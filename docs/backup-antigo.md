# 2.1-B | Preservar a instalação antiga e começar do zero

**Guia para execução futura após autorização específica.** O objetivo é arquivar a instalação antiga e provar que a cópia externa funciona. A beta começará vazia. Não importar contas, sessões nem imagens. Nenhuma das etapas liga a API.

Escopo: Arch Linux, fish, Docker local, PostgreSQL 17 exclusivo do projeto, usuário e banco agora, fotos em backend/storage. Se a instalação usa outro banco, S3, R2, outro esquema ou mais de um serviço gravando dados, pare e adapte o plano. Use um terminal privado. Não envie logs, IDs, dumps, fotos, senhas ou hashes de linhas para o GitHub ou chat.

**Regra de preservação.** Só consultar a origem por SQL e pg_dump no contêiner já em execução. O PostgreSQL pode fazer sua manutenção interna normal. Não montar, copiar diretamente, limpar, trocar permissões ou escrever no volume antigo. Não executar Compose up/down, prune, volume rm, scripts/dev.sh, scripts/backup.sh, migrações ou rotação de senha. Se o banco já estiver parado, não o recrie. Confirme separadamente o projeto e o volume antes de decidir como iniciá-lo.

Execute um bloco por vez, no mesmo fish. Se faltar resultado, houver erro ou algo não coincidir, **pare**. Confira o status imediatamente após cada bloco com `echo $status`. Zero significa sucesso, ressalvadas as inspeções visuais indicadas.

## 1. Preparar antes da pausa

Instale o pacote oficial age, caso falte. Se o Arch precisar de atualização geral, faça isso em outra janela de manutenção antes do backup. Não use atualização parcial das bases do pacman.

```fish
type -q age; or sudo pacman -S --needed age
age --version
docker context show
docker ps --filter label=com.docker.compose.service=db --format '{{.ID}} {{.Names}} {{.Image}}'
lsblk -o NAME,TYPE,SIZE,FSTYPE,TRAN,MOUNTPOINTS
```

Identifique o banco antigo pelo projeto e pasta, distinguindo os ensaios. Escolha uma pasta de trabalho local já cifrada e privada, fora do repositório e de sincronização em nuvem. O disco externo deve ser outro dispositivo físico montado, com suporte ao tamanho do arquivo. Evite FAT32 para arquivos de 4 GiB ou mais.

```fish
umask 077
read -P 'Raiz absoluta da instalação antiga: ' origem
read -P 'ID do contêiner antigo já ativo: ' antigo
read -P 'Pasta local cifrada para trabalho: ' local_seguro
read -P 'Ponto de montagem do disco externo: ' externo
set fotos "$origem/backend/storage"
set docker_root (docker info --format '{{.DockerRootDir}}')
docker inspect --format '{{.Name}} {{index .Config.Labels "com.docker.compose.project.working_dir"}} {{range .Mounts}}{{.Name}} {{.Destination}} {{end}}' "$antigo"
docker exec "$antigo" psql -XAt -U agora -d agora -c 'SHOW server_version'
findmnt --mountpoint "$externo"
df -h "$local_seguro" "$externo" "$docker_root"
```

Se o diretório do Docker não for acessível ao usuário, confira seu espaço com `sudo df -h "$docker_root"`. Registre privadamente o nome do volume antigo e o projeto. Se houver dúvida quanto à pasta de fotos ou ao contêiner, não avance. Não use o nome do volume como destino.

### Espaço livre

```fish
set banco (docker exec "$antigo" psql -XAt -U agora -d agora -c 'SELECT pg_database_size(current_database())')
set imagens (du -sb -- "$fotos" | cut -f1)
and math "($banco + $imagens) / 1073741824"
```

