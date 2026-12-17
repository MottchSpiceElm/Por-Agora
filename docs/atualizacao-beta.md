# Atualização da beta

1. Confira a versão de origem, o commit de destino e as migrações pendentes. Teste o binário com uma restauração isolada. A dev.4 conserva o esquema 010 da RC1 e aceita o envio legado sem chave de idempotência.
2. Feche o cadastro, suspenda a entrada pública e interrompa os escritores. Preserve o binário anterior. Faça o [backup cifrado](recuperacao.md) e comprove a restauração antes de migrar.
3. Atualize o binário preservando os segredos, o registro de exclusões e as imagens. O SQLx aplica migrações pendentes na inicialização. Confirme a saúde local, o estado fechado, o login, as permissões e a nova versão do aviso. Reabra somente após autorização.
4. Em falha, mantenha a entrada suspensa. Se o esquema continuar compatível, restaure o binário anterior. Caso contrário, recupere o conjunto compatível em ambiente separado, reconcilie alterações posteriores, reaplique exclusões e invalide sessões antes de promover o destino.
5. Para Android, preserve identificador e certificado, aumente o código da versão e valide a atualização no aparelho. Confira a assinatura e o SHA-256 antes de distribuir. O app RC1 mantém o texto anterior de visibilidade nos Ajustes. Atualize o aplicativo junto com o servidor para manter as instruções coerentes.
