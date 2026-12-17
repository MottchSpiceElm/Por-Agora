"""Moderação offline na instalação local. Não expõe rotas administrativas."""
import argparse
import fcntl
import getpass
import hashlib
import os
import re
import sys
from uuid import UUID

from recovery import KEYS, MEDIA, idle, require, source, sql


def read_target(env):
    handle = getpass.getpass('Usuário sem @ (oculto) > ').strip()
    require(re.fullmatch('[a-z0-9_]{3,24}', handle), 'Nome inválido.')
    # O nome digitado não integra o comando do processo nem o texto SQL.
    digest = hashlib.sha256(handle.encode()).hexdigest()
    value = sql(env, f"""SELECT id FROM users
        WHERE sha256(convert_to(handle,'UTF8'))=decode('{digest}','hex')""")
    require(value, 'Conta indisponível.')
    return UUID(value)


def confirm(text):
    require(input(f'Digite {text} para confirmar > ').strip() == text,
            'Cancelado sem alteração.')


def deactivate(env, owner):
    confirm(f'DESATIVAR {str(owner)[-6:]}')
    value = sql(env, f"""BEGIN;
        UPDATE users SET is_active=false, searchable=false WHERE id='{owner}';
        DELETE FROM sessions WHERE user_id='{owner}';
        SELECT EXISTS (SELECT FROM users WHERE id='{owner}' AND NOT is_active)
            AND NOT EXISTS (SELECT FROM sessions WHERE user_id='{owner}');
        COMMIT;""")
    require(value == 't', 'Confira a desativação antes de reabrir.')
    print('Conta inativa. Sessões e renovações removidas.')


def remove(env, owner):
    rows = sql(env, f"""SELECT seq, to_char(created_at AT TIME ZONE 'UTC',
        'YYYY-MM-DD HH24:MI:SS'), visibility FROM pfp_swaps
        WHERE owner='{owner}' ORDER BY seq DESC""")
    require(rows, 'Nenhuma troca encontrada.')
    print('Sequência | horário UTC | visibilidade')
    print(rows)
    seq = int(input('Sequência da troca > '))
    require(0 < seq < 2**63, 'Sequência inválida.')
    result = sql(env, f"""SELECT id,asset FROM pfp_swaps
        WHERE owner='{owner}' AND seq={seq}""")
    require(result, 'Troca indisponível.')
    swap, asset = map(UUID, result.split('|'))
    directory = MEDIA/'pfps'/str(owner)/str(asset)
    require(MEDIA.is_dir() and MEDIA.resolve() == MEDIA and directory.resolve() == directory,
            'Verifique o diretório local. Links não são aceitos.')
    files = [directory/name for name in ('feed.webp','thumb.webp')]
    require(all(p.is_file() and not p.is_symlink() and p.stat().st_nlink == 1 for p in files),
            'Storage inconsistente. Confira os arquivos antes de moderar.')
    print('Apenas esta publicação será removida. Reutilizações serão preservadas.')
    confirm(f'REMOVER {seq}')
    # A transação só devolve o ativo quando a última referência foi removida.
    status = sql(env, f"""BEGIN;
        DO $$ BEGIN
          PERFORM id FROM users WHERE id='{owner}' FOR UPDATE;
          DELETE FROM pfp_swaps WHERE id='{swap}' AND owner='{owner}'
              AND asset='{asset}' AND seq={seq};
          IF NOT FOUND THEN RAISE EXCEPTION 'Troca alterada'; END IF;
          DELETE FROM pfp_assets WHERE owner='{owner}' AND id='{asset}'
              AND NOT EXISTS (SELECT FROM pfp_swaps WHERE asset='{asset}');
        END $$;
        SELECT EXISTS (SELECT FROM pfp_assets WHERE owner='{owner}' AND id='{asset}');
        COMMIT;""")
    require(status in ('t', 'f'), 'Resultado inesperado. Mantenha a API parada.')
    if status == 'f':
        try:
            for file in files:
                file.unlink()
        except OSError:
            raise SystemExit('Troca removida do banco. Limpeza incompleta. Mantenha a API parada.')
    print('Publicação removida. Confira o perfil antes de reabrir.')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('acao', choices=['desativar', 'remover-pfp'])
    parser.add_argument('--port', type=int, required=True)
    args = parser.parse_args()
    require(sys.stdin.isatty() and sys.stdout.isatty() and sys.stderr.isatty(),
            'Use um terminal privado, sem redirecionamento.')
    require(not os.getenv('AWS_BUCKET'), 'Somente storage local.')
    with (KEYS/'maintenance.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        env = source(args.port)
        idle(env)
        owner = read_target(env)
        repeated = read_target(env)
        require(repeated == owner, 'Os nomes informados divergem.')
        if args.acao == 'desativar':
            deactivate(env, owner)
        else:
            remove(env, owner)


if __name__ == '__main__':
    os.umask(0o077)
    try:
        main()
    except (Exception, KeyboardInterrupt):
        sys.exit('Operação interrompida. Confira a conta e o storage antes de repetir.')
