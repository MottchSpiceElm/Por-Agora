"""API de ensaio recém-iniciada, cotas normais e cadastro fechado."""
import os
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from invite_lab import guard, convites

guard()
if not __debug__ or convites.mode() != 'closed':
    raise SystemExit('Exige ambiente fechado e Python sem otimização.')


def attempt(path, index, read=False):
    ip = f'192.0.2.{index+1}'
    request = Request(os.environ['TEST_API']+path, None if read else b'{}',
                      {'Content-Type': 'application/json', 'CF-Connecting-IP': ip,
                       'X-Forwarded-For': ip, 'X-Real-IP': ip})
    try:
        result = urlopen(request, timeout=5)
    except HTTPError as error:
        result = error
    with result:
        if result.status == 429:
            assert 'no-store' in {v.strip() for v in result.headers['Cache-Control'].split(',')}
            return int(result.headers['Retry-After'])
        assert result.status in (400,401,403,422)
        return 0


for routes, limit, window, read in [
        (('/register','/auth/register'),5,3600,False),
        (('/login',),10,900,False), (('/refresh',),30,900,False),
        (('/swaps',),10,60,False), (('/users/search?q=abc',),30,60,True),
        (('/relations/abc/request','/relations/xyz/%72equest'),20,3600,False),
        (('/account/export',),3,900,True), (('/account/delete',),5,900,False)]:
    for i in range(limit):
        assert attempt(routes[i % len(routes)], i, read) == 0
    for path in routes:
        assert 1 <= attempt(path, limit, read) <= window
assert attempt('/relations/abc/cancel', 0) == 0
assert convites.mode() == 'closed'
print('OK 8 cotas, cabeçalhos ignorados, aliases, cancelamento, Retry-After e closed')
