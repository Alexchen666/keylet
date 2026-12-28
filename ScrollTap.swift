import AppKit

/// Reverses the mouse wheel with an event tap that sees scroll events only, never keys or clicks.
@MainActor
final class ScrollTap {
    /// What the callback needs. The tap's thread keeps it alive for as long as the tap can fire.
    private final class Context: @unchecked Sendable {
        let horizontal: Bool
        var port: CFMachPort?   // set before the thread starts, then never changed
        init(horizontal: Bool) { self.horizontal = horizontal }
    }

    private(set) var settings = ScrollSettings()
    private var port: CFMachPort?
    private var timer: Timer?

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    var status: String {
        if !settings.reverse { return "Mouse scrolling: normal" }
        if !AXIsProcessTrusted() { return "Mouse scrolling: not reversed, needs Accessibility" }
        if port == nil { return "Mouse scrolling: not reversed, macOS refused" }
        return "Mouse scrolling: reversed" + (settings.horizontal ? ", horizontal too" : "")
    }

    func apply(_ new: ScrollSettings) {
        if new != settings { stop() }
        settings = new
        timer?.invalidate()
        timer = nil
        guard new.reverse else { return }
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        check()
        // Notices permission being granted or revoked, and a tap that macOS has switched off.
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func check() {
        guard settings.reverse, AXIsProcessTrusted() else { stop(); return }
        if let p = port, CFMachPortIsValid(p), CGEvent.tapIsEnabled(tap: p) { return }
        stop()
        start()
    }

    private func stop() {
        guard let p = port else { return }
        CGEvent.tapEnable(tap: p, enable: false)
        CFMachPortInvalidate(p)   // also ends the thread
        port = nil
    }

    private func start() {
        let context = Context(horizontal: settings.horizontal)
        guard let p = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: 1 << CGEventType.scrollWheel.rawValue, callback: ScrollTap.callback,
                                        userInfo: Unmanaged.passUnretained(context).toOpaque()) else { return }
        context.port = p
        port = p
        // A thread of its own, so nothing else Keylet does can hold up scrolling.
        let thread = Thread {
            guard let p = context.port else { return }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, p, 0), .defaultMode)
            withExtendedLifetime(context) {
                while CFMachPortIsValid(p) { CFRunLoopRunInMode(.defaultMode, 60, false) }
            }
        }
        thread.name = "keylet.scroll"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    nonisolated private static let callback: CGEventTapCallBack = { _, type, event, info in
        let context = Unmanaged<Context>.fromOpaque(info!).takeUnretainedValue()
        if type == .scrollWheel {
            if Scroll.isMouse(continuous: event.getIntegerValueField(.scrollWheelEventIsContinuous),
                              phase: event.getIntegerValueField(.scrollWheelEventScrollPhase),
                              momentum: event.getIntegerValueField(.scrollWheelEventMomentumPhase)) {
                Scroll.reverse(event, horizontal: context.horizontal)
            }
        } else if let p = context.port, AXIsProcessTrusted() {   // macOS switched us off; stay off if permission is gone
            CGEvent.tapEnable(tap: p, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }
}
