# Quem vê cada troca

Na versão 0.1.2-dev.4, Público significa visível para contas autenticadas com acesso. Depois de confirmar uma troca, o app abre o Perfil. Ao voltar a Descobrir, a publicação pública entra na posição cronológica dela, sem destaque especial.

| Pessoa que consulta | Descobrir | Amigos | Perfil do autor |
|---|---|---|---|
| Autor | Públicas próprias | Nenhuma própria | Todas, inclusive Só eu |
| Amizade aceita | Públicas | Públicas e Amigos | Públicas e Amigos |
| Seguidor, pedido pendente ou sem vínculo | Públicas | Nenhuma deste autor | Públicas |
| Bloqueio em qualquer sentido | Nenhuma | Nenhuma | Nenhuma |

Uma publicação pública de um amigo aparece nas duas abas. Cada aba tem um filtro independente. Seguir não libera fotos restritas nem muda a ordem. A visibilidade na busca por @ não muda o Feed.

## Como a regra é aplicada

O aplicativo envia scope=discover ou scope=friends. Em backend/src/main.rs, a consulta filtra as trocas por visible_to e depois pelo escopo. O Perfil usa o mesmo controle de acesso e filtra pelo nome. A função friends exige uma relação aceita. O próprio usuário não é amigo de si mesmo. A ordem é decrescente por seq, com até dez itens e cursor exclusivo before.

A miniatura Antes usa apenas a troca imediatamente anterior do mesmo autor, quando permitida para quem consulta. Por isso o autor pode ver sua miniatura privada junto a uma troca pública, enquanto outra pessoa vê só a foto pública. Sem permissão, a API omite o identificador anterior pelo valor nulo e recusa a mídia. Ao desfazer a amizade, essa regra já vale para novas requisições. Uma imagem já recebida pode permanecer na tela até atualizar.

## Verificação reproduzível

A suíte tests/smoke.py faz parte de tests/regression.py e exige o laboratório descartável. Cria contas fictícias, alterna relações e verifica as duas abas, a imagem anterior, os arquivos de mídia, o limite de dez e a segunda página. Não use contra uma instalação real.

A implementação corresponde aos filtros documentados. Para reduzir a dúvida de quem acabou de postar, uma melhoria opcional seria exibir “Troca publicada em Descobrir” após confirmar uma troca pública. Manter a navegação e os filtros atuais até decidir sobre essa mensagem.
