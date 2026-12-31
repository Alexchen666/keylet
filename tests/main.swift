import Carbon.HIToolbox
import Foundation

var failures = 0, count = 0
func check<T: Equatable>(_ name: String, _ got: T, _ want: T) {
    count += 1
    if got != want { failures += 1; print("FAIL \(name)\n  got  \(got)\n  want \(want)") }
}

// MARK: conversion and time parsing
let taipei = TimeZone(identifier: "Asia/Taipei")!
let winter = Date(timeIntervalSince1970: 1_797_746_400)   // 2026-12-20 06:00 UTC
func convert(_ q: String) -> [String] { Converter.answers(q, now: winter, home: taipei).map { $0.text } }
check("default partner", convert("5 mi"), ["8.04672 km"])
check("explicit target", convert("5 kg to lb"), ["11.0231 lb"])
check("temperature", convert("70 f"), ["21.1111 c"])
check("Chinese unit", convert("10 坪"), ["33.0579 sqm"])
check("one city shows both directions", convert("11:00 edinburgh"),
      ["11:00 here = 03:00 Edinburgh", "11:00 Edinburgh = 19:00 here"])
check("two cities", convert("9am sf to taipei"), ["09:00 Sf = 01:00 Taipei (next day)"])
check("plain text is not a conversion", convert("safari"), [])

// MARK: app search
func entry(_ title: String, _ others: String...) -> AppEntry {
    AppEntry(path: "/Applications/\(title).app", title: title, names: [title] + others)
}
let sample = [entry("Messages", "訊息", "信息"), entry("Notes", "備忘錄", "备忘录"), entry("Safari"), entry("System Settings", "系統設定"),
              entry("Visual Studio Code"), entry("Voice Notes Pro"), entry("Pokémon"), entry("Keynote")]
func find(_ q: String) -> [String] { Search.apps(q, in: sample).map { $0.title } }
check("prefix, ignoring case", find("SAF"), ["Safari"])
check("traditional Chinese name", find("備忘"), ["Notes"])
check("simplified Chinese name", find("备忘"), ["Notes"])
check("start of a later word", find("settings"), ["System Settings"])
check("initials", find("vsc"), ["Visual Studio Code"])
check("letters in order", find("sfri"), ["Safari"])
check("accents are ignored", find("pokemon"), ["Pokémon"])
check("start of a word beats mid-word", find("sa"), ["Safari", "Messages"])
check("no match", find("zzz"), [])
check("blank query", find("  "), [])
check("a start-of-name match, then alphabetical", find("note"), ["Notes", "Voice Notes Pro", "Keynote"])
let trucks = [entry("American Truck Simulator"), entry("Safari")]
check("start of the name breaks ties", Search.apps("s", in: trucks).map { $0.title }, ["Safari", "American Truck Simulator"])
check("result limit", Search.apps("s", in: sample, limit: 2).count, 2)

func alias(_ q: String, limit: Int = 5) -> [String] {
    Search.apps(q, in: sample, aliases: ["s": "/Applications/Keynote.app", "x": "/Applications/Gone.app"], limit: limit).map { $0.title }
}
check("an alias comes first, even with no match", Array(alias("S").prefix(2)), ["Keynote", "Safari"])
check("an alias counts towards the limit", alias("s", limit: 2), ["Keynote", "Safari"])
check("an aliased app is listed once", Search.apps("k", in: sample, aliases: ["k": "/Applications/Keynote.app"]).filter { $0.title == "Keynote" }.count, 1)
check("an alias must match in full", alias("sa").first, "Safari")
check("an alias to a missing app is skipped", alias("x"), [])

