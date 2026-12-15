"""Primitivas do ensaio local. Não usa credenciais, URLs ou volumes da aplicação."""
from contextlib import contextmanager
from hashlib import sha256
import json
from pathlib import Path
import re
import shutil
import subprocess as sp

from PIL import Image


def require(condition, message):
    if not condition:
        raise ValueError(message)


@contextmanager
def lab():
    # Apenas o contêiner recém-criado é encerrado. Nenhuma porta ou montagem do host.
    cid = sp.check_output([
        'docker', 'run', '--rm', '-d', '--network', 'none', '--shm-size=192m',
        '--user', 'postgres', '--entrypoint', 'sleep', 'postgres:17-alpine', '1800'
    ], text=True).strip()
    try:
        yield cid
    finally:
        sp.run(['docker', 'stop', '-t', '2', cid], check=True, stdout=sp.DEVNULL)


class Cluster:
    def __init__(self, cid):
        self.cmd = ['docker', 'exec', '-i', '-u', 'postgres', cid]
        self.root = self.run('mktemp', '-d', '/dev/shm/pa.XXXXXXXX').strip()
        require(re.fullmatch(r'/dev/shm/pa\.[a-zA-Z0-9]{8}', self.root), 'Pasta inválida')
        self.data = self.root + '/data'
        self.connection = ['-h', self.root, '-U', 'agora', '-d', 'postgres']

    def run(self, *cmd, **kwargs):
        return sp.check_output(self.cmd + list(cmd), text=True, **kwargs)

    def sql(self, sql):
        return self.run('psql', *self.connection, '-XqAt', '-v', 'ON_ERROR_STOP=1',
                        input=sql).strip()

    def __enter__(self):
        self.run('initdb', '-D', self.data, '-U', 'agora', '--auth-local=trust',
                 '--auth-host=reject', '--wal-segsize=1', '--locale=C', '-E', 'UTF8')
        self.run('pg_ctl', '-D', self.data, '-l', self.root + '/server.log',
                 '-o', f"-k {self.root} -c listen_addresses='' -c shared_buffers=4MB",
                 '-w', 'start')
        require(self.sql('SHOW listen_addresses') == '', 'Rede habilitada')
        return self

    def __exit__(self, *_):
        self.run('pg_ctl', '-D', self.data, '-m', 'fast', '-w', 'stop')
        # Diretório privado criado por mktemp dentro do laboratório descartável.
        self.run('find', self.root, '-depth', '-delete')

    def fingerprint(self):
        tables = self.sql("SELECT tablename FROM pg_tables WHERE schemaname='public' ORDER BY 1")
        result = {}
        for name in tables.splitlines():
            require(re.fullmatch('[a-z_][a-z_0-9]*', name), 'Tabela inesperada')
            query = f'''SELECT count(*), encode(sha256(convert_to(
                coalesce(string_agg(h,'' ORDER BY h),''),'UTF8')),'hex')
                FROM (SELECT encode(sha256(convert_to(row_to_json(t)::text,'UTF8')),'hex') h
                FROM public."{name}" t) z'''
            result[name] = self.sql("SET timezone='UTC'; " + query)
        result['sequences'] = self.sql(r"""
            SELECT format('SELECT %L,last_value,is_called FROM public.%I',sequencename,sequencename)
            FROM pg_sequences WHERE schemaname='public' ORDER BY sequencename
            \gexec
        """)
        return result


def digest(path):
    h = sha256()
    with path.open('rb') as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def inventory(db, storage):
    require(storage.is_dir() and not storage.is_symlink(), 'Armazenamento inválido')
    require(db.sql('''SELECT count(*) FROM pfp_assets a WHERE NOT EXISTS
        (SELECT FROM pfp_swaps s WHERE s.asset=a.id AND s.owner=a.owner)''') == '0',
        'Imagem sem troca')
    require(db.sql('''SELECT count(*) FROM pfp_swaps s LEFT JOIN pfp_assets a
        ON (s.owner,s.asset)=(a.owner,a.id) WHERE a.id IS NULL''') == '0',
        'Referência quebrada')
    expected = {}
    for key in db.sql("SELECT owner::text||'/'||id::text FROM pfp_assets ORDER BY id").splitlines():
        for variant, size in [('feed', 640), ('thumb', 256)]:
            expected[f'pfps/{key}/{variant}.webp'] = size
    actual = set()
    for path in storage.rglob('*'):
        require(not path.is_symlink(), 'Link simbólico')
        if not path.is_dir():
            require(path.is_file(), 'Arquivo especial')
            actual.add(path.relative_to(storage).as_posix())
    require(actual == set(expected), 'Variantes ausentes ou extras')
    result = {}
    for name, size in expected.items():
        path = storage / name
        with Image.open(path) as img:
            require(img.format == 'WEBP' and img.size == (size, size), 'Variante inválida')
            img.load()
        result[name] = digest(path)
    return result


def capture(db, storage, dest):
    dest.mkdir(mode=0o700)
    before = db.fingerprint()
    files = inventory(db, storage)
    with (dest / 'db.dump').open('xb') as dump:
        sp.run(db.cmd + ['pg_dump', *db.connection, '-Fc'], stdout=dump, check=True)
    shutil.copytree(storage, dest / 'storage', symlinks=True)
    require(inventory(db, dest / 'storage') == files and inventory(db, storage) == files
            and db.fingerprint() == before, 'Origem alterada')
    (dest / 'database.json').write_text(json.dumps(before, sort_keys=True))
    manifest = {name: digest(dest / name) for name in ('db.dump', 'database.json')}
    manifest.update({'storage/' + name: value for name, value in files.items()})
    sums = dest / 'SHA256SUMS'
    sums.write_text(''.join(f'{value}  {name}\n' for name, value in sorted(manifest.items())))
    return digest(sums)


def verify(bundle, anchor):
    sums = bundle / 'SHA256SUMS'
    require(not bundle.is_symlink() and not sums.is_symlink() and digest(sums) == anchor,
            'Manifesto alterado')
    actual = {}
    for path in bundle.rglob('*'):
        require(not path.is_symlink(), 'Link simbólico')
        if not path.is_dir() and path != sums:
            require(path.is_file(), 'Arquivo especial')
            actual[path.relative_to(bundle).as_posix()] = digest(path)
    require(sums.read_text() == ''.join(f'{h}  {p}\n' for p, h in sorted(actual.items())),
            'Integridade inválida')


def restore(db, bundle, anchor, dest):
    verify(bundle, anchor)
    require(not dest.exists() and not dest.is_symlink(), 'Destino ocupado')
    require(db.sql("SELECT count(*) FROM pg_tables WHERE schemaname='public'") == '0',
            'Banco ocupado')
    with (bundle / 'db.dump').open('rb') as dump:
        sp.run(db.cmd + ['pg_restore', *db.connection, '--single-transaction',
                         '--exit-on-error'], stdin=dump, check=True)
    shutil.copytree(bundle / 'storage', dest, symlinks=True)
    require(db.fingerprint() == json.loads((bundle / 'database.json').read_text()),
            'Divergência nas tabelas ou sequências')
    require(inventory(db, dest) == inventory(db, bundle / 'storage'), 'Imagens divergentes')
    verify(bundle, anchor)
