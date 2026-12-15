"""Executar com a API local e Pillow. Cria duas contas descartáveis."""
import os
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
    assert r.status==status,(path,r.status,body[:100])
    return json.loads(body) if body.startswith((b'{',b'[')) else body

def account():
    h='test_'+secrets.token_hex(4)
    d=dict(handle=h,password=secrets.token_hex(10))
    call('register',data=d)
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
relation(y,a,'follow')
relation(x,b,'request')
relation(x,b,'accept',404)
media(f,y,404)
relation(y,a,'accept')
media(f,y)
assert call('feed?scope=friends',y)[0]['id']==f
relation(y,a,'block')
media(u,y,404)
assert call('profiles/'+a,y)==[]
relation(y,a,'unblock')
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
