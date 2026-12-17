# 2.9 · Backup cifrado e restauração isolada

Somente para a instalação nova com banco exclusivo, esquema 010, cadastro fechado e arquivos locais. Não usar na instalação antiga, nem em bucket S3/R2. Não aponta a API para a restauração, não troca volumes, não faz rotação de senha e não publica nada. Não executar em dados reais sem confirmação específica. Aplique o código no fim deste guia antes de operar.

## O que foi comprovado

Ensaio operacional em RAM com PostgreSQL 17.12, age 1.2.1 e o binário Rust local. Duas contas sintéticas, uma amizade, duas sessões, um convite fictício pendente, duas trocas e quatro variantes. Foi cifrado um dump anterior à exclusão. Para simular uma exclusão posterior foi acrescentada uma entrada HMAC válida ao registro de laboratório e executada a reconciliação offline. O registro mais novo foi cifrado separadamente. A recuperação conferiu o conteúdo inicial, reaplicou a exclusão, verificou sessões e convites, manteve duas variantes da outra conta e desligou o banco. Não exercitou a interface de exclusão, a instalação pessoal, o HD externo, recuperação em outro aparelho ou promoção do destino.

## Proteções e limites

- scripts/recovery.py usa pg_dump em formato customizado e empacota só caminhos canônicos de imagens. O dump e o tar passam diretamente para age. O manifesto cifrado inclui horário UTC, hashes dos arquivos e impressão do conteúdo das tabelas e sequências. A cópia de ledger é independente e precisa acompanhar cada exclusão.
- A cópia exige API parada, ausência de outros clientes, fila de exclusões vazia e hashes compatíveis com o ledger. Há trava compartilhada com scripts/dev.sh, além de comparação antes e depois. Não rode outros escritores ou administradores durante a operação. Falha ou destino incompleto não vale como backup.
- A restauração exige os hashes do manifesto e do ledger guardados em local independente e confiável. O hash do ledger é o do arquivo cifrado. Nunca aceite o último arquivo apenas pela data ou recalcule o valor esperado a partir da mídia sob conferência. Quem tem a chave pública consegue criar um arquivo age. Não restaure material sem procedência comprovada.
- O processo cria um cluster novo sem TCP, em pasta exclusiva. Confere todas as tabelas, sequências, variantes e hashes antes da supressão. Em seguida executa o binário com --restore-ledger, invalida sessões e convites pendentes, exige cadastro fechado e confere a remoção de contas suprimidas e imagens. Não extrai links ou caminhos arbitrários. O cluster fica parado. Use apenas o usuário local dedicado. A autenticação local do cluster de conferência confia no acesso ao socket dentro da pasta privada.
- Chaves de assinatura do app, JWT, senha do PostgreSQL, identidade age e chave de supressão não vão no pacote. Preserve a chave de supressão separadamente. Registros antigos podem conter imagens anteriores, bloqueios desatualizados e permissões já modificadas. Reaplicar exclusões de contas não corrige essas outras mudanças. Antes de qualquer promoção real, reconciliar mudanças de privacidade e publicações, revisar acessos e usar credenciais novas. O destino deste guia é de conferência.
- Uma cópia do ledger anterior à última exclusão não comprova atualidade, mesmo autenticada. Sem registro atual confiável, não reabrir. Não há replicação externa automática. Mantenha a API privada até garantir esse processo e ensaiar a recuperação com a mídia reconectada.

## Procedimento

1. Prepare PostgreSQL compatível com o servidor, utilitários de dump e restauração, Python e age. Confira espaço para banco, imagens e temporários em armazenamento protegido. Valide o ponto de montagem externo e guarde a identidade cifrada separadamente.
2. Feche o cadastro, suspenda a entrada pública e pare a API. Confirme banco exclusivo, nenhum outro cliente, fila de exclusões vazia e integridade do registro.
3. Consulte `python3 scripts/recovery.py backup --help`. Informe porta privada do banco, destinatário público age e diretório de saída novo. O lote contém banco, imagens, registro e manifesto cifrados. Preserve separadamente os hashes do manifesto e do registro. Confira a cópia externa por comparação de bytes.
4. Após novas exclusões, gere o registro atualizado com o subcomando `ledger`. Preserve sua soma de referência em local independente. Se a versão mais recente não puder ser confirmada, interrompa a recuperação.
5. Consulte `python3 scripts/recovery.py restore --help`. Use o lote, a identidade temporária protegida, a chave original de exclusões, o registro atualizado, o binário compatível, os dois hashes e uma pasta de saída nova em área privada cifrada ou em memória. Nunca inicialize um registro vazio para substituir o anterior.
6. Exija conclusão sem erros. Confira banco, imagens, exclusões reaplicadas, sessões invalidadas, cadastro fechado e banco de ensaio parado. Remova a identidade temporária. Uma restauração de ensaio não promove o destino à produção.