// MARK: what the palette shows
check("the palette uses aliases", Search.items("s", apps: sample, aliases: ["s": "/Applications/Keynote.app"]).first, .app(sample[7]))
check("a conversion shows only answers", Search.items("5 mi", apps: sample), [.answer(Answer(text: "8.04672 km", copy: "8.04672"))])
check("other text shows apps", Search.items("saf", apps: sample), [.app(sample[2])])
check("text wants a definition", Search.wantsDefinition("saf", items: [.app(sample[2])]), true)
check("a conversion doesn't", Search.wantsDefinition("5 mi", items: [.answer(Answer(text: "", copy: ""))]), false)
check("blank text doesn't", Search.wantsDefinition(" ", items: []), false)

// MARK: hotkeys and window layouts
func keys(_ combo: String) -> [Int]? { Hotkeys.parse(combo).map { [Int($0.0), Int($0.1)] } }
check("cmd+space", keys("cmd+space"), [kVK_Space, cmdKey])
check("fn is its own modifier", keys("fn+ctrl+c"), [kVK_ANSI_C, controlKey | kEventKeyModifierFnMask])
check("fn+left is Home on a real keyboard", keys("fn+ctrl+left"), [kVK_Home, controlKey])
check("fn+right is End", keys("fn+ctrl+right"), [kVK_End, controlKey])
check("fn+up is Page Up", keys("fn+ctrl+up"), [kVK_PageUp, controlKey])
check("fn+down is Page Down", keys("fn+ctrl+down"), [kVK_PageDown, controlKey])
check("arrows without fn are unchanged", keys("ctrl+opt+left"), [kVK_LeftArrow, controlKey | optionKey])
check("a key needs a modifier", keys("c"), nil)

let small = CGRect(x: 0, y: 30, width: 1000, height: 800), big = CGRect(x: 100, y: 0, width: 3025, height: 1900)
check("right half", Layout.frame("right", in: small), CGRect(x: 500, y: 30, width: 500, height: 800))
check("reasonable is 60%, centred", Layout.frame("reasonable", in: small), CGRect(x: 200, y: 190, width: 600, height: 480))
check("reasonable stops at 1025 x 900", Layout.frame("reasonable", in: big), CGRect(x: 1100, y: 500, width: 1025, height: 900))
check("unknown layout", Layout.frame("sideways", in: small), nil)

// MARK: clipboard history
let day: TimeInterval = 86400
var clips = ClipHistory()
for (i, t) in ["one", "two", "three", "one"].enumerated() { _ = clips.add(t, now: winter + Double(i)) }
check("newest first, and a repeat moves to the top", clips.clips.map { $0.text }, ["one", "three", "two"])
check("a repeat gets the new date", clips.clips.first?.date, winter + 3)
check("blank text is ignored", clips.add(" \n", now: winter), false)
check("huge text is ignored", clips.add(String(repeating: "x", count: 1_000_001), now: winter), false)
check("text is kept exactly", { var h = ClipHistory(); _ = h.add("  a\n", now: winter); return h.clips.first?.text ?? "" }(), "  a\n")
check("filter ignores case and accents", { var h = ClipHistory(); _ = h.add("Café 台北", now: winter); _ = h.add("tea", now: winter); return h.matching("CAFE").map { $0.text } }(), ["Café 台北"])
check("no filter shows everything", clips.matching("").count, 3)
for i in 0..<250 { _ = clips.add("item \(i)", now: winter + 10) }
check("only the latest 200 are kept", [clips.clips.count, clips.clips.firstIndex { $0.text == "item 50" } ?? -1], [200, 199])
var old = ClipHistory([Clip(text: "new", date: winter - 29 * day), Clip(text: "old", date: winter - 31 * day)])
check("prune reports a change", old.prune(now: winter), true)
check("items over 30 days old go", old.clips.map { $0.text }, ["new"])
check("nothing left to prune", old.prune(now: winter), false)

