# Etapa 2.6 · Limites de requisições

Consulte também [conta e exclusões](conta.md).

| Operação | Chamadas | Janela móvel |
|---|---:|---:|
| Login | 10 | 15 min |
| Cadastro nas duas rotas juntas | 5 | 1 h |
| Renovação | 30 | 15 min |
| Upload | 10 | 1 min |
| Busca | 30 | 1 min |
| Enviar pedido de amizade | 20 | 1 h |
| Exportar | 3 | 15 min |
| Excluir conta | 5 | 15 min |

Cada chamada consome a cota da origem TCP antes da leitura do corpo. Pedidos válidos também usam uma cota separada por nome de usuário normalizado no login e cadastro ou por UUID após identificar o titular. A renovação identifica a sessão antes de cobrar a conta. Cancelar um pedido não usa a cota de envio. HTTP 429 inclui Retry-After em segundos e no-store. A primeira renovação recusada por excesso preserva o token. Se já houve uma tentativa com resposta perdida, prevalece a proteção contra reutilização da etapa 2.2.

A tabela em memória tem até 16.384 chaves com hash aleatório por processo, relógio monotônico e limpeza periódica. Quando lotada, recusa chaves novas até haver espaço. Não grava IP no banco. Por padrão ignora cabeçalhos de proxy. Para a exceção da RC1, consulte [Operação da beta](operacao-beta.md). Reiniciar zera as janelas. O modelo é para um processo, com cotas compartilhadas por usuários atrás do mesmo IP. Antes de qualquer acesso externo, resolver a autenticação do canal exclusivo e revisar as cotas reais. Sem isso todos os usuários de um proxy local compartilham o mesmo limite.

## Dois modos de teste

A regressão usa cotas 100 vezes maiores somente com compilação debug, variável de ensaio e endereço e porta reservados no código de teste. Não existe opção HTTP para mudar as cotas. O teste específico e o aparelho usam cotas normais, com reinício entre eles.

[Ambiente de ensaio](desenvolvimento.md) · [Operação da beta](operacao-beta.md)
