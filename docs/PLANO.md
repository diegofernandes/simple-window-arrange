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

## Roadmap

O roadmap principal fica no documento "Roadmap — Simple Window Arrange", mantido no projeto. Esta seção é um resumo dele no repositório.

As fases andam em sequência, e cada uma só começa quando o critério de saída da anterior for cumprido. Todo item de interface segue o mesmo caminho: design, aprovação do Diego, implementação (PR com CI verde) e teste no Mac real.

### Fase 0: validar no Mac real (concluída em 05/11/2026)

A fase passou nos 53 checks do roteiro de teste, no build `b879e0e`. Ela entrou nos PRs #1, #2 e #3.

- [x] MVP: app de barra de menus, 7 layouts prontos, editor com grade, layout por monitor, encaixe por
      arraste com ⌥ (e ⇧ para várias zonas), atalhos ⌃⌥, espaçamento e tecla configuráveis, CI no macOS.
- [x] Roteiro de teste manual executado pelo Diego (1 e 2 monitores).
- [x] Correções encontradas nos testes:
  - janela maior que a zona fica alinhada à borda externa e dentro do monitor;
  - janela de tamanho fixo menor que a zona fica centralizada;
  - o tamanho fica certo ao mover entre monitores;
  - "Limpar" pede confirmação.

**Saiu quando:** o encaixe por arraste e por atalho funcionou em Safari, Finder, VS Code e Terminal, com 1 e com 2 monitores.

### Fase 1: prioridades da revisão de design (em andamento)

Cada item é implementado depois que o design dele é aprovado.

- [ ] **HUD nos atalhos ⌃⌥.** Mostra uma miniatura do layout com a zona de destino. Substitui o som de alerta nos erros e avisa quando a janela não cabe na zona, mas só no encaixe por atalho.
- [ ] **⌘Z / ⇧⌘Z no editor.** A confirmação ao "Limpar" já existe e continua.
- [ ] **Tela de boas-vindas** com o status da permissão ao vivo. Ensina também a ordem certa do arraste: comece a arrastar e só então segure ⌥.
- [x] Base técnica:
  - os atalhos relatam o resultado (`SnapEvent`) a um `SnapFeedback`, e o HUD vai ser uma implementação dele;
  - a configuração é lida de forma tolerante, então campos novos não descartam os layouts do usuário.

**Sai quando:** o HUD, o desfazer e a tela de boas-vindas batem com os mockups e passam no teste no Mac real.

### Fase 2: editor e ajustes

- Mover e redimensionar zonas no canvas, pelas bordas e cantos.
- Redesenho do overlay (material escuro e números em pílula), trazido da Fase 1.
- Janela de ajustes dividida em Monitores / Layouts / Atalhos / Geral.
- Atalhos configuráveis (gravar a combinação de teclas).
- Miniaturas dos layouts no menu e na barra lateral.
- ~~Iniciar com o sistema (`SMAppService`).~~ Adiantado: "Abrir ao iniciar sessão" no menu, no editor e nas boas-vindas.

**Sai quando:** der para criar e ajustar um layout só com o mouse, sem apagar e redesenhar.

### Fase 3: distribuição 1.0

O app vai ser público e grátis, distribuído por download direto e pelo Homebrew.

- Ícone final do app.
- Assinatura Developer ID e notarização no CI. O workflow `release.yml` já existe e roda ao
  criar uma tag `vX.Y.Z`; falta a conta no Apple Developer Program e os segredos
  (veja `docs/RELEASE.md`).
- Instalador `.dmg` e página de releases no GitHub (o workflow cria a release como rascunho).
- Atualização automática (Sparkle) e cask no Homebrew. Requisitos de segurança do Sparkle,
  porque um app com permissão de Acessibilidade que baixa e executa código é um alvo valioso:
  - Sparkle 2, com a versão fixada no `Package.resolved`;
  - atualizações assinadas com EdDSA, além do Developer ID e da notarização;
  - appcast e downloads só por HTTPS;
  - chave privada do EdDSA fora do repositório, guardada só no environment `release`;
  - `CFBundleVersion` crescente a cada release (o workflow usa o número da execução);
  - nenhum entitlement de exceção ao hardened runtime sem revisão de segurança.
- README e uma página simples com GIFs de uso.

**Sai quando:** uma pessoa baixar o `.dmg`, abrir sem alerta de segurança e receber a próxima atualização sozinha.

### Fase 4: depois da 1.0

- Cenas: salvar e restaurar um conjunto de apps em zonas com um atalho.
- Layouts por Space (desktop virtual).
- Perfis por arranjo de monitores: trocar de layout sozinho ao conectar ou desconectar um monitor.
- Modo de arraste sem tecla, opcional (⌥ continua como padrão).
- Testes automatizados de interface do editor e smoke test do encaixe no CI.

## Riscos conhecidos

- Alguns apps impõem tamanho mínimo, ajustam o tamanho a uma grade (ex.: Terminal, por linhas e
  colunas de texto) ou ignoram a Accessibility API; a janela pode não preencher a zona exatamente.
- Com assinatura ad hoc, o macOS pode pedir a permissão de Acessibilidade de novo após cada build.
- O app não pode usar o sandbox (a Accessibility API não move janelas de outros apps a partir
  de um app em sandbox). A proteção é o hardened runtime sem entitlements, conferido por
  `scripts/smoke-test.sh`. A máquina do CI tem o SIP desligado e não aplica o hardened runtime,
  então o teste de injeção só dá veredito num Mac real.
- Segurar ⌥ **antes** de clicar na janela de outro app oculta o app ativo (comportamento do macOS);
  o recomendado é começar a arrastar e então pressionar ⌥.
