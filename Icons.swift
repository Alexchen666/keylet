import AppKit

/// Icons for the result list. App icons come from disk, so they load in the background and are kept.
@MainActor
final class Icons {
    private var loaded: [String: NSImage] = [:]
    private let queue = DispatchQueue(label: "keylet.icons", qos: .userInitiated)

    func show(_ item: PaletteItem, in view: NSImageView) {
        switch item {
        case .answer(let a):
            switch a.kind {
            case .unit: view.image = symbol("ruler")
            case .time: view.image = symbol("clock")
            case .currency: view.image = symbol("dollarsign.circle")
            case .sum: view.image = symbol("equal.circle")
            }
        case .command(let c):
            switch c {
            case .editConfig: view.image = symbol("gearshape")
            case .reloadConfig: view.image = symbol("arrow.clockwise")
            case .quit: view.image = symbol("power")
            case .mouseScrolling: view.image = symbol("computermouse")
            }
        case .app(let app): showApp(app.path, in: view)
        case .definition: showApp("/System/Applications/Dictionary.app", in: view)
        case .clip: view.image = symbol("doc.on.clipboard")
        case .clipboardBlocked: view.image = symbol("exclamationmark.triangle")
        }
    }

    private func symbol(_ name: String) -> NSImage? { NSImage(systemSymbolName: name, accessibilityDescription: nil) }

    private func showApp(_ path: String, in view: NSImageView) {
        if let icon = loaded[path] { view.image = icon; return }
        queue.async { [weak view] in
            guard let icon = Icons.load(path) else { return }
            DispatchQueue.main.async {
                self.loaded[path] = icon
                view?.image = icon   // harmless if that row is already gone
            }
        }
    }

    /// Draws the icon to a small bitmap now, so showing it later never touches the disk.
    nonisolated private static func load(_ path: String) -> NSImage? {
        var size = NSRect(x: 0, y: 0, width: 64, height: 64)
        return NSWorkspace.shared.icon(forFile: path).cgImage(forProposedRect: &size, context: nil, hints: nil)
            .map { NSImage(cgImage: $0, size: NSSize(width: 20, height: 20)) }
    }
}
