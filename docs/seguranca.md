# Segurança

Instale Gitleaks 8.24 ou posterior. Execute bash scripts/check-secrets.sh na extração limpa. Dentro de Git, o script examina o conteúdo do índice após git add e o histórico local disponível. Repita antes de cada commit. Revise manualmente os nomes, o diff e os arquivos binários. O scanner não garante ausência de credenciais.

Nunca envie chaves, arquivos de autenticação, credenciais locais, bancos, fotos, artefatos compilados ou backups. Não reutilize a senha do protótipo. Guarde os arquivos de acesso em local privado e em cópia criptografada separada. Não use shell em modo de rastreamento ao manipular segredos.

A RC1 inclui limites por operação, cadastro por convite, exportação e exclusão de conta. Para relatar uma falha, consulte a [política de segurança](../SECURITY.md). Para denúncias de conteúdo, use denuncia@poragora.com.br.
