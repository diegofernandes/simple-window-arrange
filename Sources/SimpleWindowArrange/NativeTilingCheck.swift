import Foundation
import ZoneKit

/// Lê a opção de encaixe nativo do macOS e diz se ela disputa o arraste com o app.
/// Reconsultada sempre que o aviso pode aparecer: o usuário pode mudar o ajuste a qualquer hora.
enum NativeTilingCheck {
    static func conflicts(with modifier: DragModifier) -> Bool {
        NativeTiling.conflicts(dragModifier: modifier,
                               macOSMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                               optionAcceleratorSetting: optionAcceleratorSetting)
    }

    /// Valor gravado da opção, ou `nil` se o usuário nunca mexeu nela (ligada por padrão).
    private static var optionAcceleratorSetting: Bool? {
        let value = CFPreferencesCopyAppValue(NativeTiling.optionAcceleratorKey as CFString,
                                              NativeTiling.defaultsDomain as CFString)
        return (value as? NSNumber)?.boolValue
    }

    /// Ajustes do Sistema ▸ Mesa e Dock, onde fica a opção.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")!
}
