# Como publicar uma versão

O workflow `.github/workflows/release.yml` faz tudo ao receber uma tag `vX.Y.Z`: testa, assina
com Developer ID e hardened runtime, notariza o app e o `.dmg`, confere com o Gatekeeper e cria
a release no GitHub **como rascunho**, com o `.dmg` e o SHA-256 dele.

> Este workflow ainda não rodou de verdade: ele depende dos segredos abaixo. A primeira
> execução deve ser acompanhada, com uma tag de teste (por exemplo `v0.9.0`), e o rascunho
> apagado depois.

## Preparação (uma vez)

1. **Conta no Apple Developer Program** (US$ 99 por ano).
2. **Certificado "Developer ID Application"**: crie em developer.apple.com → Certificates, ou
   pelo Xcode → Settings → Accounts → Manage Certificates. Exporte do app Acesso às Chaves
   como `.p12`, com uma senha forte.
3. **Senha específica de app** para a notarização: account.apple.com → Início de sessão e
   segurança → Senhas específicas de app.
4. No GitHub, em **Settings → Environments**, crie o environment `release` com:
   - *Required reviewers*: você mesmo. Assim cada release pede a sua aprovação antes de os
     segredos serem usados.
   - *Deployment branches and tags*: só tags `v*`.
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

## A cada versão

```sh
git checkout main && git pull
git tag v1.0.0
git push origin v1.0.0
```

1. Aprove a execução em Actions (o environment pede).
2. Quando terminar, abra o rascunho em Releases, revise as notas e publique.

A versão do app vem da tag e o número de build vem do número da execução do workflow, que
sempre cresce. Não é preciso editar o `Info.plist`.

## Se a notarização falhar

O log mostra um id de submissão. Para ver o motivo:

```sh
xcrun notarytool log <id> --apple-id <e-mail> --team-id <TEAMID> --password <senha de app>
```
