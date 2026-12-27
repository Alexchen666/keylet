import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let configURL = URL(fileURLWithPath: NSHomeDirectory() + "/.config/keylet/config")
    private var status: NSStatusItem?
    private let clipboard = Clipboard()
    private var palette: Palette?
    private var limits = ClipLimits()

    func applicationDidFinishLaunching(_ notification: Notification) {
        palette = Palette(clipboard: clipboard)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.title = "⌘"
        let menu = NSMenu()
        for (title, sel) in [("Edit Config", #selector(editConfig)), ("Reload Config", #selector(reload)),
                             ("Clear Clipboard History", #selector(clearClipboard)), ("Quit Keylet", #selector(quit))] {
            menu.addItem(withTitle: title, action: sel, keyEquivalent: "").target = self
        }
        item.menu = menu
        status = item

        // Without an Edit menu, Cmd-V and friends do nothing in the palette.
        let main = NSMenu(), holder = NSMenuItem(), edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        holder.submenu = edit
        main.addItem(holder)
        NSApp.mainMenu = main

        reload()
    }

    func applicationWillTerminate(_ notification: Notification) { clipboard.flush() }

    @objc private func clearClipboard() { clipboard.clear() }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func editConfig() {
        let c = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([configURL], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: c)
    }

    @objc private func reload() {
        Hotkeys.clear()
        Converter.cities = Converter.builtInCities
        palette?.aliases = [:]
        limits = ClipLimits()
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            warn(["Can't read \(configURL.path)"]); return
        }
        var problems: [String] = []
        for (i, rawLine) in text.components(separatedBy: .newlines).enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if let e = handle(line) { problems.append("Line \(i + 1): \(e)") }
        }
        clipboard.limits = limits
        if !problems.isEmpty { warn(problems) }
    }

    /// kind key = value, e.g. "app ctrl+opt+t = Terminal". Returns an error message, or nil.
    private func handle(_ line: String) -> String? {
        guard let sp = line.firstIndex(of: " "), let eq = line.range(of: " = ") , sp < eq.lowerBound else {
            // "convert cmd+space" has no value.
            let w = line.split(separator: " ").map(String.init)
            let modes: [String: Palette.Mode] = ["convert": .search, "clipboard": .clipboard]
            guard w.count == 2, let mode = modes[w[0]] else { return "expected: kind keys = value" }
            return Hotkeys.add(w[1]) { [weak self] in self?.palette?.toggle(mode) } ? nil : "\(w[1]) is invalid or already taken"
        }
        let kind = String(line[..<sp])
        let key = line[sp..<eq.lowerBound].trimmingCharacters(in: .whitespaces)
        let value = line[eq.upperBound...].trimmingCharacters(in: .whitespaces)
        switch kind {
        case "app":
            guard let url = Apps.find(value) else { return "no app called \(value)" }
            return Hotkeys.add(key) { Apps.toggle(url) } ? nil : "\(key) is invalid or already taken"
        case "alias":
            guard let url = Apps.find(value) else { return "no app called \(value)" }
            palette?.aliases[Search.fold(key)] = url.path
            return nil
        case "history": return limits.set(key, to: value)
        case "window":
            guard Layout.frame(value, in: .zero) != nil else { return "no layout called \(value)" }
            return Hotkeys.add(key) { Windows.apply(value) } ? nil : "\(key) is invalid or already taken"
        case "city":
            guard TimeZone(identifier: value) != nil else { return "no time zone called \(value)" }
            Converter.cities[key.lowercased()] = value
            return nil
        default: return "unknown kind \(kind)"
        }
    }

    private func warn(_ lines: [String]) {
        let a = NSAlert()
        a.messageText = "Keylet config"
        a.informativeText = lines.joined(separator: "\n")
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}
