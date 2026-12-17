# Migração e rotação de credenciais

Comece um ambiente novo com projeto Compose, volume, segredos e armazenamento exclusivos. Nunca aponte a versão antiga para um esquema mais recente.

Para migrar uma instalação compatível, interrompa escritas, faça uma [cópia cifrada](recuperacao.md) e ensaie a recuperação em ambiente separado. Verifique as migrações SQLx e seus checksums antes de aplicar as pendentes. Preserve o registro mais recente de exclusões e valide as supressões, as permissões e os arquivos antes da troca.

Para mudar uma credencial antiga, confirme a restauração primeiro. Com clientes parados, use o prompt interativo de troca de senha do PostgreSQL e atualize a credencial protegida do serviço. Não passe a senha na linha de comando. Verifique a reconexão antes de retomar escritas. Em caso de divergência, mantenha o acesso fechado e preserve a origem.
