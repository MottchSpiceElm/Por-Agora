# Backup de versões anteriores ao registro de exclusões

Para a RC1 use [recuperação](recuperacao.md). Este guia cobre exclusivamente o formato legado, sem registro externo de exclusões.

O script histórico backup.sh cria cópias sem cifragem em disco. Use apenas área protegida e confira a versão da origem. Suspenda os escritores, preserve o volume original e confira os hashes do dump, das definições globais e das fotos. Restaure em banco vazio e isolado, compare tabelas e sequências e confira os arquivos associados aos ativos. Não faça rotação antes de validar a restauração. Consulte [preservação](backup-antigo.md).
