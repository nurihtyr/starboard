import AppKit

// Starboard has no main window. It lives in the menu bar and in glass panels on the desktop.
let application = NSApplication.shared
// Before the app starts, so that it never shows in the Dock, not even while it is launching.
application.setActivationPolicy(.accessory)
let delegate = AppDelegate()
application.delegate = delegate
application.run()
