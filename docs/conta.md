# Etapa 2.5 · Seus dados e privacidade



## O que conferir

GET /account/export exige uma sessão ativa. O servidor escreve em arquivo anônimo temporário e transmite o ZIP com no-store. O celular grava em cache privativo e abre o seletor do sistema. A cópia temporária é apagada ao terminar ou cancelar e novamente na inicialização nativa. Reserve espaço para o ZIP no servidor e duas cópias no aparelho. O arquivo salvo pelo usuário fica sem senha e sobrevive à exclusão. Confira o destino escolhido, inclusive se houver sincronização em nuvem.

- manifest.json contém versão 1, horário UTC e SHA-256 de cada outro arquivo. O manifesto não calcula o próprio hash.
- account.json contém UUID, nome de usuário, criação e aceite registrado, com versões. Criação desconhecida e aceite inexistente ficam nulos em contas antigas.
- pfp_swaps.json inclui histórico próprio completo. images agrupa feed.webp e thumb.webp por ativo usado, sem duplicar reutilizações.
- relations.json traz identificadores de amizades, solicitações, seguidores, contas seguidas e bloqueios feitos pelo titular. Não revela bloqueios recebidos.

POST /account/delete exige a senha atual. Erro 403 preserva a conta. A migração 008 usa as cascatas existentes, inclui data de criação para novas contas e cria erasure_ledger e erasure_pending. A API serializa exclusões e trava o titular contra novos uploads. Na mesma transação apaga a conta, sessões e dependências e registra a supressão e a fila. O UUID temporário sai da fila após remover os objetos exclusivos. HTTP 204 indica limpeza concluída. HTTP 202 indica conta removida com nova tentativa de limpeza a cada minuto e no reinício. Cópias externas e versões históricas de buckets exigem política de retenção própria. O app encerra a sessão nos dois casos.

## Restauração protegida e etapa 2.9

Use uma única instância. A chave aleatória .secrets/erasure é independente do JWT. Nunca a regenere na restauração. O arquivo .secrets/ledger contém HMACs dos UUIDs e autenticação do conjunto com separação por finalidade. O nome de usuário pode ser escolhido por uma nova conta com outro UUID. Antes do commit, o servidor sincroniza o arquivo em disco e troca o nome atomicamente. Se houver queda após essa gravação, o próximo início conclui a intenção confirmada. Banco e sistema de arquivos não compartilham transação. Em caso de erro ambíguo, interrompa o serviço e confira a reaplicação antes de voltar.

O servidor verifica o arquivo e reaplica supressões antes de escutar. Falta, assinatura inválida ou perda de entradas conhecidas pelo banco impedem a abertura. Nunca use --init-ledger para recuperar uma instalação. Só é aceito em banco vazio sem arquivo. O procedimento antigo de restauração de laboratório sozinho não libera um ambiente restaurado para uso.

Preserve uma cópia cifrada e atual do registro após cada exclusão. Para restauração isolada siga o [procedimento da RC1](recuperacao.md).
