import Foundation

/// Where a window goes: pure geometry, y runs downwards.
enum Layout {
    // x, y, width, height as fractions of the usable screen.
    private static let fractions: [String: CGRect] = [
        "left": CGRect(x: 0, y: 0, width: 0.5, height: 1), "right": CGRect(x: 0.5, y: 0, width: 0.5, height: 1),
        "top": CGRect(x: 0, y: 0, width: 1, height: 0.5), "bottom": CGRect(x: 0, y: 0.5, width: 1, height: 0.5),
        "topleft": CGRect(x: 0, y: 0, width: 0.5, height: 0.5), "topright": CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
        "bottomleft": CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5), "bottomright": CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
        "fill": CGRect(x: 0, y: 0, width: 1, height: 1), "center": CGRect(x: 0.15, y: 0.1, width: 0.7, height: 0.8),
    ]

    static func frame(_ name: String, in s: CGRect) -> CGRect? {
        if name == "reasonable" {   // 60% of the screen, but never huge on a big display
            let w = min(1025, s.width * 0.6), h = min(900, s.height * 0.6)
            return CGRect(x: s.midX - w / 2, y: s.midY - h / 2, width: w, height: h)
        }
        return fractions[name].map {
            CGRect(x: s.minX + s.width * $0.minX, y: s.minY + s.height * $0.minY, width: s.width * $0.width, height: s.height * $0.height)
        }
    }
}
