"""Apenas em banco de ensaio local. Usa contas fictícias sem dados pessoais."""
import io
import json
import os
import re
import secrets
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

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
            if path.startswith("/users/search"):
                assert "no-store" in response.headers["Cache-Control"]
            return json.load(response)


from concurrent.futures import ThreadPoolExecutor

prefix = 'amiz' + secrets.token_hex(4)
names = [prefix + str(i) for i in range(13)]
tokens = [call('/register', body={'handle': h, 'password': secrets.token_hex(18)})['token']
          for h in names]


def page(i, kind='received', suffix=''):
    return call('/friendships/' + kind + suffix, tokens[i])


def act(i, j, action, seq=None, status=204):
    suffix = '' if seq is None else '?seq=' + str(seq)
    call('/relations/' + names[j] + '/' + action + suffix, tokens[i], {}, status)


call('/friendships/received', status=401)
act(0, 0, 'request', status=404)
for i in range(1, 12):
    act(i, 0, 'request')
first = page(0)
assert len(first['items']) == 10 and first['next']
last = page(0, suffix='?after=' + str(first['next']))
assert [r['handle'] for r in first['items'] + last['items']] == names[11:0:-1]
assert not last['next'] and not page(12)['items']
seq = page(1, 'sent')['items'][0]['seq']
act(0, 1, 'request', status=409)
act(1, 0, 'accept', seq, 404)
act(1, 0, 'decline', seq, 404)
act(0, 1, 'cancel', seq, 404)
act(0, 1, 'unfriend', seq, 404)
act(0, 1, 'decline', seq)
assert not page(1, 'sent')['items']
act(1, 0, 'request')
act(0, 1, 'accept', seq, 404)
seq = page(1, 'sent')['items'][0]['seq']
act(1, 0, 'cancel', seq)
act(0, 1, 'accept', seq, 404)
act(1, 0, 'request')
seq = page(1, 'sent')['items'][0]['seq']
act(0, 1, 'accept', seq)
act(1, 0, 'cancel', seq, 404)
act(0, 1, 'decline', seq, 404)
assert page(0, 'friends')['items'][0]['handle'] == names[1]
assert page(1, 'friends')['items'][0]['handle'] == names[0]
act(1, 0, 'unfriend', seq)
assert not page(0, 'friends')['items']
act(2, 0, 'block')
assert not page(2, 'sent')['items']
assert names[2] not in [r['handle'] for r in page(0)['items']]
act(0, 2, 'request', status=404)
seq = page(3, 'sent')['items'][0]['seq']


def race(args):
    i, j, action = args
    try:
        act(i, j, action, seq)
        return True
    except AssertionError as err:
        assert err.args == ((204, 404),)
        return False


with ThreadPoolExecutor(2) as pool:
    assert sum(pool.map(race, [(0, 3, 'accept'), (3, 0, 'cancel')])) == 1
assert not page(3, 'sent')['items']
print('OK - pedidos, paginação, isolamento, bloqueio e concorrência')
if os.getenv('G53') == '1':
    handle = prefix + 'teste'
    password = secrets.token_hex(8)
    call('/register', body={'handle': handle, 'password': password})
    for t in tokens[:2]:
        call('/relations/' + handle + '/request', t, {}, 204)
    print('Login fictício de ensaio', handle, password)
    print('Destinatário para testar cancelamento', names[12])
