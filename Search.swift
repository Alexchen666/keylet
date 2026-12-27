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

/// Keylet's own actions, found by typing their names.
enum Command: String, CaseIterable {
    case editConfig = "Edit Config", reloadConfig = "Reload Config", quit = "Quit Keylet"
}

enum PaletteItem: Equatable {
    case command(Command)
    case answer(Answer)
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
        if !answers.isEmpty { return answers.map { .answer($0) } }
        // Commands need two letters and a clear match, so they stay out of the way of apps.
        let q = fold(query)
        let commands = Command.allCases.map { AppEntry(path: $0.rawValue, title: $0.rawValue, names: [$0.rawValue]) }
            .filter { q.count > 1 && score(q, $0.keys[0]) >= 3 }
        return apps(query, in: list + commands, uses: uses, aliases: aliases).map { entry in
            Command(rawValue: entry.path).map { .command($0) } ?? .app(entry)
        }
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
