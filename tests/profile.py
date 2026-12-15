"""Apenas em banco de ensaio local. Usa contas fictícias sem dados pessoais."""
import io
import json
import os
import re
import secrets
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen
from PIL import Image

base = os.environ["TEST_API"]
if not re.fullmatch(r"http://127\.0\.0\.1:[0-9]+", base):
    raise SystemExit("Use a API de ensaio em loopback.")


def call(path, token=None, body=None, status=200):
    headers = {}
    if token:
        headers["Authorization"] = "Bearer " + token
    if isinstance(body, bytes):
        headers["Content-Type"] = "multipart/form-data; boundary=Agora"
    elif body is not None:
        headers["Content-Type"] = "application/json"
        body = json.dumps(body).encode()
    try:
        response = urlopen(Request(base + path, body, headers), timeout=15)
    except HTTPError as error:
        response = error
    with response:
        assert response.status == status, (status, response.status)
        if status == 200:
            if path.startswith("/relations/"):
                assert "no-store" in response.headers["Cache-Control"]
            return json.load(response)


prefix = 'perfil' + secrets.token_hex(4)
me, target, other = [prefix + c for c in 'abc']
password = secrets.token_hex(8)


def register(handle, pwd):
    return call('/register', body={'handle': handle, 'password': pwd})['token']


x = register(me, password)
y = register(target, secrets.token_hex(16))
z = register(other, secrets.token_hex(16))


def state(token=x, handle=target, status=200):
    return call('/relations/' + handle, token, status=status)


def act(action, token=x, handle=target, status=204):
    call('/relations/' + handle + '/' + action, token, {}, status)


def upload(visibility):
    buf = io.BytesIO()
    Image.new('RGB', (40, 40), 'green').save(buf, 'PNG')
    body = (b'--Agora\r\nContent-Disposition: form-data; name="details"\r\n\r\n'
            + json.dumps({'visibility': visibility}).encode()
            + b'\r\n--Agora\r\nContent-Disposition: form-data; name="photo"; filename="pic.png"\r\n\r\n'
            + buf.getvalue() + b'\r\n--Agora--\r\n')
    return call('/swaps', y, body)['id']


def visible():
    return [item['id'] for item in call('/profiles/' + target, x)]


state(None, status=401)
state(x, me, 404)
state(x, prefix + 'missing', 404)
empty = {'following': False, 'friendship': 'none', 'seq': None}
assert state() == empty
pub, restricted, private = [upload(v) for v in ('public', 'friends', 'private')]
act('follow')
act('follow', status=409)
assert state() == dict(empty, following=True)
assert state(y, me) == empty and visible() == [pub]
act('request')
seq = state()['seq']
assert seq and state()['friendship'] == 'sent'
assert state(y, me) == dict(empty, friendship='received', seq=seq)
assert state(z) == empty and visible() == [pub]
act('accept?seq=' + str(seq), y, me)
assert state()['friendship'] == 'friends' and state()['following']
assert visible() == [restricted, pub]
act('unfollow')
assert state() == dict(empty, friendship='friends', seq=seq)
act('unfriend?seq=' + str(seq))
assert state() == empty and visible() == [pub]
act('follow')
act('block', y, me)
state(status=404)
state(y, me, 404)
act('follow', status=404)
act('request', status=404)
act('unblock', y, me)
assert state() == empty
print('OK - perfil, seguir, amizade, privacidade e bloqueios')
if os.getenv('G53') == '1':
    act('request', z, me)
    print('Login fictício e senha temporária', me, password)
    print('Perfil com foto pública', target)
    print('Pedido recebido de', other)
