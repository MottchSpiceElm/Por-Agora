"""Somente laboratório. Compara entradas sintéticas e testa reenvios concorrentes."""
import io
import json
import os
import random
import secrets
import statistics
import time
from concurrent.futures import ThreadPoolExecutor
from urllib.request import Request, urlopen
from urllib.error import HTTPError

from PIL import Image
from invite_lab import guard, invited

guard()
base = os.environ['TEST_API']


def register():
    data = invited(dict(handle='pfp_' + secrets.token_hex(6), password=secrets.token_hex(16)))
    req = Request(base + '/register', json.dumps(data).encode(), {'Content-Type': 'application/json'})
    with urlopen(req, timeout=15) as r:
        return json.load(r)['token']


def upload(token, image, nonce=None):
    body = (b'--PfpTest\r\nContent-Disposition: form-data; name="details"\r\n\r\n'
            b'{"visibility":"private","caption":"ensaio"}\r\n--PfpTest\r\n'
            b'Content-Disposition: form-data; name="photo"; filename="pfp"\r\n\r\n'
            + image + b'\r\n--PfpTest--\r\n')
    headers = {'Content-Type': 'multipart/form-data; boundary=PfpTest',
               'Authorization': 'Bearer ' + token}
    if nonce:
        headers['Idempotency-Key'] = nonce
    start = time.perf_counter()
    with urlopen(Request(base + '/swaps', body, headers), timeout=45) as r:
        swap = json.load(r)['id']
        total = (time.perf_counter() - start) * 1000
        times = dict(part.strip().split(';dur=') for part in r.headers['Server-Timing'].split(','))
        assert set(times) == {'queue', 'receive', 'image', 'save'}
        assert all(float(v) >= 0 for v in times.values())
        return swap, [total] + [float(times[k]) for k in ('queue','receive','image','save')]


owner, other = register(), register()
source = Image.frombytes('RGB', (1920,1440), random.Random(42).randbytes(1920*1440*3))
samples = []
for width, quality in [(1280,92), (1024,82)]:
    buf = io.BytesIO()
    source.resize((width,width*3//4), Image.Resampling.LANCZOS).save(buf,'JPEG',quality=quality)
    samples.append(buf.getvalue())

if os.environ.get('PFP_BENCH') == '1':
    for data in samples:
        rows = [upload(owner, data)[1] for _ in range(4)]
        print('primeiro pedido da série (ms)', [round(value,2) for value in rows[0]])
        print(len(data), 'bytes · total fila leitura imagem armazenamento (ms)',
              [round(statistics.median(col),2) for col in zip(*rows)])
else:
    nonce = secrets.token_hex(16)
    with ThreadPoolExecutor(2) as pool:
        ids = list(pool.map(lambda _: upload(owner,samples[1],nonce)[0], range(2)))
    assert ids[0] == ids[1]
    with urlopen(Request(base+'/feed',headers={'Authorization':'Bearer '+other}),timeout=10) as r:
        assert all(row['id'] != ids[0] for row in json.load(r))
    assert upload(other,samples[1],nonce)[0] != ids[0]
    assert upload(owner,samples[0],nonce)[0] != ids[0]
    assert upload(owner,samples[1])[0] != ids[0]
    try:
        upload(owner,samples[1],'invalid')
        raise AssertionError('chave inválida aceita')
    except HTTPError as e:
        assert e.code == 400
    print('OK reenvio concorrente, isolamento, legado, métricas e chave inválida')
