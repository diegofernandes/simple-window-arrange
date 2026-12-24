/// Controla operações demoradas por chave: iniciar uma nova para a mesma chave torna a anterior
/// obsoleta. Usado para que um encaixe novo cancele a conferência do encaixe anterior da mesma
/// janela, sem mexer nas outras janelas.
public struct LatestOperation<Key: Hashable> {
    private var tokens: [Key: Int] = [:]
    private var nextToken = 0

    public init() {}

    /// Inicia uma operação e devolve o número que a identifica.
    public mutating func begin(_ key: Key) -> Int {
        nextToken += 1
        tokens[key] = nextToken
        return nextToken
    }

    /// `true` enquanto a operação for a mais recente da chave e não tiver terminado.
    public func isCurrent(_ token: Int, for key: Key) -> Bool {
        tokens[key] == token
    }

    /// Termina a operação. Não afeta uma operação mais nova da mesma chave.
    public mutating func finish(_ token: Int, for key: Key) {
        if tokens[key] == token { tokens[key] = nil }
    }

    /// Cancela a operação em andamento da chave, se houver.
    public mutating func cancel(_ key: Key) {
        tokens[key] = nil
    }
}
