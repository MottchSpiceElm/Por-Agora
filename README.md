# Por Agora

**Por agora essa é minha vibe.**

Uma rede social de fotos de perfil. Cada troca confirmada registra um momento, com visibilidade escolhida por quem publica. Acompanhe amigos em ordem cronológica e revisite suas memórias.

**Estado** · Protótipo local em desenvolvimento para a beta privada. A versão do aplicativo está em [pubspec.yaml](mobile/pubspec.yaml). O cadastro local ainda é aberto. Use apenas dados fictícios.

**Stack** · Flutter, Dart, Rust, Axum, Tokio, SQLx, PostgreSQL e WebP.

## Desenvolvimento

Com Flutter, Rust, Docker Compose, Bash e OpenSSL, execute em dois terminais a partir da raiz, em uma cópia nova.

```bash
bash scripts/dev.sh
```

```bash
cd mobile
flutter pub get
flutter run
```

Se já tem dados, consulte a [migração](docs/migracao-dados.md) antes de iniciar.

## Estrutura

- [mobile](mobile/) contém o aplicativo e os testes de widgets.
- [backend](backend/) contém a API e as migrações SQL.
- [site](site/) contém a apresentação estática.
- [scripts](scripts/), [deploy](deploy/) e [tests](tests/) reúnem ferramentas locais, configuração de contêiner e testes de integração.

[Desenvolvimento](docs/desenvolvimento.md) · [Arquitetura](docs/arquitetura.md) · [Sessões](docs/sessoes.md) · [Segurança](docs/seguranca.md) · [Backup e restauração](docs/backup-restauracao.md) · [Hospedagem](docs/hospedagem.md) · [Mudanças](CHANGELOG.md)
