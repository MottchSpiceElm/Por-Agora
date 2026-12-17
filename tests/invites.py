"""Teste de integração somente em projeto fictício. Não imprime credenciais."""
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import secrets
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from invite_lab import guard, acceptance, convites as admin

guard()
base = os.environ['TEST_API']
markers = []


def call(path, payload, expected=(200,)):
    request = Request(base + path, json.dumps(payload).encode(),
                      {'Content-Type': 'application/json'})
    try:
        result = urlopen(request, timeout=20)
    except HTTPError as error:
        result = error
    with result:
        assert result.status in expected, (path, result.status)
        if result.status == 200:
            data = json.load(result)
            markers.extend([data['refresh_token'], data['token']])
            return data


def form(code):
    return dict(handle='lab_' + secrets.token_hex(6),
                password=secrets.token_hex(16), invite=code, **acceptance())


def run():
    assert admin.mode() == 'closed'
    ident, _, code = admin.issue(5)
    markers.append(code)
    user = form(code)
    markers.append(user['password'])
    call('/register', user, (403,))
    assert admin.mode('invite') == 'invite'
    call('/register', {}, (422,))
    call('/register', dict(user, invite=None), (410,))
    call('/register', form(secrets.token_hex(16)), (410,))
    call('/register', dict(user, password='x'), (400,))
    registered = call('/register', dict(user, invite=code.upper()))
    call('/register', form(code), (410,))
    assert not admin.revoke(ident)
    assert admin.sql(f"SELECT encode(code_hash,'hex') FROM invites WHERE id='{ident}'") == hashlib.sha256(code.encode()).hexdigest()
    assert admin.sql(f"SELECT row_to_json(i) FROM invites i WHERE id='{ident}'").find(code) == -1
    ident, _, revoked = admin.issue(5)
    assert admin.revoke(ident)
    call('/register', form(revoked), (410,))
    ident, _, expired = admin.issue(1)
    admin.sql(f"""UPDATE invites SET created_at=now()-interval '2 minutes',
        expires_at=now()-interval '1 minute' WHERE id='{ident}'""")
    call('/register', form(expired), (410,))
    _, _, retry = admin.issue(5)
    call('/register', dict(user, invite=retry), (409,))
    call('/register', form(retry))
    _, _, shared = admin.issue(5)
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        results = list(pool.map(lambda _: call('/register', form(shared), (200, 410)), range(2)))
    assert sum(bool(r) for r in results) == 1
    assert admin.mode('closed') == 'closed'
    call('/register', form(admin.issue(5)[2]), (403,))
    call('/login', dict(handle=user['handle'], password=user['password']))
    attempt = secrets.token_hex(32)
    markers.append(attempt)
    body = dict(refresh_token=registered['refresh_token'], attempt_id=attempt)
    assert call('/refresh', body) == call('/refresh', body)
    call('/refresh', dict(body, attempt_id=secrets.token_hex(32)), (401,))
    if 'TEST_LOG' in os.environ:
        logs = Path(os.environ['TEST_LOG']).read_bytes()
        assert b'Por Agora: API pronta' in logs, 'Confira a captura da saída da API'
        assert all(x.encode() not in logs for x in markers)
        print('OK: marcadores de credenciais ausentes na saída da API')
    print('OK: fechado, convite, revogação, validade, rollback, corrida, login e renovação')


try:
    run()
finally:
    admin.mode('closed')
