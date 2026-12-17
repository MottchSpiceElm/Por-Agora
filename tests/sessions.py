"""Testes com API local descartável. Nunca imprime tokens ou senhas."""
import concurrent.futures
import json
import os
from invite_lab import invited
import secrets
import time
from urllib.request import Request, urlopen
from urllib.error import HTTPError

base = os.environ['TEST_API']
assert base.startswith('http://127.0.0.1:') and base.split(':')[-1].isdigit()


def call(route, data=None, token=None, codes=(200,)):
    headers = {'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    req = Request(base + '/' + route, None if data is None else json.dumps(data).encode(), headers)
    try:
        response = urlopen(req, timeout=10)
    except HTTPError as error:
        response = error
    with response:
        assert response.status in codes, (route, response.status)
        if response.status != 200:
            return None
        if route != 'feed':
            assert 'no-store' in response.headers.get('Cache-Control', '')
        return json.load(response)


def refresh(session):
    return {'refresh_token': session['refresh_token']}


credentials = {'handle': 'ensaio_' + secrets.token_hex(5), 'password': secrets.token_hex(20)}
a = call('register', invited(credentials))
b = call('login', credentials)
assert a['token'] != b['token'] and a['expires_in'] == 900
call('feed', token=a['token'])
call('feed', token=a['refresh_token'], codes=(401,))
call('feed', token=a['token'] + 'x', codes=(401,))
call('refresh', {'refresh_token': a['token']}, codes=(401,))


def attempt(session):
    return dict(refresh(session), attempt_id=secrets.token_hex(32))


def denied(session):
    call('feed', token=session['token'], codes=(401,))
    call('refresh', attempt(session), codes=(401,))


req = attempt(a)
call('refresh', dict(req, attempt_id='bad'), codes=(400,))
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    first, second = list(pool.map(lambda _: call('refresh', req), range(2)))
assert first == second and first['refresh_token'] != a['refresh_token']
time.sleep(1.05)
assert call('refresh', req) == first
call('feed', token=first['token'])
call('refresh', attempt(a), codes=(401,))
denied(first)
denied(a)
call('feed', token=b['token'])

# Antecessor antigo, inclusive com a mesma tentativa, após a segunda troca.
c = call('login', credentials)
old = attempt(c)
d = call('refresh', old)
e = call('refresh', attempt(d))
call('refresh', old, codes=(401,))
denied(e)

# Disputa entre dois identificadores distintos revoga até o resultado vencedor.
f = call('login', credentials)
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    grants = list(filter(None, pool.map(lambda r: call('refresh', r, codes=(200, 401)),
                                       [attempt(f), attempt(f)])))
assert len(grants) == 1
denied(grants[0])

# Logout após perda da resposta, usando o token já consumido.
g = call('login', credentials)
h = call('refresh', attempt(g))
for _ in range(2):
    call('logout', refresh(g), codes=(204,))
denied(h)

legacy = call('login', credentials)
new = call('refresh', refresh(legacy))
call('refresh', refresh(legacy), codes=(401,))
denied(new)

late = call('login', credentials)
req = attempt(late)
latest = call('refresh', req)
time.sleep(10.2)
call('refresh', req, codes=(401,))
denied(latest)
call('feed', token=b['token'])
call('logout', refresh(b), codes=(204,))
denied(b)
print('OK: idempotência, concorrência, reuso, expiração, logout e isolamento')
