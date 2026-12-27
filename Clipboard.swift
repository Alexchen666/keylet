import AppKit
import Carbon.HIToolbox

/// Watches the clipboard, keeps the history file up to date and pastes old items.
@MainActor
final class Clipboard {
    private(set) var history: ClipHistory
    private let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Keylet")
    private let disk = DispatchQueue(label: "keylet.clipboard", qos: .utility)
    private var seen = NSPasteboard.general.changeCount
    private var timer: Timer?

    init() {
        history = ClipHistory(ClipFile.load(from: dir))
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    var limits: ClipLimits {
        get { history.limits }
        set { history.limits = newValue }   // the next tick trims to fit
    }

    /// True when macOS would ask at every read, or refuse. We then stop reading instead of nagging.
    /// Before the first request the state is .default: reading once makes macOS ask and lists us in Settings.
    var blocked: Bool {
        guard #available(macOS 15.4, *) else { return false }
        return [.ask, .alwaysDeny].contains(NSPasteboard.general.accessBehavior)
    }

    private func tick() {
        var changed = history.prune(now: Date())
        let board = NSPasteboard.general
        if board.changeCount != seen {
            seen = board.changeCount
            if !blocked, ClipHistory.accepts((board.types ?? []).map { $0.rawValue }), let text = board.string(forType: .string),
               board.changeCount == seen {   // still the item whose types we checked
                changed = history.add(text, now: Date()) || changed
            }
        }
        if changed { save() }
    }

    private func save() {
        let clips = history.clips, dir = self.dir
        disk.async {
            do { try ClipFile.save(clips, in: dir) } catch { NSLog("Keylet: can't save clipboard history: \(error)") }
        }
    }

    func remove(_ clip: Clip) {
        history.remove(clip)
        save()
    }

    func clear() {
        history.clear()
        let dir = self.dir
        disk.sync { ClipFile.clear(in: dir) }   // after any save still in progress
    }

    func flush() { disk.sync {} }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Copies, then presses Cmd-V in the app you were using. Without Accessibility it only copies.
    static func paste(_ text: String) {
        copy(text)
        guard AXIsProcessTrusted() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {   // let that app's window get the keyboard back
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
                e?.flags = .maskCommand
                e?.post(tap: .cghidEventTap)
            }
        }
    }
}
