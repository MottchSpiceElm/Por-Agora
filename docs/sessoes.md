# Sessões seguras · Etapa 2.2



Acesso por JWT de 15 minutos. Cada login abre uma sessão independente por até 30 dias, sem estender esse limite na renovação. A API confere a sessão a cada requisição autenticada, inclusive imagens. O aplicativo mantém o JWT em memória e a credencial de renovação no armazenamento seguro separado por endereço da API. O Android desativa backup automático e o iOS restringe a chave ao aparelho. No navegador, a sessão vive apenas na aba.

## Renovação idempotente

1. O cliente compartilha a renovação entre chamadas concorrentes. Antes de enviar, salva no mesmo registro seguro o token atual, um identificador aleatório de 256 bits e a hora de início. Registros simples da etapa anterior são aceitos.
2. POST /refresh recebe refresh_token e attempt_id (64 caracteres hexadecimais minúsculos). O servidor localiza a sessão e bloqueia a linha por ID. A troca e o registro do hash consumido são confirmados na mesma transação.
3. HMAC-SHA-256 com domínio próprio, chave do servidor, sessão, token anterior e tentativa reproduz o sucessor. A expiração do JWT usa o instante original. O servidor não grava os tokens nem a resposta em claro. A migração 005 guarda hashes e horário. Não altere a chave do servidor durante uma tentativa.
4. O servidor aceita repetições idênticas por menos de 10 segundos após o consumo, só enquanto o sucessor for o atual. Não há nova rotação nem extensão da janela. O aplicativo faz no máximo uma repetição automática por chamada diante de timeout ou falha de transporte. Cada envio espera até 4 segundos. A pausa é de 250 ms. A janela local para iniciar envios é de 8 segundos desde a gravação para reservar margem de rede.
5. Outro identificador, tentativa antiga após nova rotação ou repetição fora do prazo revogam a sessão antes do HTTP 401. Uma credencial desconhecida não derruba sessões. Clientes antigos sem attempt_id podem trocar o token uma vez, sem tolerância de repetição. Não é possível detectar retroativamente tokens já descartados antes da migração.
6. Ao reabrir após perda de resposta, o app recupera a tentativa gravada. Se já passaram 8 segundos ou o relógio voltou, limpa a tentativa e exige login em vez de reenviar. Uma falha de conexão sozinha não revoga a sessão no servidor. Se o cliente apagar a credencial sem contato com o servidor, a sessão remota pode continuar até expirar. Uma requisição já em trânsito pode chegar tarde e provocar revogação.
7. Logout online revoga também pelo token anterior se a resposta da troca se perdeu. Sair offline limpa o aparelho e avisa que não foi possível confirmar a revogação. Uma rotina remove sessões expiradas na inicialização e a cada hora. A exclusão remove o histórico em cascata.

Limites: a cópia integral do pedido permite repetir o mesmo resultado dentro da janela. O identificador não é prova física do aparelho. Nunca registre corpos de autenticação, cabeçalhos, tokens ou o conteúdo do cofre. Use HTTP apenas em loopback. Limites de requisições continuam pendentes para a etapa 2.6.

[Ambiente de ensaio](desenvolvimento.md) · [Operação da beta](operacao-beta.md)
