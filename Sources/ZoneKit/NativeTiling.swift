import Foundation

/// Encaixe nativo do macOS 15 ou mais novo: com a opção "Segurar ⌥ ao arrastar janelas para
/// organizá-las" ligada (o padrão), o próprio sistema encaixa a janela em metades ou quartos ao
/// soltar o mouse com ⌥, passando por cima do encaixe do app quando a tecla de arraste também é ⌥.
public enum NativeTiling {
    /// Domínio e chave da opção em `defaults` (Ajustes ▸ Mesa e Dock ▸ Janelas).
    public static let defaultsDomain = "com.apple.WindowManager"
    public static let optionAcceleratorKey = "EnableTilingOptionAccelerator"
    /// Primeira versão do macOS com o encaixe nativo.
    public static let firstMacOSMajorVersion = 15

    /// `true` quando o encaixe nativo com ⌥ vai disputar o arraste com o app.
    /// - Parameters:
    ///   - macOSMajorVersion: versão principal do macOS (ex.: 15, 26, 27).
    ///   - optionAcceleratorSetting: valor gravado da opção; `nil` quando a chave não existe,
    ///     o que quer dizer que o usuário nunca mexeu nela e ela está ligada.
    public static func conflicts(dragModifier: DragModifier,
                                 macOSMajorVersion: Int,
                                 optionAcceleratorSetting: Bool?) -> Bool {
        guard dragModifier == .option, macOSMajorVersion >= firstMacOSMajorVersion else { return false }
        return optionAcceleratorSetting ?? true
    }

    /// Tecla de arraste de uma instalação nova (sem config.json): ⌃ Control quando ⌥ entraria
    /// em conflito com o encaixe nativo, ⌥ nos outros casos. Quem já usa o app mantém a sua.
    public static func initialDragModifier(macOSMajorVersion: Int, optionAcceleratorSetting: Bool?) -> DragModifier {
        conflicts(dragModifier: .option, macOSMajorVersion: macOSMajorVersion,
                  optionAcceleratorSetting: optionAcceleratorSetting) ? .control : .option
    }
}
