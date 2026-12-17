"""Orquestração isolada. Sempre retorna a política para closed, mesmo após falha."""
import subprocess
import sys
from pathlib import Path
from invite_lab import guard, convites as admin

guard()
if not __debug__:
    raise SystemExit('Execute sem otimização do Python.')
try:
    assert admin.mode() == 'closed'
    for suite in ('consent', 'invites', 'sessions', 'account_lifecycle', 'profile', 'friendships', 'search', 'smoke', 'upload'):
        if suite == 'sessions':
            assert admin.mode('invite') == 'invite'
        subprocess.run([sys.executable, str(Path(__file__).with_name(suite + '.py'))], check=True)
finally:
    if admin.mode('closed') != 'closed' or admin.mode() != 'closed':
        raise SystemExit('Falha ao confirmar fechamento. Pare a API de ensaio.')
    print('Cadastro confirmado em closed.')
