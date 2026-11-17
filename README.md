# Simple Window Arrange

App nativo para macOS que organiza janelas em **zonas** que você define, pensado para monitores
grandes (ultrawide, 4K, 5K). Fica na barra de menus.

## Instalar

Baixe o `.dmg` da [última versão](https://github.com/diegofernandes/simple-window-arrange/releases/latest),
abra e arraste o app para **Aplicativos**. Ou, pelo Homebrew:

```sh
brew install --cask diegofernandes/tap/simple-window-arrange
```

Por enquanto o app não é assinado pela Apple, então o macOS bloqueia a primeira abertura:

1. Abra o app. O macOS avisa que não pode verificá-lo: clique em **Concluído** (ou **OK**).
2. Vá em **Ajustes do Sistema → Privacidade e Segurança**, role até o aviso sobre o
   Simple Window Arrange e clique em **Abrir Mesmo Assim**.

Pelo Terminal, o passo 2 equivale a
`xattr -dr com.apple.quarantine "/Applications/Simple Window Arrange.app"`.

Ao atualizar, o macOS pode pedir de novo a permissão de Acessibilidade. Se o encaixe parar de
funcionar, remova o app da lista em **Privacidade e Segurança → Acessibilidade** e adicione de novo.

## Como usar

1. Abra o app. Ele pede permissão de **Acessibilidade** (Ajustes do Sistema → Privacidade e
   Segurança → Acessibilidade). Sem ela não é possível mover janelas de outros apps.
2. Clique no ícone na barra de menus → **Editar layouts…** para escolher um layout pronto ou
   desenhar o seu, e para definir qual layout cada monitor usa.
3. Encaixe janelas:
   - **Arrastando:** comece a arrastar uma janela pela barra de título e segure **⌥ Option**.
     As zonas aparecem; solte o mouse sobre a zona desejada. Segure **⇧ Shift** também para
     ocupar várias zonas de uma vez (da primeira zona em que passou até a atual).
   - **Teclado:**

| Atalho | Ação |
|---|---|
| ⌃⌥1 … ⌃⌥9 | Janela em foco vai para a zona N (números mostrados no editor) |
| ⌃⌥← / ⌃⌥→ | Zona anterior / seguinte (passa para o próximo monitor no fim) |
| ⌃⌥⇧← / ⌃⌥⇧→ | Mover para o monitor vizinho, na zona equivalente |
| ⌃⌥↩ | Ocupar a tela inteira |

### Editor de layouts

- Arraste sobre a área de desenho para criar uma zona alinhada à grade (colunas e linhas ajustáveis).
- Clique numa zona para selecioná-la; use **Dividir ⇆ / ⇅** ou **Remover zona**.
- Zonas podem se sobrepor: no arraste, vale a menor zona sob o cursor.
- Alguns apps têm largura ou altura mínima maior que a zona. Nesse caso a janela fica maior que a
  zona, alinhada à borda externa dela, e nunca sai do monitor. Apps de tamanho fixo menores que a
  zona (como os Ajustes do Sistema) ficam centralizados nela.
- Ajuste o **espaçamento** entre janelas e a **tecla** usada no arraste.
- Marque **Abrir ao iniciar sessão** para o app abrir sozinho quando você entra no Mac (também no
  menu da barra e no último passo das boas-vindas). O estado é o mesmo de Ajustes do Sistema →
  Geral → Itens de Início.

A configuração fica em `~/Library/Application Support/SimpleWindowArrange/config.json`.

## Privacidade e segurança

- O app não usa a rede e não coleta nem envia nenhum dado.
- A permissão de Acessibilidade é usada só para ler a posição e o tamanho das janelas e para
  movê-las. O app não lê o conteúdo nem o título das janelas e não registra o que você digita:
  os atalhos são registrados no sistema um a um, sem monitorar o teclado.
- A única coisa gravada em disco é o `config.json` acima (layouts, espaçamento e o layout de
  cada monitor). Se esse arquivo ficar ilegível, o app o guarda como `config.invalido-<data>.json`
  na mesma pasta e volta aos layouts padrão.
- Para relatar uma falha de segurança, veja [SECURITY.md](SECURITY.md).

## Compilar

Requer macOS 13+ e Xcode 15+ (ou as Command Line Tools com Swift 5.9+).

```sh
swift test                 # testes da lógica de zonas
scripts/build-app.sh       # gera "build/Simple Window Arrange.app"
scripts/smoke-test.sh      # confere assinatura e proteção contra injeção de código no app gerado
open "build/Simple Window Arrange.app"
```

> Num Xcode recém-instalado, `swift test` pode falhar com `SIGSEGV` dentro do XCTest. Rode
> `sudo xcodebuild -runFirstLaunch` uma vez e tente de novo.

Cada build do GitHub Actions também publica o `.app` compactado e o `.dmg` como artefatos.
Para publicar uma versão, veja [docs/RELEASE.md](docs/RELEASE.md).

> Como o app é assinado ad hoc, o macOS pode pedir a permissão de Acessibilidade novamente
> depois de recompilar. Se o encaixe parar de funcionar, remova e adicione o app de novo na lista
> de Acessibilidade.

## Estrutura

- `Sources/ZoneKit` — modelo, geometria, presets e persistência (sem AppKit, com testes).
- `Sources/SimpleWindowArrange` — app: barra de menus, Accessibility API, atalhos, overlay e editor.
- `docs/PLANO.md` — plano, decisões de arquitetura e próximos passos.

## Licença

[MIT](LICENSE).
