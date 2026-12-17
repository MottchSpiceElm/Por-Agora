"""Apenas em banco de ensaio local. Usa contas fictícias sem dados pessoais."""
import io
import json
import os
from invite_lab import invited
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
            if path.startswith("/users/search"):
                assert "no-store" in response.headers["Cache-Control"]
            return json.load(response)


prefix = 'busca' + secrets.token_hex(4)
names = [prefix + '_%02d' % i for i in range(13)]
other = prefix + 'x00'
tokens = {h: call('/register', body=invited({'handle': h, 'password': secrets.token_hex(18)}))['token']
          for h in names + [other]}
me, target = names[0:2]
x, y = tokens[me], tokens[target]


def search(q, token=x, status=200, **params):
    return call('/users/search?' + urlencode(dict(q=q, **params)), token, status=status)


def upload(visibility):
    buf = io.BytesIO()
    Image.new('RGB', (40, 40), 'green').save(buf, 'PNG')
    body = (b'--Agora\r\nContent-Disposition: form-data; name="details"\r\n\r\n'
            + json.dumps({'visibility': visibility}).encode()
            + b'\r\n--Agora\r\nContent-Disposition: form-data; name="photo"; filename="pic.png"\r\n\r\n'
            + buf.getvalue() + b'\r\n--Agora--\r\n')
    return call('/swaps', y, body)['id']


search(prefix, None, 401)
for bad in ['', '@', 'a', '@@foo', 'ab%', 'a b', 'a'*25]:
    search(bad, status=400)
search(prefix, after='xyz', status=400)
def visibility(token, enabled):
    req = Request(base + '/account/privacy', json.dumps({'searchable': enabled}).encode(),
                  {'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json'},
                  method='PATCH')
    with urlopen(req, timeout=10) as response:
        assert json.load(response) == {'searchable': enabled}
    assert call('/account/privacy', token) == {'searchable': enabled}


assert call('/account/privacy', y) == {'searchable': True}
assert search('@' + target)['items'][0]['handle'] == target
visibility(y, False)
assert not search(target)['items']
assert target not in [row['handle'] for row in search(prefix)['items']]
assert search(other)['items'][0]['handle'] == other
visibility(y, True)
page = search('  @' + prefix.upper() + '_ ')
assert len(page['items']) == 10 and page['next'] == names[10]
tail = search(prefix + '_', after=page['next'])
assert tail['next'] is None
assert page['items'] + tail['items'] == [{'handle': n, 'photo': None} for n in names[1:]]
assert not search(me)['items']
assert search(other)['items'][0]['handle'] == other
pub = upload('public')
friends = upload('friends')
private = upload('private')
assert search(target)['items'][0]['photo'] == pub
visibility(y, False)
call('/relations/' + target + '/request', x, {}, 204)
assert not search(target)['items']
seq = call('/friendships/received', y)['items'][0]['seq']
call('/relations/' + me + f'/accept?seq={seq}', y, {}, 204)
assert not search('@' + target)['items']
assert call('/account/privacy', y) == {'searchable': False}
visibility(y, True)
assert search(target)['items'][0]['photo'] == friends
call('/media/' + private + '/thumb', x, status=404)
call('/relations/' + me + '/block', y, {}, 204)
assert not search(target)['items'] and not search(me, y)['items']
call('/media/' + pub + '/thumb', x, status=404)
print('OK: prefixo, @, cursor, limites, visibilidade e bloqueio bilateral')
