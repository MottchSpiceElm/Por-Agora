# Busca por @ no Moto G53

## Ensaio isolado no fish

Use o ZIP completo em pasta nova. Tenha Docker Compose, Rust, Python com venv, Flutter do projeto, adb e apkanalyzer no PATH. Confira se as portas 55482 e 35482 estão livres e se o projeto Docker paensaio012 ainda não existe. Se houver conflito, pare e escolha outros valores em todos os comandos.

Terminal 1, com o ZIP em Downloads. O script cria segredos de ensaio e inicia o banco local. A API aplica as migrações na inicialização.

```fish
docker compose ls -a
ss -ltn | grep -E ':(55482|35482) '
```

```fish
mkdir ~/pa-ensaio-012
and cd ~/pa-ensaio-012
and unzip ~/Downloads/Por-Agora-busca.zip
and cd Por-Agora
and env COMPOSE_PROJECT_NAME=paensaio012 DB_PORT=55482 API_PORT=35482 bash scripts/dev.sh
```

Terminal 2, após a API iniciar. O teste cria usuários fictícios no banco de ensaio. Guarde o prefixo impresso.

```fish
cd ~/pa-ensaio-012/Por-Agora
and curl -fsS http://127.0.0.1:35482/healthz
and python3 -m venv .venv
and .venv/bin/pip install Pillow
and env TEST_API=http://127.0.0.1:35482 .venv/bin/python tests/search.py
```

Conecte apenas o G53 autorizado. Execute no terminal 2. Pare se algum passo falhar.

```fish
adb devices
cd mobile
and flutter pub get
and dart analyze lib test
and flutter test
and adb reverse tcp:35482 tcp:35482
and env ORG_GRADLE_PROJECT_paIsolated=true flutter build apk --debug --dart-define=API=http://127.0.0.1:35482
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

1. Cadastre uma conta fictícia com outro prefixo. No Feed, toque na lupa.
2. Digite o prefixo impresso com @ e depois sem @, em maiúsculas. Confira a mesma primeira página de dez pessoas em ordem alfabética. Toque em Carregar mais e confira que não há duplicatas.
3. Abra um resultado e volte. Troque rapidamente o texto e apague. Resultados antigos não devem reaparecer. Um caractere não dispara busca.
4. Busque seu próprio @ completo. Sua conta deve ficar de fora. Em Ajustes, bloqueie um dos resultados e repita a busca em uma nova tela. Ele deve sumir. Desbloqueie e refaça a busca.

Encerre com Ctrl+C no terminal 1. No terminal 2, pare apenas o banco de ensaio, preservando o volume.

```fish
adb reverse --remove tcp:35482
cd ~/pa-ensaio-012/Por-Agora
and env COMPOSE_PROJECT_NAME=paensaio012 DB_PORT=55482 docker compose stop db
```

## Aplicar ao código depois do ensaio

Na raiz do repositório da etapa 1.1, confira se o status está limpo e se os arquivos listados correspondem à base validada. O ZIP incremental sobrescreve os arquivos de mesmo nome. Se houver alterações locais ou divergências, compare antes de aplicar. Baixe também busca.sha256.

```fish
git status --short
unzip -Z1 ~/Downloads/Por-Agora-busca-incremental.zip
```

```fish
unzip -o ~/Downloads/Por-Agora-busca-incremental.zip
and sha256sum -c ~/Downloads/busca.sha256
and git status --short
and bash scripts/check-secrets.sh
```

A migração 003 cria um índice. Iniciar a API fora do ensaio aplicaria migrações pendentes ao banco configurado. Este roteiro não inicia a API no ambiente real.
