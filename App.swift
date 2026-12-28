import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let configURL = URL(fileURLWithPath: NSHomeDirectory() + "/.config/keylet/config")
    private let clipboard = Clipboard()
    private let scrollTap = ScrollTap()
    private var scrolling = ScrollSettings()   // as read so far; applied once the whole config is
    private var palette: Palette?

    func applicationDidFinishLaunching(_ notification: Notification) {
        palette = Palette(clipboard: clipboard)
        palette?.onCommand = { [weak self] command in
            switch command {
            case .editConfig: self?.editConfig()
            case .reloadConfig: self?.reload()
            case .quit: NSApp.terminate(nil)
            case .mouseScrolling: self?.openScrollSettings()
            }
        }
        palette?.scrollStatus = { [weak self] in self?.scrollTap.status ?? "" }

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

    /// Opening Keylet while it runs shows the palette: the way back in if the config breaks its hotkey.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        palette?.show(.search)
        return false
    }

    private func editConfig() {
        NSWorkspace.shared.open([configURL], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration())
    }

    /// Permission is granted in System Settings; everything else is in the config.
    private func openScrollSettings() {
        if scrollTap.settings.reverse, !AXIsProcessTrusted(),
           let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(u)
        } else {
            editConfig()
        }
    }

    private func reload() {
        Hotkeys.clear()
        Converter.cities = Converter.builtInCities
        palette?.aliases = [:]
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            warn(["Can't read \(configURL.path)"]); return
        }
        clipboard.limits = ClipLimits()   // only once the file is read, so a missing one can't trim the history
        scrolling = ScrollSettings()
        var problems: [String] = []
        for (i, rawLine) in text.components(separatedBy: .newlines).enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if let e = handle(line) { problems.append("Line \(i + 1): \(e)") }
        }
        scrollTap.apply(scrolling)
        if !problems.isEmpty { warn(problems) }
    }

    /// kind key = value, e.g. "app ctrl+opt+t = Terminal". Returns an error message, or nil.
    private func handle(_ line: String) -> String? {
        guard let sp = line.firstIndex(of: " "), let eq = line.range(of: " = "), sp < eq.lowerBound else {
            // "convert cmd+space" has no value.
            let w = line.split(separator: " ").map(String.init)
            let modes: [String: Palette.Mode] = ["convert": .search, "clipboard": .clipboard]
            guard w.count == 2, let mode = modes[w[0]] else { return "expected: kind keys = value" }
            return hotkey(w[1]) { [weak self] in self?.palette?.toggle(mode) }
        }
        let kind = String(line[..<sp])
        let key = line[sp..<eq.lowerBound].trimmingCharacters(in: .whitespaces)
        let value = line[eq.upperBound...].trimmingCharacters(in: .whitespaces)
        switch kind {
        case "app":
            guard let url = Apps.find(value) else { return "no app called \(value)" }
            return hotkey(key) { Apps.toggle(url) }
        case "alias":
            guard let url = Apps.find(value) else { return "no app called \(value)" }
            palette?.aliases[Search.fold(key)] = url.path
            return nil
        case "history": return clipboard.limits.set(key, to: value)
        case "scroll": return scrolling.set(key, to: value)
        case "window":
            guard Layout.frame(value, in: .zero) != nil else { return "no layout called \(value)" }
            return hotkey(key) { Windows.apply(value) }
        case "city":
            guard TimeZone(identifier: value) != nil else { return "no time zone called \(value)" }
            Converter.cities[key.lowercased()] = value
            return nil
        default: return "unknown kind \(kind)"
        }
    }

    private func hotkey(_ combo: String, _ action: @escaping () -> Void) -> String? {
        Hotkeys.add(combo, action) ? nil : "\(combo) is invalid or already taken"
    }

    private func warn(_ lines: [String]) {
        let a = NSAlert()
        a.messageText = "Keylet config"
        a.informativeText = lines.joined(separator: "\n")
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}
