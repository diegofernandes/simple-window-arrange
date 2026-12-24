import Foundation

extension AppConfig {
    /// Desfaz (ou refaz) um passo do editor sem tocar no que mudou fora dele: leva a configuração
    /// de `after` para `before` só nos valores que o passo mudou. Um valor que outra parte do app
    /// alterou depois do passo (ex.: o layout do monitor, pela barra de menus) fica como está.
    public func reverting(from after: AppConfig, to before: AppConfig) -> AppConfig {
        func pick<T: Equatable>(_ path: KeyPath<AppConfig, T>) -> T {
            self[keyPath: path] == after[keyPath: path] ? before[keyPath: path] : self[keyPath: path]
        }
        var result = self
        result.gap = pick(\.gap)
        result.dragModifier = pick(\.dragModifier)
        result.showShortcutHUD = pick(\.showShortcutHUD)
        result.hasCompletedOnboarding = pick(\.hasCompletedOnboarding)
        result.defaultLayoutID = pick(\.defaultLayoutID)
        for key in Set(before.screenAssignments.keys).union(after.screenAssignments.keys)
        where screenAssignments[key] == after.screenAssignments[key] {
            result.screenAssignments[key] = before.screenAssignments[key]
        }
        result.layouts = Self.revert(layouts, from: after.layouts, to: before.layouts)
        return result
    }

    private static func revert(_ current: [Layout], from after: [Layout], to before: [Layout]) -> [Layout] {
        if current == after { return before }
        // Outra parte do app mexeu na lista (ex.: as boas-vindas criaram um layout): compara um a um.
        var result: [Layout] = current.compactMap { layout in
            guard let new = after.first(where: { $0.id == layout.id }), new == layout else { return layout }
            return before.first { $0.id == layout.id }
        }
        for (index, layout) in before.enumerated()
        where !after.contains(where: { $0.id == layout.id }) && !result.contains(where: { $0.id == layout.id }) {
            result.insert(layout, at: min(index, result.count))
        }
        return result
    }
}