var limits = ClipLimits()
check("limits without config lines", limits, ClipLimits(items: 200, days: 30))
check("set items", limits.set("items", to: "100"), nil)
check("set days", limits.set("days", to: "7"), nil)
check("both are set", limits, ClipLimits(items: 100, days: 7))
for bad in ["0", "-1", "1001", "7 days", ""] { check("items rejects '\(bad)'", limits.set("items", to: bad), "history items must be a whole number from 1 to 1000") }
check("days has its own maximum", limits.set("days", to: "366"), "history days must be a whole number from 1 to 365")
check("unknown setting", limits.set("weeks", to: "1"), "no history setting called weeks")
check("a bad value changes nothing", limits, ClipLimits(items: 100, days: 7))
var limited = ClipHistory((0..<150).map { Clip(text: "\($0)", date: winter - Double($0) * day / 10) })
limited.limits = ClipLimits(items: 100, days: 30)
check("a lower item limit trims what's there", [limited.prune(now: winter) ? 1 : 0, limited.clips.count], [1, 100])
limited.limits = ClipLimits(items: 100, days: 7)
_ = limited.prune(now: winter)
check("so does a lower day limit", limited.clips.count, 71)
check("the newest are kept", limited.clips.first?.text, "0")
limited.clear()
check("clearing empties it but keeps the limits", [limited.clips.count, limited.limits.items, limited.limits.days], [0, 100, 7])
for i in 0..<101 { _ = limited.add("n\(i)", now: winter) }
check("adding respects the limit", limited.clips.count, 100)

var removing = ClipHistory(["a", "b", "c"].map { Clip(text: $0, date: winter) })
removing.remove(Clip(text: "b", date: winter))
check("removing one entry leaves the rest in order", removing.clips.map { $0.text }, ["a", "c"])
removing.remove(Clip(text: "gone", date: winter))
check("removing a missing entry does nothing", removing.clips.count, 2)

let plain = "public.utf8-plain-text"
check("plain text is accepted", ClipHistory.accepts([plain]), true)
check("text with a picture of itself is accepted (Excel)", ClipHistory.accepts(["com.microsoft.x", plain, "public.png"]), true)
check("images are ignored", ClipHistory.accepts(["public.tiff", plain]), false)
check("files are ignored", ClipHistory.accepts(["public.file-url", plain]), false)
check("passwords are ignored", ClipHistory.accepts([plain, "org.nspasteboard.ConcealedType"]), false)
check("transient items are ignored", ClipHistory.accepts([plain, "org.nspasteboard.TransientType"]), false)
check("no text at all", ClipHistory.accepts(["public.html"]), false)

