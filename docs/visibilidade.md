# Visibilidade na busca por @

Na versão 0.1.2-dev.3, o cadastro por convite grava a preferência ligada para novas contas. O padrão do banco continua desligado para outras origens. Nenhuma conta existente é atualizada. O campo Usuário sem @ em Relações continua aceitando um nome completo conhecido, mesmo com a busca desligada. Bloqueios e permissões continuam valendo. Em Ajustes → Seus dados e privacidade, a pessoa pode escolher aparecer na busca. O app consulta o servidor e só confirma mudanças após a resposta. Se uma gravação ficar sem confirmação, toque para consultar novamente.

## Regras

- A migração 009 acrescenta searchable com padrão falso e is_active com padrão verdadeiro. A segunda coluna é um filtro de elegibilidade na busca. A moderação pode desativar contas. A exclusão da etapa 2.5 remove a linha do usuário.
- O índice parcial ordena por handle com collation C apenas entre contas ativas e visíveis. A consulta por prefixo mantém o sublinhado literal. Ignora o próprio usuário e bloqueios em ambas as direções antes do limite e do cursor. Nem amigos encontram pelo @ uma conta oculta. O termo exato usa a mesma regra. A cota permanece em 30 consultas por minuto por origem e conta.
- O perfil continua acessível pelos caminhos já permitidos, como uma amizade aceita ou uma publicação pública no Feed. Permanecem as regras de visibilidade por troca. Ocultar o nome na busca não impede que alguém conheça o @ por outros meios.
- GET /account/privacy retorna apenas a preferência da sessão. PATCH /account/privacy aceita exclusivamente o objeto JSON com searchable booleano, sem ID ou nome de usuário. Ambos devolvem a preferência persistida com Cache-Control private, no-store. A exportação inclui searchable em account.json.
- O aviso jurídico atualizado tem uma nova versão calculada pelo servidor. Os aceites anteriores permanecem intactos.
- A migração fecha o cadastro na primeira aplicação. Não emite convites. O modo de cadastro continua administrável posteriormente pelo responsável.

## Verificação no laboratório

1. Preserve uma conta com a preferência desligada e outra com ela ligada. Após reiniciar com o novo binário, confira ambas sem gravar alterações.
2. Cadastre uma conta fictícia por convite. Com outra conta, procure pelo prefixo e pelo nome completo. Desative a opção e repita. Nenhuma das duas buscas deve listar a conta.
3. Informe o nome completo sem @ em Relações e solicite amizade. Mesmo depois de aceitar, o perfil oculto permanece fora da busca. Ative novamente e confira a busca e o bloqueio nos dois sentidos.
4. Verifique que o cadastro do laboratório terminou fechado. Nenhuma migração é necessária. O servidor deriva a versão do aviso dos bytes incorporados no binário. Aceites anteriores permanecem vinculados ao texto original.
