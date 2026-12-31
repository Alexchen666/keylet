import Foundation

/// Works out sums such as "200 + 10%" or "sqrt(16) * 2": no UI, no disk.
enum Calculator {
    /// The result, or nil unless the text is a complete sum with an operator or a function.
    static func value(_ query: String) -> Double? {
        var q = (query.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? query).lowercased()
        for (sign, plain) in [("×", "*"), ("÷", "/"), ("−", "-")] { q = q.replacingOccurrences(of: sign, with: plain) }
        q = q.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.hasSuffix("=") { q.removeLast() }
        var parser = Parser(q)
        guard let v = parser.sum()?.value, parser.atEnd, parser.didWork, v.isFinite else { return nil }
        return v
    }

    static func answer(_ query: String) -> Answer? {
        value(query).map(format).map { Answer(text: "= \($0)", copy: $0, kind: .sum) }
    }

    /// Up to 15 significant digits; very large and very small numbers use an exponent.
    static func format(_ v: Double) -> String {
        if v == 0 { return "0" }   // also -0
        let size = abs(v)
        guard size >= 1e-10, size < 1e15 else { return String(format: "%.15g", v) }
        var s = String(format: "%.\(max(0, 14 - Int(floor(log10(size)))))f", v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s
    }

    private static let constants = ["pi": Double.pi, "π": Double.pi, "e": M_E]
    private static let functions: [String: (Double) -> Double] = [
        "sqrt": { $0.squareRoot() }, "cbrt": { cbrt($0) }, "ln": { log($0) }, "log": { log10($0) }, "log2": { log2($0) }, "exp": { exp($0) },
        "sin": { clean(sin($0), $0) }, "cos": { clean(cos($0), $0) },
        "tan": { clean(cos($0), $0) == 0 ? .nan : clean(tan($0), $0) },
        "asin": { asin($0) }, "acos": { acos($0) }, "atan": { atan($0) },
        "abs": { abs($0) }, "round": { tidy($0).rounded() }, "floor": { floor(tidy($0)) }, "ceil": { ceil(tidy($0)) },
    ]

    /// 1.1 * 100 is really 110.00000000000001; cutting it to the 15 digits we show keeps ceil from giving 111.
    private static func tidy(_ v: Double) -> Double {
        abs(v) < 1e15 ? Double(String(format: "%.15g", v)) ?? v : v
    }

    /// sin(pi) comes out as 1.2e-16 because pi itself is rounded; such leftovers become 0.
    private static func clean(_ result: Double, _ x: Double) -> Double {
        abs(x) >= 1 && abs(result) < 1e-15 * abs(x) ? 0 : result
    }

    /// Rounds a + b to 15 digits of the larger one, so 1234.1 - 1234 is 0.1. Whole numbers up to 2^53 are already exact.
    private static func add(_ a: Double, _ b: Double) -> Double {
        let r = a + b, larger = max(abs(a), abs(b))
        guard larger > 0, larger.isFinite else { return r }
        if larger <= 0x1p53, a == a.rounded(), b == b.rounded() { return r }
        let places = 14 - floor(log10(larger))
        let scale = pow(10, abs(places))
        let rounded = places >= 0 ? (r * scale).rounded() / scale : (r / scale).rounded() * scale
        return rounded.isFinite ? rounded : r   // the scale overflows for extremely small numbers
    }

    /// One method per level of precedence, loosest first. Each returns nil if the text doesn't fit.
    private struct Parser {
        struct Term { var value: Double, isPercent = false }

        private let text: [Character]
        private var i = 0, depth = 0
        private(set) var didWork = false

        init(_ s: String) { text = Array(s) }

        var atEnd: Bool { mutating get { skipSpaces(); return i == text.count } }

        private mutating func skipSpaces() { while i < text.count, text[i].isWhitespace { i += 1 } }

        /// Takes the next character if it is one of these.
        private mutating func take(_ options: String) -> Character? {
            skipSpaces()
            guard i < text.count, options.contains(text[i]) else { return nil }
            i += 1
            return text[i - 1]
        }

        private mutating func run(while test: (Character) -> Bool) -> String {
            let start = i
            while i < text.count, test(text[i]) { i += 1 }
            return String(text[start..<i])
        }

        mutating func sum() -> Term? {
            guard var left = product() else { return nil }
            while let op = take("+-") {
                guard let right = product() else { return nil }
                let amount = right.isPercent ? left.value * right.value : right.value   // 200 + 10% is 220
                left = Term(value: add(left.value, op == "+" ? amount : -amount))
                didWork = true
            }
            return left
        }

        private mutating func product() -> Term? {
            guard var left = unary() else { return nil }
            while let op = take("*/") {
                guard let right = unary() else { return nil }
                left = Term(value: op == "*" ? left.value * right.value : left.value / right.value)
                didWork = true
            }
            return left
        }

        /// Every way to nest passes through here, so this is where depth is limited.
        private mutating func unary() -> Term? {
            depth += 1
            defer { depth -= 1 }
            guard depth <= 100 else { return nil }
            guard let sign = take("+-") else { return power() }
            guard var t = unary() else { return nil }
            if sign == "-" { t.value = -t.value }
            return t
        }

        private mutating func power() -> Term? {
            guard let base = postfix() else { return nil }
            guard take("^") != nil else { return base }
            guard let exponent = unary() else { return nil }
            didWork = true
            return Term(value: pow(base.value, exponent.value))
        }

        private mutating func postfix() -> Term? {
            guard let v = primary() else { return nil }
            var t = Term(value: v)
            while let mark = take("%°") {
                t = mark == "%" ? Term(value: t.value / 100, isPercent: true) : Term(value: t.value * .pi / 180)
            }
            return t
        }

        private mutating func primary() -> Double? {
            if take("(") != nil { return closing() }
            if i < text.count, text[i].isLetter {
                let name = run { $0.isLetter || $0.isNumber }
                if let constant = constants[name] { return constant }
                guard let function = functions[name], take("(") != nil, let x = closing() else { return nil }
                didWork = true
                return function(x)
            }
            let number = run { ("0"..."9").contains($0) || $0 == "," || $0 == "." }
            guard number.range(of: #"^(\d{1,3}(,\d{3})+|\d+)?(\.\d+)?$"#, options: .regularExpression) != nil else { return nil }
            return Double(number.replacingOccurrences(of: ",", with: ""))
        }

        private mutating func closing() -> Double? {
            guard let t = sum(), take(")") != nil else { return nil }
            return t.value
        }
    }
}
