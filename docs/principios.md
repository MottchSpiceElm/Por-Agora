# Princípios do Por Agora

> Por agora essa é minha vibe.

Este documento guarda a ideia de fundo do produto. Ele serve para quem desenvolve (pessoas ou assistentes de código) não perder o fio a cada versão: antes de construir qualquer coisa, volte aqui.

*Última revisão: 16/12/2026.*

---

## 1. A ideia

Para existir diante dos outros, todo mundo precisa dizer quem é. Quando alguém quer saber quem você é, no fundo quer saber o que é importante na sua vida: não apenas o que você escolheu, mas os princípios por trás das escolhas. (Ideia inspirada em uma reflexão de Clóvis de Barros Filho sobre identidade e autodefinição.)

Uma foto de perfil é uma resposta curta a essa pergunta, dada sem palavras. Trocar de foto é dizer: "por agora, sou isto".

O Por Agora existe para ser o lugar dessa autodefinição. Ela é sempre provisória: pode mudar quando a pessoa mudar, sem punição e sem julgamento. É isso que o nome quer dizer.

## 2. A pergunta-guia

> **O que tem feito parte da sua vida ultimamente?**

E, quando a pessoa troca de foto:

> **O que está por trás dessa troca?**

## 3. O que o Por Agora é e o que não é

**É**

- Um espaço calmo para dizer quem se é agora e acompanhar como isso muda.
- Um lugar para guardar memórias: cada troca de foto conta um pedaço da história.
- Um lugar onde avatares, personagens, artes e estéticas são identidades tão válidas quanto um rosto.

**Não é**

- Uma vitrine de desempenho, popularidade ou produtividade.
- Uma rede para ganhar seguidores ou "engajamento".
- Um lugar que cobra presença, constância ou perfeição.

## 4. Os cinco mandamentos (inegociáveis)

1. **Identidade sem rosto obrigatório.** Ninguém precisa mostrar o rosto para participar.
2. **Liberdade de mudança.** A pessoa troca de foto quantas vezes quiser, sem punição nem julgamento.
3. **Ritmo calmo.** Sem rankings públicos, sem sequências ("streaks") punitivas, sem contagens de vaidade em destaque, sem "visto por último" obrigatório e sem notificações que geram culpa.
4. **Relações humanas e privacidade real.** Amizade exige aceitação. Seguir é unilateral. Cada troca tem visibilidade própria (Só eu, Amigos ou Público), aplicada no servidor, e o bloqueio prevalece sobre qualquer permissão.
5. **Leveza em aparelhos modestos.** O app precisa rodar bem em celulares com pouca memória e em redes ruins.

## 5. Da ideia ao produto (direção, ainda não implementada)

A ideia de autodefinição aponta para quatro caminhos. Eles são direção de produto, não promessa de versão.

1. **O "porquê" da troca.** A legenda deixa de ser só "opcional" e passa a convidar o motivo, com sugestões leves ("calma", "mudança", "saudade", "um novo interesse").
2. **"O que importa para mim, por agora."** Uma frase curta (ou até três) no perfil, editável, que guarda o histórico, como acontece com as fotos. Os princípios também mudam com o tempo.
3. **Memórias como história.** Foto, data e motivo formam uma linha do tempo de quem a pessoa foi. As "Eras" nascem daí: grupos de memórias com algo em comum.
4. **Boas-vindas opcionais.** Na primeira vez, uma pergunta simples ("Se alguém perguntasse quem você é, o que você diria?") que pode ser pulada.

## 6. Regras para qualquer funcionalidade nova

- **Tudo o que fala da pessoa é opcional.** Nada de campos obrigatórios que exijam "profundidade".
- **Visibilidade primeiro.** O que a pessoa escreve tem a mesma visibilidade da troca e começa privado.
- **Linguagem acolhedora.** Sem cobrança, sem "você ainda não...", sem comparação com outras pessoas.
- **Nada de vaidade.** Sem rankings, contadores públicos de popularidade ou mecânicas de competição.
- **Histórico da própria pessoa.** Ela vê, reaproveita e apaga o que é dela.
- **Privacidade no servidor.** A regra vale na API e no banco, não apenas na tela.
- **Leve e resiliente.** Funciona em celular modesto, com rede instável, e avisa com clareza quando algo falha.
- **Notificações com parcimônia.** Só quando necessárias e nunca para gerar culpa ou urgência.

## 7. Perguntas antes de construir

1. Isso ajuda a pessoa a dizer quem ela é agora, ou só a aparecer mais?
2. Pode ser ignorado sem que a pessoa se sinta mal?
3. Cria alguma comparação, ranking ou pressão social?
4. Qual a visibilidade padrão, e ela protege a pessoa?
5. Funciona em um celular de 4 GB de memória e em rede ruim?
6. A pessoa consegue ver, exportar e apagar o que fez?

Se alguma resposta for ruim, repense a funcionalidade antes de implementá-la.

## 8. Decisões atuais da beta

- Beta fechada, por convite, somente para adultos (18 anos ou mais).
- Visibilidade por troca (Só eu, Amigos, Público), com bloqueio prevalecendo.
- A pessoa pode exportar e excluir seus dados pelo próprio aplicativo.
- Os textos legais (aviso de privacidade e termos) são rascunhos para revisão jurídica.
- O padrão de "Aparecer na busca" na beta é ligado para contas novas, e a pessoa pode desligar a qualquer momento.

Este registro muda conforme o produto evolui; quando uma decisão mudar, atualize aqui e anote o motivo.