O resultado é S em GiB. É uma estimativa. Reserve na pasta local **4 × S + 2 GiB** para a cópia, o tar, a versão cifrada e a extração de conferência. No disco do Docker reserve **3 × tamanho do banco + 3 GiB** para a imagem, a restauração, índices e WAL. Some os valores quando compartilharem o disco. No externo reserve **1,25 × S + 1 GiB** e confirme o tamanho real antes de copiar. Exemplo com banco de 1 GiB e fotos de 4 GiB: 22 GiB locais, 6 GiB para Docker e 7,25 GiB externos. Muitos arquivos pequenos podem consumir mais espaço e inodes. Confira também `df -i`.

## 2. Parar apenas o backend antigo

Feche o app nos aparelhos e aguarde uploads e exclusões terminarem. Suspenda outros escritores. Identifique a porta real, normalmente 3000, e confira o executável e a pasta do processo.

```fish
ss -ltnp 'sport = :3000'
read -P 'PID confirmado do backend antigo: ' pid_api
ps -p "$pid_api" -o pid,comm
readlink -f "/proc/$pid_api/cwd"
```

Se foi iniciado por cargo run ou scripts/dev.sh, use Ctrl+C no terminal correto após terminar as requisições. Para serviço gerenciado, pare apenas a unidade da API pelo gerenciador que a iniciou. Se for processo avulso sem terminal, só após confirmar novamente PID e pasta, use `kill -TERM "$pid_api"`. Não use kill -9 nem mate processos por nome. Se houver reinício automático, resolva isso antes de capturar.

```fish
ss -ltnp 'sport = :3000'
function pa_sem_clientes
    set -l n (docker exec "$antigo" psql -XAt -v ON_ERROR_STOP=1 -U agora -d agora -c "SELECT count(*) FROM pg_stat_activity WHERE datname=current_database() AND backend_type='client backend' AND pid<>pg_backend_pid()")
    and test "$n" = 0
end
pa_sem_clientes
and echo 'Sem outros clientes no banco'
```

Espere apenas o cabeçalho do ss e a confirmação acima. Mantenha todos os escritores desligados. A consulta é pontual e não impede novas conexões.

## 3. Criar a cópia local

Este roteiro lê o esquema public e preserva o banco da aplicação e as imagens. Não arquiva credenciais, configurações do host ou outros bancos. Guarde separadamente a versão do código, parâmetros necessários e segredos em cofre cifrado. O ensaio usa um novo papel local, sem reaplicar senhas antigas.

```fish
function pa_resumo -a cid db
    printf '%s\n' 'SET TIME ZONE $$UTC$$;' 'SELECT format($q$SELECT %L,count(*),encode(sha256(convert_to(coalesce(string_agg(h,$e$$e$ ORDER BY h),$e$$e$),$u$UTF8$u$)),$u$hex$u$) FROM (SELECT encode(sha256(convert_to(row_to_json(t)::text,$u$UTF8$u$)),$u$hex$u$) h FROM public.%I t) x$q$,tablename,tablename) FROM pg_tables WHERE schemaname=$s$public$s$ ORDER BY tablename' '\gexec' 'SELECT format($q$SELECT %L,last_value,is_called FROM public.%I$q$,sequencename,sequencename) FROM pg_sequences WHERE schemaname=$s$public$s$ ORDER BY sequencename' '\gexec' | docker exec -i "$cid" psql -XqAt -v ON_ERROR_STOP=1 -U agora -d "$db"
    set -l codigos $pipestatus
    test "$codigos[1]" = 0; and test "$codigos[2]" = 0
end
function pa_hashes -a pasta
    env LC_ALL=C bash -o pipefail -c 'cd "$1" && find . -type f -print0 | sort -z | xargs -0 -r sha256sum' bash "$pasta"
end
test -d "$fotos"
and not test -L "$fotos"
and find "$fotos" -not -type d -not -type f -print
```

O último comando não deve listar nada. Pare se aparecerem links ou arquivos especiais. A impressão digital abaixo agrega hashes em memória por tabela e é destinada a esta instalação pequena.

