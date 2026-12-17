# Cadastro por convite · etapa 2.3

## Regras do servidor

A migração 006 cria registration_policy com uma única linha em modo closed. O modo persiste no PostgreSQL após reinício. O modo invite permite apenas cadastros com código válido. Não há modo aberto ou endpoint HTTP de administração. Fechar não desconecta contas, não invalida códigos pendentes e não interrompe um cadastro que já obteve o bloqueio de leitura da política. Para inutilizar um convite pendente, revogue-o.

O código consiste em 16 bytes aleatórios do sistema, apresentados como 32 caracteres hexadecimais. O app e a API removem espaços externos e normalizam para minúsculas. A ferramenta envia ao banco apenas SHA-256. A tabela contém ID público administrativo, resumo e datas de criação, validade, consumo e revogação. Não vincula o código ao nome do usuário. O código funciona para quem o possuir até o primeiro uso, expiração ou revogação. Se perdido, revogue pelo ID e gere outro. Prazo padrão de 60 minutos, faixa de 1 a 10080 minutos.

O servidor verifica modo e convite antes de calcular Argon2id. Sob transação, bloqueia a política para leitura, faz UPDATE condicional do convite e cria conta e sessão. Falhas anteriores à confirmação desfazem o consumo. Sem resposta após a confirmação, tente login antes de repetir o cadastro. HTTP 403 indica fechamento, 410 unifica convite inválido, vencido, revogado ou usado e 409 indica nome ocupado.

## Segredos e logs

O arquivo local .secrets/jwt alimenta JWT_SECRET. O nome histórico foi mantido para evitar duplicação de segredos. Use um segredo aleatório exclusivo por instalação, gerado com 32 bytes aleatórios pelo script dev.sh. O servidor deriva duas chaves de 32 bytes com HKDF-SHA-256, salt público por-agora/keys/v1 e finalidades access-jwt/hs256 e refresh-successor/hmac-sha256. Somente as derivadas ficam no estado da aplicação. Não envie a raiz ou derivadas para o celular. A senha do banco permanece separada. Comprometimento da raiz compromete ambas as chaves.

JWTs emitidos antes da atualização deixam de validar. O token de renovação atual pode abrir uma nova sessão de acesso com a chave derivada. Evite atualizar durante uma renovação pendente: uma repetição da versão anterior pode exigir novo login. Alterar a raiz, sozinho, não apaga sessões nem invalida todos os refresh tokens ativos no banco. Uma rotação por comprometimento deve também revogar sessões.

API e app não imprimem credenciais ou corpos de autenticação. O teste procura valores sintéticos exatos no log capturado e exige o marcador de inicialização. Não habilite rastreamento de corpos, headers ou parâmetros em depuradores, proxies ou logs de infraestrutura. O comando criar exibe o código uma vez no terminal. Use terminal privado sem gravação ou compartilhamento e limpe o histórico visual. Não passe códigos em argumentos nem os envie para o chat. As saídas de listar e status não revelam códigos.



[Ambiente de ensaio](desenvolvimento.md) · [Operação da beta](operacao-beta.md)
