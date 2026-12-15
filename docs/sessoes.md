# Sessão persistente · teste local

A migração 002_sessions.sql acrescenta uma tabela ao banco. A migração 001 permanece intacta. O SQLx aplica as migrações ao iniciar. Nesta etapa use só a pasta de ensaio e um projeto Compose novo. Tokens antigos não têm identificador de sessão e exigem um novo login. Não é necessário recriar contas.

## Como funciona

- O login e o cadastro devolvem um JWT de 15 minutos e uma credencial de renovação aleatória. Cada login cria uma sessão independente com limite absoluto de 30 dias. Após esse prazo, entre novamente.
- O app guarda apenas a credencial de renovação no armazenamento seguro da plataforma, com chave separada por endereço de API. Android usa Keystore e armazenamento cifrado, com backup do app desabilitado. No iOS, Keychain limitado a este aparelho desbloqueado. No navegador, os tokens ficam na memória da aba.
- Ao abrir o app, o cliente tenta renovar. Falhas de conexão permitem tentar novamente. O app também renova perto do vencimento ou após um 401 nas chamadas da API. Requisições concorrentes compartilham uma renovação. O servidor mantém somente SHA-256 da credencial de renovação e a substitui atomicamente. Repetir a credencial já consumida retorna 401. Se a resposta da rotação se perder, poderá ser necessário entrar novamente.
- Sair com conexão apaga a credencial local e revoga a sessão correspondente. O backend verifica a sessão em cada requisição autenticada, incluindo imagens. JWTs anteriores dessa sessão deixam de valer para novos acessos. Sem conexão a saída é local, com aviso. Não há fila de revogação offline. Credenciais copiadas anteriormente podem continuar válidas até expirar. Sessões vencidas são recusadas, mas ainda não há limpeza periódica de registros.
- Não registre credenciais, corpos de autenticação ou cabeçalhos. HTTP somente em loopback para teste. Este pacote não autoriza a implantação pública.

## Ensaio em um G53 sem substituir o app instalado

Use uma pasta nova, banco de ensaio novo e dados fictícios. Confira que as portas estão livres e que não existe aplicativo com o identificador de ensaio em uso. Mantenha o primeiro terminal aberto, na raiz.

```bash
COMPOSE_PROJECT_NAME=paensaio011 DB_PORT=55481 API_PORT=35481 bash scripts/dev.sh
```

No segundo terminal, na mesma raiz, com JDK 17 ou 21, Flutter compatível e adb disponível, execute os passos separadamente. Confirme que a API responde antes de instalar.

```bash
curl -f http://127.0.0.1:35481/healthz
TEST_API=http://127.0.0.1:35481 python3 tests/sessions.py
(cd backend && cargo test --locked)
cd mobile
flutter pub get
dart analyze lib test
flutter test
adb reverse tcp:35481 tcp:35481
ORG_GRADLE_PROJECT_paIsolated=true flutter build apk --debug --dart-define=API=http://127.0.0.1:35481
```

O APK precisa ter sufixo .ensaio. Confira com apkanalyzer, do Android SDK Command-line Tools. Se não estiver disponível, instale a ferramenta antes de prosseguir. O bloco só instala se o identificador estiver correto. Não desinstale a versão anterior.

```bash
APK=build/app/outputs/flutter-apk/app-debug.apk
if [ "$(apkanalyzer manifest application-id "$APK")" = br.com.por_agora.ensaio ]; then
  adb install -r "$APK" && adb shell am start -n br.com.por_agora.ensaio/br.com.por_agora.MainActivity
else
  echo "Instalação cancelada. Confira o identificador."
fi
```

1. Crie uma conta fictícia e confirme que o feed abre. Não publique dados reais.
2. Force a parada e abra o app de teste pelos comandos abaixo. O feed deve abrir sem pedir senha.
3. Espere pelo menos 16 minutos e atualize o feed. A autenticação deve ser renovada automaticamente.
4. Com a API ligada, toque em Ajustes → Sair. Repita os dois comandos. Deve aparecer a tela de entrada.
5. Opcionalmente, entre de novo, pare o app e interrompa a API. Abra o app, espere a opção de repetir, reinicie a mesma API com as mesmas portas e escolha Tentar novamente.

```bash
adb shell am force-stop br.com.por_agora.ensaio
adb shell am start -n br.com.por_agora.ensaio/br.com.por_agora.MainActivity
```

Para encerrar, use Ctrl+C no primeiro terminal. A partir da raiz execute:

```bash
adb reverse --remove tcp:35481
COMPOSE_PROJECT_NAME=paensaio011 DB_PORT=55481 docker compose stop db
```