```fish
set trabalho (mktemp -d "$local_seguro/pa-antigo.XXXXXXXX")
and set lote "$trabalho/lote"
and mkdir "$lote"
and pa_sem_clientes
and pa_resumo "$antigo" agora > "$lote/resumo"
and test -s "$lote/resumo"
and pa_hashes "$fotos" > "$lote/imagens.sha256"
and docker exec "$antigo" pg_dump -U agora -d agora -Fc --no-owner --no-acl > "$lote/db.dump"
and cp -a -- "$fotos" "$lote/storage"
and pa_hashes "$lote/storage" > "$trabalho/copia"
and cmp "$lote/imagens.sha256" "$trabalho/copia"
and pa_hashes "$fotos" > "$trabalho/depois"
and cmp "$lote/imagens.sha256" "$trabalho/depois"
and pa_resumo "$antigo" agora > "$trabalho/banco-depois"
and cmp "$lote/resumo" "$trabalho/banco-depois"
and pa_sem_clientes
and pa_hashes "$lote" > "$trabalho/SHA256SUMS"
and tar -C "$trabalho" -cf "$trabalho/arquivo.tar" SHA256SUMS lote
and echo 'Captura local concluída'
```

Se houver divergência, não aprove a cópia. Investigue os escritores e recomece em pasta nova. O tar contém informações sensíveis em claro dentro do espaço local cifrado.

## 4. Cifrar e copiar para outro dispositivo

Use uma frase longa, exclusiva e aleatória no prompt do age. Não use uma variável de shell, argumento, arquivo no mesmo disco ou mensagem de chat. Guarde a frase num gerenciador de senhas com recuperação independente. Sem ela a cópia será irrecuperável.

```fish
set nome (basename "$trabalho").tar.age
age -p -o "$trabalho/$nome" "$trabalho/arquivo.tar"
and stat -c '%s bytes' "$trabalho/$nome"
and sha256sum "$trabalho/$nome"
and df -B1 "$externo"
```

Registre o SHA-256 do arquivo cifrado em local independente. Confirme espaço e ponto de montagem novamente. O bloco grava apenas o arquivo cifrado em pasta nova.

```fish
mountpoint -q "$externo"
and set destino (mktemp -d "$externo/pa-copia.XXXXXXXX")
and cp -- "$trabalho/$nome" "$destino/$nome"
and sync -f "$destino"
and cmp "$trabalho/$nome" "$destino/$nome"
and sha256sum "$destino/$nome"
and echo "$destino"
```

Anote o destino localmente. Ejete com segurança e reconecte o disco. Confira o dispositivo com lsblk e findmnt. Se o ponto mudar, redefina externo e destino. Leia o arquivo do disco reconectado e compare seu hash com o registro independente.

## 5. Restaurar exclusivamente a partir do disco externo

```fish
mountpoint -q "$externo"
and cmp "$trabalho/$nome" "$destino/$nome"
and set prova (mktemp -d "$local_seguro/pa-prova.XXXXXXXX")
and age -d "$destino/$nome" | tar -xf - --no-same-owner -C "$prova"
set resultados $pipestatus
test (count $resultados) -eq 2; and test "$resultados[1]" = 0; and test "$resultados[2]" = 0
and env LC_ALL=C bash -c 'cd "$1" && sha256sum --quiet -c SHA256SUMS' bash "$prova"
and pa_hashes "$prova/lote/storage" > "$prova/verificado"
and cmp "$prova/verificado" "$prova/lote/imagens.sha256"
and echo 'Cópia externa decifrada e íntegra'
```

Pare se a mensagem final não aparecer. Use exclusivamente o arquivo produzido e conferido acima. Não extraia arquivos de terceiros. A próxima etapa cria um contêiner novo, sem rede, portas, bind mounts ou referência ao volume antigo. O Docker aloca armazenamento próprio descartável. A autenticação local de teste vale apenas nesse contêiner isolado, com TCP desligado.

