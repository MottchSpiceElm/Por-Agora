# Ensaio local em Android

Use uma cópia nova, sem dados, arquivos de ambiente ou chaves anteriores. Prepare Docker Compose, Bash, OpenSSL, flock, Rust 1.93 ou posterior, Python 3, JDK 17 ou 21, Flutter estável, SDK Android e ADB. Para iOS use macOS, Xcode e CocoaPods. Escolha duas portas locais livres e distintas. Confirme que o contexto Docker é local. A inicialização do registro é exclusiva de um banco vazio. Nunca a repita em reinícios ou restaurações. No primeiro terminal Fish, na raiz, execute o bloco abaixo.

```fish
set -gx COMPOSE_PROJECT_NAME paensaio(random)(random)
echo "$COMPOSE_PROJECT_NAME"
read -P 'Porta local do banco: ' DB_PORT
read -P 'Porta local da API: ' API_PORT
if string match -qr '^[1-9][0-9]{0,4}$' -- "$DB_PORT"; and string match -qr '^[1-9][0-9]{0,4}$' -- "$API_PORT"; and test "$API_PORT" != "$DB_PORT"; and test "$DB_PORT" -le 65535; and test "$API_PORT" -le 65535
    set -gx DB_PORT "$DB_PORT"
    set -gx API_PORT "$API_PORT"
    bash scripts/dev.sh --init-ledger
    and bash scripts/dev.sh
end
```

Confirme que o banco pertence ao projeto recém-criado. O SQLx migra o banco no início. Mantenha a API local. No segundo terminal, na mesma raiz, conecte apenas um aparelho de testes com depuração USB autorizada.

```fish
read -P 'Repita a porta da API: ' API_PORT
curl -fsS "http://127.0.0.1:$API_PORT/healthz"
and adb reverse "tcp:$API_PORT" "tcp:$API_PORT"
and cd mobile
and flutter pub get
and env ORG_GRADLE_PROJECT_paIsolated=true flutter run --debug --dart-define=API=http://127.0.0.1:$API_PORT
```

O sufixo Android de ensaio separa os dados do aplicativo. Use contas fictícias. Ao encerrar o Flutter, remova o redirecionamento com `adb reverse --remove "tcp:$API_PORT"`. No primeiro terminal, encerre a API com Ctrl+C e execute `env DB_PORT="$DB_PORT" docker compose stop db`. O volume fica preservado. Guarde o nome do projeto para repetir o ensaio.


## Reinício e acesso

Na mesma cópia, reponha as três variáveis do ensaio e execute somente `bash scripts/dev.sh`. Confira o estado em outro terminal na raiz com as mesmas variáveis exportadas e `python3 scripts/convites.py status`. O cadastro começa fechado. Para uma conta fictícia, use o [procedimento de convite](operacao-beta.md#janela-de-convite) exclusivamente no projeto descartável. Feche a janela e confira o estado ao terminar. Não use credenciais da beta.
