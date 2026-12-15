# Pedidos e amizades no Moto G53

## Ensaio isolado no fish

Use o ZIP completo em pasta nova. Tenha Docker Compose, Rust, Python com venv, Flutter do projeto, adb e apkanalyzer no PATH. Confira se as portas 55483 e 35483 estão livres e se o projeto Docker paensaio013 ainda não existe. Se houver conflito, pare e escolha outros valores em todos os comandos.

Terminal 1, com o ZIP em Downloads. O script cria segredos de ensaio e inicia o banco local. A API aplica as migrações na inicialização.

```fish
docker compose ls -a
ss -ltn | grep -E ':(55483|35483) '
```

```fish
mkdir ~/pa-ensaio-013
and cd ~/pa-ensaio-013
and unzip ~/Downloads/Por-Agora-pedidos.zip
and cd Por-Agora
and env COMPOSE_PROJECT_NAME=paensaio013 DB_PORT=55483 API_PORT=35483 bash scripts/dev.sh
```

Terminal 2, após a API iniciar. O teste cria usuários fictícios no banco de ensaio. Use o login temporário e o destinatário impressos apenas neste ensaio. Não compartilhe a saída.

```fish
cd ~/pa-ensaio-013/Por-Agora
and curl -fsS http://127.0.0.1:35483/healthz
and python3 -m venv .venv
and .venv/bin/pip install Pillow
and env G53=1 TEST_API=http://127.0.0.1:35483 .venv/bin/python tests/friendships.py
```

Conecte apenas o G53 autorizado. Execute no terminal 2. Pare se algum passo falhar.

```fish
adb devices
cd mobile
and flutter pub get
and dart analyze lib test
and flutter test
and adb reverse tcp:35483 tcp:35483
and env ORG_GRADLE_PROJECT_paIsolated=true flutter build apk --debug --dart-define=API=http://127.0.0.1:35483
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

1. Se necessário, saia da conta de ensaio anterior. Entre com o login fictício impresso no terminal. Em Ajustes, abra Pedidos e amizades. Em Recebidos devem aparecer dois pedidos.
2. Aceite um e recuse o outro. Em Amigos, confira que apenas a pessoa aceita aparece. Volte a Recebidos e puxe para atualizar.
3. Em Ajustes, digite o destinatário indicado no terminal sem @ e toque em Pedir amizade. Em Pedidos e amizades → Enviados, cancele o pedido. Confira que desapareceu ao reabrir.
4. Em Amigos, toque em Desfazer amizade e depois em Voltar. Verifique que a amizade permanece. Repita confirmando a remoção e atualize a lista.
5. Para repetir, execute novamente o teste com G53=1 e entre na nova conta fictícia. Os pedidos são consultados ao abrir, trocar de aba ou puxar para atualizar. Não há notificações push.

Encerre com Ctrl+C no terminal 1. No terminal 2, pare apenas o banco de ensaio, preservando o volume.

```fish
adb reverse --remove tcp:35483
cd ~/pa-ensaio-013/Por-Agora
and env COMPOSE_PROJECT_NAME=paensaio013 DB_PORT=55483 docker compose stop db
```

## Aplicar ao código depois do ensaio

Na raiz do repositório da etapa 1.2, confira se o status está limpo e se os arquivos listados correspondem à base validada. O ZIP incremental sobrescreve os arquivos de mesmo nome. Se houver alterações locais ou divergências, compare antes de aplicar. Baixe também pedidos.sha256.

```fish
git status --short
unzip -Z1 ~/Downloads/Por-Agora-pedidos-incremental.zip
```

```fish
unzip -o ~/Downloads/Por-Agora-pedidos-incremental.zip
and sha256sum -c ~/Downloads/pedidos.sha256
and git status --short
and bash scripts/check-secrets.sh
```

A migração 004 adiciona um identificador por vínculo e índices. Iniciar a API fora do ensaio aplicaria migrações pendentes ao banco configurado. Este roteiro não inicia a API no ambiente real.
