import CoreGraphics

/// Mouse scrolling rules: which events to change, and how. No event tap here.
/// Config: "scroll reverse = on", "scroll horizontal = off" and "scroll minimum = 1".
struct ScrollSettings: Equatable {
    var reverse = false, horizontal = false
    var minimum = 0.0   // lines per wheel notch; 0 is off

    /// Whether there is anything to change.
    var active: Bool { reverse || minimum > 0 }

    /// Returns an error message, or nil.
    mutating func set(_ name: String, to value: String) -> String? {
        if name == "minimum" {
            guard let lines = Double(value), (0...10).contains(lines) else { return "scroll minimum must be a number from 0 to 10" }
            minimum = lines
            return nil
        }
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

    /// Lifts a small vertical movement to a minimum number of lines, because macOS shrinks slow notches to about a tenth of one.
    /// Leaves smooth scrolling alone: it sends many events that are meant to be tiny.
    static func raise(_ e: CGEvent, to minimum: Double) {
        guard minimum > 0, e.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return }
        let lines = e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        guard lines != 0, abs(lines) < minimum else { return }
        let sign: Double = lines < 0 ? -1 : 1
        // At least 1, for apps that read only whole lines. A line is 10 points. Line delta first, as in flip.
        e.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64(sign * max(1, minimum.rounded(.down))))
        e.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(sign * max(1, (minimum * 10).rounded())))
        e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: sign * minimum)
    }

    /// Reads everything first and writes the line delta first, because setting it can recalculate the other two.
    private static func flip(_ e: CGEvent, _ line: CGEventField, _ point: CGEventField, _ fixed: CGEventField) {
        let l = e.getIntegerValueField(line), p = e.getIntegerValueField(point), f = e.getDoubleValueField(fixed)
        e.setIntegerValueField(line, value: -l)
        e.setIntegerValueField(point, value: -p)
        e.setDoubleValueField(fixed, value: -f)
    }
}
