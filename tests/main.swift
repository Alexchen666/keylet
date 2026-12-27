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
func find(_ q: String, _ uses: [String: Int] = [:]) -> [String] {
    Search.apps(q, in: sample, uses: Dictionary(uniqueKeysWithValues: uses.map { ("/Applications/\($0.key).app", $0.value) })).map { $0.title }
}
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
check("ties are alphabetical", find("note"), ["Notes", "Voice Notes Pro", "Keynote"])
check("most-used first among equal matches", find("note", ["Voice Notes Pro": 3]), ["Voice Notes Pro", "Notes", "Keynote"])
check("exact name beats most-used", find("notes", ["Voice Notes Pro": 99]), ["Notes", "Voice Notes Pro"])
let trucks = [entry("American Truck Simulator"), entry("Safari")]
check("start of the name breaks ties", Search.apps("s", in: trucks, uses: [:]).map { $0.title }, ["Safari", "American Truck Simulator"])
check("but most-used still wins", Search.apps("s", in: trucks, uses: ["/Applications/American Truck Simulator.app": 1]).first?.title, "American Truck Simulator")
check("result limit", Search.apps("s", in: sample, uses: [:], limit: 2).count, 2)

// MARK: what the palette shows
check("a conversion shows only answers", Search.items("5 mi", apps: sample, uses: [:]), [.answer(text: "8.04672 km", copy: "8.04672")])
check("other text shows apps", Search.items("saf", apps: sample, uses: [:]), [.app(sample[2])])
check("text wants a definition", Search.wantsDefinition("saf", items: [.app(sample[2])]), true)
check("a conversion doesn't", Search.wantsDefinition("5 mi", items: [.answer(text: "", copy: "")]), false)
check("blank text doesn't", Search.wantsDefinition(" ", items: []), false)

print("\(count - failures)/\(count) passed")
exit(failures == 0 ? 0 : 1)
