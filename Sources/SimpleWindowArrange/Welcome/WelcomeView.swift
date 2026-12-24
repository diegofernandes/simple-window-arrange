import AppKit
import SwiftUI
import ZoneKit

struct WelcomeView: View {
    @ObservedObject var model: WelcomeModel

    var body: some View {
        VStack(spacing: 0) {
            if !model.permissionOnly {
                StepIndicator(current: model.step)
                    .padding(.top, 16)
            }
            Group {
                switch model.step {
                case .permission: PermissionStep(model: model)
                case .monitors: MonitorsStep(model: model)
                case .tryIt: TryItStep(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 32)

            Divider()
            bottomBar
                .frame(height: 64)
                .padding(.horizontal, 20)
        }
        .frame(width: 720, height: 540)
    }

    @ViewBuilder
    private var bottomBar: some View {
        HStack(spacing: 12) {
            if model.step == .permission {
                WhyLink()
            }
            if model.step == .tryIt {
                Toggle("Abrir ao iniciar sessão", isOn: $model.openAtLogin)
                    .controlSize(.regular)
            }
            Spacer()
            switch model.step {
            case .permission:
                Button("Mais tarde") { model.onClose?() }
                if model.trusted {
                    if model.permissionOnly {
                        Button("Pronto") { model.onClose?() }
                            .keyboardShortcut(.defaultAction)
                    } else {
                        Button("Continuar") { model.go(to: .monitors) }
                            .keyboardShortcut(.defaultAction)
                    }
                } else {
                    Button("Abrir Ajustes do Sistema") { model.openSystemSettings() }
                        .keyboardShortcut(.defaultAction)
                }
            case .monitors:
                Button("Voltar") { model.go(to: .permission) }
                Button("Continuar") { model.go(to: .tryIt) }
                    .keyboardShortcut(.defaultAction)
            case .tryIt:
                Button("Voltar") { model.go(to: .monitors) }
                Button("Começar") { model.onFinish?() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .controlSize(.large)
    }
}

// MARK: - Indicador de passos

private struct StepIndicator: View {
    let current: WelcomeModel.Step

    var body: some View {
        HStack(spacing: 10) {
            ForEach(WelcomeModel.Step.allCases, id: \.rawValue) { step in
                if step.rawValue > 0 {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.3))
                        .frame(width: 28, height: 1)
                }
                let active = step == current
                let done = step.rawValue < current.rawValue
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(active || done ? Color.accentColor : Color.secondary.opacity(0.2))
                            .frame(width: 20, height: 20)
                        if done {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        } else {
                            Text("\(step.rawValue + 1)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(active ? .white : .secondary)
                        }
                    }
                    Text(step.title)
                        .font(.system(size: 12, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? .primary : .secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Passo \(step.rawValue + 1) de 3: \(step.title)")
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

// MARK: - Passo 1: permissão

private struct PermissionStep: View {
    @ObservedObject var model: WelcomeModel

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("Permita que o app mova suas janelas")
                .font(.system(size: 22, weight: .semibold))
                .multilineTextAlignment(.center)
            Text("Para encaixar janelas de outros apps nas zonas, o macOS precisa da sua autorização em Acessibilidade. O app não lê o conteúdo das janelas, só a posição e o tamanho.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
                .fixedSize(horizontal: false, vertical: true)
            status
                .padding(.top, 4)
            Spacer()
        }
    }

    @ViewBuilder
    private var status: some View {
        if model.trusted {
            Label("Permissão concedida", systemImage: "checkmark.circle.fill")
                .foregroundColor(.green)
                .font(.system(size: 13, weight: .medium))
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Aguardando permissão…")
            }
            .foregroundColor(.orange)
            .font(.system(size: 13, weight: .medium))
            .accessibilityElement(children: .combine)
        }
    }
}

private struct WhyLink: View {
    @State private var showing = false

    var body: some View {
        Button("Por que isso é necessário?") { showing.toggle() }
            .buttonStyle(.link)
            .popover(isPresented: $showing, arrowEdge: .top) {
                Text("O macOS só deixa um app mover e redimensionar janelas de outros apps com a permissão de Acessibilidade. O Simple Window Arrange usa essa permissão apenas para a posição e o tamanho das janelas, e nada sai do seu Mac.")
                    .font(.system(size: 13))
                    .frame(width: 300)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
            }
    }
}

// MARK: - Passo 2: monitores

private struct MonitorsStep: View {
    @ObservedObject var model: WelcomeModel

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text("Escolha um layout para cada monitor")
                    .font(.system(size: 22, weight: .semibold))
                Text("Já sugerimos um pelo formato da tela. Dá para mudar depois no menu do app.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.top, 20)

            MonitorArrangement(model: model)
                .frame(height: 190)

            if let key = model.selectedScreenKey {
                PresetRow(model: model, screenKey: key)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Monitores na disposição e proporções reais, com as zonas do layout de cada um.
private struct MonitorArrangement: View {
    @ObservedObject var model: WelcomeModel

    var body: some View {
        GeometryReader { geo in
            let screens = Screens.orderedScreens
            let frames = screens.map(\.frame)
            let bounds = frames.dropFirst().reduce(frames.first ?? .zero) { $0.union($1) }
            let labelHeight: CGFloat = 20
            let scale = min(geo.size.width / max(bounds.width, 1),
                            (geo.size.height - labelHeight) / max(bounds.height, 1)) * 0.95
            let offsetX = (geo.size.width - bounds.width * scale) / 2
            let offsetY = (geo.size.height - labelHeight - bounds.height * scale) / 2

            ZStack(alignment: .topLeading) {
                ForEach(Array(screens.enumerated()), id: \.offset) { item in
                    let screen = item.element
                    let key = Screens.key(for: screen)
                    let f = screen.frame
                    // Cocoa (origem embaixo) → desenho (origem em cima).
                    let rect = CGRect(x: offsetX + (f.minX - bounds.minX) * scale,
                                      y: offsetY + (bounds.maxY - f.maxY) * scale,
                                      width: f.width * scale, height: f.height * scale)
                    let layout = model.state.config.layout(forScreen: key)
                    let selected = key == model.selectedScreenKey

                    VStack(spacing: 4) {
                        ZonePreview(zones: layout?.orderedZones ?? [], selected: selected)
                            .frame(width: rect.width - 4, height: rect.height - 4)
                        Text("\(screen.localizedName) · \(layout?.name ?? "Sem layout")")
                            .font(.system(size: 11))
                            .foregroundStyle(selected ? .primary : .secondary)
                            .lineLimit(1)
                            .frame(width: max(rect.width, 160))
                    }
                    .position(x: rect.midX, y: rect.midY + labelHeight / 2)
                    .onTapGesture { model.selectedScreenKey = key }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    // VoiceOver (AXPress) seleciona o monitor como o clique.
                    .accessibilityAction { model.selectedScreenKey = key }
                }
            }
        }
    }
}

/// Fileira com as miniaturas dos 7 layouts prontos; clicar aplica ao monitor selecionado.
private struct PresetRow: View {
    @ObservedObject var model: WelcomeModel
    let screenKey: String

    var body: some View {
        let current = model.presetID(forScreen: screenKey)
        HStack(spacing: 8) {
            ForEach(Presets.all) { preset in
                let selected = preset.id == current
                Button {
                    model.assign(preset, toScreen: screenKey)
                } label: {
                    VStack(spacing: 4) {
                        ZonePreview(zones: preset.zones, selected: selected)
                            .frame(width: 76, height: 44)
                        Text(preset.shortName)
                            .font(.system(size: 10))
                            .foregroundStyle(selected ? .primary : .secondary)
                            .lineLimit(1)
                    }
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 2)
                    )
                }
                .buttonStyle(.plain)
                .help(preset.name)
                .accessibilityLabel(preset.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// Miniatura de zonas numeradas dentro de um retângulo (monitor ou layout pronto).
struct ZonePreview: View {
    let zones: [Zone]
    var selected = false
    var lit: Set<Int> = []
    var showNumbers = true

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(nsColor: .underPageBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.4),
                                    lineWidth: selected ? 2 : 1)
                    )
                ForEach(Array(zones.enumerated()), id: \.element.id) { item in
                    let z = item.element
                    let on = lit.contains(item.offset)
                    let r = CGRect(x: z.x * size.width, y: z.y * size.height,
                                   width: z.width * size.width, height: z.height * size.height)
                        .insetBy(dx: 2.5, dy: 2.5)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.accentColor.opacity(on ? 0.75 : (selected ? 0.28 : 0.16)))
                        .overlay(
                            Group {
                                if showNumbers && r.height > 14 && r.width > 10 {
                                    Text("\(item.offset + 1)")
                                        .font(.system(size: min(11, r.height * 0.4), weight: .semibold))
                                        .foregroundStyle(on ? Color.white : Color.primary.opacity(0.7))
                                }
                            }
                        )
                        .frame(width: max(r.width, 1), height: max(r.height, 1))
                        .position(x: r.midX, y: r.midY)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Passo 3: experimente

private struct TryItStep: View {
    @ObservedObject var model: WelcomeModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var key: DragModifier { model.state.config.dragModifier }

    /// O que acontece ao segurar a tecla antes do clique depende da tecla.
    private var tip: String {
        let order = "Segure \(key.symbol) depois de começar a arrastar."
        switch key {
        case .option: return order + " Antes do clique, o macOS esconde o app."
        case .control: return order + " Antes do clique, vira clique com o botão direito."
        case .command, .shift: return order
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Arraste uma janela e segure \(key.symbol)")
                .font(.system(size: 22, weight: .semibold))
                .padding(.top, 20)

            if reduceMotion {
                DragDemoFrames(key: key.symbol)
                    .frame(height: 170)
            } else {
                DragDemoAnimation(key: key.symbol)
                    .frame(width: 330, height: 180)
                    .accessibilityLabel("Animação: uma janela é arrastada, a tecla \(key.spokenName) é pressionada, as zonas aparecem e a janela encaixa numa zona.")
            }

            if model.state.nativeTilingConflict {
                NativeTilingWarningBox(
                    title: "Antes, resolva um conflito",
                    message: "O macOS também usa ⌥ ao arrastar janelas, e o encaixe dele passa na frente das suas zonas.",
                    settingsButton: "Abrir Ajustes",
                    onOpenSettings: NativeTilingCheck.openSettings,
                    onUseControl: { model.state.config.dragModifier = .control }
                )
                .frame(maxWidth: 520)
            } else {
                Label(tip,
                      systemImage: "info.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    ShortcutKeys("⌃⌥ 1…9"); Text("ir para a zona")
                    ShortcutKeys("⌃⌥ ← →"); Text("zona anterior / seguinte")
                }
                GridRow {
                    ShortcutKeys("⌃⌥⇧ ← →"); Text("outro monitor")
                    ShortcutKeys("⌃⌥ ↩"); Text("tela inteira")
                }
            }
            .font(.system(size: 12))
            Spacer(minLength: 0)
        }
    }
}

private struct ShortcutKeys: View {
    let keys: String
    init(_ keys: String) { self.keys = keys }

    var body: some View {
        Text(keys)
            .font(.system(size: 12, weight: .medium).monospaced())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.15)))
    }
}

/// Zonas da demonstração: três colunas.
private let demoZones = Presets.columns(3)

/// Laço de 6 s: o cursor pega a janela pela barra de título, arrasta, a tecla ⌥ aparece,
/// as zonas acendem e a janela encaixa na zona da direita.
private struct DragDemoAnimation: View {
    let key: String

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6)
            DemoScene(t: t, key: key)
        }
    }
}

private struct DemoScene: View {
    /// Tempo no laço, de 0 a 6 s.
    let t: Double
    /// Símbolo da tecla de arraste mostrado na tecla da animação.
    let key: String

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let target = demoZones[2].rect
            let zoneFrame = CGRect(x: target.minX * size.width, y: target.minY * size.height,
                                   width: target.width * size.width, height: target.height * size.height)
                .insetBy(dx: 4, dy: 4)
            let start = CGRect(x: size.width * 0.12, y: size.height * 0.2,
                               width: size.width * 0.42, height: size.height * 0.5)
            let dragged = start.offsetBy(dx: size.width * 0.4, dy: size.height * 0.08)

            // Fases: 0–0,8 cursor vai à barra; 0,8–2,4 arrasta; 2,4–3,6 ⌥ e zonas; 3,6–4,2 encaixa;
            // 4,2–5,4 parado; 5,4–6 some e recomeça.
            let dragP = ease(progress(t, 0.8, 2.4))
            let snapP = ease(progress(t, 3.6, 4.2))
            let window = lerp(lerp(start, dragged, dragP), zoneFrame, snapP)
            let showZones = t >= 2.4 && t < 4.4
            let showOption = t >= 2.4 && t < 4.2
            let fade = 1 - progress(t, 5.4, 6)

            let grip = CGPoint(x: window.minX + window.width * 0.35, y: window.minY + 7)
            let cursorStart = CGPoint(x: size.width * 0.5, y: size.height * 0.9)
            let cursor = t < 0.8 ? lerp(cursorStart, CGPoint(x: start.minX + start.width * 0.35, y: start.minY + 7),
                                         ease(progress(t, 0, 0.8)))
                                 : grip

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .underPageBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.4)))

                if showZones {
                    ZonePreview(zones: demoZones, lit: t >= 2.8 ? [2] : [])
                        .opacity(0.95)
                }

                DemoWindow()
                    .frame(width: window.width, height: window.height)
                    .position(x: window.midX, y: window.midY)
                    .opacity(fade)

                Image(systemName: "cursorarrow")
                    .font(.system(size: 16))
                    .foregroundColor(.primary)
                    .shadow(color: .white, radius: 1)
                    .position(x: cursor.x + 5, y: cursor.y + 8)
                    .opacity(snapP > 0.99 ? 0 : fade)

                if showOption {
                    KeyCap(label: key)
                        .position(x: size.width - 26, y: size.height - 22)
                }
            }
        }
    }

