import SwiftUI

/// Caixa de aviso do conflito com o encaixe nativo do macOS (editor e boas-vindas): fundo laranja
/// claro, triângulo, título em negrito, texto e dois botões pequenos.
struct NativeTilingWarningBox: View {
    let title: String
    let message: String
    let settingsButton: String
    let onOpenSettings: () -> Void
    let onUseControl: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.system(size: 15))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button(settingsButton, action: onOpenSettings)
                    Button("Usar ⌃ Control", action: onUseControl)
                }
                .controlSize(.small)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.35)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Aviso: \(title)")
    }
}
