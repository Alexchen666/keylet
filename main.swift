import AppKit

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }   // main.swift already runs on the main thread
app.delegate = delegate
app.setActivationPolicy(.accessory)   // no Dock icon
app.run()
