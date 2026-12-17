# Por Agora · Envio de PFP

## O que muda

O seletor nativo recebe limite de 1024 × 1024 dentro da proporção original e qualidade 82, frente a 1280 e 92 no RC1. Formatos sem perda, transparência e codecs do aparelho podem limitar a compressão. O limite de 8 MiB permanece. O aplicativo guarda os bytes comprimidos da prévia e abre um fluxo de leitura para enviar. O cache decodificado permanece em 40 MiB e 40 imagens. O servidor continua recortando e produzindo somente WebP 640 e 256 sem EXIF.

A barra mede bytes da parte da foto consumidos pelo cliente HTTP, sem contar cabeçalho ou formulário. Pode avançar de uma vez quando os buffers locais aceitam tudo. A confirmação permanece pendente até a resposta. O botão bloqueia toque duplo. Timeout de 45 s sinaliza cancelamento do envio ao transporte. A tela conserva arquivo, recorte, legenda e visibilidade durante a tentativa e após erro. O usuário decide repetir. Não há fila em segundo plano. Sair da tela ou encerrar o app descarta o rascunho.

No POST /swaps a chave opcional Idempotency-Key tem 128 bits aleatórios em hexadecimal. O backend deriva o UUID da troca com SHA-256, incluindo titular, nonce, campos e bytes da imagem. Sob a trava de linha do titular verifica a existência antes de gravar variantes. A repetição com o mesmo conteúdo e chave retorna o ID existente enquanto a troca existir. A tentativa ainda consome cota e processamento. Editar o rascunho cria outra intenção. A proteção não atravessa reinstalação, remoção do registro nem cobre reutilização de memória. O RC1 ignora a chave, portanto em resposta perdida confira o perfil antes de repetir contra servidor antigo. Cliente anterior continua usando UUID aleatório e o mesmo JSON com id. Teste sempre o par novo no laboratório.

## Medições

Servidor Rust release local com PostgreSQL 17, armazenamento local, sem proxy e JPEG sintético de ruído 1920 × 1440 gerado pelo Pillow, sem fotos pessoais. Quatro pedidos por configuração em cada rodada. A primeira coluna HTTP inclui o transporte em loopback, autenticação e a resposta. As durações do servidor são internas ao HTTP e as medianas independentes não precisam somar o total.

| Entrada | Bytes | HTTP RC1 original | HTTP instrumentado | Recepção | Imagem | Gravação |
|---|---:|---:|---:|---:|---:|---:|
| 1280 q92, rodada 1 | 984536 | 43,94 | 64,80 | 2,31 | 52,47 | 5,12 |
| 1024 q82, rodada 1 | 391843 | 32,79 | 33,01 | 0,36 | 26,92 | 5,01 |
| 1280 q92, rodada 2 | 984536 | 61,88 | 49,74 | 1,00 | 42,68 | 4,61 |
| 1024 q82, rodada 2 | 391843 | 36,90 | 32,39 | 0,32 | 28,27 | 2,79 |

Tempos em milissegundos. Fila mediana 0,00 ms. Na segunda rodada o primeiro pedido ao servidor instrumentado com configuração RC1 levou 48,79 ms no total, 2,08 ms lendo o corpo, 41,37 ms processando e 2,96 ms gravando. O primeiro pedido da segunda série ocorreu com servidor já aquecido. A redução de 60,2% em bytes vale só para a amostra. Não há conclusão sobre a causa dos 16–20 s no 5G.

Server-Timing informa queue (espera da vaga), receive (leitura multipart), image (validação, hash quando presente, decodificação e WebP) e save (banco e storage). A leitura pode coincidir com a transmissão ou começar após buffering. O intervalo HTTP menos os tempos internos também inclui conexão, trânsito, proxy, autenticação e resposta. Não o chame de upload puro. A preparação no seletor e o carregamento posterior do perfil ficam fora do HTTP. O ensaio sintético usa o caminho sem chave para compatibilidade com o RC1. O teste funcional cobre a chave. Nenhum identificador ou conteúdo aparece nas métricas.
