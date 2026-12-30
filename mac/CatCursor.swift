// Cat Cursor for Mac: a little cat that follows the mouse.
//
//   CatArt.swift      = the drawings
//   CatBrain.swift    = what the cat does and where it goes
//   CatPointer.swift  = hiding the normal pointer, and always giving it back
//   CatSettings.swift = the settings window
//   CatCursor.swift   = this file: shows the cat on the screen, and the icon in the menu bar
//
// What it reads: where the mouse is, and whether a mouse button was pressed. Not the keyboard, no internet.
// It needs no permissions in System Settings.

import AppKit
import Carbon.HIToolbox
import IOKit.pwr_mgt

let SIZES: [(String, Double)] = [("Tiny", 34), ("Small", 44), ("Medium", 60), ("Large", 84)]
let POINTERS = [("Red laser pointer", "laser"), ("Normal arrow", "arrow"), ("Only the pet", "cat")]
let ROOM: [String: (Double, Double)] = ["laser": (12, 12), "arrow": (4, 15), "cat": (0, 0)]   // on the pointer's left and right
let CAT_HEIGHT = 87.0            // the same height in steps of the drawing grid
let TILT_STEP = 14.0             // the cat leans in steps of this many degrees
let PICTURES_KEPT = 220          // when there are more, start collecting again
let LASER_SIZE = 32.0

let FAST_TICK = 1 / 90.0, CALM_TICK = 1 / 30.0       // seconds between pictures
let OPEN_SETTINGS = Notification.Name("CatCursorOpenSettings")
let SLIDESHOW_APPS = ["com.microsoft.Powerpoint", "com.apple.iWork.Keynote", "com.apple.Keynote"]

/// Everything I can choose.
struct Look: Equatable {
    var coat = "Tangle"
    var eyes = "Round"
    var size = 44.0
    var pointer = "laser"        // or "arrow", or "cat" for only the cat

    static func load() -> Look {
        let saved = UserDefaults.standard
        var look = Look()
        if let coat = saved.string(forKey: "coat"), COATS.contains(where: { $0.name == coat }) { look.coat = coat }
        if let eyes = saved.string(forKey: "eyes"), EYES.contains(where: { $0.name == eyes }) { look.eyes = eyes }
        if SIZES.contains(where: { $0.1 == saved.double(forKey: "size") }) { look.size = saved.double(forKey: "size") }
        if let pointer = saved.string(forKey: "pointer"), POINTERS.contains(where: { $0.1 == pointer }) { look.pointer = pointer }
        return look
    }

    func save() {
        let saved = UserDefaults.standard
        saved.set(coat, forKey: "coat")
        saved.set(eyes, forKey: "eyes")
        saved.set(size, forKey: "size")
        saved.set(pointer, forKey: "pointer")
    }
}


// ---------- Start with the Mac ----------

/// A small file in my Library that tells the Mac to start the cat when I log in.
enum StartWithMac {
    static let name = Bundle.main.bundleIdentifier ?? "CatCursor"
    static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(name).plist")

    static var isOn: Bool {
        get { FileManager.default.fileExists(atPath: file.path) }
        set {
            if !newValue {
                try? FileManager.default.removeItem(at: file)
                return
            }
            let job: [String: Any] = ["Label": name, "ProgramArguments": [Bundle.main.executablePath!, "--quiet"], "RunAtLoad": true,
                                      "LimitLoadToSessionType": "Aqua", "ProcessType": "Interactive"]
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0).write(to: file)
        }
    }
}


// ---------- A see-through window with one picture in it ----------

final class PictureWindow: NSWindow {
    private var shown: CGImage?

    init(level: Int) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true            // clicks go through it
        isReleasedWhenClosed = false
        animationBehavior = .none
        self.level = NSWindow.Level(level)   // above other windows, menus and the Dock
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        contentView!.wantsLayer = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }

    /// left and top are measured from the top left corner of the main screen.
    func show(_ picture: CGImage, left: Double, top: Double, sharpness: Double) {
        let width = Double(picture.width) / sharpness, height = Double(picture.height) / sharpness
        let x = (left * sharpness).rounded() / sharpness
        let y = ((mainScreenHeight() - top - height) * sharpness).rounded() / sharpness
        let place = NSRect(x: x, y: y, width: width, height: height)
        if place.size != frame.size { setFrame(place, display: false) } else if place.origin != frame.origin { setFrameOrigin(place.origin) }
        if picture !== shown {
            shown = picture
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            contentView!.layer!.contentsScale = sharpness
            contentView!.layer!.contents = picture
            CATransaction.commit()
        }
        if !isVisible { orderFrontRegardless() }
    }

    func hide() {
        if isVisible { orderOut(nil) }
    }
}


