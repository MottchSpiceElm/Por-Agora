# 2.8 · Auditoria de permissões

Revisão estática das 21 combinações de método e rota declaradas na API, SQL e cliente móvel. Compilação Rust local. Sem suíte de testes, simulação HTTP, revisão de dependências por CVE ou validação física. O parecer não certifica ausência de falhas.

## Correções

- A conta inativa ainda podia entrar, renovar sessão e aparecer fora da busca. A migração 010 reforça visible_to, apaga sessões inativas e revoga sessões ao desativar uma conta. A API verifica atividade no acesso, na renovação, no login e nos vínculos. A migração fecha o cadastro e não toca nos registros de aceite.
- O aceite legado sem seq podia aceitar uma solicitação mais nova do mesmo par. Agora aceitar exige o número do pedido junto com o remetente e o destinatário corretos. O app já o envia.
- Uma referência anterior inconsistente podia misturar autores. Feed e exportação exigem o mesmo titular. A exportação ignora amizades e vínculos de seguir em conflito com bloqueios ou inatividade. A lista dos bloqueios feitos pelo próprio titular permanece, apenas com IDs.
- No-store e nosniff agora incluem falhas, feed e perfil. As rejeições textuais de extratores perdem o corpo para evitar eco de parâmetros. A inicialização informa falhas sem imprimir detalhes de conexão. O teto de extração padrão passa a 8 KiB, com exceções de 2 KiB para excluir conta e 8 MiB mais 16 KiB de envelope para multipart.
- Reutilizar uma foto passou a consumir a mesma cota de publicação que enviar uma nova. O cliente diferencia falta de permissão e recurso indisponível sem exibir o corpo bruto.
- API nativa sem CORS permissivo. Requisições com Origin são recusadas, inclusive de navegador local. Não usar esta configuração para um cliente web. Na 2.8 só a origem TCP era considerada. A RC1 prevê uma exceção explícita para o túnel e a origem HTTPS da API. Consulte [Operação](operacao-beta.md).

## Inventário revisado

| Rotas | Regra de autorização |
|---|---|
| GET /healthz e /legal/notice | Sem autenticação. Estado mínimo e documentos públicos. |
| POST /auth/register e /register | Mesma cota, modo, convite e aceite. Consumo, criação e sessão na mesma transação. |
| POST /login, /refresh e /logout | Argon2, JWT com sessão ativa e HMAC por finalidade. Renovação usa hash, histórico e trava da sessão. Logout exige a credencial de renovação. |
| GET /feed e /profiles/{handle} | Autoria resolvida no banco. visible_to na troca e na anterior. Privada só para titular, friends para titular ou amizade aceita. Bloqueio bilateral tem precedência. Perfil sem conteúdo permitido devolve lista vazia. |
| GET /media/{id}/{variant} | UUID da troca sujeito a visible_to em cada leitura, inclusive por URL antiga. Sem permissão ou inexistente resulta em 404. Caminho deriva da conta e do ativo consultados. Só feed e thumb. |
| POST /swaps, POST /swaps/{id}/reuse, DELETE /swaps/{id} | Dono extraído da sessão. Reutilizar e excluir exigem autoria. Ativo preservado enquanto houver referência. |
| GET /friendships/{kind}, GET /relations/{handle}, POST /relations/{handle}/{action} | Par correto e direção do pedido, trava das contas em ordem, filtro bilateral antes da paginação. Bloquear e desbloquear são exceções intencionais para gerenciar o próprio bloqueio. Bloquear desfaz amizade e seguimentos. Desbloquear não remove o bloqueio criado pelo outro. |
| GET /users/search | Exclui a própria conta, inativos, ocultos e bloqueios antes do cursor. Miniatura somente de troca permitida. |
| GET e PATCH /account/privacy | Somente titular. Sem ID externo. Ocultar o @ não restringe o acesso permitido por outros caminhos. |
| GET /account/export e POST /account/delete | ZIP exclusivamente do titular. Exclusão exige senha e grava supressão antes do commit. Limpeza de arquivos tem repetição quando pendente. |

## Imagens, cliente e riscos residuais

JPEG, PNG e WebP são detectados pelos bytes. Limites de 8 MiB, 8192 por eixo e 16 megapixels. A orientação é aplicada e o WebP é refeito com pixels RGBA em 640 e 256, sem copiar EXIF, GPS ou o arquivo original. Isso não remove informações que aparecem nos próprios pixels. O bucket ou diretório deve permanecer privado e fora do servidor de páginas.

Não encontrei impressão explícita de senhas ou tokens nos fluxos revisados. O app usa cofre para renovação, JWT em memória, chave de imagem por sessão, cacheWidth e limite 40 MiB / 40 entradas. O Android permite HTTP no debug e desativa backup automático. Não habilitar logs de cabeçalho ou corpo no proxy. O limite de cache não é um teto para todo o processo.

Um bloqueio não revoga capturas ou bytes já entregues, nem cancela uma transferência iniciada com permissão anterior. O cache em RAM pode manter conteúdo já visto. A exclusão isolada de troca registra falha de limpeza sem fila persistente por ativo. O acesso via API depende da linha da troca, e a etapa de backup deve detectar arquivos órfãos. A cota em RAM reinicia com o processo. Antes da abertura externa, validar novamente sessão, bloqueios, aceite por seq, mídia e seletor nativo, confirmar canal de denúncia, revisão jurídica, cópia externa e recuperação.

[Ambiente de ensaio](desenvolvimento.md) · [Operação da beta](operacao-beta.md)
