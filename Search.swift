import Foundation

/// Pure search logic: no UI, no disk.
struct AppEntry: Equatable {
    let path: String
    let title: String
    let keys: [String]   // every name, English and Chinese, folded once here so typing stays fast

    init(path: String, title: String, names: [String]) {
        self.path = path
        self.title = title
        keys = Set(names.map(Search.fold)).sorted()
    }
}

enum PaletteItem: Equatable {
    case answer(text: String, copy: String)
    case app(AppEntry)
    case definition(word: String, text: String)
    case clip(Clip)
    case clipboardBlocked
}

enum Search {
    /// What can be shown at once. Definitions are looked up separately, off the main thread.
    static func items(_ query: String, apps list: [AppEntry], uses: [String: Int], aliases: [String: String] = [:], rates: Rates? = nil) -> [PaletteItem] {
        var answers = Converter.answers(query)
        if answers.isEmpty, let a = rates?.answer(query) { answers = [a] }
        if !answers.isEmpty { return answers.map { .answer(text: $0.text, copy: $0.copy) } }
        return apps(query, in: list, uses: uses, aliases: aliases).map { .app($0) }
    }

    static func wantsDefinition(_ query: String, items: [PaletteItem]) -> Bool {
        if case .answer? = items.first { return false }
        return !fold(query).isEmpty
    }

    /// An app whose alias (folded name -> path) is exactly the query, then the best kind of match first, then most used, then names starting with the query, then alphabetical.
    static func apps(_ query: String, in apps: [AppEntry], uses: [String: Int], aliases: [String: String] = [:], limit: Int = 5) -> [AppEntry] {
        let q = fold(query)
        if q.isEmpty { return [] }
        let ranked = apps.map { app in
            (app: app, score: app.keys.map { score(q, $0) }.max() ?? 0, uses: uses[app.path] ?? 0, leads: app.keys.contains { $0.hasPrefix(q) })
        }
            .filter { $0.score > 0 }
            .sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                if a.uses != b.uses { return a.uses > b.uses }
                if a.leads != b.leads { return a.leads }
                return a.app.title.localizedStandardCompare(b.app.title) == .orderedAscending
            }
        let aliased = apps.filter { $0.path == aliases[q] }
        return Array((aliased + ranked.map { $0.app }.filter { !aliased.contains($0) }).prefix(limit))
    }

    static func fold(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// 4 whole name, 3 start of a word or initials, 2 anywhere, 1 letters in order from the start of a word, 0 none.
    private static func score(_ q: String, _ name: String) -> Int {
        if name == q { return 4 }
        let starts = name.indices.filter { $0 == name.startIndex || !name[name.index(before: $0)].isLetter && name[$0].isLetter }
        if starts.contains(where: { name[$0...].hasPrefix(q) }) { return 3 }
        if q.count > 1, String(starts.map { name[$0] }).hasPrefix(q) { return 3 }
        if name.contains(q) { return 2 }
        return starts.contains { inOrder(q, name[$0...]) } ? 1 : 0
    }

    private static func inOrder(_ q: String, _ name: Substring) -> Bool {
        guard name.first == q.first else { return false }
        var rest = q[...]
        for c in name where c == rest.first { rest.removeFirst() }
        return rest.isEmpty
    }
}
