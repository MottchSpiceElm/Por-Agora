# Histórico de mudanças

Organizado segundo [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/).

## [Não lançado]

## [0.1.2-dev.4]

- Auditoria do Feed com testes para autoria, visibilidade, vínculos, bloqueios, imagem anterior e paginação. Consulte [a matriz de acesso](docs/feed.md).

## [0.1.2-dev.3]

- Novas contas convidadas aparecem na busca por padrão. As preferências existentes permanecem intactas. Ajustes e o aviso de privacidade explicam a diferença entre busca e ações diretas.

## [0.1.2-dev.2]

- Feed e Perfil reservam o espaço da foto durante a carga, distinguem falhas de listas vazias e oferecem ações contextuais.

## [0.1.2-dev.1] - 2026-12-16

### Adicionado
- Progresso por bytes da foto, confirmação separada, repetição manual do mesmo rascunho e proteção contra envios duplicados.
- Tempos de fila, recepção, processamento e gravação em Server-Timing para investigar a primeira troca.

### Alterado
- Seleção de imagem com limite sugerido de 1024 px e qualidade 82 nos formatos suportados.
- Regressões de busca, amizades e cache alinhadas com as regras do RC1.

## [0.1.1-rc1] - 2026-12-15

### Adicionado
- Moderação local com confirmação, guia da beta e assinatura Android opcional com chave externa.
- Confiança opcional no IP da Cloudflare apenas em loopback e regras de origem HTTPS.

### Alterado
- Rascunhos atualizados sobre backup, privacidade e denúncias, com novos hashes de aceite.

## [Desenvolvimento anterior à RC1]

### Corrigido
- Autorização de contas ativas, pedidos versionados e privacidade de mídia, exportação e respostas HTTP.

### Adicionado
- Backup em fluxo com age, conferência de banco e imagens e restauração offline com registro de exclusões independente.
- Visibilidade na busca por @ opcional, desativada por padrão e incluída na exportação do titular.
- Cotas por origem e conta com janelas móveis, HTTP 429 e tempo de espera no app.
- Exportação ZIP do titular e exclusão com senha, fila de limpeza e registro autenticado para restaurações.
- Autodeclaração de maioridade e aceite transacional das versões do aviso de privacidade e dos termos da beta no cadastro.
- Cadastro fechado por padrão, convites descartáveis e administração local.
- Derivação HKDF-SHA-256 de chaves distintas para JWT e renovação.
- Ensaio isolado de backup e restauração com dados sintéticos, verificação SHA-256 e testes de falha.
- Ações de seguir e gerenciar amizade pelo perfil aberto no Feed ou na busca.
- Pedidos de amizade recebidos e enviados, com aceite, recusa, cancelamento e opção de desfazer amizade.
- Busca por @ no Feed com paginação, bloqueio bilateral e miniaturas conforme a visibilidade.
- Sessão persistente em Android e iOS com renovação de uso único e revogação por aparelho.
- Verificação local de segredos, backup e ensaio de restauração.

### Alterado
- Scripts e documentação organizados por finalidade.
- Aplicativo, API e página de apresentação reunidos no projeto.

### Segurança
- Renovação idempotente por dez segundos, detecção de reuso e revogação por sessão (migração 005).
- Credenciais aleatórias locais e acesso ao banco restrito ao loopback.
- Build de distribuição bloqueado até configurar a assinatura oficial.

## [0.1.0] - 2026-12-15

### Adicionado
- Autodeclaração de maioridade e aceite transacional das versões do aviso de privacidade e dos termos da beta no cadastro.
- Cadastro fechado por padrão, convites descartáveis e administração local.
- Derivação HKDF-SHA-256 de chaves distintas para JWT e renovação.
- Ensaio isolado de backup e restauração com dados sintéticos, verificação SHA-256 e testes de falha.
- Ações de seguir e gerenciar amizade pelo perfil aberto no Feed ou na busca.
- Pedidos de amizade recebidos e enviados, com aceite, recusa, cancelamento e opção de desfazer amizade.
- Busca por @ no Feed com paginação, bloqueio bilateral e miniaturas conforme a visibilidade.
- Base recuperada do protótipo local com contas, trocas de foto, feed, memórias e controles de privacidade. A data identifica a base de desenvolvimento, sem publicação de binário.
