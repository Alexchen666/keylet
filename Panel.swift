import AppKit

final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// One line of the result list. Clicking it does the same as Return.
final class RowView: NSView {
    private let onClick: () -> Void

    init(frame: NSRect, text: NSAttributedString, lines: Int, selected: Bool, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 6
        if selected { layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.3).cgColor }
        let label = NSTextField(wrappingLabelWithString: "")
        label.isSelectable = false
        label.attributedStringValue = text
        label.maximumNumberOfLines = lines
        label.cell?.truncatesLastVisibleLine = true
        label.frame = bounds.insetBy(dx: 10, dy: 6)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseDown(with event: NSEvent) { onClick() }
}

/// One text field and a short result list. Arrows select, Return acts, Escape closes.
@MainActor
final class Palette: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    private static let width: CGFloat = 520, fieldHeight: CGFloat = 60
    private let panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: fieldHeight),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let background = NSVisualEffectView()
    private let field = NSTextField()
    private let index = AppIndex()
    private var rows: [RowView] = []
    private var items: [PaletteItem] = []
    private var selected = 0
    private var top: CGFloat = 0
    private let lookups = DispatchQueue(label: "keylet.dictionary", qos: .userInitiated)
    private var lookup: DispatchWorkItem?

    override init() {
        super.init()
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 22)
        field.placeholderString = "App, word, 5 mi, 11:00 edinburgh"
        field.delegate = self
        background.addSubview(field)
        panel.contentView = background
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false   // panels default to true, and we are never the active app
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        index.refresh()
    }

    func toggle() {
        if panel.isVisible { close(); return }
        index.refresh()   // picks up newly installed apps for next time
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let v = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: v.midX - Self.width / 2, y: 0))
            top = v.minY + v.height * 0.8
        }
        field.stringValue = ""
        refresh()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }

    private func close() {
        lookup?.cancel()
        panel.orderOut(nil)
    }

    private func refresh() {
        let query = field.stringValue
        items = Search.items(query, apps: index.apps, uses: index.uses)
        selected = 0
        render()

        lookup?.cancel()
        guard Search.wantsDefinition(query, items: items) else { return }
        let word = query.trimmingCharacters(in: .whitespaces)
        let work = DispatchWorkItem { [weak self] in
            guard let text = Definitions.find(word) else { return }
            DispatchQueue.main.async {
                guard let self = self, self.panel.isVisible, self.field.stringValue == query else { return }
                self.items.append(.definition(word: word, text: text))   // last, so the selection never shifts
                self.render()
            }
        }
        lookup = work
        lookups.async(execute: work)
    }

    private func render() {
        rows.forEach { $0.removeFromSuperview() }
        let heights = items.map { item -> CGFloat in if case .definition = item { return 92 } else { return 34 } }
        let height = Self.fieldHeight + heights.reduce(0, +) + (items.isEmpty ? 0 : 10)
        panel.setFrame(NSRect(x: panel.frame.minX, y: top - height, width: Self.width, height: height), display: true)
        panel.invalidateShadow()
        field.frame = NSRect(x: 18, y: height - 46, width: Self.width - 36, height: 32)
        var y = height - Self.fieldHeight
        rows = items.indices.map { i in
            y -= heights[i]
            let frame = NSRect(x: 8, y: y, width: Self.width - 16, height: heights[i])
            return RowView(frame: frame, text: Self.label(items[i]), lines: heights[i] > 34 ? 5 : 1, selected: i == selected) { [weak self] in
                self?.act(i)
            }
        }
        rows.forEach { background.addSubview($0) }
    }

    private static func label(_ item: PaletteItem) -> NSAttributedString {
        let size: CGFloat, text: String
        switch item {
        case .answer(let t, _): (size, text) = (16, t)
        case .app(let a): (size, text) = (16, a.title)
        case .definition(_, let t): (size, text) = (12, t)
        }
        return NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.labelColor])
    }

    private func act(_ i: Int) {
        guard items.indices.contains(i) else { return }
        let item = items[i]
        close()
        switch item {
        case .answer(_, let copy):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(copy, forType: .string)
        case .app(let app): index.open(app)
        case .definition(let word, _): Definitions.open(word)
        }
    }

    func controlTextDidChange(_ obj: Notification) { refresh() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): act(selected)
        case #selector(NSResponder.cancelOperation(_:)): close()
        case #selector(NSResponder.moveDown(_:)): move(1)
        case #selector(NSResponder.moveUp(_:)): move(-1)
        default: return false
        }
        return true
    }

    private func move(_ step: Int) {
        selected = max(0, min(items.count - 1, selected + step))
        render()
    }

    func windowDidResignKey(_ notification: Notification) { close() }
}
