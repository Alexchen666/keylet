import Foundation

/// Pure conversion logic: no UI, no network.
struct Answer: Equatable {
    enum Kind { case unit, time, currency }
    let text: String, copy: String
    var kind = Kind.unit
}

enum Converter {
    // name -> (dimension, factor to that dimension's base unit)
    private static let table: [String: (String, Double)] = {
        var t: [String: (String, Double)] = [:]
        func add(_ dim: String, _ factor: Double, _ names: String) {
            for n in names.split(separator: ",") { t[String(n)] = (dim, factor) }
        }
        add("length", 0.001, "mm,millimetre,millimetres,millimeter,millimeters")
        add("length", 0.01, "cm,centimetre,centimetres,centimeter,centimeters")
        add("length", 1, "m,metre,metres,meter,meters")
        add("length", 1000, "km,kilometre,kilometres,kilometer,kilometers")
        add("length", 0.0254, "in,inch,inches,\"")
        add("length", 0.3048, "ft,foot,feet,'")
        add("length", 0.9144, "yd,yard,yards")
        add("length", 1609.344, "mi,mile,miles")
        add("length", 1852, "nmi,nautical mile,nautical miles")
        add("mass", 0.001, "mg,milligram,milligrams")
        add("mass", 1, "g,gram,grams")
        add("mass", 1000, "kg,kilo,kilos,kilogram,kilograms")
        add("mass", 1_000_000, "t,tonne,tonnes")
        add("mass", 28.349523125, "oz,ounce,ounces")
        add("mass", 453.59237, "lb,lbs,pound,pounds")
        add("mass", 6350.29318, "st,stone")
        add("mass", 600, "台斤,catty,catties")
        add("volume", 0.001, "ml,millilitre,millilitres,milliliter,milliliters")
        add("volume", 1, "l,litre,litres,liter,liters")
        add("volume", 3.785411784, "gal,gallon,gallons,us gal")
        add("volume", 4.54609, "uk gal,imperial gallon,imperial gallons")
        add("volume", 0.56826125, "pint,pints,pt,uk pint")
        add("volume", 0.473176473, "us pint,us pints")
        add("volume", 0.0295735295625, "fl oz,floz")
        add("volume", 0.2365882365, "cup,cups")
        add("volume", 0.01478676478125, "tbsp")
        add("volume", 0.00492892159375, "tsp")
        add("area", 1, "m2,m²,sqm,sq m")
        add("area", 1_000_000, "km2,km²,sq km")
        add("area", 0.09290304, "ft2,ft²,sqft,sq ft")
        add("area", 4046.8564224, "acre,acres")
        add("area", 10000, "ha,hectare,hectares")
        add("area", 400.0 / 121.0, "坪,ping")
        add("speed", 1, "m/s,mps")
        add("speed", 1 / 3.6, "km/h,kmh,kph")
        add("speed", 0.44704, "mph")
        add("speed", 1852.0 / 3600.0, "kn,knot,knots")
        add("time", 0.001, "ms")
        add("time", 1, "s,sec,secs,second,seconds")
        add("time", 60, "min,mins,minute,minutes")
        add("time", 3600, "h,hr,hrs,hour,hours")
        add("time", 86400, "d,day,days")
        add("time", 604800, "week,weeks")
        add("data", 1, "b,byte,bytes")
        for (i, p) in ["k", "m", "g", "t"].enumerated() {
            let dec = pow(1000, Double(i + 1)), bin = pow(1024, Double(i + 1))
            add("data", dec, "\(p)b")
            add("data", bin, "\(p)ib")
            add("data", dec / 8, "\(p)bit,\(p.uppercased())b")   // Mb = megabit, MB = megabyte
        }
        add("energy", 1, "j,joule,joules")
        add("energy", 1000, "kj")
        add("energy", 4184, "kcal")
        add("energy", 3_600_000, "kwh")
        add("temp", 0, "c,°c,celsius")
        add("temp", 1, "f,°f,fahrenheit")
        add("temp", 2, "k,kelvin")
        return t
    }()

