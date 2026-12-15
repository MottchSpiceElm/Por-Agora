# Desenvolvimento

Use Rust 1.93 ou posterior, PostgreSQL 17 via Docker Compose, Flutter estável compatível com pubspec.yaml, JDK 17 ou 21, SDK Android, OpenSSL e Bash. Para iOS use macOS, Xcode e CocoaPods. O projeto Android utiliza Kotlin integrado. A distribuição está bloqueada.

Em instalação nova execute bash scripts/dev.sh. Ele gera arquivos aleatórios de acesso em .secrets com permissões restritas, inicia o banco em 127.0.0.1:54329 e a API em 127.0.0.1:3000. O SQLx aplica as migrações. Use Ctrl+C para parar a API. O comando docker compose stop db preserva o volume.

Para celular Android via USB, use adb reverse tcp:3000 tcp:3000 e, dentro de mobile, flutter run --dart-define=API=http://127.0.0.1:3000. O emulador Android usa 10.0.2.2 por padrão.

## Teste descartável

Crie uma segunda extração limpa do ZIP em pasta separada, sem dados ou segredos. Use um identificador Compose novo e mantenha a API no primeiro terminal.

```bash
COMPOSE_PROJECT_NAME=poragoraensaio DB_PORT=55473 API_PORT=35473 bash scripts/dev.sh
```

No segundo terminal, na mesma pasta, execute os testes. O teste de integração cria contas fictícias. Não execute no banco que deseja preservar.

```bash
curl -f http://127.0.0.1:35473/healthz
python3 -m venv .venv
.venv/bin/pip install Pillow
TEST_API=http://127.0.0.1:35473 .venv/bin/python tests/smoke.py
(cd backend && cargo test --locked)
(cd mobile && flutter pub get && dart analyze lib test && flutter test)
```

Após parar a API, use COMPOSE_PROJECT_NAME=poragoraensaio DB_PORT=55473 docker compose stop db. Não reutilize essa pasta na migração.
