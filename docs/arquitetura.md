## Experiência

1. **Entrar ou criar conta.** O cadastro começa fechado e exige convite quando habilitado. Escolha um nome com 3 a 24 letras minúsculas ASCII, dígitos ou sublinhado. A senha tem no mínimo 8 caracteres e no máximo 128 bytes. Argon2id protege a senha. O JWT HS256 fica em memória por até 15 minutos. Consulte [sessões](sessoes.md) para renovação e revogação.
2. **Trocar.** Selecione na galeria. O seletor solicita até 1280 × 1280. Desloque a janela quadrada pelo eixo mais longo da imagem. Fotos quadradas já preenchem a área. Escreva até 280 caracteres Unicode, escolha Só eu, Amigos ou Público e confirme. Até esse momento nada vai para a API. Sair da tela descarta o rascunho.
3. **Feed.** Descobrir lista trocas públicas de contas acessíveis. Amigos lista publicações públicas ou de amigos das amizades aceitas. Puxe para atualizar ou carregue mais 10. Toque no nome para abrir a linha do tempo daquela pessoa. A foto anterior só aparece se o leitor puder acessar a troca anterior.
4. **Perfil.** A primeira troca é a atual. Outros usuários veem a última permitida. Em ⋯, reutilize com nova legenda e audiência, ou exclua com confirmação. Excluir a atual promove a anterior. Excluir a última referência à imagem aciona a remoção dos dois arquivos. O vínculo anterior de um card fica vazio se o registro original for excluído.
5. **Ajustes.** Para testar, use duas contas. Uma conta pede amizade e a outra aceita. A v0.1 usa nomes conhecidos, sem caixa de entrada. Seguir registra um vínculo unilateral, sem ampliar acesso ou alterar a ordem. Bloquear desfaz amizade e seguimentos nos dois sentidos. Desbloquear não restaura vínculos.

## Código e contratos

| Caminho | Responsabilidade |
|---|---|
| backend/Cargo.toml e Cargo.lock | Dependências Rust fixadas |
| backend/migrations/001_init.sql | users, friendships, follows, blocks, pfp_assets e pfp_swaps, índices e funções de permissão |
| backend/src/main.rs | Axum, Tokio, pool SQLx, storage, feed e perfis |
| backend/src/accounts.rs | Cadastro, login, JWT e relações |
| backend/src/photos.rs | Ingestão, recorte, WebP, publicação, reutilização, exclusão e leitura |
| mobile/lib/main.dart e api.dart | Tema, autenticação, navegação, cache e cliente HTTP |
| mobile/lib/compose.dart e timeline.dart | Troca, feed, perfis e memórias |
| mobile/android e mobile/ios | Projetos nativos gerados pelo Flutter |

Todas as rotas exceto cadastro, login, GET /legal/notice, renovação, saída e GET `/healthz` exigem `Authorization: Bearer <JWT>`. Público significa acessível a contas autenticadas sem bloqueio. A conta é identificada pelo token. A API decide a visibilidade com SQL em cada consulta, inclusive ao servir bytes. As tabelas não habilitam RLS. Restrinja o acesso ao PostgreSQL ao serviço.

| Método e caminho | Entrada ou resultado |
|---|---|
| GET /legal/notice | Textos vigentes e suas versões SHA-256 |
| POST /auth/register ou /register | Convite, declaração 18+, aceites e versões conforme o [contrato](consentimento.md). Retorna a sessão. |
| POST /login | handle e password. Retorna handle, token, refresh_token e expires_in |
| POST /refresh | Recebe refresh_token e attempt_id de 64 dígitos hexadecimais minúsculos. Ver [sessões](sessoes.md) para os limites de repetição |
| POST /logout | Recebe refresh_token, revoga a sessão correspondente e retorna 204 |
| POST /relations/{handle}/{action} | request, accept, remove, follow, unfollow, block ou unblock |
| POST /swaps | Multipart com photo e details. Exemplo de details abaixo |
| POST /swaps/{id}/reuse | JSON com visibility e caption opcional. Apenas o dono |
| GET /feed?scope=discover&limit=10 | Use friends para amigos e before igual ao último seq para avançar |
| GET /profiles/{handle}?limit=10 | Mesmo cursor. O primeiro item da primeira página é a última PFP visível |
| GET /media/{id}/feed ou /thumb | WebP autenticado pelo UUID da troca |
| DELETE /swaps/{id} | Apenas o dono. Retorna 204 |

```json
{"visibility":"friends","caption":"Chuva na janela","offset":0.25}
```

O offset varia de −1 (esquerda ou topo) a 1 (direita ou base). O padrão é zero. A API usa ordem decrescente de sequência de inserção, com data UTC exibida no fuso local. Um bloqueio de linha por dono serializa trocas, reutilização e exclusão. A chave composta impede associar um arquivo de outra pessoa. O perfil deriva da linha do tempo e dispensa atualizar um segundo campo de PFP atual.

## Imagens e storage

O servidor valida o formato pelos bytes, aceita JPEG, PNG e WebP até 8 MiB, restringe cada eixo a 8192 e a imagem a 16 megapixels. Aplica a orientação, recorta, converte para pixels RGBA e reencoda WebP sem metadados. Dois trabalhos pesados por processo podem executar simultaneamente, fora das tarefas assíncronas. O arquivo enviado fica apenas em memória no backend.

Cada novo upload cria `pfps/{user_id}/{swap_id}/feed.webp` de 640 × 640 e `thumb.webp` de 256 × 256. Na reutilização, a chave física conserva o UUID inicial. A URL autenticada ganha o UUID da nova troca. Nunca publique a pasta nem o bucket. A resposta usa Cache-Control private, no-store. Não use uma CDN com cache compartilhado nessas rotas.

Sem AWS_BUCKET, o processo usa ./storage. Para S3, defina AWS_BUCKET, AWS_REGION, AWS_ACCESS_KEY_ID e AWS_SECRET_ACCESS_KEY. Para R2, use AWS_REGION=auto e AWS_ENDPOINT=https://ID_DA_CONTA.r2.cloudflarestorage.com. Use bucket privado e limite as credenciais ao prefixo pfps/. Para rodar sem Compose, defina DATABASE_URL, JWT_SECRET aleatório com pelo menos 32 bytes e opcionalmente BIND. Execute `cargo run --locked` em backend. O adaptador remoto requer validação com um bucket de teste.

## Decisões da v0.1

| Escolha recomendada e adotada | Outra opção |
|---|---|
| Só eu por padrão evita exposição acidental e exige ação para compartilhar | Público reduz um toque, com maior risco de engano |
| Recorte 1:1 por deslocamento reduz dependências e limita o zoom | Editor nativo com pinça dá mais controle e amplia o trabalho de integração |
| WebP sem perdas preserva traços e texto, com arquivos maiores em fotografias | WebP com perdas economiza rede e exige outro encoder e calibração |
| Cursor por sequência evita repetição quando entram novas trocas | Paginação por número facilita saltos e pode repetir registros após inserções |

