"""Testes com API local descartável. Nunca imprime tokens ou senhas."""
import concurrent.futures
import json
import os
import secrets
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
a = call('register', credentials)
b = call('login', credentials)
assert a['token'] != b['token'] and a['expires_in'] == 900
call('feed', token=a['token'])
call('feed', token=a['refresh_token'], codes=(401,))
call('feed', token=a['token'] + 'x', codes=(401,))
call('refresh', {'refresh_token': a['token']}, codes=(401,))
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    winners = list(filter(None, pool.map(
        lambda _: call('refresh', refresh(a), codes=(200, 401)), range(2))))
assert len(winners) == 1
c = winners[0]
assert c['refresh_token'] != a['refresh_token']
call('refresh', refresh(a), codes=(401,))
call('feed', token=c['token'])
for _ in range(2):
    call('logout', refresh(c), codes=(204,))
for previous in [a, c]:
    call('feed', token=previous['token'], codes=(401,))
call('refresh', refresh(c), codes=(401,))
call('feed', token=b['token'])
call('logout', refresh(b), codes=(204,))
print('OK: sessão, concorrência, rotação, revogação e isolamento')
