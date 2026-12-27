import AppKit
import ApplicationServices

/// Press once to show an app, press again to hide it.
@MainActor
enum Apps {
    static func find(_ name: String) -> URL? {
        if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) { return u }
        let dirs = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities",
                    NSHomeDirectory() + "/Applications", "/System/Library/CoreServices", "/System/Cryptexes/App/System/Applications"]
        return dirs.map { URL(fileURLWithPath: "\($0)/\(name).app") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func toggle(_ url: URL) {
        let id = Bundle(url: url)?.bundleIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, id != nil, front.bundleIdentifier == id {
            front.hide()
        } else {
            open(url)
        }
    }

    static func open(_ url: URL) {
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

@MainActor
enum Windows {
    // x, y, width, height as fractions of the usable screen; y runs downwards.
    static let layouts: [String: CGRect] = [
        "left": CGRect(x: 0, y: 0, width: 0.5, height: 1), "right": CGRect(x: 0.5, y: 0, width: 0.5, height: 1),
        "top": CGRect(x: 0, y: 0, width: 1, height: 0.5), "bottom": CGRect(x: 0, y: 0.5, width: 1, height: 0.5),
        "topleft": CGRect(x: 0, y: 0, width: 0.5, height: 0.5), "topright": CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
        "bottomleft": CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5), "bottomright": CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
        "fill": CGRect(x: 0, y: 0, width: 1, height: 1), "center": CGRect(x: 0.15, y: 0.1, width: 0.7, height: 0.8),
    ]

    static func askForPermission() {
        let key = "AXTrustedCheckOptionPrompt"
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func apply(_ name: String) {
        guard AXIsProcessTrusted() else { askForPermission(); return }
        guard let f = layouts[name], let app = NSWorkspace.shared.frontmostApplication else { return }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &ref) == .success,
              let r = ref, CFGetTypeID(r) == AXUIElementGetTypeID() else { NSSound.beep(); return }
        let win = r as! AXUIElement
        guard let primary = NSScreen.screens.first, let current = frame(win) else { return }

        // Accessibility measures from the top-left of the primary screen; AppKit from its bottom-left.
        func flipped(_ s: CGRect) -> CGRect {
            CGRect(x: s.minX, y: primary.frame.height - s.maxY, width: s.width, height: s.height)
        }
        func overlap(_ s: NSScreen) -> CGFloat {
            let i = flipped(s.frame).intersection(current)
            return i.isNull ? 0 : i.width * i.height
        }
        let screen = NSScreen.screens.max { overlap($0) < overlap($1) } ?? primary
        let v = flipped(screen.visibleFrame)
        var pos = CGPoint(x: v.minX + v.width * f.minX, y: v.minY + v.height * f.minY)
        var size = CGSize(width: v.width * f.width, height: v.height * f.height)
        guard let p = AXValueCreate(.cgPoint, &pos), let s = AXValueCreate(.cgSize, &size) else { return }
        // Size, move, size again: some apps clamp the first resize to the old position.
        AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, s)
        AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, p)
        AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, s)
    }

    private static func frame(_ w: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &s) == .success,
              let pv = p, let sv = s else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(pv as! AXValue, .cgPoint, &point)
        AXValueGetValue(sv as! AXValue, .cgSize, &size)
        return CGRect(origin: point, size: size)
    }
}
