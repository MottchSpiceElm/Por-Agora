# Ações no perfil pelo Moto G53

## Ensaio isolado no fish

Use o ZIP completo em pasta nova. Tenha Docker Compose, Rust, Python com venv, Flutter do projeto, adb e apkanalyzer no PATH. Confira se as portas 55484 e 35484 estão livres e se o projeto Docker paensaio014 ainda não existe. Se houver conflito, pare e escolha outros valores em todos os comandos.

Terminal 1, com o ZIP em Downloads. O script cria segredos de ensaio e inicia o banco local. A API aplica as migrações na inicialização.

```fish
docker compose ls -a
ss -ltn | grep -E ':(55484|35484) '
```

```fish
mkdir ~/pa-ensaio-014
and cd ~/pa-ensaio-014
and unzip ~/Downloads/Por-Agora-perfil.zip
and cd Por-Agora
and env COMPOSE_PROJECT_NAME=paensaio014 DB_PORT=55484 API_PORT=35484 bash scripts/dev.sh
```

Terminal 2, após a API iniciar. O teste cria usuários fictícios no banco de ensaio. Use o login temporário e os dois perfis impressos apenas neste ensaio. Não compartilhe a saída.

```fish
cd ~/pa-ensaio-014/Por-Agora
and curl -fsS http://127.0.0.1:35484/healthz
and python3 -m venv .venv
and .venv/bin/pip install Pillow
and env G53=1 TEST_API=http://127.0.0.1:35484 .venv/bin/python tests/profile.py
```

Conecte apenas o G53 autorizado. Execute no terminal 2. Pare se algum passo falhar.

```fish
adb devices
cd mobile
and flutter pub get
and dart analyze lib test
and flutter test
and adb reverse tcp:35484 tcp:35484
and env ORG_GRADLE_PROJECT_paIsolated=true flutter build apk --debug --dart-define=API=http://127.0.0.1:35484
```

O bloco abaixo atualiza apenas o app de ensaio. A sessão do ensaio anterior pode perder a validade porque o banco e a chave mudaram.

```fish
set apk build/app/outputs/flutter-apk/app-debug.apk
if test (apkanalyzer manifest application-id "$apk") = br.com.por_agora.ensaio
    adb install -r "$apk"
    and adb shell am start -n br.com.por_agora.ensaio/br.com.por_agora.MainActivity
else
    echo 'Identificador de ensaio não confirmado. Instalação cancelada.'
end
```

1. Saia da sessão de ensaio anterior se necessário e entre com o login fictício impresso. Na busca, abra o perfil com foto pública. Deve aparecer somente a foto pública. As imagens de teste são quadrados verdes.
2. Toque em Seguir. Volte e abra o mesmo @ pelo Feed. Confira Deixar de seguir. A foto exclusiva para amigos e a privada continuam ocultas.
3. Toque em Pedir amizade. Verifique Pedido enviado e cancele. Confirme que Deixar de seguir continua disponível. Toque nele e confira Seguir.
4. Busque o outro perfil, que enviou um pedido e não tem fotos. Aceite e confira Vocês são amigos. Toque em Desfazer amizade, volte sem confirmar e verifique que a amizade continua. Repita confirmando.
5. Confira que o perfil próprio não exibe botões sociais. Para testar Recusar, gere outro conjunto com G53=1 e entre com o novo login. Em caso de conexão interrompida, atualize o perfil puxando para baixo antes de repetir uma ação.

Seguir é unilateral. O Feed mantém Descobrir e Amigos, sem nova aba. O teste automatizado também confere a visibilidade após aceite e remoção da amizade.

Encerre com Ctrl+C no terminal 1. No terminal 2, pare apenas o banco de ensaio, preservando o volume.

```fish
adb reverse --remove tcp:35484
cd ~/pa-ensaio-014/Por-Agora
and env COMPOSE_PROJECT_NAME=paensaio014 DB_PORT=55484 docker compose stop db
```

## Aplicar ao código depois do ensaio

Na raiz do repositório da etapa 1.3, confira se o status está limpo e se os arquivos listados correspondem à base validada. O ZIP incremental sobrescreve os arquivos de mesmo nome. Se houver alterações locais ou divergências, compare antes de aplicar. Baixe também perfil.sha256.

```fish
git status --short
unzip -Z1 ~/Downloads/Por-Agora-perfil-incremental.zip
```

```fish
unzip -o ~/Downloads/Por-Agora-perfil-incremental.zip
and sha256sum -c ~/Downloads/perfil.sha256
and git status --short
and bash scripts/check-secrets.sh
```

Esta etapa usa as migrações existentes até a 004. Não há mudança de esquema. Iniciar a API fora do ensaio aplicaria migrações pendentes ao banco configurado. Este roteiro não inicia a API no ambiente real.