    private func progress(_ t: Double, _ a: Double, _ b: Double) -> Double {
        min(max((t - a) / (b - a), 0), 1)
    }

    private func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }

    private func lerp(_ a: CGRect, _ b: CGRect, _ p: Double) -> CGRect {
        CGRect(x: a.minX + (b.minX - a.minX) * p, y: a.minY + (b.minY - a.minY) * p,
               width: a.width + (b.width - a.width) * p, height: a.height + (b.height - a.height) * p)
    }

    private func lerp(_ a: CGPoint, _ b: CGPoint, _ p: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p)
    }
}

/// Janela genérica da demonstração: barra de título com os três botões.
private struct DemoWindow: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Circle().fill(Color.red.opacity(0.8)).frame(width: 6, height: 6)
                Circle().fill(Color.yellow.opacity(0.8)).frame(width: 6, height: 6)
                Circle().fill(Color.green.opacity(0.8)).frame(width: 6, height: 6)
                Spacer()
            }
            .padding(.horizontal, 6)
            .frame(height: 14)
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.95))
            Rectangle().fill(Color(nsColor: .textBackgroundColor))
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.5), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
    }
}

private struct KeyCap: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 32, height: 28)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.5)))
            .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
    }
}

/// Com Reduzir movimento: três quadros estáticos numerados.
private struct DragDemoFrames: View {
    let key: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            frame(t: 1.6, caption: "1. Comece a arrastar pela barra de título")
            frame(t: 3.2, caption: "2. Só então segure \(key): as zonas aparecem")
            frame(t: 4.8, caption: "3. Solte sobre a zona para encaixar")
        }
    }

    private func frame(t: Double, caption: String) -> some View {
        VStack(spacing: 6) {
            DemoScene(t: t, key: key)
                .frame(width: 190, height: 110)
                .accessibilityHidden(true)
            Text(caption)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 190)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
