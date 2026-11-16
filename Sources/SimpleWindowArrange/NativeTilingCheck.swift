import AppKit
import ZoneKit

/// Lê a opção de encaixe nativo do macOS ("Segurar ⌥ ao arrastar janelas para organizá-las") e
/// diz se ela disputa o arraste com o app. Reconsultada sempre que o aviso pode aparecer, porque o
/// usuário pode mudar o ajuste a qualquer hora.
enum NativeTilingCheck {
    static func conflicts(with modifier: DragModifier) -> Bool {
        NativeTiling.conflicts(dragModifier: modifier,
                               macOSMajorVersion: macOSMajorVersion,
                               optionAcceleratorSetting: optionAcceleratorSetting)
    }

    /// Tecla de arraste de uma instalação nova.
    static var initialDragModifier: DragModifier {
        NativeTiling.initialDragModifier(macOSMajorVersion: macOSMajorVersion,
                                         optionAcceleratorSetting: optionAcceleratorSetting)
    }

    private static var macOSMajorVersion: Int {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    }

    /// Valor gravado da opção, ou `nil` se o usuário nunca mexeu nela (ligada por padrão).
    private static var optionAcceleratorSetting: Bool? {
        let domain = NativeTiling.defaultsDomain as CFString
        // Descarta o cache do domínio de outro app para ler o valor atual do disco.
        CFPreferencesAppSynchronize(domain)
        let value = CFPreferencesCopyAppValue(NativeTiling.optionAcceleratorKey as CFString, domain)
        return (value as? NSNumber)?.boolValue
    }

    /// Ajustes do Sistema ▸ Mesa e Dock, onde fica a opção.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")!

    static func openSettings() {
        NSWorkspace.shared.open(settingsURL)
    }
}
