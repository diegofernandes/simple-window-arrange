import AppKit
import ServiceManagement
import SwiftUI

/// "Abrir ao iniciar sessão": registro do app como item de início pelo `SMAppService.mainApp`.
/// O estado vem sempre do macOS, nunca do config.json, porque a pessoa pode mudá-lo em
/// Ajustes do Sistema › Geral › Itens de Início. Fica fora do histórico do ⌘Z.
enum LoginItem {
    enum Status {
        /// Registrado e permitido: o app abre ao iniciar sessão.
        case enabled
        /// Não registrado (`.notRegistered` ou `.notFound`).
        case disabled
        /// Registrado, mas desligado pela pessoa em Itens de Início (`.requiresApproval`).
        case blockedInSettings
    }

    static var status: Status {
        switch SMAppService.mainApp.status {
        case .enabled: return .enabled
        case .requiresApproval: return .blockedInSettings
        default: return .disabled
        }
    }

    static var isEnabled: Bool { status == .enabled }

    /// Marca (`register`) ou desmarca (`unregister`). O macOS mostra sozinho a notificação
    /// "Item de início adicionado". Devolve `false` se o sistema recusou a mudança.
    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            NSLog("Simple Window Arrange: não foi possível %@ o item de início: %@",
                  enabled ? "registrar" : "remover", error.localizedDescription)
            return false
        }
    }

    /// Ajustes do Sistema › Geral › Itens de Início.
    static func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

/// Primeira caixa do bloco Comportamento do editor, com a legenda cinza e, quando a pessoa
/// desligou o app em Itens de Início, o botão para abrir esses Ajustes.
struct LoginItemSetting: View {
    @State private var status = LoginItem.status
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Abrir ao iniciar sessão", isOn: Binding(
                get: { status == .enabled },
                set: { change(to: $0) }
            ))
            Group {
                Text(caption)
                    .font(.system(size: 12))
                    .foregroundColor(failed ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // A legenda de erro manda tentar nos Ajustes, então o botão aparece com ela também.
                if status == .blockedInSettings || failed {
                    Button("Abrir Itens de Início", action: LoginItem.openSettings)
                        .controlSize(.small)
                        .padding(.top, 2)
                }
            }
            .padding(.leading, 20)
        }
        .frame(maxWidth: 360, alignment: .leading)
        .onAppear(perform: refresh)
        // Ao voltar dos Ajustes do Sistema, a caixa acompanha o que a pessoa mudou lá.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private var caption: String {
        if failed { return "Não foi possível mudar essa opção. Tente nos Ajustes do Sistema." }
        if status == .blockedInSettings {
            return "Desativado em Ajustes do Sistema › Geral › Itens de Início. Ative lá para o app abrir sozinho."
        }
        return "O app aparece na barra de menus assim que você entra no Mac."
    }

    private func change(to enabled: Bool) {
        failed = !LoginItem.setEnabled(enabled)
        // Em caso de falha, a caixa volta ao estado real.
        status = LoginItem.status
    }

    private func refresh() {
        failed = false
        status = LoginItem.status
    }
}
