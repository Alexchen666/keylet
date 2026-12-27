import AppKit

final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// One text field and the answer. Return copies, Escape closes.
@MainActor
final class ConvertPanel: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    private let panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 112),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let field = NSTextField(frame: NSRect(x: 18, y: 66, width: 424, height: 32))
    private let output = NSTextField(labelWithString: "")
    private var answers: [Answer] = []

    override init() {
        super.init()
        let bg = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 460, height: 112))
        bg.material = .popover
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 12
        bg.layer?.masksToBounds = true
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 22)
        field.placeholderString = "5 mi, 70 f, 11:00 edinburgh"
        field.delegate = self
        output.frame = NSRect(x: 18, y: 12, width: 424, height: 48)
        output.font = .systemFont(ofSize: 16)
        output.textColor = .secondaryLabelColor
        output.maximumNumberOfLines = 2
        bg.addSubview(field)
        bg.addSubview(output)
        panel.contentView = bg
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false   // panels default to true, and we are never the active app
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
    }

    func toggle() {
        if panel.isVisible { panel.orderOut(nil); return }
        field.stringValue = ""
        refresh()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let v = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: v.midX - 230, y: v.minY + v.height * 0.68))
        }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }

    private func refresh() {
        answers = Converter.answers(field.stringValue)
        output.stringValue = answers.map { $0.text }.joined(separator: "\n")
    }

    func controlTextDidChange(_ obj: Notification) { refresh() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.insertNewline(_:)) {
            guard let a = answers.first else { return true }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(a.copy, forType: .string)
            panel.orderOut(nil)
            return true
        }
        if selector == #selector(NSResponder.cancelOperation(_:)) { panel.orderOut(nil); return true }
        return false
    }

    func windowDidResignKey(_ notification: Notification) { panel.orderOut(nil) }
}
