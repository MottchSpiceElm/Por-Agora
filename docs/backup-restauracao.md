# Backup e restauração

> Para preservar a instalação antiga e começar do zero, siga apenas o [guia 2.1-B](backup-antigo.md) após autorização. Não combine os procedimentos.

> Para a etapa 2.1-A, use exclusivamente o [ensaio com dados fictícios](ensaio-backup.md). Os comandos abaixo são do fluxo legado de operação real e não fazem parte do ensaio.

Escopo exclusivo do Compose original do Por Agora com serviço db, PostgreSQL 17, banco e papel agora e arquivos locais em backend/storage. Não use para um cluster compartilhado, armazenamento remoto ou outros bancos. Requer Bash, Docker Compose, GNU tar, sha256sum, OpenSSL e espaço para cópias completas. Execute sem rastreamento de shell, como usuário local. Não compartilhe logs privados.

Pare a API e todos os escritores. Deixe apenas o PostgreSQL original ativo. Em uma extração limpa, informe o caminho absoluto da raiz de origem.

```bash
read -r -p "Pasta de origem: " ORIGEM
bash scripts/backup.sh "$ORIGEM"
```

O script gera uma pasta privada em backups com dump completo do banco da aplicação, objetos globais sem senhas, imagens e SHA-256. Guarde também as configurações e segredos originais separadamente, criptografados. Copie o backup para outro dispositivo protegido antes de rotacionar.

O script restaura o dump em outro banco num contêiner descartável sem rede externa, com a mesma imagem PostgreSQL da origem. Extrai as imagens em separado, compara os hashes das linhas das tabelas públicas, valores das sequências e arquivo de imagens, e exige ambas as variantes para cada asset. O contêiner temporário é encerrado ao sair. Em caso de erro, investigue antes de prosseguir.

## Recuperação manual em outro projeto

Use uma pasta recém-extraída e projeto Compose exclusivo com volume novo. Não rode o script de desenvolvimento antes da restauração. Não use a pasta de dados original. Informe a pasta absoluta do backup. Execute em uma sessão Bash separada.

```bash
set -euo pipefail
umask 077
read -r -p "Pasta do backup: " B
(cd "$B" && sha256sum -c SHA256SUMS)
export COMPOSE_PROJECT_NAME="recuperacao$(openssl rand -hex 8)" DB_PORT=55474 API_PORT=35474
echo "$COMPOSE_PROJECT_NAME"
mkdir .secrets
openssl rand -hex 32 >.secrets/db_password
docker compose up -d --wait db
docker compose exec -T db pg_restore --exit-on-error --single-transaction -U agora -d agora <"$B/db.dump"
mkdir backend/storage
tar xzf "$B/photos.tgz" -C backend/storage
bash scripts/backup.sh .
bash scripts/dev.sh
```

Anote o nome do projeto e as portas para futuras execuções na mesma pasta. O Compose cria o papel local. Não aplique globals.sql sobre um servidor existente. Valide login e imagens antes de considerar a recuperação concluída.
