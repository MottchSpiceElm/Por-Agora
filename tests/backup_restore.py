"""Ensaio 2.1-A. Só dados sintéticos. Sem parâmetros de banco ou de origem."""
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from uuid import uuid4

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from backup_lab import Cluster, capture, inventory, lab, require, restore, verify


def seed(db, storage):
    for migration in sorted((ROOT / 'backend/migrations').glob('*.sql')):
        db.sql(migration.read_text())
    user, friend, blocked, stranger, first, second, reused = [uuid4() for _ in range(7)]
    # Nenhuma credencial de login funcional.
    db.sql(f"""
        INSERT INTO users(id,handle,password_hash) VALUES ('{user}','nuvem','invalido'),
          ('{friend}','vento','invalido'),('{blocked}','sol','invalido'),
          ('{stranger}','lua','invalido');
        INSERT INTO legal_documents(version,body)
          SELECT encode(sha256(convert_to(t,'UTF8')),'hex'),t
          FROM (VALUES ('aviso fictício'),('termos fictícios')) AS docs(t);
        INSERT INTO registration_consents(user_id,adult_confirmed,privacy_accepted,
              terms_accepted,privacy_version,terms_version)
          SELECT '{user}',true,true,true,p.version,t.version
          FROM legal_documents p,legal_documents t
          WHERE p.body='aviso fictício' AND t.body='termos fictícios';
        INSERT INTO friendships(requester,recipient,accepted) VALUES
          ('{friend}','{user}',true),('{user}','{stranger}',false);
        INSERT INTO follows VALUES ('{stranger}','{user}');
        INSERT INTO blocks VALUES ('{user}','{blocked}');
        INSERT INTO sessions(user_id,refresh_hash) VALUES ('{user}',sha256(gen_random_uuid()::text::bytea));
        INSERT INTO pfp_assets VALUES ('{first}','{user}'),('{second}','{user}');
        INSERT INTO pfp_swaps(id,owner,asset,previous,caption,visibility) VALUES
          ('{first}','{user}','{first}',NULL,'céu','public'),
          ('{second}','{user}','{second}','{first}','luz','friends'),
          ('{reused}','{user}','{first}','{second}','mar','private');
    """)
    for asset, color in [(first, 'navy'), (second, 'green')]:
        folder = storage / 'pfps' / str(user) / str(asset)
        folder.mkdir(parents=True)
        for variant, size in [('feed', 640), ('thumb', 256)]:
            Image.new('RGB', (size, size), color).save(folder / (variant + '.webp'), 'WEBP')


def permissions(db):
    counts = db.sql("""SELECT u.handle,count(s.id) FROM users u
        LEFT JOIN pfp_swaps s ON visible_to(u.id,s.owner,s.visibility)
        GROUP BY u.handle ORDER BY u.handle""")
    require(counts.splitlines() == ['lua|1', 'nuvem|3', 'sol|0', 'vento|2'],
            'Permissões divergentes')


def rejects(reason, fn):
    try:
        fn()
    except ValueError as error:
        require(str(error) == reason, 'Erro inesperado')
        print('Rejeitado corretamente:', reason)
    else:
        raise RuntimeError('Falha não detectada: ' + reason)


def exercise(cid, root):
    storage, bundle, dest = (root / p for p in ['source', 'backup', 'restored'])
    with Cluster(cid) as source:
        seed(source, storage)
        permissions(source)
        original = source.fingerprint()
        anchor = capture(source, storage, bundle)
        verify(bundle, anchor)
        print('Origem conferida. Dump PostgreSQL e manifesto SHA-256 gerados.')
        thumb = next(storage.rglob('thumb.webp'))
        data = thumb.read_bytes()
        thumb.unlink()
        rejects('Variantes ausentes ou extras', lambda: inventory(source, storage))
        Image.new('RGB', (16, 16)).save(thumb, 'WEBP')
        rejects('Variante inválida', lambda: inventory(source, storage))
        thumb.write_bytes(data)
        extra = storage / 'extra'
        extra.write_bytes(data)
        rejects('Variantes ausentes ou extras', lambda: inventory(source, storage))
        extra.unlink()
        extra.symlink_to(thumb)
        rejects('Link simbólico', lambda: inventory(source, storage))
        extra.unlink()
        # Simula uma referência quebrada apenas no cluster efêmero de origem.
        source.sql("SET session_replication_role='replica'; "
                   "UPDATE pfp_swaps SET asset=gen_random_uuid() WHERE visibility='private'")
        rejects('Referência quebrada', lambda: inventory(source, storage))
        source.sql("INSERT INTO pfp_assets SELECT gen_random_uuid(),id FROM users LIMIT 1")
        rejects('Imagem sem troca', lambda: inventory(source, storage))
    # A origem já foi encerrada. O destino não pode consultar suas tabelas.
    with Cluster(cid) as target:
        attempt = lambda: restore(target, bundle, anchor, dest)
        for path in (bundle / 'db.dump', next(bundle.rglob('feed.webp')), bundle / 'SHA256SUMS'):
            data = path.read_bytes()
            path.write_bytes(data[:-1])
            rejects('Manifesto alterado' if path.name == 'SHA256SUMS' else 'Integridade inválida',
                    attempt)
            path.write_bytes(data)
        rejects('Destino ocupado', lambda: restore(target, bundle, anchor, storage))
        attempt()
        permissions(target)
        require(target.sql('SELECT count(*) FROM registration_consents') == '1',
                'Aceite ausente após restauração')
        require(target.fingerprint() == original, 'Conteúdo restaurado incorreto')
        rejects('Banco ocupado', lambda: restore(target, bundle, anchor, root / 'other'))
        print('OK: 4 contas, 2 vínculos de amizade (1 pendente), 1 seguidor, 1 bloqueio, 1 sessão.')
        print('OK: 3 trocas, 2 imagens, 4 variantes WebP. Permissões 3/2/1/0.')
        print('OK: tabelas, sequências, manifesto e restauração independente.')


if __name__ == '__main__':
    require(len(sys.argv) == 1, 'Este ensaio não aceita parâmetros.')
    os.umask(0o077)
    with TemporaryDirectory(prefix='pa-lab-') as temp, lab() as cid:
        exercise(cid, Path(temp))
