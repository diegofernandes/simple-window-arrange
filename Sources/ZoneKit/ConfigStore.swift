import Foundation

/// Lê e grava a configuração em JSON.
/// Local padrão: ~/Library/Application Support/SimpleWindowArrange/config.json
public struct ConfigStore {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("SimpleWindowArrange", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    /// Tamanho máximo aceito para o arquivo. Uma configuração real tem poucos KB.
    public static let maxFileSize = 2 * 1024 * 1024

    /// Carrega a configuração. Se o arquivo não existir, devolve o padrão. Se existir mas não
    /// puder ser lido como configuração, é renomeado para `config.invalido-<data>.json` antes de
    /// devolver o padrão, para que a próxima gravação não apague o que o usuário tinha.
    /// Valores fora dos limites são ajustados (`AppConfig.sanitized`).
    public func load() -> AppConfig {
        guard FileManager.default.fileExists(atPath: url.path) else { return .default }
        guard let config = decode(), !config.layouts.isEmpty else {
            setAsideInvalidFile()
            return .default
        }
        return config
    }

    private func decode() -> AppConfig? {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
        guard let size, size <= Self.maxFileSize,
              let data = try? Data(contentsOf: url),
              let config = try? JSONDecoder().decode(AppConfig.self, from: data) else { return nil }
        return config.sanitized()
    }

    /// Guarda o arquivo ilegível ao lado do original, com data e hora no nome.
    private func setAsideInvalidFile() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "config.invalido-\(formatter.string(from: Date())).json"
        let backup = url.deletingLastPathComponent().appendingPathComponent(name)
        do {
            try FileManager.default.moveItem(at: url, to: backup)
            NSLog("SimpleWindowArrange: configuração ilegível guardada em \(backup.path)")
        } catch {
            NSLog("SimpleWindowArrange: não foi possível guardar a configuração ilegível: \(error)")
        }
    }

    public func save(_ config: AppConfig) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: url, options: .atomic)
    }
}
