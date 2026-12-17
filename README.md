# Por Agora

*Por agora essa é minha vibe.*

O que tem feito parte da sua vida ultimamente? No Por Agora, cada troca confirmada da foto de perfil vira uma publicação. Acompanhe as mudanças em ordem cronológica e revisite suas fotos em Memórias.

## Beta fechada para Android

A participação exige convite e idade mínima de 18 anos. [Site](https://poragora.com.br/) · [Release RC1](https://github.com/MottchSpiceElm/Por-Agora/releases/tag/v0.1.1-rc1)

[APK ARM64](https://github.com/MottchSpiceElm/Por-Agora/releases/download/v0.1.1-rc1/por-agora-rc1-arm64-v8a.apk) · [ARM de 32 bits](https://github.com/MottchSpiceElm/Por-Agora/releases/download/v0.1.1-rc1/por-agora-rc1-armeabi-v7a.apk) · [x86_64](https://github.com/MottchSpiceElm/Por-Agora/releases/download/v0.1.1-rc1/por-agora-rc1-x86_64.apk) · [Conferir SHA-256](https://github.com/MottchSpiceElm/Por-Agora/releases/download/v0.1.1-rc1/SHA256SUMS.txt)

A versão de desenvolvimento é [0.1.2-dev.4+18](mobile/pubspec.yaml). Os downloads acima continuam na RC1. Consulte [o Feed](docs/feed.md), [o envio de fotos](docs/envio-pfp.md) e [a atualização segura](docs/atualizacao-beta.md). Os textos jurídicos da beta seguem em revisão.

## Desenvolvimento local

1. Prepare Docker Compose, Rust, Flutter, JDK, SDK Android, Bash, OpenSSL e Python. Use uma cópia limpa e um banco exclusivo para dados fictícios.
2. Siga o [guia Fish](docs/desenvolvimento.md) para definir o projeto isolado e as portas. Somente em um banco novo e vazio, execute `bash scripts/dev.sh --init-ledger` uma vez. Inicie a API com `bash scripts/dev.sh`. O cadastro começa fechado.
3. Conecte o aparelho por USB e execute o aplicativo de ensaio com a API local conforme o guia. O emulador também pode usar o redirecionamento ADB.

## Estrutura

- `mobile/` · Flutter e Dart
- `backend/` · Rust, Axum, Tokio, SQLx e PostgreSQL
- `scripts/` e `tests/` · ferramentas e verificações locais
- `docs/`, `deploy/` e `site/` · documentação, empacotamento e página estática

[Princípios](docs/principios.md) · [Arquitetura](docs/arquitetura.md) · [Backup](docs/recuperacao.md) · [Segurança](SECURITY.md) · [Histórico](CHANGELOG.md)

## Direitos

Todos os direitos reservados. Nenhuma licença de código aberto foi concedida. Dependências de terceiros mantêm suas próprias licenças.
