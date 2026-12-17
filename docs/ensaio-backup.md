# Ensaio automatizado com dados fictícios

Use uma cópia descartável em máquina de desenvolvimento com Python 3.10+, venv, pip, Docker local e ao menos 2 GiB livres para o Docker. Não reutilize configurações de serviços ativos. Revise os destinos do teste antes de executá-lo. Na raiz, em Fish, execute o bloco abaixo.

```fish
python3 -m venv .venv
and .venv/bin/python -m pip install Pillow
and .venv/bin/python -c 'from PIL import features; assert features.check("webp")'
and .venv/bin/python tests/backup_restore.py
and echo 'Ensaio concluído'
```

Os casos negativos devem rejeitar cópias inválidas. Exija saída zero do conjunto e confira a restauração válida. Um teste com dados fictícios não substitui a conferência da mídia de recuperação.
