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

    /// Carrega a configuração; se o arquivo não existir ou estiver inválido, devolve o padrão.
    public func load() -> AppConfig {
        guard let data = try? Data(contentsOf: url),
              let config = try? JSONDecoder().decode(AppConfig.self, from: data),
              !config.layouts.isEmpty else {
            return .default
        }
        return config
    }

    public func save(_ config: AppConfig) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: url, options: .atomic)
    }
}
