# Como publicar uma versão

O workflow `.github/workflows/release.yml` roda ao receber uma tag `vX.Y.Z`: testa, monta o app
universal com hardened runtime, gera o `.dmg` e cria a release no GitHub **como rascunho**, com
três arquivos: o `.dmg`, o SHA-256 dele e o cask do Homebrew (`simple-window-arrange.rb`).

Ele tem dois modos, escolhidos sozinho pela presença dos segredos da Apple:

| | Sem assinatura (hoje) | Assinado (com o Apple Developer Program) |
| --- | --- | --- |
| Assinatura | ad hoc | Developer ID, com carimbo de tempo |
| Notarização | não | app e `.dmg`, com o ticket grampeado |
| Primeira abertura | o macOS bloqueia; o usuário libera em Privacidade e Segurança | abre direto |
| Permissão de Acessibilidade | pode ser pedida de novo a cada atualização | continua valendo entre versões |
| Notas da release | começam com as instruções de instalação | só as notas geradas |
| Homebrew | só pelo tap próprio | tap próprio, e depois o Homebrew oficial |

Se só parte dos segredos existir, o workflow falha em vez de escolher um modo.

## A cada versão

```sh
git checkout main && git pull
git tag v1.0.0
git push origin v1.0.0
```

Sem terminal, use o botão: Actions → **Release** → **Run workflow**, na main, com a versão
(por exemplo `1.0.0`). O workflow cria a tag `v1.0.0` no commit atual da main e segue igual.

Se a release for criada pela página do GitHub (Releases → Draft a new release, com uma tag nova),
o workflow só roda quando ela é **publicada**, porque um rascunho não cria a tag. Ele então anexa
o `.dmg`, o SHA-256 e o cask a essa release alguns minutos depois. Prefira o botão ou a tag.

1. Se o environment `release` pedir aprovação, aprove a execução em Actions. Vale configurar o
   environment já agora, mesmo sem segredos (passo 4 da preparação abaixo): assim nenhuma
   release sai sem você aprovar.
2. Quando terminar, abra o rascunho em Releases, revise as notas e publique.
3. Atualize o cask no tap (abaixo).

A versão do app vem da tag e o número de build vem do número da execução do workflow, que
sempre cresce. Não é preciso editar o `Info.plist`.

Antes da primeira versão de verdade, vale testar com uma tag como `v0.9.0`: baixe o `.dmg` do
rascunho num Mac, siga as instruções das notas, e apague o rascunho e a tag depois
(`git push --delete origin v0.9.0`).

## Homebrew

O Homebrew oficial (`homebrew/cask`) não aceita apps sem assinatura e notarização. Até lá a
distribuição é por um tap próprio, que é só um repositório chamado `homebrew-tap`:

1. Uma vez: crie o repositório público `diegofernandes/homebrew-tap` com uma pasta `Casks/`.
2. A cada versão publicada: copie o `simple-window-arrange.rb` da release para
   `Casks/simple-window-arrange.rb` no tap e faça commit.

Quem instala:

```sh
brew install --cask diegofernandes/tap/simple-window-arrange
```

No modo sem assinatura o cask mostra, ao instalar, como liberar o app no Gatekeeper. Ele não
remove a quarentena sozinho: essa decisão fica com quem instala.

## O que o usuário faz no modo sem assinatura

As notas da release trazem estes passos, e o README também:

1. Abrir o `.dmg` e arrastar o app para Aplicativos.
2. Abrir o app; o macOS avisa que não pode verificá-lo.
3. Ajustes do Sistema → Privacidade e Segurança → **Abrir Mesmo Assim** (ou
   `xattr -dr com.apple.quarantine "/Applications/Simple Window Arrange.app"`).

A assinatura ad hoc muda a cada build, e o macOS liga a permissão de Acessibilidade à
assinatura. Por isso, a cada atualização, a pessoa pode precisar remover e adicionar o app de
novo em Privacidade e Segurança → Acessibilidade. O Developer ID resolve isso.

## Ligar a assinatura (quando houver a conta Apple)

Nada no workflow precisa mudar: basta criar os segredos abaixo. A próxima tag sai assinada e
notarizada. Depois disso, crie também a variável `REQUIRE_SIGNING` = `true` no environment
`release`: com ela, se um segredo sumir, a release falha em vez de sair sem assinatura.

> O modo assinado ainda não rodou de verdade. A primeira execução deve ser acompanhada, com uma
> tag de teste, e o rascunho apagado depois.

### Preparação (uma vez)

1. **Conta no Apple Developer Program** (US$ 99 por ano).
2. **Certificado "Developer ID Application"**: crie em developer.apple.com → Certificates, ou
   pelo Xcode → Settings → Accounts → Manage Certificates. Exporte do app Acesso às Chaves
   como `.p12`, com uma senha forte.
3. **Senha específica de app** para a notarização: account.apple.com → Início de sessão e
   segurança → Senhas específicas de app.
4. No GitHub, em **Settings → Environments**, crie o environment `release` com:
   - *Required reviewers*: você mesmo. Assim cada release pede a sua aprovação antes de os
     segredos serem usados.
   - *Deployment branches and tags*: tags `v*` e a branch `main` (para o botão Run workflow).
5. Dentro do environment `release`, crie os segredos:

| Segredo | Valor |
| --- | --- |
| `DEVELOPER_ID_P12_BASE64` | saída de `base64 -i certificado.p12` |
| `DEVELOPER_ID_P12_PASSWORD` | a senha do `.p12` |
| `DEVELOPER_ID_IDENTITY` | `Developer ID Application: Seu Nome (TEAMID)` |
| `APPLE_ID` | o e-mail da conta Apple |
| `APPLE_TEAM_ID` | o Team ID de 10 caracteres |
| `APPLE_APP_PASSWORD` | a senha específica de app |

Depois de criar os segredos, apague o `.p12` do disco ou guarde-o num gerenciador de senhas.
Nunca coloque esses valores no repositório nem em segredos fora do environment `release`.

## Se a notarização falhar

O log mostra um id de submissão. Para ver o motivo:

```sh
xcrun notarytool log <id> --apple-id <e-mail> --team-id <TEAMID> --password <senha de app>
```
