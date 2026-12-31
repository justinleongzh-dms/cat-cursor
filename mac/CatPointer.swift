// Cat Cursor for Mac: hiding the normal pointer, and always giving it back.
//
// The Mac has no official way for an app in the background to hide the pointer, so this uses the same unofficial
// switch as other apps that need it ("SetsCursorInBackground"). If a future macOS removes it, nothing breaks:
// the normal pointer simply stays.
//
// A small helper does the hiding: this same program, started a second time with "--hide-pointer". It has no windows.
// If the program with the cat did it, its windows would turn the text pointer of the app below into an arrow.
//
// The pointer is only hidden, never replaced. macOS itself forgets the hiding the moment the helper is gone, and the
// helper stops when the cat's program is gone, also after a crash or a forced quit. A second thread watches for a
// program that hangs, and stops it.

import AppKit

private typealias Number = @convention(c) () -> Int32
private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

private func find<T>(_ name: String, _ type: T.Type) -> T? {
    guard let found = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }
    return unsafeBitCast(found, to: type)
}


// ---------- The helper ----------

/// Runs in the helper. It reads one letter at a time: h = hide, s = show. No more letters = the cat is gone.
func runPointerHelper() -> Never {
    guard let isVisible = find("CGCursorIsVisible", Number.self), let connection = find("CGSMainConnectionID", Number.self),
          let set = find("CGSSetConnectionProperty", SetProperty.self) else { exit(3) }
    let me = connection()
    guard set(me, me, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0 else { exit(3) }

    var hidden = false
    func hide() { if !hidden { CGDisplayHideCursor(CGMainDisplayID()); hidden = true } }
    func show() { if hidden { CGDisplayShowCursor(CGMainDisplayID()); hidden = false } }

    /// macOS sometimes says the pointer is hidden while it is on the screen, for example when Deskflow hides it too.
    /// A pointer with its own picture is also in the list of windows, so look there.
    func isInWindowList() -> Bool {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        let level = Int(CGWindowLevelForKey(.cursorWindow))
        return windows.contains { $0[kCGWindowLayer as String] as? Int == level && $0[kCGWindowOwnerName as String] as? String == "Window Server" }
    }

    let letters = DispatchSource.makeReadSource(fileDescriptor: 0, queue: .main)
    letters.setEventHandler {
        var buffer = [UInt8](repeating: 0, count: 64)
        let count = read(0, &buffer, 64)
        if count <= 0 { exit(0) }
        if buffer[count - 1] == UInt8(ascii: "h") { hide() } else { show() }
    }
    letters.resume()

    var round = 0
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.schedule(deadline: .now(), repeating: .milliseconds(10))
    timer.setEventHandler {
        guard hidden else { return }
        round += 1
        if isVisible() != 0 || (round % 20 == 0 && isInWindowList()) {       // macOS showed it again
            show()
            hide()
        }
    }
    timer.resume()
    withExtendedLifetime((letters, timer)) { dispatchMain() }
}


// ---------- In the cat's program ----------

final class CatPointer {
    enum Kind { case arrow, link, other }        // other = text, resize and so on: those keep their own look

    private let changeCount = find("CGSCurrentCursorSeed", Number.self)
    private(set) var hidden = false
    private var helper: Process?
    private var line = Pipe()                    // the letters go through here
    private var startsLeft = 5                   // if the helper keeps stopping, leave the pointer alone

    private(set) var kind = Kind.arrow
    private(set) var picture: NSCursor?          // what the pointer looks like now
    private(set) var pictureNumber = 0           // goes up when the picture changes
    private var pictureData: Data?
    private var arrowData: Data?, linkData: Data?
    private var normalPicturesUntil = 0.0
    private var lastCount: Int32 = -1
    private var changedAt = -1.0
    private var nextLook = 0.0

    private func startHelper() -> Bool {
        if let helper, helper.isRunning { return true }
        hidden = false
        guard startsLeft > 0 else { return false }
        startsLeft -= 1
        let new = Process()
        line = Pipe()
        new.executableURL = Bundle.main.executableURL
        new.arguments = ["--hide-pointer"]
        new.standardInput = line
        do { try new.run() } catch { return false }
        // Without this, writing to a helper that just stopped would stop the cat too
        _ = fcntl(line.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        helper = new
        return true
    }

    private func send(_ letter: String) {
        _ = letter.withCString { write(line.fileHandleForWriting.fileDescriptor, $0, 1) }
    }

    /// Hide the pointer. Gives back false if that isn't possible.
    func hide() -> Bool {
        guard startHelper() else { return false }
        if !hidden {
            send("h")
            hidden = true
        }
        return true
    }

    func show() {
        if hidden {
            send("s")
            hidden = false
        }
    }

    /// When the cat's program stops normally.
    func stop() {
        show()
        helper?.terminate()
    }

    /// Find out which pointer the app under the mouse wants to show now. Works while the pointer is hidden too.
    func look(now: Double) {
        let count = changeCount?() ?? lastCount &+ 1
        if count != lastCount {
            lastCount = count
            changedAt = now
            nextLook = 0
        }
        let age = now - changedAt                // the new picture can come a moment after the new number
        guard age < 0.3, now >= nextLook else { return }
        nextLook = now + (age < 0.1 ? 0.008 : 0.03)

        if now > normalPicturesUntil {           // now and then again, in case I choose other pointers in System Settings
            normalPicturesUntil = now + 10
            arrowData = NSCursor.arrow.image.tiffRepresentation
            linkData = NSCursor.pointingHand.image.tiffRepresentation
        }
        guard let current = NSCursor.currentSystem, let data = current.image.tiffRepresentation else { return }
        if data == pictureData { return }
        pictureData = data
        picture = current
        pictureNumber += 1
        kind = data == arrowData ? .arrow : data == linkData ? .link : .other
    }

    // ----- The watcher -----

    private var lastSign = DispatchTime.now().uptimeNanoseconds
    private var hiddenAtLastSign = false
    private let lock = NSLock()

    /// The main program calls this many times a second.
    func stillAlive() {
        lock.lock()
        lastSign = DispatchTime.now().uptimeNanoseconds
        hiddenAtLastSign = hidden
        lock.unlock()
    }

    /// If the main program hangs for five seconds while the pointer is hidden, stop it. The pointer comes back by itself.
    func startWatching() {
        stillAlive()
        let watcher = Thread {
            while true {
                Thread.sleep(forTimeInterval: 1)
                self.lock.lock()
                let quiet = DispatchTime.now().uptimeNanoseconds - self.lastSign
                let hidden = self.hiddenAtLastSign
                self.lock.unlock()
                if hidden && quiet > 5_000_000_000 { _exit(1) }
            }
        }
        watcher.qualityOfService = .userInteractive
        watcher.start()
    }
}
