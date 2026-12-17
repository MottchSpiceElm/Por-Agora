# Hospedagem

A [página pública](https://poragora.com.br/) e os [APKs assinados](https://github.com/MottchSpiceElm/Por-Agora/releases) são independentes do servidor da API. A pasta site contém uma cópia estática. Compare os links, a versão, o SHA-256 do arquivo e o certificado com a publicação antes de qualquer implantação.

O Dockerfile em deploy usa backend como contexto. Mantenha banco e arquivos locais em rede privada. Publique somente a API sob HTTPS, com origem restrita e acesso local limitado ao conector autorizado. Confira [operação](operacao-beta.md) e [recuperação](recuperacao.md).
