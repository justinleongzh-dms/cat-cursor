// The start of the program. "--icon file.png" only draws the app's icon, for install.sh.

import AppKit
import UniformTypeIdentifiers

if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--icon" {
    let file = URL(fileURLWithPath: CommandLine.arguments[2]) as CFURL
    let picture = CGImageDestinationCreateWithURL(file, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(picture, drawFace(coatNamed("Tangle"), pixels: 1024), nil)
    exit(CGImageDestinationFinalize(picture) ? 0 : 1)
}

if CommandLine.arguments.contains("--hide-pointer") { runPointerHelper() }

// A cat is already on the screen: open its settings instead
let me = NSRunningApplication.current
let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "none").filter { $0 != me }
if !others.isEmpty {
    DistributedNotificationCenter.default().postNotificationName(OPEN_SETTINGS, object: nil, userInfo: nil, deliverImmediately: true)
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)          // no icon in the Dock
let catApp = CatApp()
app.delegate = catApp
app.run()
