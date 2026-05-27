import AppKit

// Register our custom document controller before the app launches.
// NSDocumentController.shared returns the first instance created,
// so this ensures our subclass is used throughout.
let _ = DocumentController()

let app = NSApplication.shared
app.setActivationPolicy(.regular)

let delegate = AppDelegate()
app.delegate = delegate

app.run()
