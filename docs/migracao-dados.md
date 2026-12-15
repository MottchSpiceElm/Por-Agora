# Rotação de credencial na instalação antiga

Use apenas para a configuração descrita no [guia de backup](backup-restauracao.md). Esta operação muda a senha do banco original. Não a execute para testar o código. Preserve a pasta original, o volume e uma cópia externa do backup. Não use docker compose down -v.

1. Pare a API antiga e todos os clientes. Mantenha o contêiner db ativo. Abra o terminal em uma extração nova do pacote que ainda não executou dev.sh. Faça o backup e a conferência conforme o guia e copie os arquivos para outro dispositivo protegido.
2. Na mesma sessão, descubra o projeto antigo. Confirme visualmente que o contêiner, volume e porta são os esperados. Não publique a saída.

```bash
CID=$(cd "$ORIGEM" && docker compose ps -q db)
export COMPOSE_PROJECT_NAME=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$CID")
docker inspect -f '{{.Name}} {{range .Mounts}}{{.Name}} {{end}}' "$CID"
docker port "$CID" 5432
```

3. Somente após confirmar, execute o comando abaixo. Ele repete o backup e a restauração em isolamento, depois aguarda a palavra ROTACIONAR. Antes de confirmar, anote a nova pasta de backup. A senha aleatória é gerada localmente. Os dois avisos de senha do psql são atendidos pelo script. Não forneça a senha no terminal ou no chat.

```bash
bash scripts/backup.sh "$ORIGEM" --rotate
```

4. Só continue após a mensagem de autenticação TCP verificada. Use o backup recém-verificado. O comando recria o contêiner do serviço db mantendo o mesmo volume nomeado. Confirme que COMPOSE_PROJECT_NAME continua definido e corresponde ao projeto antigo.

```bash
set -euo pipefail
: "${COMPOSE_PROJECT_NAME:?}"
read -r -p "Pasta absoluta do backup verificado: " B
(cd "$B" && sha256sum -c SHA256SUMS)
mkdir backend/storage
tar xzf "$B/photos.tgz" -C backend/storage
docker compose up --force-recreate --wait -d db
docker compose exec -T db psql -U agora -d agora -c 'SELECT count(*) FROM users'
bash scripts/dev.sh
```

Confira a quantidade de contas, faça login de novo e confira as fotos. O novo segredo JWT invalida as sessões anteriores. Nas próximas sessões exporte o mesmo COMPOSE_PROJECT_NAME antes dos comandos Compose e dev.sh. A pasta antiga ficará com a configuração desatualizada. Não volte a iniciar o script antigo.

Se houver interrupção durante a troca, preserve .secrets/db_password.pending e os backups. Não gere outra credencial nem reinicie o banco às cegas. Verifique localmente qual credencial autentica via TCP antes de concluir a troca. Se necessário, use o procedimento de recuperação em volume separado.
