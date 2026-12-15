# Plano antes da beta externa

Cada entrega depende da validação anterior. A etapa 1.4 foi validada no aparelho. Os itens abaixo são planejamento. A numeração corresponde à checklist original.

## Ordem de execução proposta

**11 → 5 → 6 → 7 → 8 → 9 → 10 → 12.** Antecipar o backup protege a base atual. Repetir a verificação do backup no item 12 com o esquema final. Nenhum convite real, túnel ou exposição da API antes da restauração comprovada. Nos testes automatizados, usar exclusivamente contas, tokens e convites fictícios.

### 11. Backup, restauração e destino dos dados

- Preparar scripts e validar primeiro em dados fictícios. Para dados reais, apresentar comandos ao operador e aguardar autorização separada.
- Pausar escritas para obter banco e imagens consistentes. Gerar dump PostgreSQL e cópia das variantes, manifesto SHA-256 e cópia cifrada fora da máquina. Guardar chaves separadamente. Documentar periodicidade, retenção, rotação e alerta de falha.
- Restaurar em banco, volume e diretório de imagens isolados, sem sobrescrever a origem. Conferir hashes, contagens, vínculos, arquivos ausentes, acessos de amigos e bloqueios. Registrar data, duração e resultado sem dados pessoais.
- Decisão confirmada. Começar do zero, sem importar contas, sessões ou fotos. Preservar a instalação antiga e comprovar a restauração de sua cópia externa cifrada. O [guia 2.1-B](backup-antigo.md) exige autorização específica para execução. A etapa 2.1-A foi validada com dados fictícios.
- Antes do primeiro convite, validar também o backup do ambiente novo. A afirmação de cópias em outro local depende de evidência dessa proteção para a própria beta.

### 5. Reutilização de refresh token

Guardar apenas resumos criptográficos dos tokens consumidos, vinculados à sessão até expirar. Rotação atômica sob bloqueio. Ao detectar reutilização, confirmar a revogação no banco antes de devolver 401. Invalidar também o acesso já emitido daquela sessão. Testar concorrência, perda de resposta, logout e independência de outros aparelhos. Não repetir automaticamente uma renovação ambígua.

### 6. Cadastro fechado e convites

Fechado por padrão, com modo exclusivo por convite. Gerar códigos aleatórios com validade e revogação, armazenar só o resumo e consumir na mesma transação da criação. Duas tentativas simultâneas permitem uma conta. Falha na criação não consome o convite. Testar fechamento imediato. Manter fechado até a aprovação final.

### 7. Maioridade, privacidade e exclusão de conta

- Exigir autodeclaração de 18+ no servidor antes da criação. Não coletar documento ou data de nascimento para essa declaração. Apresentar antes do cadastro os dados, finalidade, armazenamento, trânsito pela Cloudflare, retenção, contato e exclusão. Registrar versão e data do aceite.
- Antecipar a exclusão para a Fase A. Preferir fluxo no app com reautenticação. Mínimo aceitável antes do primeiro acesso externo: procedimento manual testado com conta fictícia, verificação de titularidade sem solicitar senha, canal e prazo informados ao convidado.
- Revogar sessões, remover vínculos, publicações e arquivos sem referências. Verificar a indisponibilidade da mídia anterior e o tratamento de cópias antigas após restauração. Testar falhas parciais e repetição segura.

### 8. Limites de requisições

Limitar login, cadastro, refresh, busca, pedidos e upload antes de operações caras. Usar conta quando disponível e IP, com armazenamento limitado, expiração, HTTP 429 e Retry-After. Testar rajadas, desbloqueio automático e cabeçalhos falsos. Só confiar no IP da Cloudflare em canal local exclusivo e autenticado do túnel. Loopback sozinho não comprova a origem.

### 9. Aparecer na busca

Ligado por padrão na beta por convite. Opção disponível em Ajustes desde o primeiro teste externo, persistida no servidor. Aplicar antes da paginação, inclusive na busca exata. Bloqueio prevalece. Explicar que ocultar a conta da busca não oculta publicações públicas. Testar desligar, reabrir, religar e conferir com outra conta. Revisitar o padrão antes de ampliar o público.

### 10. Revisão de acesso

Validar bloqueio nos dois sentidos, inclusive por URL de mídia antiga, miniatura, PFP anterior, perfil, busca e listas. Repetir para mudanças de amizade, exclusão e reutilização de fotos. Verificar limpeza de cache após troca de conta. Testar remoção de publicação e disponibilizar canal de denúncia antes do primeiro convite.

### 12. Revisão final

Conferir PostgreSQL e backend em loopback, armazenamento privado, segredos fora do código, logs sem tokens, dependências, Gitleaks e testes no aparelho. Revalidar restauração do esquema definitivo e exclusão de conta. Documentar como suspender cadastros e interromper acesso. Preparar somente o backend para exposição. Nenhum serviço será ligado automaticamente. Exigir autorização explícita “pode ligar” e confirmação de cada etapa de infraestrutura.

## Distribuição decidida, execução pendente

O responsável cria manualmente um repositório público separado e publica os anexos no GitHub Releases. O projeto principal fica privado. APK assinado localmente, SHA-256 de cada arquivo e impressão digital SHA-256 do certificado de assinatura. Verificar assinatura e comparar a impressão por canal independente. Guardar o keystore em duas cópias cifradas separadas. Testar download sem conta e atualização com a mesma assinatura. Não versionar APK, keystore, senha ou convite. O download é público e o cadastro exige convite.

## Após o primeiro teste restrito

Facilitar bloqueio pelo perfil, criar denúncia de publicação e tratamento administrativo. Se o procedimento de exclusão inicial for manual, priorizar sua automação no app. Rever a configuração de busca antes de convidar mais pessoas.

## Ajustes aprovados para as próximas entregas

- **2.2 — Concorrência e conexão.** Proposta para revisão antes de implementar: o app compartilha uma única renovação em andamento. Cada tentativa lógica recebe um identificador aleatório persistido antes do envio. Se a resposta se perder, permitir uma repetição em até 10 segundos com o mesmo token e identificador, retornando o mesmo resultado protegido por criptografia e com expiração curta, sem nova rotação. Não conceder tolerância geral ao token antigo. Token consumido com outro identificador ou fora da janela indica reutilização e revoga apenas a sessão afetada. Timeout isolado não é prova de reutilização. Depois da janela, o app pede novo login em vez de reenviar a credencial antiga. Testar concorrência, queda antes e depois da confirmação e roubo do token. O identificador não protege contra cópia integral da requisição.
- **2.4 — Privacidade.** Revisar o [rascunho jurídico](privacidade-rascunho.md). Criar e testar o canal de contato antes de exibi-lo no cadastro.
- **2.5 — Exclusão durável.** Manter registro mínimo de exclusões separado do banco restaurável, com acesso restrito, cópia independente e identificadores estáveis, sem nomes ou fotos. Registrar a solicitação durável antes de confirmar a exclusão, tratar falhas com repetição idempotente e só concluir após remover vínculos, sessões e mídia sem referências. Restaurar offline, conferir integridade e atualização do registro externo, reaplicar exclusões e invalidar sessões restauradas antes de liberar qualquer acesso. Se o registro não estiver disponível ou houver dúvida de completude, manter o serviço fechado. Testar backup anterior à exclusão seguido de restauração e de nova execução. Reter o registro pelo período em que existirem cópias capazes de reintroduzir a conta, sujeito à revisão jurídica.
- **Ideia futura.** Aba Seguindo no Feed, em ordem cronológica e respeitando visibilidade e bloqueios. Fora do escopo atual.