let dir = FileManager.default.temporaryDirectory.appendingPathComponent("keylet-test-\(UUID().uuidString)")
let file = dir.appendingPathComponent("clipboard.json").path
check("no file yet", ClipFile.load(from: dir), [])
try? ClipFile.save([Clip(text: "first", date: winter)], in: dir)
try? ClipFile.save([Clip(text: "私 \"q\"", date: winter)], in: dir)
check("saved and loaded", ClipFile.load(from: dir), [Clip(text: "私 \"q\"", date: winter)])
check("only I can read the file", (try? FileManager.default.attributesOfItem(atPath: file))?[.posixPermissions] as? Int, 0o600)
check("no temporary file is left", try? FileManager.default.contentsOfDirectory(atPath: dir.path), ["clipboard.json"])
check("excluded from backups", try? dir.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
ClipFile.clear(in: dir)
check("clear removes the file", FileManager.default.fileExists(atPath: file), false)
try? FileManager.default.removeItem(at: dir)

func typed(_ q: String, _ apps: [AppEntry] = sample) -> [PaletteItem] { Search.items(q, apps: apps) }
check("commands are found by name", ["edit", "reload config", "quit"].map { typed($0).first }, [.command(.editConfig), .command(.reloadConfig), .command(.quit)])
check("or by a later word", typed("config"), [.command(.editConfig), .command(.reloadConfig)])
check("one letter shows only apps", typed("q"), [])
check("loose matches don't show commands", typed("qt"), [])
let quick = entry("QuickTime Player")
check("an equally good app comes before Quit", typed("qui", [quick]), [.app(quick), .command(.quit)])

// MARK: what each entry is
check("units", Converter.answers("5 mi").first?.kind, .unit)
check("times", Converter.answers("11:00 edinburgh").first?.kind, .time)
let withSource = Data(#"[{"text":"a","date":0,"source":"com.apple.Safari"}]"#.utf8)
let resaved = (try? JSONDecoder().decode([Clip].self, from: withSource)).flatMap { try? JSONEncoder().encode($0) }
check("the history file never records the app", resaved.map { String(decoding: $0, as: UTF8.self).contains("Safari") }, false)

// MARK: currency
func json(_ rows: String...) -> Data {
    Data("[\(rows.map { r in let p = r.split(separator: " "); return "{\"date\":\"\(p[0])\",\"base\":\"USD\",\"quote\":\"\(p[1])\",\"rate\":\(p[2])}" }.joined(separator: ","))]".utf8)
}
let rates = Rates(json("2026-12-28 USD 1.0", "2026-12-27 TWD 32", "2026-12-28 JPY 160", "2026-12-28 EUR 0.8", "2026-12-28 GBP 0.5", "2026-12-26 BTC 0.00001", "2026-12-27 CUP 24"))
func money(_ q: String) -> String? { rates?.answer(q)?.text }
check("to TWD by default", money("100 usd"), "100 USD = 3200.00 TWD (rate from 2026-12-27)")
check("to a named currency", money("100 usd to jpy"), "100 USD = 16000.00 JPY (rate from 2026-12-28)")
check("no 'to' needed, neither side USD", money("50 eur gbp"), "50 EUR = 31.25 GBP (rate from 2026-12-28)")
check("shows the older of two dates", money("50 eur twd"), "50 EUR = 2000.00 TWD (rate from 2026-12-27)")
check("TWD goes to USD by default", money("64 twd"), "64 TWD = 2.00 USD (rate from 2026-12-27)")
check("commas, capitals, no space", money("1,000USD"), "1000 USD = 32000.00 TWD (rate from 2026-12-27)")
check("half-typed 'to'", money("100 usd to"), "100 USD = 3200.00 TWD (rate from 2026-12-27)")
check("small results keep their digits", money("5 usd btc"), "5 USD = 0.00005 BTC (rate from 2026-12-26)")
check("copies just the number", rates?.answer("100 usd")?.copy, "3200.00")
check("unknown currency", money("100 abc"), nil)
check("no amount", money("usd"), nil)
check("bad data is rejected", Rates(Data("{\"message\":\"oops\"}".utf8)) == nil, true)
check("empty data is rejected", Rates(Data("[]".utf8)) == nil, true)
check("never fetched", Rates.isDue(last: nil, now: winter), true)
check("fetched 23 hours ago", Rates.isDue(last: winter - 23 * 3600, now: winter), false)
check("fetched 25 hours ago", Rates.isDue(last: winter - 25 * 3600, now: winter), true)
check("palette shows currency", Search.items("100 usd", apps: sample, rates: rates), [.answer(Answer(text: "100 USD = 3200.00 TWD (rate from 2026-12-27)", copy: "3200.00", kind: .currency))])
check("5 cup is cups, not Cuban pesos", Search.items("5 cup", apps: sample, rates: rates), [.answer(Answer(text: "1182.94 ml", copy: "1182.94"))])

// MARK: mouse scrolling
// (continuous, phase, momentum) as logged from an MX Master 3S and a built-in trackpad
check("a wheel is a mouse", Scroll.isMouse(continuous: 0, phase: 0, momentum: 0), true)
check("smooth scrolling without phases is a mouse", Scroll.isMouse(continuous: 1, phase: 0, momentum: 0), true)
for (phase, momentum) in [(128, 0), (1, 0), (2, 0), (4, 0), (8, 0), (0, 1), (0, 2), (0, 3)] as [(Int64, Int64)] {
    check("trackpad phase \(phase), momentum \(momentum)", Scroll.isMouse(continuous: 1, phase: phase, momentum: momentum), false)
}

let vertical: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1]
let sideways: [CGEventField] = [.scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2]
/// A real event with the deltas logged from the mouse: line, point, fixed-point.
func scrolled(_ deltas: [Double] = [-9, -95, -9.5], continuous: Int64 = 0, _ change: (CGEvent) -> Void) -> [[Double]] {
    let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0)!
    for axis in [vertical, sideways] { for (f, v) in zip(axis, deltas) { e.setDoubleValueField(f, value: v) } }
    e.setIntegerValueField(.scrollWheelEventIsContinuous, value: continuous)
    change(e)
    return [vertical, sideways].map { $0.map { e.getDoubleValueField($0) } }
}
check("the test event holds what we set", scrolled { _ in }, [[-9, -95, -9.5], [-9, -95, -9.5]])
check("all three vertical deltas flip, horizontal stays", scrolled { Scroll.reverse($0, horizontal: false) }, [[9, 95, 9.5], [-9, -95, -9.5]])
check("horizontal flips too when asked", scrolled { Scroll.reverse($0, horizontal: true) }, [[9, 95, 9.5], [9, 95, 9.5]])

