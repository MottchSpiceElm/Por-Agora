# Preservação de uma instalação anterior

Identifique a versão do software e do PostgreSQL, o volume e o armazenamento de imagens. Registre em inventário privado apenas o que for necessário para recuperar a instalação. Reserve espaço para a cópia, o banco restaurado, imagens e temporários. Não conte com compressão para caber no disco.

Suspenda escritas e confira as conexões antes da captura. Mantenha o volume de origem intacto. Para dados reais use a ferramenta de recuperação da versão correspondente, com cifragem em fluxo por age e temporários protegidos. Preserve o banco, imagens, manifesto e registro de exclusões. Guarde a identidade de recuperação protegida e separada das cópias.

Verifique os hashes após copiar para mídia externa e faça uma restauração isolada. Aplique o registro de exclusões mais recente, invalide sessões e mantenha o cadastro fechado. Não reconecte a cópia à rede pública. Só considere o backup válido após conferir dados, imagens e exclusões. Documente a data e o resultado sem dados pessoais.
