import AppKit

final class KeyPanel: NSPanel {
    var onControlX: ((_ shift: Bool) -> Void)?
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection([.control, .command, .option, .shift])
        if event.type == .keyDown, event.keyCode == 7, mods == .control || mods == [.control, .shift] {   // X
            if !event.isARepeat { onControlX?(mods.contains(.shift)) }   // holding it down must not empty the list
            return
        }
        super.sendEvent(event)
    }
}

/// One line of the result list. Clicking it does the same as Return.
final class RowView: NSView {
    let icon = NSImageView()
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
        icon.frame = NSRect(x: 10, y: frame.height - 27, width: 20, height: 20)
        icon.contentTintColor = .secondaryLabelColor   // symbols only; app icons keep their colours
        label.frame = NSRect(x: 38, y: 6, width: frame.width - 48, height: frame.height - 12)
        addSubview(icon)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseDown(with event: NSEvent) { onClick() }
}

/// One text field and a short result list. Arrows select, Return acts, Escape closes.
@MainActor
final class Palette: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    enum Mode { case search, clipboard }
    private static let width: CGFloat = 520, fieldHeight: CGFloat = 60, maxRows = 9
    private let panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: fieldHeight),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let background = NSVisualEffectView()
    private let field = NSTextField()
    var aliases: [String: String] = [:]   // from the config
    var onCommand: ((Command) -> Void)?
    var scrollStatus: () -> String = { "" }
    private let index = AppIndex()
    private let icons = Icons()
    private let rates = RateStore()
    private let clipboard: Clipboard
    private var mode = Mode.search
    private var rows: [RowView] = []
    private var items: [PaletteItem] = []
    private var selected = 0
    private var offset = 0   // first visible row
    private var top: CGFloat = 0
    private let lookups = DispatchQueue(label: "keylet.dictionary", qos: .userInitiated)
    private var lookup: DispatchWorkItem?

    init(clipboard: Clipboard) {
        self.clipboard = clipboard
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
        field.delegate = self
        background.addSubview(field)
        panel.contentView = background
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false   // panels default to true, and we are rarely the active app
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        panel.onControlX = { [weak self] shift in shift ? self?.clearClipboard() : self?.deleteSelected() }
        index.refresh()
    }

    func toggle(_ newMode: Mode) {
        if panel.isVisible, mode == newMode { close() } else { show(newMode) }
    }

    func show(_ newMode: Mode) {
        mode = newMode
        field.placeholderString = mode == .search ? "Type Something" : "Clipboard history"
        index.refresh()   // picks up newly installed apps for next time
        rates.refresh()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let v = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: v.midX - Self.width / 2, y: 0))
            top = v.minY + v.height * 0.8
        }
        field.stringValue = ""
        refresh()
        NSApp.unhideWithoutActivation()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }

    private func close() {
        lookup?.cancel()
        panel.orderOut(nil)
        if NSApp.isActive { NSApp.hide(nil) }   // opened from Finder: give the previous app its focus back
    }

    private func refresh() {
        let query = field.stringValue
        lookup?.cancel()
        selected = 0
        if mode == .clipboard {
            items = (clipboard.blocked ? [.clipboardBlocked] : []) + clipboard.history.matching(query).map { .clip($0) }
            render()
            return
        }
        items = Search.items(query, apps: index.apps, aliases: aliases, rates: rates.rates)
        render()
        guard Search.wantsDefinition(query, items: items) else { return }
        let word = query.trimmingCharacters(in: .whitespaces)
        let work = DispatchWorkItem { [weak self] in
            guard let text = Definitions.find(word) else { return }
            DispatchQueue.main.async {
                guard let self = self, self.panel.isVisible, self.mode == .search, self.field.stringValue == query else { return }
                self.items.append(.definition(word: word, text: text))   // last, so the selection never shifts
                self.render()
            }
        }
        lookup = work
        lookups.async(execute: work)
    }

    private func render() {
        rows.forEach { $0.removeFromSuperview() }
        offset = max(0, min(offset, selected), selected - Self.maxRows + 1)
        let visible = offset..<min(offset + Self.maxRows, items.count)
        let heights = items[visible].map { item -> CGFloat in if case .definition = item { return 92 } else { return 34 } }
        let height = Self.fieldHeight + heights.reduce(0, +) + (items.isEmpty ? 0 : 10)
        panel.setFrame(NSRect(x: panel.frame.minX, y: top - height, width: Self.width, height: height), display: true)
        panel.invalidateShadow()
        field.frame = NSRect(x: 18, y: height - 46, width: Self.width - 36, height: 32)
        var y = height - Self.fieldHeight
        rows = visible.map { i in
            let h = heights[i - offset]
            y -= h
            let frame = NSRect(x: 8, y: y, width: Self.width - 16, height: h)
            let row = RowView(frame: frame, text: label(items[i]), lines: h > 34 ? 5 : 1, selected: i == selected) { [weak self] in
                self?.act(i)
            }
            icons.show(items[i], in: row.icon)
            return row
        }
        rows.forEach { background.addSubview($0) }
    }

    private func label(_ item: PaletteItem) -> NSAttributedString {
        let size: CGFloat, text: String
        switch item {
        case .answer(let a): (size, text) = (16, a.text)
        case .app(let a): (size, text) = (16, a.title)
        case .command(let c): (size, text) = (16, c == .mouseScrolling ? scrollStatus() : c.rawValue)
        case .definition(_, let t): (size, text) = (12, t)
        case .clip(let c): (size, text) = (14, c.text.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " "))
        case .clipboardBlocked: (size, text) = (14, "Paused: allow Keylet to paste from other apps in Settings")
        }
        return NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.labelColor])
    }

    private func act(_ i: Int) {
        guard items.indices.contains(i) else { return }
        let item = items[i]
        close()
        switch item {
        case .answer(let a): Clipboard.copy(a.copy)
        case .app(let app): Apps.open(URL(fileURLWithPath: app.path))
        case .command(let c): onCommand?(c)
        case .definition(let word, _): Definitions.open(word)
        case .clip(let clip): Clipboard.paste(clip.text)
        case .clipboardBlocked:
            if let u = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension") { NSWorkspace.shared.open(u) }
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

    /// Clipboard only. Clears everything, not just what the filter shows.
    private func clearClipboard() {
        guard mode == .clipboard else { return }
        clipboard.clear()
        refresh()
    }

    /// Clipboard only. The next entry takes the selection.
    private func deleteSelected() {
        guard items.indices.contains(selected), case .clip(let clip) = items[selected] else { return }
        clipboard.remove(clip)
        items.remove(at: selected)
        move(0)
    }

    private func move(_ step: Int) {
        selected = max(0, min(items.count - 1, selected + step))
        render()
    }

    func windowDidResignKey(_ notification: Notification) { close() }
}
