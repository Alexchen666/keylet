import AppKit

/// Installed apps and how often each was opened from the palette. Disk work stays off the main thread.
@MainActor
final class AppIndex {
    private(set) var apps: [AppEntry] = []
    private(set) var uses = UserDefaults.standard.dictionary(forKey: "uses") as? [String: Int] ?? [:]
    private var scanning = false

    func refresh() {
        if scanning { return }
        scanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let found = AppIndex.scan()
            DispatchQueue.main.async { self.apps = found; self.scanning = false }
        }
    }

    func open(_ app: AppEntry) {
        uses[app.path, default: 0] += 1
        UserDefaults.standard.set(uses, forKey: "uses")
        Apps.open(URL(fileURLWithPath: app.path))
    }

    nonisolated private static func scan() -> [AppEntry] {
        let fm = FileManager.default
        var paths = ["/System/Library/CoreServices/Finder.app"]
        for dir in ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications",
                    "/System/Library/CoreServices/Applications", "/System/Cryptexes/App/System/Applications"] {
            for item in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where !item.hasPrefix(".") {
                let path = "\(dir)/\(item)"
                if item.hasSuffix(".app") { paths.append(path); continue }
                // One level down, for Utilities and vendor folders.
                paths += ((try? fm.contentsOfDirectory(atPath: path)) ?? []).filter { $0.hasSuffix(".app") }.map { "\(path)/\($0)" }
            }
        }
        var seen = Set<String>()
        return paths.compactMap { path in
            let file = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            guard seen.insert(file).inserted else { return nil }
            var title = fm.displayName(atPath: path)
            if title.hasSuffix(".app") { title.removeLast(4) }
            return AppEntry(path: path, title: title, names: [file, title] + chineseNames(path))
        }
    }

    /// Apple's apps keep every language in one .loctable; others have a folder per language.
    nonisolated private static func chineseNames(_ app: String) -> [String] {
        let res = app + "/Contents/Resources"
        var tables: [NSDictionary] = []
        if let all = NSDictionary(contentsOfFile: res + "/InfoPlist.loctable") as? [String: Any] {
            tables = all.filter { $0.key.hasPrefix("zh") }.compactMap { $0.value as? NSDictionary }
        }
        for dir in (try? FileManager.default.contentsOfDirectory(atPath: res)) ?? [] where dir.hasPrefix("zh") && dir.hasSuffix(".lproj") {
            if let t = NSDictionary(contentsOfFile: "\(res)/\(dir)/InfoPlist.strings") { tables.append(t) }
        }
        return tables.flatMap { t in ["CFBundleDisplayName", "CFBundleName"].compactMap { t[$0] as? String } }.filter { !$0.isEmpty }
    }
}

/// Offline lookup in the dictionaries enabled in Dictionary.app, in the order set there.
enum Definitions {
    static func find(_ word: String) -> String? {
        let text = DCSCopyTextDefinition(nil, word as CFString, CFRange(location: 0, length: (word as NSString).length))?
            .takeRetainedValue() as String?
        return text.map { String($0.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(400)) }
    }

    @MainActor static func open(_ word: String) {
        var url = URLComponents()
        url.scheme = "dict"
        url.host = ""
        url.path = "/" + word
        if let u = url.url { NSWorkspace.shared.open(u) }
    }
}
