import Foundation

/// Clipboard history rules and its file: no UI, no pasteboard.
struct Clip: Codable, Equatable {
    let text: String
    let date: Date
    let key: String   // folded once here so filtering stays fast
    private enum CodingKeys: String, CodingKey { case text, date }

    init(text: String, date: Date) {
        self.text = text
        self.date = date
        key = Search.fold(String(text.prefix(10_000)))
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(text: try c.decode(String.self, forKey: .text), date: try c.decode(Date.self, forKey: .date))
    }
}

/// Config: "history items = 100" and "history days = 7".
struct ClipLimits: Equatable {
    var items = 200, days = 30

    /// Returns an error message, or nil.
    mutating func set(_ name: String, to value: String) -> String? {
        let settings: [String: (WritableKeyPath<ClipLimits, Int>, Int)] = ["items": (\.items, 1000), "days": (\.days, 365)]
        guard let (path, most) = settings[name] else { return "no history setting called \(name)" }
        guard let n = Int(value), (1...most).contains(n) else { return "history \(name) must be a whole number from 1 to \(most)" }
        self[keyPath: path] = n
        return nil
    }
}

struct ClipHistory {
    var limits = ClipLimits()
    private(set) var clips: [Clip]   // newest first

    init(_ clips: [Clip] = []) { self.clips = clips }

    /// Returns false if the text isn't worth keeping.
    mutating func add(_ text: String, now: Date) -> Bool {
        if text.utf8.count > 1_000_000 || text.allSatisfy(\.isWhitespace) { return false }
        clips.removeAll { $0.text == text }
        clips.insert(Clip(text: text, date: now), at: 0)
        clips = Array(clips.prefix(limits.items))
        return true
    }

    mutating func clear() { clips = [] }

    mutating func remove(_ clip: Clip) { clips.removeAll { $0.text == clip.text } }

    /// Drops items over either limit. Returns true if any went.
    mutating func prune(now: Date) -> Bool {
        let before = clips.count
        clips.removeAll { now.timeIntervalSince($0.date) > Double(limits.days) * 86400 }
        clips = Array(clips.prefix(limits.items))
        return clips.count != before
    }

    func matching(_ query: String) -> [Clip] {
        let q = Search.fold(query)
        return q.isEmpty ? clips : clips.filter { $0.key.contains(q) }
    }

    /// Text only. An image listed first is a copied image; listed later it's just a picture of the text.
    static func accepts(_ types: [String]) -> Bool {
        let ignored = ["public.file-url", "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"]
        return types.contains("public.utf8-plain-text") && !types.contains(where: ignored.contains)
            && !["public.png", "public.tiff", "public.jpeg"].contains(types[0])
    }
}

enum ClipFile {
    private static let name = "clipboard.json"

    /// Written to a private temporary file, then swapped in, so it is never readable by others or half-written.
    static func save(_ clips: [Clip], in dir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var folder = dir, noBackup = URLResourceValues()
        noBackup.isExcludedFromBackup = true   // on the folder, because the file is replaced at every save
        try folder.setResourceValues(noBackup)
        let temp = dir.appendingPathComponent(name + ".tmp").path
        guard fm.createFile(atPath: temp, contents: try JSONEncoder().encode(clips), attributes: [.posixPermissions: 0o600]),
              rename(temp, dir.appendingPathComponent(name).path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    static func load(from dir: URL) -> [Clip] {
        (try? Data(contentsOf: dir.appendingPathComponent(name))).flatMap { try? JSONDecoder().decode([Clip].self, from: $0) } ?? []
    }

    static func clear(in dir: URL) {
        for n in [name, name + ".tmp"] { try? FileManager.default.removeItem(at: dir.appendingPathComponent(n)) }
    }
}
