# Etapa 2.4 · Maioridade e aceite dos documentos

O cadastro da beta exige convite. Use dados fictícios em ensaios locais.

## Contrato

GET /legal/notice é público e retorna privacy, terms, privacy_version e terms_version com Cache-Control: no-store. Cada versão é o SHA-256 hexadecimal dos bytes UTF-8 do texto entregue, incluindo espaços e quebras de linha. Os arquivos em backend/src/legal são incorporados à compilação. A edição de qualquer texto exige recompilar e reiniciar a API. O app consulta os dois documentos ao selecionar Criar conta e não usa navegador externo. Se houver falha, fica bloqueado até o carregamento. HTTP 422 limpa as caixas e força nova consulta.

POST /auth/register e o caminho legado POST /register usam o mesmo handler. Além de handle, password e invite, envie adult_confirmed, privacy_accepted e terms_accepted como booleanos true e as duas versões exatas recebidas. A segunda caixa representa os dois aceites. Clientes antigos sem essas confirmações não podem cadastrar. Login de contas anteriores continua disponível.

A migração 007 não atribui aceite retroativo. Na transação de cadastro ficam consumo do convite, usuário, textos inéditos em legal_documents, registro único em registration_consents e sessão. O servidor calcula accepted_at por clock_timestamp() em timestamptz. A exibição depende do fuso da consulta. A tabela não armazena IP, horário do aparelho nem dados de identificação adicionais. A versão corresponde ao conteúdo integral preservado mesmo após edições futuras. Alterações de texto devem ser versionadas, sem substituir o arquivo histórico no banco.

A declaração não comprova idade documentalmente e o sistema não mede se a pessoa leu. O aviso e os termos são rascunhos para revisão jurídica. Antes da beta externa, confirmar identificação do controlador, contato ativo, bases legais, fornecedores, retenção, exportação, exclusão, política de cópias e tratamento de contas preexistentes. Não afirmar a existência de cópia externa sem prova. Consulte o [guia de operação](operacao-beta.md) para administrar convites.

[Ambiente de ensaio](desenvolvimento.md) · [Operação da beta](operacao-beta.md)