// 0.125 and 0.5 because the fixed-point field holds them exactly
check("a slow notch rises to the minimum, horizontal stays", scrolled([0, 1, 0.125]) { Scroll.raise($0, to: 1) }, [[1, 10, 1], [0, 1, 0.125]])
check("a slow notch keeps its direction", scrolled([-1, -1, -0.125]) { Scroll.raise($0, to: 2.5) }[0], [-2, -25, -2.5])
check("a minimum under one line", scrolled([1, 1, 0.125]) { Scroll.raise($0, to: 0.5) }[0], [1, 5, 0.5])
check("a fast notch is unchanged", scrolled { Scroll.raise($0, to: 3) }[0], [-9, -95, -9.5])
check("no minimum, no change", scrolled([0, 1, 0.125]) { Scroll.raise($0, to: 0) }[0], [0, 1, 0.125])
check("no movement stays still", scrolled([0, 0, 0]) { Scroll.raise($0, to: 1) }[0], [0, 0, 0])
check("smooth scrolling is not raised", scrolled([0, 1, 0.125], continuous: 1) { Scroll.raise($0, to: 1) }[0], [0, 1, 0.125])
check("reversed and raised", scrolled([0, 1, 0.125]) { Scroll.reverse($0, horizontal: false); Scroll.raise($0, to: 1) }[0], [-1, -10, -1])

var scrolling = ScrollSettings()
check("off by default", scrolling, ScrollSettings(reverse: false, horizontal: false))
check("turn on", scrolling.set("reverse", to: "on"), nil)
check("only vertical", scrolling, ScrollSettings(reverse: true, horizontal: false))
_ = scrolling.set("horizontal", to: "on")
check("horizontal too", scrolling, ScrollSettings(reverse: true, horizontal: true))
_ = scrolling.set("reverse", to: "off")
check("turn off", scrolling.reverse, false)
check("must be on or off", scrolling.set("reverse", to: "yes"), "scroll reverse must be on or off")
check("unknown scroll setting", scrolling.set("speed", to: "on"), "no scroll setting called speed")
check("nothing to do", scrolling.active, false)
check("set a minimum", scrolling.set("minimum", to: "1.5"), nil)
check("minimum is kept", scrolling.minimum, 1.5)
check("a minimum works without reverse", scrolling.active, true)
for bad in ["-1", "11", "on", "nan", ""] {
    check("minimum \(bad)", scrolling.set("minimum", to: bad), "scroll minimum must be a number from 0 to 10")
}
check("a bad minimum changes nothing", scrolling.minimum, 1.5)
_ = scrolling.set("minimum", to: "0")
check("0 turns the minimum off", scrolling.active, false)
check("its state is found in the palette", typed("scroll"), [.command(.mouseScrolling)])

