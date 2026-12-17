# Operação da beta Android RC1

## Preparação

Confirme o projeto Compose privado, a instalação, o volume, os canais de contato e a recuperação validada. Configure COMPOSE_PROJECT_NAME e DB_PORT no ambiente autorizado. Confira o estado com `python3 scripts/convites.py status`. Mantenha o cadastro fechado fora das janelas de convite.

## Emergência

Suspenda a entrada pública no serviço dedicado. Feche o cadastro pelo administrador local e confirme o estado fechado. Verifique a indisponibilidade externa e preserve evidências sem dados pessoais. Reabra somente após validar a causa e a recuperação. Os identificadores e comandos específicos pertencem ao manual privado.

## Origem, TLS e IP

Por padrão TRUST_CLOUDFLARE_TUNNEL é false. A API usa apenas o IP da conexão. Para um ensaio estritamente local mantenha a variável ausente ou false. O modo de túnel só aceita o literal true, exige escuta em IP de loopback e verifica o par local. BIND deve ser um endereço IP com porta. Configuração de confiança com escuta pública impede a inicialização. A opção de regressão com cotas ampliadas fica inativa nesse modo.

A entrada pública da beta é https://api.poragora.com.br. Exigir HTTPS e redirecionar HTTP na borda. Encaminhar exclusivamente à porta da API em 127.0.0.1 no mesmo computador. Não publicar o PostgreSQL, storage ou diretórios locais. Não armazenar respostas em cache no proxy. A borda deve substituir CF-Connecting-IP. A API só usa um valor IPv4 ou IPv6 único e válido. Ausência, duplicidade, lista ou valor inválido usam o IP TCP. X-Forwarded-For nunca é usado. Não confiar em cabeçalho de protocolo para liberar HTTP.

Loopback não autentica o processo local. Isole o acesso à porta para o conector dedicado, por exemplo em namespace de rede exclusivo, antes de habilitar a confiança. Sem isolamento, outro cliente local pode forjar o cabeçalho. O modo local não aceita Origin. No modo confiável são aceitos clientes nativos sem Origin e a origem exata https://api.poragora.com.br. Não há CORS para outros sites. HSTS por um ano é enviado no modo de túnel e só tem efeito em HTTPS. Permanecem no-store, nosniff e política restritiva de conteúdo. O TLS público termina na borda. A página de apresentação não precisa chamar a API.

## Documentos e aceite

GET /legal/notice retorna os textos e hashes independentes dos bytes UTF-8, incluindo a quebra de linha final. Recompilar o backend após qualquer alteração. Novos cadastros precisam enviar as duas versões vigentes, os dois aceites e a declaração 18+. Versão antiga recebe 422 antes de consumir o convite. Aceites anteriores permanecem como foram registrados.

```fish
sha256sum backend/src/legal/privacy.txt backend/src/legal/terms.txt
```

## Janela de convite

Só executar após aprovação. Gere com cadastro fechado, uma vez por pessoa, em terminal privado. Envie o código por canal privado. Guarde só o ID administrativo para revogação. O botão de emergência e a expiração do código não dispensam confirmar closed.

```fish
python3 scripts/convites.py modo closed
and python3 scripts/convites.py criar --minutos 15
```

Quando o convidado estiver pronto, abra uma janela curta. Outros códigos válidos também funcionarão enquanto a janela estiver aberta.

```fish
python3 scripts/convites.py modo invite
and python3 scripts/convites.py status
```

Feche imediatamente após o uso ou interrupção. O prazo do convite não fecha o modo automaticamente.

```fish
python3 scripts/convites.py modo closed
and python3 scripts/convites.py status
and python3 scripts/convites.py listar
```

Para cancelar um código ainda válido, use o ID e nunca o código.

```fish
read -P 'ID administrativo do convite > ' invite_id
and python3 scripts/convites.py revogar "$invite_id"
set -e invite_id
```

## Moderação offline

Receba o relato em denuncia@poragora.com.br, registre apenas o necessário em área restrita e confira contexto, @, data e fuso. Não peça material ilegal ou íntimo. Responda com a decisão e ofereça revisão. Interrompa o acesso externo, feche o cadastro, pare a API e outros clientes e mantenha somente o banco local. Exige esquema 010, fila de exclusões vazia e storage local. Não use com S3 ou R2.

O script solicita o @ duas vezes sem eco. Desativar exige a confirmação exibida, oculta da busca e derruba as sessões e seus refresh tokens. Não apaga a conta.

```fish
python3 scripts/moderacao.py desativar --port "$DB_PORT"
```

Para remover uma troca, compare a hora UTC e a visibilidade, informe a sequência da publicação e confirme a frase exibida. Cancelar antes da confirmação não altera dados. A remoção é definitiva. Se for a atual, a troca anterior pode voltar a ser a atual. A ferramenta preserva reutilizações e só remove os dois arquivos ao desaparecer a última referência.

```fish
python3 scripts/moderacao.py remover-pfp --port "$DB_PORT"
```

Se a limpeza física falhar, mantenha a API parada e reconcilie o storage antes de copiar ou reabrir. Mantenha registro restrito das medidas para reaplicá-las após recuperação. O ledger de contas excluídas não registra sanções nem remoções individuais.


## Recuperação

Siga o [procedimento de backup cifrado e restauração](recuperacao.md). Mantenha a cópia externa e o registro de exclusões atualizados.

## Distribuição Android

Mantenha a chave de assinatura fora da árvore, com duas cópias protegidas em mídias diferentes. Conserve o identificador do app, aumente o código da versão e use o mesmo certificado. Compile para a API HTTPS oficial. Confira cada arquivo com apksigner verify --print-certs e sha256sum. Compare a impressão digital com a versão anterior antes de publicar. Atualize os links e hashes do site em conjunto.

## Texto para o convidado

> O Por Agora está em beta fechada para adultos convidados. Baixe o APK compatível pelo link oficial recebido. Antes de instalar, calcule o SHA-256 do arquivo com um verificador confiável e compare os 64 caracteres com o valor confirmado por outro canal. Se tiver acesso a um computador, use `sha256sum nome-do-arquivo.apk`. Se houver divergência, pare e avise a equipe.
>
> Abra o arquivo. Se o Android solicitar, permita temporariamente “Instalar apps desconhecidos” apenas para o aplicativo que abriu o APK. Mantenha o Play Protect ligado e permita a verificação. Se ele bloquear a instalação ou sinalizar risco, não contorne o aviso. Interrompa e entre em contato. Depois de instalar, retire a permissão em Configurações → Apps → Acesso especial → Instalar apps desconhecidos.
>
> Leia os documentos antes de criar sua conta. Seu convite é pessoal e de uso único. Nunca envie senha ou código por e-mail. Para direitos de privacidade, escreva para privacidade@poragora.com.br. Para denúncias, use denuncia@poragora.com.br.
