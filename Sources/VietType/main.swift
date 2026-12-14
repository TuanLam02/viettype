import Cocoa

// App chỉ có biểu tượng trên thanh menu, không hiện trên Dock.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
