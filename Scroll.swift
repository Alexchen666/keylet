import CoreGraphics

/// Mouse scrolling rules: which events to change, and how. No event tap here.
/// Config: "scroll reverse = on" and "scroll horizontal = off".
struct ScrollSettings: Equatable {
    var reverse = false, horizontal = false

    /// Returns an error message, or nil.
    mutating func set(_ name: String, to value: String) -> String? {
        let settings: [String: WritableKeyPath<ScrollSettings, Bool>] = ["reverse": \.reverse, "horizontal": \.horizontal]
        guard let path = settings[name] else { return "no scroll setting called \(name)" }
        guard ["on", "off"].contains(value) else { return "scroll \(name) must be on or off" }
        self[keyPath: path] = value == "on"
        return nil
    }
}

enum Scroll {
    /// A wheel isn't continuous. Vendor smooth scrolling is, but unlike a trackpad it has no phases.
    static func isMouse(continuous: Int64, phase: Int64, momentum: Int64) -> Bool {
        continuous == 0 || (phase == 0 && momentum == 0)
    }

    static func reverse(_ e: CGEvent, horizontal: Bool) {
        flip(e, .scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1)
        if horizontal { flip(e, .scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2) }
    }

    /// Reads everything first and writes the line delta first, because setting it can recalculate the other two.
    private static func flip(_ e: CGEvent, _ line: CGEventField, _ point: CGEventField, _ fixed: CGEventField) {
        let l = e.getIntegerValueField(line), p = e.getIntegerValueField(point), f = e.getDoubleValueField(fixed)
        e.setIntegerValueField(line, value: -l)
        e.setIntegerValueField(point, value: -p)
        e.setDoubleValueField(fixed, value: -f)
    }
}