```fish
set imagem (docker inspect -f '{{.Image}}' "$antigo")
and set teste (docker run --rm -d --network none --label pa.prova=backup21b -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_USER=agora -e POSTGRES_DB=conferencia "$imagem" postgres -c listen_addresses=)
and docker inspect --format '{{.Id}} {{.HostConfig.NetworkMode}} {{range .Mounts}}{{.Name}} {{.Destination}}{{end}}' "$teste"
```

Confira que a rede é none e que o volume da prova é diferente do antigo. Aguarde o processo definitivo do Postgres. Não prossiga se falhar.

```fish
function pa_pronto
    for tentativa in (seq 90)
        if test "$(docker exec "$teste" cat /proc/1/comm)" = postgres
            and docker exec "$teste" pg_isready -q -U agora -d conferencia
            return 0
        end
        sleep 1
    end
    return 1
end
pa_pronto
and test "$teste" != "$antigo"
and test "$(docker inspect -f '{{index .Config.Labels "pa.prova"}}' "$teste")" = backup21b
and docker exec -i "$teste" pg_restore --exit-on-error --single-transaction --no-owner --no-acl -U agora -d conferencia < "$prova/lote/db.dump"
and pa_resumo "$teste" conferencia > "$prova/restaurado"
and cmp "$prova/lote/resumo" "$prova/restaurado"
and echo 'Tabelas e sequências conferidas'
```

Verifique a correspondência de cada imagem com as duas variantes. A contagem de arquivos pode superar o esperado se houver órfãos. Investigue a divergência sem apagar nada.

```fish
docker exec "$teste" psql -XAt -v ON_ERROR_STOP=1 -U agora -d conferencia -c "SELECT 'pfps/'||owner::text||'/'||id::text||'/'||v||'.webp' FROM pfp_assets CROSS JOIN unnest(ARRAY['feed','thumb']) AS v ORDER BY 1" > "$prova/esperado"
and env LC_ALL=C sort -o "$prova/esperado" "$prova/esperado"
and find "$prova/lote/storage" -type f -size +0c -printf '%P\n' > "$prova/presente"
and env LC_ALL=C sort -o "$prova/presente" "$prova/presente"
and cmp "$prova/esperado" "$prova/presente"
and docker exec "$teste" psql -XAt -v ON_ERROR_STOP=1 -U agora -d conferencia -c 'SELECT (SELECT count(*) FROM users),(SELECT count(*) FROM pfp_swaps),(SELECT count(*) FROM pfp_assets)'
and echo 'Banco e variantes recuperados'
```

Confira localmente as três contagens de contas, trocas e imagens e abra algumas miniaturas e imagens na pasta extraída com visualizador offline. Não conecte a API à prova. Se algum passo falhar, preserve a origem e não marque o backup como aprovado.

## 6. Encerrar a prova e guardar a cópia

Somente após confirmar o ID da prova, o rótulo e a rede, encerre exclusivamente o contêiner descartável. O parâmetro --rm usado na criação remove a prova e seu volume anônimo ao parar. Nenhum comando de limpeza global é necessário.

```fish
test "$teste" != "$antigo"
and test "$(docker inspect -f '{{index .Config.Labels "pa.prova"}}' "$teste")" = backup21b
and test "$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$teste")" = none
and docker stop "$teste"
and docker inspect -f '{{.State.Running}}' "$antigo"
```

Guarde privadamente data, versão, SHA-256 do arquivo cifrado, duração e resultado. Ejete o disco e guarde-o em outro local físico. Depois da conferência, remova apenas as pastas temporárias criadas nesta sessão pelo gerenciador de arquivos, em área cifrada. Não confunda o diretório externo com as pastas de trabalho. Não presuma apagamento seguro de SSD por exclusão normal.

Deixe o backend antigo desligado. Não use o projeto Compose ou volume antigo para iniciar a beta. A nova instalação terá diretório, nome de projeto, portas, segredos e volume próprios, verificados antes da primeira inicialização. Este guia não inicia a beta. A cópia antiga não comprova o backup da futura beta.
