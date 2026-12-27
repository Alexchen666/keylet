import AppKit
import Carbon.HIToolbox

/// System-wide hotkeys. macOS hands these to us before the front app sees them,
/// which is why they win over in-app shortcuts.
enum Hotkeys {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var refs: [EventHotKeyRef] = []
    private static var installed = false

    static func clear() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        actions = [:]
    }

    /// Returns false if the combination is malformed or already taken.
    static func add(_ combo: String, _ action: @escaping () -> Void) -> Bool {
        install()
        guard let (code, mods) = parse(combo) else { return false }
        let id = UInt32(actions.count + 1)
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: 0x4B4C4554, id: id)
        let status = RegisterEventHotKey(code, mods, hotKeyID, GetEventDispatcherTarget(), 0, &ref)
        guard status == noErr, let r = ref else { return false }
        refs.append(r)
        actions[id] = action
        return true
    }

    private static func install() {
        if installed { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            Hotkeys.fire(id.id)
            return noErr
        }, 1, &spec, nil, nil)
    }

    private static func fire(_ id: UInt32) { actions[id]?() }

    static func parse(_ combo: String) -> (UInt32, UInt32)? {
        var mods = 0
        var code: Int?
        for part in combo.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch part {
            case "cmd", "command": mods |= cmdKey
            case "ctrl", "control": mods |= controlKey
            case "opt", "option", "alt": mods |= optionKey
            case "shift": mods |= shiftKey
            case "fn", "globe": mods |= kEventKeyModifierFnMask
            default:
                guard code == nil, let c = keys[part] else { return nil }
                code = c
            }
        }
        guard var c = code, mods != 0 else { return nil }
        // Keyboards send fn+arrow as Home, End, Page Up or Page Down, with fn already implied.
        if mods & kEventKeyModifierFnMask != 0, let nav = [123: 115, 124: 119, 126: 116, 125: 121][c] {
            c = nav
            mods &= ~kEventKeyModifierFnMask
        }
        return (UInt32(c), UInt32(mods))
    }

    private static let keys: [String: Int] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
        "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25,
        "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36,
        "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47,
        "tab": 48, "space": 49, "`": 50, "delete": 51, "left": 123, "right": 124, "down": 125, "up": 126,
    ]
}
