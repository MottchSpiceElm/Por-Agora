"""Somente ambiente descartável. Nenhuma credencial é impressa."""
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


def post(data, expected, route='/auth/register'):
    req = Request(base + route, json.dumps(data).encode(), {'Content-Type': 'application/json'})
    try:
        res = urlopen(req, timeout=15)
    except HTTPError as err:
        res = err
    with res:
        assert res.status == expected, (route, res.status)
        if expected == 422:
            assert json.load(res)['error']
        if expected == 200:
            return json.load(res)


def run():
    assert admin.mode() == 'closed'
    with urlopen(base + '/legal/notice', timeout=10) as res:
        assert 'no-store' in res.headers['Cache-Control']
        documents = json.load(res)
    for kind in ('privacy', 'terms'):
        text = documents[kind]
        assert 'RASCUNHO — Beta Fechada para Revisão Jurídica' in text
        assert hashlib.sha256(text.encode()).hexdigest() == documents[kind + '_version']
    ident, code = admin.issue(5)[::2]
    name = 'legal_' + secrets.token_hex(6)
    data = dict(handle=name, password=secrets.token_hex(16), invite=code, **acceptance())
    post(data, 403)
    assert admin.mode('invite') == 'invite'
    for key in ('adult_confirmed', 'privacy_accepted', 'terms_accepted',
                'privacy_version', 'terms_version'):
        incomplete = data.copy()
        del incomplete[key]
        post(incomplete, 422)
        post(dict(data, **{key: 'old' if key.endswith('version') else False}), 422)
    post(dict(data, adult_confirmed='true'), 422)
    post(dict(data, terms_accepted=False), 422, '/register')
    assert admin.sql(f"SELECT used_at IS NULL FROM invites WHERE id='{ident}'") == 't'
    assert admin.sql(f"SELECT count(*) FROM users WHERE handle='{name}'") == '0'
    before = admin.sql('SELECT extract(epoch FROM clock_timestamp())')
    result = post(dict(data, accepted_at='1970-01-01T00:00:00Z'), 200)
    after = admin.sql('SELECT extract(epoch FROM clock_timestamp())')
    check = admin.sql(f"""SELECT count(*) FROM registration_consents c
        JOIN users u ON u.id=c.user_id
        JOIN legal_documents p ON p.version=c.privacy_version
        JOIN legal_documents t ON t.version=c.terms_version
        WHERE u.handle='{name}' AND adult_confirmed AND privacy_accepted AND terms_accepted
        AND c.privacy_version='{data["privacy_version"]}' AND c.terms_version='{data["terms_version"]}'
        AND extract(epoch FROM accepted_at) BETWEEN {before} AND {after}
        AND EXISTS(SELECT FROM sessions WHERE user_id=u.id)""")
    assert check == '1'
    assert admin.sql(f"SELECT used_at IS NOT NULL FROM invites WHERE id='{ident}'") == 't'
    post(data, 410)
    other, _, fresh = admin.issue(5)
    post(dict(data, invite=fresh), 409)
    assert admin.sql(f"SELECT used_at IS NULL FROM invites WHERE id='{other}'") == 't'
    assert admin.revoke(other)
    if 'TEST_LOG' in os.environ:
        logs = Path(os.environ['TEST_LOG']).read_bytes()
        assert b'Por Agora: API pronta' in logs
        assert all(v.encode() not in logs for v in (
            name, code, fresh, data['password'], result['refresh_token'], result['token']))
        print('OK: saída da API sem marcadores de cadastro')
    print('OK: documentos, rejeições, convite intacto, aceite, horário do servidor e rollback')


try:
    run()
finally:
    admin.mode('closed')
