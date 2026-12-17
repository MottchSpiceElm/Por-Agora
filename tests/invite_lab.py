"""Auxiliar exclusivo da instalação descartável da etapa 2.6."""
import os
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import convites


def guard():
    if (os.environ.get('TEST_API') != 'http://127.0.0.1:35489'
            or os.environ.get('COMPOSE_PROJECT_NAME') != 'paensaio026'):
        raise SystemExit('Use somente o ambiente isolado de docs/limites.md.')


def invited(data):
    guard()
    return dict(data, invite=convites.issue(5)[2], **acceptance())


def acceptance():
    import json
    from urllib.request import urlopen
    guard()
    with urlopen(os.environ['TEST_API'] + '/legal/notice', timeout=10) as response:
        doc = json.load(response)
    return dict(adult_confirmed=True, privacy_accepted=True, terms_accepted=True,
                privacy_version=doc['privacy_version'], terms_version=doc['terms_version'])