    // Used when you type only "5 mi".
    private static let partner: [String: String] = [
        "mm": "in", "cm": "in", "m": "ft", "km": "mi", "in": "cm", "ft": "m", "yd": "m", "mi": "km",
        "g": "oz", "kg": "lb", "oz": "g", "lb": "kg", "st": "kg", "台斤": "kg",
        "ml": "fl oz", "l": "gal", "gal": "l", "pint": "ml", "fl oz": "ml", "cup": "ml", "tbsp": "ml", "tsp": "ml",
        "sqm": "坪", "坪": "sqm", "sqft": "sqm", "acre": "sqm", "ha": "acre",
        "km/h": "mph", "mph": "km/h", "m/s": "km/h", "kn": "km/h",
        "kj": "kcal", "kcal": "kj", "c": "f", "f": "c", "k": "c",
    ]

    // Cities the system time zone list doesn't name. Extend in the config: city leeds = Europe/London
    static var cities: [String: String] = builtInCities
    static let builtInCities: [String: String] = [
        "edinburgh": "Europe/London", "glasgow": "Europe/London", "manchester": "Europe/London", "cardiff": "Europe/London",
        "uk": "Europe/London", "scotland": "Europe/London", "england": "Europe/London",
        "taiwan": "Asia/Taipei", "台北": "Asia/Taipei", "台灣": "Asia/Taipei", "japan": "Asia/Tokyo", "osaka": "Asia/Tokyo",
        "kyoto": "Asia/Tokyo", "korea": "Asia/Seoul", "beijing": "Asia/Shanghai", "shenzhen": "Asia/Shanghai",
        "mumbai": "Asia/Kolkata", "delhi": "Asia/Kolkata", "bangalore": "Asia/Kolkata", "bengaluru": "Asia/Kolkata",
        "india": "Asia/Kolkata", "hanoi": "Asia/Ho_Chi_Minh", "barcelona": "Europe/Madrid", "spain": "Europe/Madrid",
        "munich": "Europe/Berlin", "hamburg": "Europe/Berlin", "frankfurt": "Europe/Berlin", "germany": "Europe/Berlin",
        "france": "Europe/Paris", "milan": "Europe/Rome", "geneva": "Europe/Zurich",
        "san francisco": "America/Los_Angeles", "sf": "America/Los_Angeles", "santa clara": "America/Los_Angeles",
        "san jose": "America/Los_Angeles", "seattle": "America/Los_Angeles", "california": "America/Los_Angeles",
        "la": "America/Los_Angeles", "austin": "America/Chicago", "houston": "America/Chicago", "dallas": "America/Chicago",
        "boston": "America/New_York", "washington": "America/New_York", "miami": "America/New_York",
        "nyc": "America/New_York", "utc": "UTC", "gmt": "UTC",
        "pt": "America/Los_Angeles", "et": "America/New_York", "cet": "Europe/Paris",
    ]

    static func answers(_ raw: String, now: Date = Date(), home: TimeZone = .current) -> [Answer] {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return [] }
        // "5 pt" is pints, not 5 o'clock Pacific: a bare number tries units first.
        let clock = q.range(of: #"^(now\b|\d{1,2}:|\d{1,2}\s*(am|pm)\b)"#, options: [.regularExpression, .caseInsensitive]) != nil
        let units = clock ? [] : unitAnswer(q)
        return units.isEmpty ? timeAnswers(q.lowercased(), now: now, home: home) : units
    }

    // MARK: units

    private static func lookup(_ words: [String]) -> (String, String, Double)? {
        let s = words.joined(separator: " ")
        for key in [s, s.lowercased()] { if let v = table[key] { return (s, v.0, v.1) } }
        return nil
    }

