"""Cópia local offline. Não inicia a API nem restaura em um banco existente."""
import argparse
import contextlib
import datetime
import fcntl
import hashlib
import hmac
import io
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess as sp
import sys
import tarfile
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
KEYS = ROOT / '.secrets'
MEDIA = ROOT / 'backend/storage'
BASE = dict(PATH=os.environ['PATH'], LC_ALL='C', PGCLIENTENCODING='UTF8',
            PGOPTIONS='-c timezone=UTC -c datestyle=ISO,MDY')
UUID = r'[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}'
PHOTO = re.compile(rf'pfps/{UUID}/{UUID}/(feed|thumb)\.webp')
NULL = sp.DEVNULL


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def run(*cmd, data=None, env=BASE, cwd=None):
    return sp.run(cmd, input=data, env=env, cwd=cwd, stdout=sp.PIPE,
                  stderr=NULL, check=True).stdout


def checksum(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def durable(path):
    fd = os.open(path, os.O_RDONLY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def private(path):
    require(path.is_file() and not path.is_symlink() and path.stat().st_uid == os.getuid()
            and not path.stat().st_mode & 0o077, 'Confira propriedade e permissão 600 da chave.')
    return path


def sql(env, command):
    return run('psql', '-XqAt', '-v', 'ON_ERROR_STOP=1', env=env,
               data=command.encode()).decode().strip()


def source(port):
    require(1024 <= port <= 65535, 'Porta inválida.')
    return dict(BASE, PGUSER='agora', PGDATABASE='agora', PGHOST='127.0.0.1',
                PGPORT=str(port), PGPASSWORD=private(KEYS/'db_password').read_text().strip())


def idle(env):
    require(sql(env, """SELECT mode='closed'
      AND NOT EXISTS (SELECT FROM pg_stat_activity WHERE datname=current_database()
        AND backend_type='client backend' AND pid<>pg_backend_pid())
      AND NOT EXISTS (SELECT FROM erasure_pending)
      AND (SELECT max(version)=10 AND bool_and(success) FROM _sqlx_migrations)
      FROM registration_policy WHERE singleton""") == 't',
      'Exige esquema 010, cadastro fechado, fila vazia e API e clientes parados.')


def fingerprint(env):
    # Compara conteúdo de todas as tabelas e posições das sequências.
    rows = sql(env, r"""SELECT format(
      'SELECT %L,count(*),coalesce(string_agg(h, '''' ORDER BY h COLLATE "C"),'''') FROM
      (SELECT encode(sha256(convert_to(row_to_json(t)::text,''UTF8'')),''hex'') h FROM public.%I t) q',
      tablename,tablename) FROM pg_tables WHERE schemaname='public' ORDER BY tablename COLLATE "C"
\gexec
SELECT format('SELECT %L,last_value,is_called FROM public.%I',sequencename,sequencename)
 FROM pg_sequences WHERE schemaname='public' ORDER BY sequencename COLLATE "C"
\gexec""")
    return hashlib.sha256(rows.encode()).hexdigest()


def inventory(env, storage):
    require(storage.is_dir() and not storage.is_symlink(), 'Storage local ausente.')
    expected = {f'pfps/{pair}/{variant}.webp' for pair in
                sql(env, "SELECT owner::text||'/'||id::text FROM pfp_assets").splitlines()
                for variant in ('feed', 'thumb')}
    actual = {}
    for folder, dirs, files in os.walk(storage, onerror=fail_walk):
        for name in dirs + files:
            path = Path(folder)/name
            require(not path.is_symlink(), 'Link no storage.')
            if path.is_dir():
                continue
            rel = path.relative_to(storage).as_posix()
            require(path.is_file() and PHOTO.fullmatch(rel) and path.stat().st_nlink == 1,
                    'Objeto inesperado no storage.')
            actual[rel] = checksum(path)
    require(expected == actual.keys(), 'Variantes ausentes ou órfãs. Não prossiga.')
    return actual


def fail_walk(error):
    raise error


def journal(env):
    key = private(KEYS/'erasure').read_bytes().strip()
    raw = private(KEYS/'ledger').read_bytes()
    mac, body = raw.split(b'\n', 1)
    require(re.fullmatch(rb'[0-9a-f]{64}', key) and hmac.compare_digest(
        mac, hmac.digest(key, b'ledger-v1:'+body, 'sha256').hex().encode()),
        'Registro de exclusões inválido.')
    require(set(json.loads(body)) == set(sql(env, 'SELECT tag FROM erasure_ledger').splitlines()),
            'Registro divergente. Reconciliar antes de copiar.')
    return raw


@contextlib.contextmanager
def encrypt(path, recipient):
    with path.open('xb') as target:
        with sp.Popen(['age', '-r', recipient], env=BASE, stdin=sp.PIPE,
                      stdout=target, stderr=NULL) as proc:
            with proc.stdin as stream:
                yield stream
            require(proc.wait() == 0, 'Falha na cifragem.')
        os.fsync(target.fileno())


def pack(args):
    require(not os.getenv('AWS_BUCKET'), 'Somente storage local.')
    dest = args.output.resolve()
    require(not dest.is_relative_to(ROOT), 'Guarde a cópia fora do projeto.')
    with (KEYS/'maintenance.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        env = source(args.port)
        idle(env)
        ledger = journal(env)
        dest.mkdir(mode=0o700)
        if args.action == 'backup':
            files = inventory(env, MEDIA)
            db_hash = fingerprint(env)
            with encrypt(dest/'database.age', args.recipient) as stream:
                sp.run(['pg_dump', '-Fc', '--no-owner', '--no-acl'], env=env,
                       stdout=stream, stderr=NULL, check=True)
            with encrypt(dest/'images.age', args.recipient) as stream:
                with tarfile.open(mode='w|', fileobj=stream) as tar:
                    for rel in sorted(files):
                        tar.add(MEDIA/rel, arcname=rel, recursive=False)
            require(db_hash == fingerprint(env) and files == inventory(env, MEDIA),
                    'Dados alterados durante a cópia.')
            manifest = dict(version=1, utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                            database=db_hash, files=files,
                            encrypted={k:checksum(dest/k) for k in ('database.age','images.age')})
            with encrypt(dest/'manifest.age', args.recipient) as stream:
                stream.write(json.dumps(manifest, sort_keys=True).encode())
        with encrypt(dest/'ledger.age', args.recipient) as stream:
            stream.write(ledger)
        idle(env)
        require(ledger == journal(env), 'O registro mudou durante a cópia.')
        durable(dest)
        durable(dest.parent)
        if args.action == 'backup':
            print('MANIFEST_SHA256', checksum(dest/'manifest.age'))
        print('LEDGER_SHA256', checksum(dest/'ledger.age'))


@contextlib.contextmanager
def decrypt(path, identity):
    with sp.Popen(['age', '-d', '-i', str(identity), str(path)], env=BASE,
                  stdout=sp.PIPE, stderr=NULL) as proc:
        with proc.stdout as stream:
            yield stream
            shutil.copyfileobj(stream, sink, length=65536)
        require(proc.wait() == 0, 'Falha de autenticação age.')


def verify(path, expected):
    require(path.is_file() and not path.is_symlink() and checksum(path) == expected,
            'Hash externo divergente. Recuperação bloqueada.')


def unpack(args, storage, files):
    seen = set()
    with decrypt(args.bundle/'images.age', args.identity) as stream:
        with tarfile.open(mode='r|', fileobj=stream) as tar:
            for entry in tar:
                rel = entry.name
                require(entry.isfile() and PHOTO.fullmatch(rel) and rel in files and rel not in seen
                        and 0 < entry.size <= 8*1024*1024, 'Entrada de imagem inválida.')
                path = storage/rel
                path.parent.mkdir(parents=True, exist_ok=True)
                with tar.extractfile(entry) as src, path.open('xb') as out:
                    shutil.copyfileobj(src, out)
                verify(path, files[rel])
                seen.add(rel)
    require(seen == files.keys(), 'Cópia de imagens incompleta.')


def restore(args):
    root = args.output.resolve()
    parent = root.parent
    require(not root.is_relative_to(ROOT) and re.fullmatch(r'/[A-Za-z0-9_./-]+',str(root))
            and len(str(root)) <= 78, 'Escolha um caminho curto e novo fora do projeto.')
    require(parent.stat().st_uid == os.getuid() and not parent.stat().st_mode & 0o077,
            'A pasta mãe deve ser privada, modo 700.')
    fs = run('stat', '-f', '-c', '%T', parent).strip()
    if fs != b'tmpfs':
        device = run('findmnt','-n','-o','SOURCE','-T',parent).decode().strip().split('[')[0]
        require(device.startswith('/dev/') and b'crypt' in
                run('lsblk','-snro','TYPE',device).split(), 'Use tmpfs ou volume cifrado.')
    private(args.identity)
    key = private(args.key).read_text().strip()
    verify(args.bundle/'manifest.age', args.manifest_sha)
    verify(args.ledger, args.ledger_sha)
    with decrypt(args.bundle/'manifest.age',args.identity) as stream:
        manifest = json.load(stream)
    require(manifest['version']==1, 'Versão incompatível.')
    for name in ('database.age','images.age'):
        verify(args.bundle/name,manifest['encrypted'][name])
    root.mkdir(mode=0o700)
    storage = root/'storage'
    storage.mkdir()
    ledger = root/'ledger'
    with decrypt(args.ledger, args.identity) as stream:
        ledger.write_bytes(stream.read())
    unpack(args, storage, manifest['files'])
    data = root/'pgdata'
    env = dict(BASE, PGHOST=str(root), PGDATABASE='agora', PGUSER='agora', PGPORT='5432',
               TMPDIR=str(root))
    run('initdb','-D',data,'-U','agora','--auth-local=trust','--auth-host=reject',
        '--locale=C','-E','UTF8',env=env)
    run('pg_ctl','-D',data,'-l',root/'postgres.log','-o',
        f"-k {root} -c listen_addresses='' -c shared_buffers=16MB -c jit=off",
        '-w','start',env=env)
    try:
        run('createdb','agora',env=env)
        require(sql(env,'SHOW listen_addresses')=='', 'Rede habilitada.')
        with decrypt(args.bundle/'database.age',args.identity) as stream:
            sp.run(['pg_restore','-e','-1','-O','-x','-d','agora'], env=env,
                   stdin=stream, stdout=NULL, stderr=NULL, check=True)
        require(fingerprint(env)==manifest['database'] and inventory(env,storage)==manifest['files'],
                'Banco ou mídia divergente antes da supressão.')
        offline = dict(BASE, DATABASE_URL='postgresql://agora@localhost/agora?host='+quote(str(root),safe=''),
                       ERASURE_KEY=key, ERASURE_FILE=str(ledger), LATEST_LEDGER_SHA256=checksum(ledger),
                       JWT_SECRET=secrets.token_hex(32),TMPDIR=str(root))
        run(args.binary.resolve(),'--restore-ledger',env=offline,cwd=root)
        idle(env)
        require(sql(env, """SELECT NOT EXISTS(SELECT FROM sessions)
            AND NOT EXISTS(SELECT FROM refresh_history)
            AND NOT EXISTS(SELECT FROM invites WHERE used_at IS NULL AND revoked_at IS NULL)""")=='t',
            'Credenciais antigas ainda presentes.')
        tags = set(json.loads(ledger.read_bytes().split(b'\n',1)[1]))
        require(tags==set(sql(env,'SELECT tag FROM erasure_ledger').splitlines()),
                'Registro incompleto.')
        from uuid import UUID
        for identifier in sql(env,'SELECT id FROM users').splitlines():
            require(hmac.digest(key.encode(), b'account-v1:'+UUID(identifier).bytes,'sha256').hex()
                    not in tags, 'Titular suprimido reapareceu.')
        inventory(env,storage)
    finally:
        run('pg_ctl','-D',data,'-m','fast','-w','stop',env=env)
    durable(root)
    print('OK Banco e imagens conferidos. Exclusões reaplicadas. Sessões invalidadas. Cadastro fechado. Banco parado.')


def main():
    os.umask(0o077)
    parser=argparse.ArgumentParser()
    commands=parser.add_subparsers(dest='action',required=True)
    for mode in ('backup','ledger'):
        cmd=commands.add_parser(mode)
        cmd.add_argument('--port',required=True,type=int)
        cmd.add_argument('--recipient',required=True)
        cmd.add_argument('--output',required=True,type=Path)
    cmd=commands.add_parser('restore')
    for name in ('bundle','identity','key','ledger','output','binary'):
        cmd.add_argument('--'+name,required=True,type=Path)
    for name in ('manifest-sha','ledger-sha'):
        cmd.add_argument('--'+name,required=True)
    args=parser.parse_args()
    if args.action=='restore':
        restore(args)
    else:
        pack(args)


if __name__=='__main__':
    try:
        with open(os.devnull,'wb') as sink:
            main()
    except Exception:
        sys.exit('Operação interrompida. Confira versões, espaço, permissões, origem e chaves. Não use um destino parcial.')