// ---------- The mouse and the screens ----------
// The Mac measures from the bottom left corner of the main screen, the cat's brain from the top left.

func mainScreenHeight() -> Double { Double(NSScreen.screens.first?.frame.height ?? 0) }

func mousePosition() -> Point {
    let mouse = NSEvent.mouseLocation
    return Point(mouse.x, mainScreenHeight() - mouse.y)
}

/// The screen this spot is on, or the nearest one.
func screenAt(_ spot: Point) -> NSScreen? {
    let x = spot.x, y = mainScreenHeight() - spot.y
    func away(_ s: NSScreen) -> Double {
        hypot(max(s.frame.minX - x, 0, x - s.frame.maxX), max(s.frame.minY - y, 0, y - s.frame.maxY))
    }
    return NSScreen.screens.min { away($0) < away($1) }
}

func edges(_ screen: NSScreen) -> Edges {
    let f = screen.frame, height = mainScreenHeight()
    return Edges(left: f.minX, top: height - f.maxY, right: f.maxX, bottom: height - f.minY)
}

/// How often a mouse button was pressed since the Mac started.
func pressCount(_ button: CGEventType) -> UInt32 {
    CGEventSource.counterForEventType(.combinedSessionState, eventType: button)
}

/// A full-screen video, game or slideshow. An ordinary app in full screen doesn't count: many people work like that.
func somethingFillsTheScreen() -> Bool {
    guard let front = NSWorkspace.shared.frontmostApplication else { return false }
    let presenting = SLIDESHOW_APPS.contains(front.bundleIdentifier ?? "") || keepsScreenAwake(front.processIdentifier)
    guard presenting else { return false }
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    for window in list where window[kCGWindowOwnerPID as String] as? pid_t == front.processIdentifier {
        guard let bounds = window[kCGWindowBounds as String] as? NSDictionary, let box = CGRect(dictionaryRepresentation: bounds) else { continue }
        for screen in NSScreen.screens {
            let e = edges(screen)
            if box.minX <= e.left && box.maxX >= e.right && box.maxY >= e.bottom && box.minY <= e.top + screen.safeAreaInsets.top { return true }
        }
    }
    return false
}

/// Players keep the screen from going dark while a video plays. Safari does it through a helper process.
func keepsScreenAwake(_ app: pid_t) -> Bool {
    var found: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsByProcess(&found) == kIOReturnSuccess, let all = found?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
    for (process, requests) in all {
        for request in requests {
            let type = request[kIOPMAssertionTypeKey] as? String ?? "", name = request[kIOPMAssertionNameKey] as? String ?? ""
            guard type == kIOPMAssertPreventUserIdleDisplaySleep || type == kIOPMAssertionTypeNoDisplaySleep else { continue }
            if name == "Electron" { continue }       // a "keep awake" switch in an app, not a video
            if process.int32Value == app || name.contains("WebKit") { return true }
        }
    }
    return false
}


// ---------- The app ----------

final class CatApp: NSObject, NSApplicationDelegate {
    private(set) var look = Look.load()
    private(set) var off = false             // turned off by me
    private(set) var settings: SettingsWindow!

    private var away = false                 // hidden for a full-screen video or a locked screen
    private var locked = false
    private let pointer = CatPointer()
    private var cat: Cat!
    private let catWindow = PictureWindow(level: Int(CGWindowLevelForKey(.cursorWindow)) - 2)
    private let laserWindow = PictureWindow(level: Int(CGWindowLevelForKey(.cursorWindow)) - 1)
    private var laserShown = false
    private var lasers: [String: CGImage] = [:]

    private struct PictureKey: Hashable {
        var pose: Pose, frame: Int, extra: Extra, mirror: Bool, tilt: Double, scale: Double
    }
    private var pictures: [PictureKey: (CGImage, Point)] = [:]

    private var icon: NSStatusItem!
    private let turnItem = NSMenuItem(title: "Turn off", action: #selector(turnFromMenu), keyEquivalent: "c")
    private var timer: Timer?
    private var tickLength = 0.0
    private var lastTime = ProcessInfo.processInfo.systemUptime
    private var nextCheck = 0.0
    private var lastPresses: (UInt32, UInt32) = (0, 0)
    private var watchers: [Any] = []
    private var stayingAwake: NSObjectProtocol?

    // ----- Starting and stopping -----

    func applicationDidFinishLaunching(_ notification: Notification) {
        let mouse = mousePosition()
        cat = Cat(x: mouse.x + 60, y: mouse.y + 90)
        settings = SettingsWindow(app: self)
        makeMenu()
        listen()
        lastPresses = (pressCount(.leftMouseDown), pressCount(.rightMouseDown))
        if StartWithMac.isOn { StartWithMac.isOn = true }        // in case the app was moved to another folder
        if CommandLine.arguments.contains("--start-with-mac") { StartWithMac.isOn = true }
        pointer.startWatching()
        stayResponsive(true)
        tick()
        if !CommandLine.arguments.contains("--quiet") { settings.open() }
        #if TESTING
        runTest()
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) { pointer.show() }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings.open()
        return false
    }

