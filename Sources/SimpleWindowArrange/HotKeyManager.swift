import Carbon.HIToolbox
import Foundation

/// Atalhos globais via `RegisterEventHotKey` (Carbon). Não exige permissão extra e
/// consome a tecla, então o atalho não chega ao app em foco.
final class HotKeyManager {
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var nextID: UInt32 = 1
    private var handlerRef: EventHandlerRef?

    private static let signature: OSType = 0x5357_4152 // "SWAR"

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event,
                                           EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID),
                                           nil,
                                           MemoryLayout<EventHotKeyID>.size,
                                           nil,
                                           &hotKeyID)
            guard status == noErr else { return status }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            manager.actions[hotKeyID.id]?()
            return noErr
        }, 1, &spec, userData, &handlerRef)
    }

    deinit {
        unregisterAll()
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }

    /// - Parameters:
    ///   - keyCode: código virtual da tecla (`kVK_*`).
    ///   - modifiers: combinação de `cmdKey`, `optionKey`, `controlKey`, `shiftKey`.
    func register(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers),
                                         EventHotKeyID(signature: Self.signature, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            hotKeyRefs.append(ref)
            actions[id] = action
        } else {
            NSLog("SimpleWindowArrange: não foi possível registrar atalho (keyCode \(keyCode)): \(status)")
        }
    }

    func unregisterAll() {
        hotKeyRefs.forEach { UnregisterEventHotKey($0) }
        hotKeyRefs.removeAll()
        actions.removeAll()
    }
}

/// Atalhos padrão do app.
enum DefaultHotKeys {
    static let base = controlKey | optionKey

    /// Teclas 1...9 na fileira de números (os códigos não são sequenciais).
    static let numberKeys: [Int] = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
        kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]

    static func install(on manager: HotKeyManager, snapper: WindowSnapper) {
        for (i, key) in numberKeys.enumerated() {
            manager.register(keyCode: key, modifiers: base) { snapper.snapFocused(toZoneNumber: i + 1) }
        }
        manager.register(keyCode: kVK_RightArrow, modifiers: base) { snapper.cycleFocused(step: 1) }
        manager.register(keyCode: kVK_LeftArrow, modifiers: base) { snapper.cycleFocused(step: -1) }
        manager.register(keyCode: kVK_RightArrow, modifiers: base | shiftKey) { snapper.moveFocusedToScreen(step: 1) }
        manager.register(keyCode: kVK_LeftArrow, modifiers: base | shiftKey) { snapper.moveFocusedToScreen(step: -1) }
        manager.register(keyCode: kVK_Return, modifiers: base) { snapper.fillFocused() }
    }
}
