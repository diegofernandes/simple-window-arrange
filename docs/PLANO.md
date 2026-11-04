# Plano: Simple Window Arrange

App nativo para macOS que permite definir **zonas** em monitores grandes e encaixar janelas nelas.

## Objetivo

Em monitores ultrawide/4K, maximizar janelas desperdiça espaço e posicioná-las à mão é lento.
O app deixa o usuário desenhar o próprio layout de zonas por monitor e encaixar janelas nele
com o mouse ou com o teclado.

## Arquitetura

| Parte | Tecnologia | Responsabilidade |
|---|---|---|
| `ZoneKit` (biblioteca) | Swift puro (Foundation/CoreGraphics) | Modelo (`Zone`, `Layout`, `AppConfig`), geometria (espaçamento, acerto de zona, união, conversão de coordenadas), grade do editor, presets, persistência em JSON. Coberto por testes. |
| `SimpleWindowArrange` (app) | AppKit + SwiftUI | Ícone na barra de menus, editor de layouts, overlay de zonas, atalhos globais, monitor de arraste. |
| Accessibility API (`AXUIElement`) | ApplicationServices | Ler e alterar posição/tamanho de janelas de outros apps. |
| Carbon `RegisterEventHotKey` | Carbon | Atalhos globais de teclado. |
| `NSEvent` global monitors | AppKit | Detectar o arraste de janelas com a tecla modificadora. |

Decisões principais:

- **Zonas normalizadas (0…1) com origem no topo-esquerdo.** O mesmo layout funciona em telas de
  resoluções diferentes e a matemática bate direto com as coordenadas da Accessibility API.
- **Layout por monitor**, lembrado pelo UUID do display (sobrevive a reconectar o monitor).
- **Espaçamento uniforme**: bordas internas recebem meio gap de cada lado e bordas externas o gap
  inteiro, então o espaço entre janelas e entre janela e borda é sempre igual.
- **Zonas podem se sobrepor**; no arraste, vence a menor zona sob o cursor. Isso permite, por
  exemplo, uma zona "metade" e zonas "quarto" no mesmo layout.
- **Arraste só ativa se a janela realmente se moveu** (posição muda e tamanho não), evitando
  encaixes acidentais ao selecionar texto ou redimensionar com a tecla pressionada.
- **Swift Package sem projeto Xcode**: compila com `swift build`, o script monta o `.app`.
  Fácil de revisar e de rodar em CI.

## MVP (este PR)

- [x] App de barra de menus (sem ícone no Dock), pede permissão de Acessibilidade.
- [x] 7 layouts prontos: metades, terços, foco central 1·2·1, grade 2×2, quatro colunas,
      principal + pilha, ultrawide com laterais divididas.
- [x] Editor: lista de layouts, desenhar zonas arrastando sobre uma grade configurável,
      dividir/remover zonas, pré-visualização na proporção do monitor real.
- [x] Escolher layout por monitor (no editor e no menu).
- [x] Encaixe por arraste: arrastar a janela + ⌥ mostra as zonas; soltar encaixa.
      Com ⇧ junto, a janela ocupa várias zonas.
- [x] Atalhos: ⌃⌥1…9 (zona N), ⌃⌥←/→ (zona anterior/seguinte, atravessando monitores),
      ⌃⌥⇧←/→ (mover para outro monitor na zona equivalente), ⌃⌥↩ (tela inteira).
- [x] Ajustes: espaçamento entre janelas e tecla modificadora do arraste.
- [x] CI no GitHub Actions (macOS): testes + build universal + `.app` como artefato.

## Próximos passos

1. Atalhos configuráveis pelo usuário (gravar combinação de teclas).
2. Editar zonas arrastando bordas e cantos (redimensionar sem apagar e redesenhar).
3. Iniciar com o sistema (`SMAppService`).
4. Ícone do app, assinatura Developer ID e notarização para distribuir sem alertas.
5. "Cenas": salvar e restaurar um conjunto de apps em zonas específicas com um atalho.
6. Layouts diferentes por Space/desktop.
7. Testes de interface do editor e smoke test do encaixe em CI.

## Riscos conhecidos

- Alguns apps impõem tamanho mínimo ou ignoram a Accessibility API; a janela pode não preencher
  a zona exatamente.
- Com assinatura ad hoc, o macOS pode pedir a permissão de Acessibilidade de novo após cada build.
- Segurar ⌥ **antes** de clicar na janela de outro app oculta o app ativo (comportamento do macOS);
  o recomendado é começar a arrastar e então pressionar ⌥.
