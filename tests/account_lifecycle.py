"""Somente ensaio local. Restaura o dump em um banco descartável novo."""
import hashlib
import io
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess as sp
import tempfile
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from uuid import UUID
from zipfile import ZipFile
from PIL import Image
from invite_lab import guard, invited, convites as admin

guard()
root = Path(__file__).resolve().parents[1]
url = os.environ['TEST_API']
project = os.environ['COMPOSE_PROJECT_NAME']
storage = root / 'backend/storage'
keys = root / '.secrets'
binary = Path(os.environ.get('CARGO_TARGET_DIR', root / 'backend/target')).resolve() / 'debug/por-agora'
assert binary.is_file() and os.environ['DB_PORT'] == '55489'


def call(path, token='', data=None, expected=200):
    headers = {}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    if isinstance(data, bytes):
        headers['Content-Type'] = 'multipart/form-data; boundary=Agora'
    elif data is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(data).encode()
    try:
        response = urlopen(Request(url + path, data, headers), timeout=30)
    except HTTPError as error:
        response = error
    with response:
        assert response.status == expected, (expected, response.status)
        if expected == 200:
            if path == '/account/export':
                assert 'no-store' in response.headers['Cache-Control']
            return json.load(response) if response.headers.get_content_type() == 'application/json' else response.read()


def db(*args, data=None):
    return sp.run(['docker', 'compose', '-f', str(root / 'compose.yaml'), '-p', project,
                   'exec', '-T', 'db', *args], input=data, capture_output=True, check=True).stdout


def restore(snapshot, folder, uid):
    name = 'rollback_' + secrets.token_hex(7)
    db('createdb', '-U', 'agora', name)
    try:
        db('pg_restore', '-e', '-U', 'agora', '-d', name, data=snapshot)
        def count(query):
            return db('psql', '-XAt', '-U', 'agora', '-d', name, '-c', query).strip()
        query = f"SELECT count(*) FROM users WHERE id='{uid}'"
        assert count(query) == b'1'
        ledger = keys / 'ledger'
        env = dict(ERASURE_FILE=str(ledger), ERASURE_KEY=(keys/'erasure').read_text().strip(),
                   JWT_SECRET=secrets.token_hex(32), LATEST_LEDGER_SHA256='0'*64,
                   DATABASE_URL="postgres://agora:" + (keys/'db_password').read_text().strip()
                   + '@127.0.0.1:' + os.environ['DB_PORT'] + '/' + name)
        def replay():
            return sp.run([binary, '--restore-ledger'], cwd=folder, env=env,
                          capture_output=True, timeout=45).returncode
        assert replay() != 0 and count(query) == b'1'
        env['LATEST_LEDGER_SHA256'] = hashlib.sha256(ledger.read_bytes()).hexdigest()
        assert replay() == replay() == 0
        assert count(query) == b'0' and count('SELECT count(*) FROM sessions') == b'0'
        assert count('SELECT mode FROM registration_policy') == b'closed'
        assert not list((folder/'storage/pfps'/uid).rglob('*.webp'))
    finally:
        db('dropdb', '-U', 'agora', name)


def upload(token, caption):
    buf = io.BytesIO()
    Image.new('RGB', (32, 32), tuple(secrets.token_bytes(3))).save(buf, 'PNG')
    body = (b'--Agora\r\nContent-Disposition: form-data; name="details"\r\n\r\n'
            + json.dumps(dict(visibility='public', caption=caption)).encode()
            + b'\r\n--Agora\r\nContent-Disposition: form-data; name="photo"; filename="p.png"\r\n\r\n'
            + buf.getvalue() + b'\r\n--Agora--\r\n')
    return call('/swaps', token, body)['id']


def run():
    creds = [dict(handle='lab'+secrets.token_hex(6), password=secrets.token_hex(18)) for _ in range(2)]
    a, b = [call('/register', data=invited(c)) for c in creds]
    x, y = a['token'], b['token']
    second = call('/login', data=creds[0])
    other = creds[1]['handle']
    call('/relations/'+other+'/request', x, {}, 204)
    sid = upload(x, 'teste')
    foreign = upload(y, other)
    call('/account/export', expected=401)
    raw = call('/account/export', x)
    markers = [x, y, a['refresh_token'], creds[0]['password'], other, foreign, 'password_hash', 'refresh_token']
    assert all(v.encode() not in raw for v in markers)
    with ZipFile(io.BytesIO(raw)) as z:
        manifest = json.loads(z.read('manifest.json'))
        assert manifest['format_version'] == 1 and manifest['generated_at']
        assert len(z.namelist()) == 6 and set(z.namelist()) == set(manifest['sha256']) | {'manifest.json'}
        for name, digest in manifest['sha256'].items():
            assert hashlib.sha256(z.read(name)).hexdigest() == digest
        account = json.loads(z.read('account.json'))
        uid = str(UUID(account['id']))
        assert account['created_at'] and account['registration_consents']['adult_confirmed']
        assert account['handle'] == creds[0]['handle']
        assert len(json.loads(z.read('relations.json'))['friendships']) == 1
        assert [s['id'] for s in json.loads(z.read('pfp_swaps.json'))] == [sid]
        for variant in ('feed', 'thumb'):
            assert z.read(f'images/{sid}/{variant}.webp') == call(f'/media/{sid}/{variant}', y)
    call('/account/delete', x, dict(password=secrets.token_hex(16)), 403)
    call('/feed', x)
    snapshot = db('pg_dump', '-Fc', '-U', 'agora', '-d', 'agora')
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        shutil.copytree(storage, folder/'storage')
        call('/account/delete', x, dict(password=creds[0]['password']), 204)
        for session in (a, second):
            call('/feed', session['token'], expected=401)
            call('/refresh', data=dict(refresh_token=session['refresh_token'],
                                       attempt_id=secrets.token_hex(32)), expected=401)
        call('/login', data=creds[0], expected=401)
        call('/relations/'+creds[0]['handle'], y, expected=404)
        call('/media/'+sid+'/feed', y, expected=404)
        call('/media/'+foreign+'/feed', y)
        for table, column in [('users','id'), ('sessions','user_id'), ('registration_consents','user_id'),
                              ('pfp_assets','owner'), ('pfp_swaps','owner'), ('friendships','requester'),
                              ('erasure_pending','owner')]:
            assert admin.sql(f"SELECT count(*) FROM {table} WHERE {column}='{uid}'") == '0'
        assert not list((storage/'pfps'/uid).rglob('*.webp'))
        restore(snapshot, folder, uid)
    logs = Path(os.environ['TEST_LOG']).read_bytes()
    assert all(v.encode() not in logs for v in markers + [uid, creds[0]['handle']])
    print('OK ZIP, isolamento, exclusão, sessões, logs e restauração anterior com reaplicação dupla')


run()
