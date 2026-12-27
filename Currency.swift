import Foundation

/// Exchange rates against USD and the sums done with them: no UI, no network.
struct Rates {
    private struct Row: Decodable { let date: String, base: String, quote: String, rate: Double }
    private var rows: [String: Row] = [:]

    init?(_ data: Data) {
        guard let list = try? JSONDecoder().decode([Row].self, from: data) else { return nil }
        for r in list where r.base == "USD" && r.rate > 0 { rows[r.quote] = r }
        if rows.isEmpty { return nil }
    }

    /// "100 usd", "100 usd to jpy" or "50 eur gbp".
    func answer(_ query: String) -> Answer? {
        let q = query.trimmingCharacters(in: .whitespaces).uppercased()
        let pattern = #"^([0-9][0-9,]*(?:\.[0-9]+)?|\.[0-9]+)\s*([A-Z]{3,5})(?:\s+(?:(?:TO|IN|AS|=|->)\s+)?([A-Z]{3,5}))?(?:\s+(?:TO|IN))?$"#
        guard let m = try! NSRegularExpression(pattern: pattern).firstMatch(in: q, range: NSRange(q.startIndex..., in: q)) else { return nil }
        func group(_ i: Int) -> String? { Range(m.range(at: i), in: q).map { String(q[$0]) } }
        guard let amount = group(1)?.replacingOccurrences(of: ",", with: ""), let n = Double(amount), let from = group(2) else { return nil }
        let to = group(3) ?? (from == "TWD" ? "USD" : "TWD")
        guard from != to, let a = rows[from], let b = rows[to] else { return nil }
        let value = n / a.rate * b.rate
        let result = value >= 1 ? String(format: "%.2f", value) : Converter.format(value)
        let date = [a, b].filter { $0.quote != "USD" }.map { $0.date }.min() ?? a.date   // the older of the two
        return Answer(text: "\(amount) \(from) = \(result) \(to) (rate from \(date))", copy: result, kind: .currency)
    }

    /// At most one request a day.
    static func isDue(last: Date?, now: Date) -> Bool {
        last.map { abs(now.timeIntervalSince($0)) >= 86400 } ?? true
    }
}