    private func listen() {
        // The laser follows every mouse move right away, not only at the next tick
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        watchers.append(NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] _ in self?.mouseMoved() } as Any)
        watchers.append(NSEvent.addLocalMonitorForEvents(matching: moves) { [weak self] event in self?.mouseMoved(); return event } as Any)

        let messages = DistributedNotificationCenter.default()
        messages.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.setLocked(true) }
        messages.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.setLocked(false) }
        messages.addObserver(forName: OPEN_SETTINGS, object: nil, queue: .main) { [weak self] _ in self?.settings.open() }
        let workspace = NSWorkspace.shared.notificationCenter        // another person's turn on this Mac
        workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.setLocked(true) }
        workspace.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.setLocked(false) }

        // Control+Option+Shift+C. macOS tells me only about this one, so no other keys are read
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            let app = Unmanaged<CatApp>.fromOpaque(me!).takeUnretainedValue()
            app.turn(on: app.off)
            return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), nil)
        var hotKey: EventHotKeyRef?
        RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey | shiftKey), EventHotKeyID(signature: 0x43415443, id: 1),
                            GetApplicationEventTarget(), 0, &hotKey)
    }

    private func setLocked(_ now: Bool) {
        locked = now
        nextCheck = 0
        tick()
    }

    // ----- Choices -----

    func change(_ how: (inout Look) -> Void) {
        how(&look)
        look.save()
        cat.moving = false
        cat.tilt = 0
        pictures.removeAll()
        showIcon()
        settings.refresh()
        tick()
    }

    func turn(on: Bool) {
        off = !on
        turnItem.title = off ? "Turn on" : "Turn off"
        stayResponsive(on)
        tick()                               // right away, not at the next tick
        settings.refresh()
    }

    /// Otherwise macOS slows down apps that have no window in front.
    private func stayResponsive(_ on: Bool) {
        if on && stayingAwake == nil {
            stayingAwake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "The cat follows the mouse")
        } else if !on, let activity = stayingAwake {
            ProcessInfo.processInfo.endActivity(activity)
            stayingAwake = nil
        }
    }

    // ----- The icon in the menu bar -----

    private func makeMenu() {
        icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings", action: #selector(openSettings), keyEquivalent: "").target = self
        turnItem.keyEquivalentModifierMask = [.control, .option, .shift]
        turnItem.target = self
        menu.addItem(turnItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        icon.menu = menu
        showIcon()
    }

    private func showIcon() {
        let face = NSImage(cgImage: drawFace(coatNamed(look.coat), pixels: 44, eyes: look.eyes), size: NSSize(width: 22, height: 22))
        face.accessibilityDescription = "Cat Cursor"
        icon.button?.image = face
        icon.button?.toolTip = "Cat Cursor"
    }

    @objc private func openSettings() { settings.open() }
    @objc private func turnFromMenu() { turn(on: off) }

    // ----- Many times a second -----

    private func setTick(_ length: Double) {
        if length == tickLength { return }
        tickLength = length
        timer?.invalidate()
        let next = Timer(timeInterval: length, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(next, forMode: .common)     // also while a menu is open
        timer = next
    }

    private func mouseMoved() {
        guard laserShown else {
            if !off && !away && look.pointer != "arrow" { tick() }     // the pointer may just have come back
            return
        }
        showLaser(at: mousePosition(), link: laserIsLink)
    }

    private func tick() {
        defer { pointer.stillAlive() }
        let now = ProcessInfo.processInfo.systemUptime
        let seconds = min(0.1, now - lastTime)
        lastTime = now
        let mouse = mousePosition()
        let presses = (pressCount(.leftMouseDown), pressCount(.rightMouseDown))
        let leftClick = presses.0 != lastPresses.0, rightClick = presses.1 != lastPresses.1
        lastPresses = presses

        if now > nextCheck {                 // twice a second
            nextCheck = now + 0.5
            away = !off && (locked || somethingFillsTheScreen())
        }
        guard !off, !away, let screen = screenAt(mouse), let catScreen = screenAt(Point(cat.x, cat.y)) else {
            changePointer("arrow", mouse, now)
            catWindow.hide()
            setTick(CALM_TICK * 4)
            return
        }

        changePointer(look.pointer, mouse, now)
        let unit = look.size / CAT_HEIGHT, onlyCat = look.pointer == "cat"
        cat.update(seconds: seconds, mouse: mouse, unit: unit, screen: edges(screen), leftClick: leftClick, rightClick: rightClick,
                   isPointer: onlyCat, room: ROOM[look.pointer]!)
        showCat(unit, sharpness: catScreen.backingScaleFactor)
        let busy = cat.moving || onlyCat || cat.action == .swat || cat.action == .wiggle || cat.action == .dizzy
        setTick(busy ? FAST_TICK : CALM_TICK)
    }

    // ----- The pointer -----

    private var laserIsLink = false
    private var restingAt = Point(0, 0)
    private var checksLeft: [Double] = []

    /// Only the arrow and the link hand are replaced. Text, resize and waiting pointers stay normal.
    private func changePointer(_ wanted: String, _ mouse: Point, _ now: Double) {
        let kind = wanted == "arrow" ? .other : pointer.kind(now: now)
        if mouse.x != restingAt.x || mouse.y != restingAt.y {
            restingAt = mouse
            checksLeft = [now + 1, now + 5]
        } else if let next = checksLeft.first, now > next {      // the mouse stopped: maybe it left this Mac
            checksLeft.removeFirst()
            pointer.checkOthers()
        }
        if kind == .other || pointer.hide() != .hidden {
            pointer.show()
            laserWindow.hide()
            laserShown = false
            return
        }
        laserShown = wanted == "laser"
        if laserShown {
            laserIsLink = kind == .link
            showLaser(at: mouse, link: laserIsLink)
        } else {
            laserWindow.hide()
        }
    }

    private func showLaser(at mouse: Point, link: Bool) {
        let sharpness = screenAt(mouse)?.backingScaleFactor ?? 2
        let key = "\(link) \(sharpness)"
        let picture = lasers[key] ?? drawLaser(pixels: Int(LASER_SIZE * sharpness), link: link)
        lasers[key] = picture
        laserWindow.show(picture, left: mouse.x - LASER_SIZE / 2, top: mouse.y - LASER_SIZE / 2, sharpness: sharpness)
    }

    // ----- The cat -----

    private func showCat(_ unit: Double, sharpness: Double) {
        let frames = FRAMES[cat.pose]!
        let tilt = (cat.tilt / TILT_STEP).rounded(.toNearestOrEven) * TILT_STEP
        let key = PictureKey(pose: cat.pose, frame: Int(cat.t * Double(frames)) % frames, extra: cat.extra, mirror: cat.mirror, tilt: tilt,
                             scale: unit * sharpness)
        if pictures[key] == nil {
            if pictures.count >= PICTURES_KEPT { pictures.removeAll() }
            pictures[key] = drawCat(coatNamed(look.coat), key.pose, key.frame, key.extra, scale: key.scale, mirror: key.mirror, tilt: tilt, eyes: look.eyes)
        }
        let (picture, tip) = pictures[key]!
        if look.pointer == "cat" {           // the spot between the ears is where I click
            catWindow.show(picture, left: cat.x - tip.x * unit, top: cat.y - tip.y * unit, sharpness: sharpness)
        } else {
            catWindow.show(picture, left: cat.x + LEFT * unit, top: cat.y + TOP * unit, sharpness: sharpness)
        }
    }

    #if TESTING
    // Only in the test version: writes down what it does, and can hang or crash on purpose.
    private func runTest() {
        let wishes = ProcessInfo.processInfo.environment
        var last = ""
        watchers.append(Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [unowned self] _ in
            let line = "pose \(cat.pose) off \(off) away \(away) realPointerHidden \(pointer.hidden) laser \(laserWindow.isVisible) cat \(catWindow.isVisible)"
            if line != last { last = line; print(String(format: "%.2f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000)), "CAT", line); fflush(stdout) }
        })
        func later(_ name: String, _ what: @escaping () -> Void) {
            if let after = wishes[name].flatMap(Double.init) { DispatchQueue.main.asyncAfter(deadline: .now() + after, execute: what) }
        }
        later("CAT_HANG") { print("hanging now"); fflush(stdout); while true {} }
        later("CAT_CRASH") { print("crashing now"); fflush(stdout); fatalError("on purpose") }
        later("CAT_QUIT") { NSApp.terminate(nil) }
        later("CAT_OFF") { [unowned self] in turn(on: false) }
        later("CAT_ON") { [unowned self] in turn(on: true) }
        later("CAT_PRESS_AT") { [unowned self] in
            for name in wishes["CAT_PRESS"]!.split(separator: ",") {
                settings.press(String(name))
                print("pressed \(name):", look, "off", off, "startsWithMac", StartWithMac.isOn, "menu says", turnItem.title); fflush(stdout)
            }
        }
        if let path = wishes["CAT_PICTURE"] { later("CAT_PICTURE_AT") { [unowned self] in settings.savePicture(path) } }
    }
    #endif
}