    private static func unitAnswer(_ q: String) -> [Answer] {
        guard let r = q.range(of: #"^[-+]?[0-9][0-9,]*(\.[0-9]+)?|^[-+]?\.[0-9]+"#, options: .regularExpression),
              let n = Double(q[r].replacingOccurrences(of: ",", with: "")) else { return [] }
        let words = q[r.upperBound...].split(separator: " ").map(String.init)
        if words.isEmpty { return [] }
        for i in stride(from: 1, to: words.count, by: 1) {
            guard let a = lookup(Array(words[..<i])) else { continue }
            var rest = Array(words[i...])
            if rest.count > 1, ["in", "to", "as", "=", "->"].contains(rest[0].lowercased()) { rest.removeFirst() }
            if let b = lookup(rest), a.1 == b.1 { return [result(n, a, b)] }
        }
        guard let a = lookup(words) else { return [] }
        // Partner by name, or by any alias with the same dimension and factor.
        let p = partner[a.0.lowercased()] ?? partner.first { table[$0.key]?.0 == a.1 && table[$0.key]?.1 == a.2 }?.value
        guard let p = p, let b = lookup([p]) else { return [] }
        return [result(n, a, b)]
    }

    private static func result(_ n: Double, _ a: (String, String, Double), _ b: (String, String, Double)) -> Answer {
        let v: Double
        if a.1 == "temp" {
            let c = a.2 == 0 ? n : a.2 == 1 ? (n - 32) / 1.8 : n - 273.15
            v = b.2 == 0 ? c : b.2 == 1 ? c * 1.8 + 32 : c + 273.15
        } else { v = n * a.2 / b.2 }
        let s = format(v)
        return Answer(text: "\(s) \(b.0)", copy: s)
    }

    static func format(_ v: Double) -> String {
        if v == 0 { return "0" }
        let digits = max(0, min(10, 5 - Int(floor(log10(abs(v))))))
        var s = String(format: "%.\(digits)f", v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s == "-0" ? "0" : s
    }

    // MARK: time zones

    static func zone(_ name: String) -> TimeZone? {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { return nil }
        if let id = cities[n] { return TimeZone(identifier: id) }
        let key = n.replacingOccurrences(of: " ", with: "_")
        let id = TimeZone.knownTimeZoneIdentifiers.first {
            let l = $0.lowercased()
            return l == key || l.hasSuffix("/" + key)
        }
        return id.flatMap { TimeZone(identifier: $0) }
    }

    private static func timeAnswers(_ q: String, now: Date, home: TimeZone) -> [Answer] {
        let ns = q as NSString
        let re = try! NSRegularExpression(pattern: #"^(?:(now)|(\d{1,2})(?::(\d{2}))?\s*(am|pm)?)\s+(.+)$"#)
        guard let m = re.firstMatch(in: q, range: NSRange(location: 0, length: ns.length)) else { return [] }
        func g(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : ns.substring(with: m.range(at: i)) }
        let isNow = g(1) != nil
        // A bare "11 edinburgh" is allowed; unit names are never city names, so units still fall through.
        var words = g(5)!.split(separator: " ").map(String.init).filter { $0 != "time" }
        if let f = words.first, ["in", "to", "at", "from"].contains(f), words.count > 1 { words.removeFirst() }

        var h = Int(g(2) ?? "0")!, min = Int(g(3) ?? "0")!
        if let ap = g(4) {
            guard (1...12).contains(h) else { return [] }
            h = h % 12 + (ap == "pm" ? 12 : 0)
        }
        guard h < 24, min < 60 else { return [] }

        func line(_ from: TimeZone, _ fromName: String, _ to: TimeZone, _ toName: String) -> Answer? {
            var cal = Calendar(identifier: .gregorian); cal.timeZone = from
            var date = now
            if !isNow {
                var c = cal.dateComponents([.year, .month, .day], from: now)
                c.hour = h; c.minute = min
                guard let d = cal.date(from: c) else { return nil }
                date = d
            }
            func clock(_ z: TimeZone) -> (String, Int) {
                var k = Calendar(identifier: .gregorian); k.timeZone = z
                let c = k.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                var u = Calendar(identifier: .gregorian); u.timeZone = TimeZone(identifier: "UTC")!
                let day = u.date(from: DateComponents(year: c.year, month: c.month, day: c.day))!
                return (String(format: "%02d:%02d", c.hour!, c.minute!), Int((day.timeIntervalSince1970 / 86400).rounded()))
            }
            let a = clock(from), b = clock(to)
            let shift = b.1 == a.1 ? "" : b.1 > a.1 ? " (next day)" : " (previous day)"
            return Answer(text: "\(a.0) \(fromName) = \(b.0) \(toName)\(shift)", copy: b.0, kind: .time)
        }

        // "11:00 edinburgh to tokyo"
        if let i = words.firstIndex(where: { ["to", "in"].contains($0) }), i > 0, i < words.count - 1 {
            let a = words[..<i].joined(separator: " "), b = words[(i + 1)...].joined(separator: " ")
            guard let za = zone(a), let zb = zone(b) else { return [] }
            return [line(za, a.capitalized, zb, b.capitalized)].compactMap { $0 }
        }
        // One city: "11:00 edinburgh" can mean either direction, so show both.
        let name = words.joined(separator: " ")
        guard let z = zone(name) else { return [] }
        let there = line(home, "here", z, name.capitalized)
        return (isNow ? [there] : [there, line(z, name.capitalized, home, "here")]).compactMap { $0 }
    }
}