// MARK: calculator
func calc(_ q: String) -> String? { Calculator.value(q).map(Calculator.format) }
for (q, want) in [
    ("(1200 + 350) * 1.05", "1627.5"), ("1,200+1", "1201"), ("6 × 7 ÷ 2", "21"), ("5/2", "2.5"), (".5+1", "1.5"),
    ("2+3*4", "14"), ("10-3-2", "5"), ("-2^2", "-4"), ("2^3^2", "512"), ("2^-1", "0.5"), ("3--2", "5"),
    ("15% * 80", "12"), ("200 + 10%", "220"), ("200 - 10%", "180"), ("100 + 10% * 2", "100.2"),
    ("sqrt(16)", "4"), ("SQRT(16)+1", "5"), ("cbrt(27)", "3"), ("log(1000)", "3"), ("log2(8)", "3"), ("ln(e)", "1"), ("exp(0)", "1"),
    ("sin(30°)", "0.5"), ("cos(60°)", "0.5"), ("tan(45°)", "1"), ("sin(pi)", "0"), ("sin(180°)", "0"), ("cos(90°)", "0"),
    ("asin(1)*2", "3.14159265358979"), ("acos(1)", "0"), ("atan(0)", "0"), ("2*π", "6.28318530717959"),
    ("abs(-3)", "3"), ("round(2.5)", "3"), ("floor(-1.5)", "-2"), ("ceil(1.2)", "2"),
    ("0.1+0.2", "0.3"), ("123456.78 + 1", "123457.78"), ("1234.1 - 1234", "0.1"), ("1/100000", "0.00001"), ("0*-1", "0"),
    ("2^100", "1.26765060022823e+30"), ("（1＋2）×3", "9"), ("5 − 3", "2"), ("5+3=", "8"),
] { check("calculate \(q)", calc(q), want) }
for q in ["", "5", "-5", "15%", "pi", "log", "(5)", "5+", "(1+2", "1+2)", "sqrt 16", "sqrt()", "2pi", "1/0", "sqrt(-1)", "log(0)",
          "tan(90°)", "asin(2)", "10^999", "1.2.3+1", "1,5 + 1", "foo(2)", "5 % 3", "7-zip"] {
    check("no answer for '\(q)'", calc(q), nil)
}
check("deep brackets don't crash", calc(String(repeating: "(", count: 100_000) + "1+1"), nil)
check("nor do many minus signs", calc(String(repeating: "-", count: 100_000) + "1"), nil)
check("a long sum still works", calc(Array(repeating: "1", count: 5000).joined(separator: "+")), "5000")
check("palette shows a sum", Search.items("2+3", apps: sample, rates: rates), [.answer(Answer(text: "= 5", copy: "5", kind: .sum))])
check("a sum wants no definition", Search.wantsDefinition("2+3", items: Search.items("2+3", apps: sample)), false)
check("units come before sums", Search.items("5 mi", apps: sample).first, .answer(Answer(text: "8.04672 km", copy: "8.04672")))
let named = [entry("7-Zip"), entry("Pi"), entry("Logger")]
for (q, i) in [("7-zip", 0), ("pi", 1), ("log", 2)] { check("\(q) still finds its app", typed(q, named).first, .app(named[i])) }
for (q, want) in [("ceil(1.1*100)", "110"), ("floor(4.35*100)", "435"), ("floor(1000^(1/3))", "10"), ("round(1.005*100)/100", "1.01"),
                  ("floor(9007199254740991)", "9.00719925474099e+15"), ("floor(2.999)", "2")] {
    check("rounding ignores binary noise: \(q)", calc(q), want)
}
for (q, want) in [("1735689600123457-1735689600123450", "7"), ("9007199254740991-9007199254740990", "1"), ("0.1*3-0.3", "0")] {
    check("subtracting keeps whole numbers exact: \(q)", calc(q), want)
}

print("\(count - failures)/\(count) passed")
exit(failures == 0 ? 0 : 1)
