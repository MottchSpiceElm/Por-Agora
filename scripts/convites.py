"""Administração local. Somente o hash do código é enviado ao PostgreSQL."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
from uuid import UUID

ROOT = Path(__file__).resolve().parents[1]


def sql(statement):
    project = os.environ.get('COMPOSE_PROJECT_NAME', '')
    if not re.fullmatch('[a-z0-9][a-z0-9_-]*', project):
        raise SystemExit('Defina explicitamente COMPOSE_PROJECT_NAME.')
    command = ['docker', 'compose', '-f', str(ROOT / 'compose.yaml'), '-p', project,
               'exec', '-T', 'db', 'psql', '-XqAt', '-v', 'ON_ERROR_STOP=1',
               '-U', 'agora', '-d', 'agora']
    result = subprocess.run(command, cwd=ROOT, input=statement, text=True, capture_output=True)
    if result.returncode:
        raise SystemExit('Falha no banco. Verifique projeto, serviço db e migração 006.')
    return result.stdout.strip()


def mode(value=None):
    if value is None:
        return sql('SELECT mode FROM registration_policy WHERE singleton')
    if value not in ('closed', 'invite'):
        raise ValueError('Modo inválido')
    return sql(f"UPDATE registration_policy SET mode='{value}' WHERE singleton RETURNING mode")


def issue(minutes):
    if not 1 <= minutes <= 10080:
        raise SystemExit('Validade permitida de 1 a 10080 minutos.')
    code = secrets.token_hex(16)
    summary = hashlib.sha256(code.encode()).hexdigest()
    result = sql(f"""INSERT INTO invites(code_hash,expires_at)
        VALUES (decode('{summary}','hex'),clock_timestamp()+interval '{int(minutes)} minutes')
        RETURNING id,expires_at""")
    identifier, expires = result.split('|')
    return identifier, expires, code


def revoke(identifier):
    return sql(f"""UPDATE invites SET revoked_at=clock_timestamp()
      WHERE id='{UUID(str(identifier))}' AND used_at IS NULL AND revoked_at IS NULL
      AND expires_at>clock_timestamp() RETURNING id""")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest='action', required=True)
    commands.add_parser('status')
    commands.add_parser('listar')
    commands.add_parser('modo').add_argument('valor', choices=['closed', 'invite'])
    commands.add_parser('criar').add_argument('--minutos', type=int, default=60)
    commands.add_parser('revogar').add_argument('id', type=UUID)
    args = cli.parse_args()
    if args.action == 'criar':
        if not sys.stdout.isatty():
            raise SystemExit('Use um terminal privado sem redirecionamento.')
        identifier, expires, code = issue(args.minutos)
        print('ID', identifier, '· Validade', expires)
        print('Código exibido uma única vez', code)
    elif args.action == 'revogar':
        if not revoke(args.id):
            raise SystemExit('Convite inexistente ou inativo.')
        print('Revogado.')
    elif args.action == 'listar':
        print(sql("""SELECT id, expires_at, CASE
          WHEN used_at IS NOT NULL THEN 'usado'
          WHEN revoked_at IS NOT NULL THEN 'revogado'
          WHEN expires_at<=clock_timestamp() THEN 'expirado'
          ELSE 'disponível' END FROM invites ORDER BY created_at DESC LIMIT 50"""))
    else:
        print(mode(getattr(args, 'valor', None)))


if __name__ == '__main__':
    main()
