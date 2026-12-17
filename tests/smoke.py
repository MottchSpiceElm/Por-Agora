"""Executar com a API local e Pillow. Cria duas contas descartáveis."""
import os
from invite_lab import guard, invited

guard()
import io,json,secrets,urllib.request as http
from urllib.error import HTTPError
from PIL import Image

def call(path,token='',data=None,status=200,method=None):
    headers={'Authorization':'Bearer '+token}
    if isinstance(data,bytes):
        headers['Content-Type']='multipart/form-data; boundary=Agora'
    elif data is not None:
        data=json.dumps(data).encode()
        headers['Content-Type']='application/json'
    try:
        r=http.urlopen(http.Request(os.environ.get('TEST_API','http://127.0.0.1:3000')+'/'+path,data,headers,method=method))
    except HTTPError as e:
        r=e
    body=r.read()
    assert r.status==status,(path,r.status)
    return json.loads(body) if body.startswith((b'{',b'[')) else body

def account():
    h='test_'+secrets.token_hex(4)
    d=dict(handle=h,password=secrets.token_hex(10))
    call('register',data=invited(d))
    return h,call('login',data=d)['token']

a,x=account()
b,y=account()
def upload(vis,fmt='JPEG',status=200,extra=b''):
    buf=io.BytesIO()
    ex=Image.Exif()
    ex[270]='METADATA_SECRET'
    if fmt:
        Image.new('RGB',(120,80),'green').save(buf,fmt,exif=ex)
    body=b'--Agora\r\nContent-Disposition: form-data; name="details"\r\n\r\n'+json.dumps(dict(visibility=vis)).encode()+b'\r\n--Agora\r\nContent-Disposition: form-data; name="photo"; filename="x.jpg"\r\n\r\n'+(buf.getvalue() or b'bad')+extra+b'\r\n--Agora--\r\n'
    return call('swaps',x,body,status)
def relation(t,h,action,status=204):
    call(f'relations/{h}/{action}',t,{},status)
def media(i,t,status=200):
    for name,size in [('feed',640),('thumb',256)]:
        raw=call(f'media/{i}/{name}',t,status=status)
        if status==200:
            img=Image.open(io.BytesIO(raw))
            assert img.size==(size,size) and img.format=='WEBP' and not img.getexif() and b'METADATA_SECRET' not in raw
def remove(i,t=x,status=204):
    call('swaps/'+i,t,method='DELETE',status=status)

upload('public',None,400)
upload('public','JPEG',413,b'x'*(8*1024*1024))
upload('invalid','JPEG',400)
p=upload('private')['id']
u=upload('public','PNG')['id']
f=upload('friends','WEBP')['id']
media(p,x)
call('swaps/'+p+'/reuse',x,dict(visibility='private',caption='a'*281),400)
call('swaps/'+p+'/reuse',y,dict(visibility='public'),404)
media(p,y,404)
media(u,y)
remove(u,y,404)
assert call('profiles/'+a,y)[0]['previous'] is None
def feed(token, scope):
    rows = call('feed?scope=' + scope, token)
    return [row for row in rows if row['handle'] == a]


def check_feed(token, public, friends):
    discover = feed(token, 'discover')
    assert [r['id'] for r in discover] == public
    assert [r['id'] for r in feed(token, 'friends')] == friends
    if public:
        assert discover[0]['previous'] == (p if token == x else None)


check_feed(x, [u], [])
assert [r['id'] for r in call('profiles/'+a, x)] == [f, u, p]
check_feed(y, [u], [])
relation(y,a,'follow')
check_feed(y, [u], [])
relation(x,b,'request')
check_feed(y, [u], [])
seq = call('friendships/received',y)['items'][0]['seq']
relation(x,b,f'accept?seq={seq}',404)
media(f,y,404)
relation(y,a,f'accept?seq={seq}')
media(f,y)
check_feed(y, [u], [f, u])
check_feed(x, [u], [])
assert feed(y, 'friends')[0]['previous'] == u
media(p, y, 404)
new = call('swaps/'+u+'/reuse', x, dict(visibility='public'))['id']
assert feed(y, 'discover')[0]['previous'] == f
assert feed(y, 'friends')[0]['previous'] == f
relation(y, a, 'unfriend?seq=' + str(seq))
assert feed(y, 'discover')[0]['previous'] is None
assert not feed(y, 'friends')
media(f, y, 404)
remove(new)
check_feed(y, [u], [])
relation(y,a,'block')
check_feed(y, [], [])
media(u,y,404)
assert call('profiles/'+a,y)==[]
relation(y,a,'unblock')
relation(x,b,'block')
check_feed(y, [], [])
relation(x,b,'unblock')
check_feed(y, [u], [])
batch = [call('swaps/'+u+'/reuse', x, dict(visibility='public'))['id'] for _ in range(11)]
first = call('feed?scope=discover&limit=50', y)
assert [r['id'] for r in first] == batch[:0:-1]
second = call('feed?scope=discover&before='+str(first[-1]['seq']), y)
assert [r['id'] for r in second[:2]] == [batch[0], u]
for swap in reversed(batch):
    remove(swap)
print('OK Feed: autoria, escopos, relações, bloqueios, imagem anterior e cursor')
media(f,y,404)
ids=[call('swaps/'+u+'/reuse',x,dict(visibility='private'))['id'] for _ in range(11)]
remove(u)
media(ids[0],x)
page=call('profiles/'+a,x)
assert len(page)==10 and call('profiles/'+a+'?before='+str(page[-1]['seq']),x)[0]['id']==ids[0]
for i in ids+[p,f]:
    remove(i)
media(ids[0],x,404)
print('OK')
