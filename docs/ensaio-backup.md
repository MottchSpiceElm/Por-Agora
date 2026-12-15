# Ensaio 2.1-A no fish

Use somente o pacote da etapa 2.1-A. Não abra a instalação anterior, não inicie o app, não rode scripts/backup.sh, dev.sh ou Docker Compose. Este ensaio não usa o G53, o banco de desenvolvimento nem a pasta de fotos do aplicativo. Nenhuma porta é publicada.

## Preparação

Use Linux, Docker local, Python 3.10+ com venv, pip e unzip. Verifique o espaço no diretório de dados do Docker. Recomenda-se deixar ao menos 2 GiB livres para a imagem e as camadas de trabalho. Se o contexto apontar para outra máquina, pare.

```fish
docker context show
docker info --format '{{.DockerRootDir}}'
df -h
```

## Teste em diretório novo

Baixe Por-Agora-ensaio.zip. Abra um terminal fish e execute o bloco. O Docker pode baixar postgres:17-alpine se necessário. A criação do ambiente Python instala Pillow para decodificar WebP.

```fish
set lab (mktemp -d)
and unzip -q ~/Downloads/Por-Agora-ensaio.zip -d "$lab"
and cd "$lab/Por-Agora"
and python3 -m venv .venv
and .venv/bin/python -m pip install Pillow
and .venv/bin/python -c 'from PIL import features; assert features.check("webp")'
and .venv/bin/python tests/backup_restore.py
```

O único argumento do Python após o interpretador é o arquivo de teste. Não passe URL de banco, caminho de fotos, credenciais ou nome de contêiner. Para repetir na mesma pasta, execute a última linha sem o prefixo and.

## Como validar

A. O script cria um contêiner descartável sem rede externa ou volumes do projeto. Dois clusters PostgreSQL 17 independentes usam sockets Unix privados. O primeiro recebe as migrações SQL e dados sintéticos sem senhas utilizáveis. O script encerra a origem antes de restaurar.

B. O teste gera db.dump em formato custom, storage com os quatro WebP, database.json com contagens e impressões das tabelas e sequências, e SHA256SUMS. O hash do manifesto fica separado em memória. Só se restauram os dados gerados pelo próprio teste. Não se deve abrir dumps de terceiros.

C. Espere 11 linhas de rejeição intencional e as três linhas finais abaixo. A imagem Alpine pode emitir aviso de locale durante initdb. Uma exceção, interrupção ou saída diferente de zero indica falha.

```text
OK: 4 contas, 2 vínculos de amizade (1 pendente), 1 seguidor, 1 bloqueio, 1 sessão.
OK: 3 trocas, 2 imagens, 4 variantes WebP. Permissões 3/2/1/0.
OK: tabelas, sequências, manifesto e restauração independente.
```

D. O teste compara todas as linhas públicas do esquema de ensaio, sequências e arquivos WebP decodificados. O dono vê três trocas, o amigo duas, o seguidor uma e a pessoa bloqueada nenhuma. O teste usa a função SQL visible_to. Não testa login, tráfego HTTP ou restauração de sessões para uso real.

E. Os arquivos sintéticos e o contêiner são descartados ao final. A extração e o ambiente Python permanecem no diretório de ensaio. O limite de vida do contêiner é 30 minutos caso o processo seja interrompido. Este teste não cria backup permanente, não valida cópias reais e não autoriza a etapa 2.1-B.

## Aplicação ao repositório após validar

Em outro terminal, na raiz da etapa 1.4 commitada, confira se o estado está limpo e revise a lista antes de sobrescrever os arquivos. Baixe o incremental, ensaio.sha256 e ensaio-arquivos.txt.

```fish
git status --short
unzip -Z1 ~/Downloads/Por-Agora-ensaio-incremental.zip
```

```fish
unzip -o ~/Downloads/Por-Agora-ensaio-incremental.zip
and sha256sum -c ~/Downloads/ensaio.sha256
and git status --short
```

Após revisar os arquivos, adicione apenas os listados. A verificação de segredos do projeto lê o índice Git e o histórico. Pare se houver achados e não publique a saída.

```fish
git add --pathspec-from-file=$HOME/Downloads/ensaio-arquivos.txt
and git diff --cached --stat
and git diff --cached --check
and bash scripts/check-secrets.sh
```

Se tudo estiver correto, faça seu commit local com o e-mail noreply já configurado.
