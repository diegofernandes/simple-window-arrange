import AppKit
import Combine
import SwiftUI
import ZoneKit

/// Informações de uma tela para exibição no editor (NSScreen não é ideal como estado do SwiftUI).
struct ScreenInfo: Identifiable {
    let id: String
    let name: String
    let size: CGSize

    static func current() -> [ScreenInfo] {
        Screens.orderedScreens.map {
            ScreenInfo(id: Screens.key(for: $0), name: $0.localizedName, size: $0.visibleFrame.size)
        }
    }

    var aspect: CGFloat { size.height > 0 ? size.width / size.height : 16.0 / 9.0 }
}

struct LayoutEditorView: View {
    @ObservedObject var state: AppState
    @ObservedObject var model: EditorModel
    @State private var grid = GridSpec(columns: 12, rows: 6)
    @State private var screens: [ScreenInfo] = ScreenInfo.current()
    @State private var previewScreenID: String?
    @State private var confirmingClear = false
    @FocusState private var nameFocused: Bool

    init(model: EditorModel) {
        _model = ObservedObject(wrappedValue: model)
        _state = ObservedObject(wrappedValue: model.state)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 230)
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                if let index = model.layoutIndex {
                    editor(for: index)
                } else {
                    Spacer()
                    Text("Crie ou selecione um layout à esquerda.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                    Spacer()
                }
                Divider()
                settings
            }
            .padding(16)
        }
        .frame(minWidth: 900, minHeight: 620)
        .onAppear {
            state.refreshNativeTilingConflict()
            screens = ScreenInfo.current()
            if model.selectedLayoutID == nil { model.selectedLayoutID = state.config.layouts.first?.id }
            if previewScreenID == nil { previewScreenID = screens.first?.id }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.refreshNativeTilingConflict()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screens = ScreenInfo.current()
        }
    }

    // MARK: - Lista de layouts

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            List(selection: $model.selectedLayoutID) {
                Section("Layouts") {
                    ForEach(state.config.layouts) { layout in
                        HStack {
                            Text(layout.name)
                            Spacer()
                            Text("\(layout.zones.count)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .tag(Optional(layout.id))
                    }
                }
            }
            .onChange(of: model.selectedLayoutID) { _ in
                // A seleção de zona fica: ela só vale se a zona for do layout selecionado
                // (`canRemoveZone`), e assim desfazer restaura layout e zona juntos.
                model.finishRename()
            }
            Divider()
            HStack(spacing: 8) {
                Menu {
                    Button("Layout vazio") { model.addLayout(ZoneKit.Layout(name: "Novo layout", zones: [])) }
                    Divider()
                    ForEach(Presets.all) { preset in
                        Button(preset.name) { model.addLayout(preset.makeLayout()) }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Novo layout")

                Button {
                    model.duplicateSelected()
                } label: {
                    Image(systemName: "plus.square.on.square")
                }
                .buttonStyle(.borderless)
                .disabled(model.layoutIndex == nil)
                .help("Duplicar layout")

                Button {
                    model.deleteSelected()
                } label: {
                    Image(systemName: "minus")
                }
                .buttonStyle(.borderless)
                .disabled(model.layoutIndex == nil || state.config.layouts.count <= 1)
                .help("Excluir layout")
                Spacer()
            }
            .padding(8)
        }
    }

    // MARK: - Editor do layout selecionado

    @ViewBuilder
    private func editor(for index: Int) -> some View {
        let layout = $state.config.layouts[index]

        HStack {
            TextField("Nome", text: Binding(
                get: { layout.wrappedValue.name },
                set: { model.rename(layoutAt: index, to: $0) }
            ))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
                .focused($nameFocused)
                .onSubmit { model.finishRename() }
                .onChange(of: nameFocused) { focused in
                    if !focused { model.finishRename() }
                }
            Spacer()
            if screens.count > 1 {
                Picker("Pré-visualizar em", selection: $previewScreenID) {
                    ForEach(screens) { Text($0.name).tag(Optional($0.id)) }
                }
                .frame(maxWidth: 320)
            }
            undoButtons
        }

        HStack(spacing: 16) {
            Stepper("Colunas da grade: \(grid.columns)", value: $grid.columns, in: 1...24)
            Stepper("Linhas: \(grid.rows)", value: $grid.rows, in: 1...12)
            Spacer()
            Button("Dividir ⇆") { model.splitSelected(.vertical) }
                .disabled(!model.canRemoveZone)
                .help("Divide a zona selecionada em duas colunas")
            Button("Dividir ⇅") { model.splitSelected(.horizontal) }
                .disabled(!model.canRemoveZone)
                .help("Divide a zona selecionada em duas linhas")
            Button("Remover zona") { model.removeSelectedZone() }
                .disabled(!model.canRemoveZone)
                .help("Remove a zona selecionada (⌫)")
            Button("Limpar") { confirmingClear = true }
                .disabled(state.config.layouts[index].zones.isEmpty)
        }
        .confirmationDialog(clearQuestion(for: index), isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Remover zonas", role: .destructive) { model.clearZones() }
            Button("Cancelar", role: .cancel) {}
        }

        ZoneCanvas(zones: state.config.layouts[index].zones,
                   selectedZoneID: $model.selectedZoneID,
                   grid: grid,
                   aspect: previewAspect,
                   onCreate: { model.createZone($0) })
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        Text("Arraste na área acima para desenhar uma zona alinhada à grade. Clique numa zona para selecioná-la. Os números indicam o atalho ⌃⌥1…9.")
            .font(.callout)
            .foregroundStyle(.secondary)
    }

    /// Desfazer e refazer na barra do editor, com a próxima ação na dica.
    private var undoButtons: some View {
        HStack(spacing: 2) {
            Button {
                model.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!model.canUndo)
            .help(model.undoHelp)
            .accessibilityLabel("Desfazer")

            Button {
                model.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(!model.canRedo)
            .help(model.redoHelp)
            .accessibilityLabel("Refazer")
        }
        .buttonStyle(.borderless)
        .imageScale(.large)
    }

    private func clearQuestion(for index: Int) -> String {
        let layout = state.config.layouts[index]
        let count = layout.zones.count
        return count == 1 ? "Remover a zona de \(layout.name)?" : "Remover as \(count) zonas de \(layout.name)?"
    }

    private var previewAspect: CGFloat {
        screens.first { $0.id == previewScreenID }?.aspect ?? screens.first?.aspect ?? 16.0 / 9.0
    }

    // MARK: - Ajustes gerais

    private var settings: some View {
        HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Layout de cada monitor").font(.headline)
                ForEach(screens) { screen in
                    Picker(screen.name, selection: assignmentBinding(for: screen.id)) {
                        ForEach(state.config.layouts) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .frame(maxWidth: 380)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Comportamento").font(.headline)
                // Ajuste do sistema, e não da configuração: fica fora do ⌘Z.
                LoginItemSetting()
                HStack {
                    Text("Espaçamento: \(Int(state.config.gap)) pt")
                        .monospacedDigit()
                        .frame(width: 130, alignment: .leading)
                    Slider(value: $state.config.gap, in: 0...40, step: 1) { editing in
                        model.continuousEditing("Espaçamento", began: editing)
                    }
                    .frame(width: 160)
                }
                Picker("Tecla para encaixar ao arrastar", selection: Binding(
                    get: { state.config.dragModifier },
                    set: { model.setDragModifier($0) }
                )) {
                    ForEach(DragModifier.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .frame(maxWidth: 360)
                if state.nativeTilingConflict {
                    NativeTilingWarningBox(
                        title: "O macOS também usa ⌥ ao arrastar janelas",
                        message: "Com ⌥, o encaixe do sistema passa na frente das suas zonas. Desligue ‘Segurar ⌥ ao arrastar janelas para organizá-las’ nos Ajustes ou use outra tecla.",
                        settingsButton: "Abrir Ajustes de Janelas",
                        onOpenSettings: NativeTilingCheck.openSettings,
                        onUseControl: { model.setDragModifier(.control) }
                    )
                    .frame(maxWidth: 360)
                }
                Toggle("Mostrar HUD ao usar atalhos", isOn: Binding(
                    get: { state.config.showShortcutHUD },
                    set: { model.setShowShortcutHUD($0) }
                ))
                    .help("Mostra a zona de destino na tela ao usar ⌃⌥. Desligado, os erros tocam o som de alerta.")
            }
        }
    }

    private func assignmentBinding(for screenKey: String) -> Binding<UUID?> {
        Binding(
            get: { state.config.layout(forScreen: screenKey)?.id },
            set: { newValue in
                if let newValue { model.assign(layoutID: newValue, toScreen: screenKey) }
            }
        )
    }
}

/// Área de desenho das zonas, com a proporção da tela escolhida.
struct ZoneCanvas: View {
    let zones: [Zone]
    @Binding var selectedZoneID: UUID?
    let grid: GridSpec
    let aspect: CGFloat
    /// Chamado com a zona desenhada ao soltar o arraste.
    let onCreate: (Zone) -> Void

    @State private var draft: Zone?

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .underPageBackgroundColor))

                gridLines(size: size)

                // Mesma ordem dos atalhos ⌃⌥N.
                let ordered = zones.sorted(by: Zone.readingOrder)
                ForEach(Array(ordered.enumerated()), id: \.element.id) { item in
                    zoneView(item.element, number: item.offset + 1, size: size)
                }

                if let draft {
                    let r = scaled(draft.rect, size)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.accentColor.opacity(0.25))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        draft = grid.zone(from: normalized(value.startLocation, size),
                                          to: normalized(value.location, size))
                    }
                    .onEnded { value in
                        let zone = grid.zone(from: normalized(value.startLocation, size),
                                             to: normalized(value.location, size))
                        draft = nil
                        onCreate(zone)
                    }
            )
        }
        .aspectRatio(aspect, contentMode: .fit)
    }

    private func zoneView(_ zone: Zone, number: Int, size: CGSize) -> some View {
        let r = scaled(zone.rect, size).insetBy(dx: 3, dy: 3)
        let selected = zone.id == selectedZoneID
        return RoundedRectangle(cornerRadius: 6)
            .fill(Color.accentColor.opacity(selected ? 0.45 : 0.18))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor, lineWidth: selected ? 3 : 1.5))
            .overlay(
                Text("\(number)")
                    .font(.system(size: max(min(r.height * 0.25, 36), 12), weight: .semibold))
                    .foregroundStyle(.primary)
            )
            .frame(width: max(r.width, 1), height: max(r.height, 1))
            .position(x: r.midX, y: r.midY)
            .onTapGesture { selectedZoneID = zone.id }
    }

    private func gridLines(size: CGSize) -> some View {
        Path { path in
            for c in 1..<max(grid.columns, 1) {
                let x = size.width * CGFloat(c) / CGFloat(grid.columns)
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            for r in 1..<max(grid.rows, 1) {
                let y = size.height * CGFloat(r) / CGFloat(grid.rows)
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
        }
        .stroke(Color.secondary.opacity(0.25), lineWidth: 0.5)
        .allowsHitTesting(false)
    }

    private func scaled(_ r: CGRect, _ size: CGSize) -> CGRect {
        CGRect(x: r.minX * size.width, y: r.minY * size.height,
               width: r.width * size.width, height: r.height * size.height)
    }

    private func normalized(_ p: CGPoint, _ size: CGSize) -> CGPoint {
        CGPoint(x: p.x / max(size.width, 1), y: p.y / max(size.height, 1))
    }
}
