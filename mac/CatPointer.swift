// Cat Cursor for Mac: hiding the normal pointer, and always giving it back.
//
// The Mac has no official way for an app in the background to hide the pointer, so this uses the same unofficial
// switch as other apps that need it ("SetsCursorInBackground"). If a future macOS removes it, nothing breaks:
// the normal pointer simply stays.
//
// The pointer is only hidden, never replaced. macOS itself forgets the hiding the moment this program is gone,
// also after a crash or a forced quit. The only other way to get stuck is a program that hangs, so a second
// thread watches for that and stops the program.

import AppKit

final class CatPointer {
    enum Kind { case arrow, link, other }        // other = text, resize and so on: those stay normal

    private typealias Number = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    private static func find<T>(_ name: String, _ type: T.Type) -> T? {
        guard let found = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }
        return unsafeBitCast(found, to: type)
    }

    private let isVisible = find("CGCursorIsVisible", Number.self)
    private let changeCount = find("CGSCurrentCursorSeed", Number.self)
    private let canHide: Bool
    private(set) var hidden = false

    private var kindNow = Kind.other
    private var lastCount: Int32 = -1
    private var lookAgainUntil = 0.0
    private var nextLook = 0.0
    private var arrowPicture: Data?, linkPicture: Data?
    private var picturesUntil = 0.0

    init() {
        var works = false
        if let connection = CatPointer.find("CGSMainConnectionID", Number.self),
           let set = CatPointer.find("CGSSetConnectionProperty", SetProperty.self) {
            let me = connection()
            works = set(me, me, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
        }
        canHide = works && isVisible != nil
    }

    enum Result { case hidden, alreadyGone, impossible }

    /// Hide the pointer. alreadyGone = another app hides it, for example a video, or Deskflow when the mouse is on
    /// my other computer. Then there is nothing to replace.
    func hide() -> Result {
        guard canHide else { return .impossible }
        if hidden && isVisible!() != 0 { show() }        // macOS showed it again, for example after switching apps
        if !hidden {
            if isVisible!() == 0 { return .alreadyGone }
            CGDisplayHideCursor(CGMainDisplayID())
            hidden = true
        }
        return .hidden
    }

    /// While I hide the pointer I can't see whether another app hides it too. So let go for an instant and look.
    func checkOthers() {
        if hidden {
            show()
            _ = hide()
        }
    }

    func show() {
        if hidden {
            CGDisplayShowCursor(CGMainDisplayID())
            hidden = false
        }
    }

    /// Which pointer the app under the mouse wants to show now. Works while the pointer is hidden too.
    func kind(now: Double) -> Kind {
        let count = changeCount?() ?? lastCount &+ 1
        if count != lastCount {
            lastCount = count
            nextLook = 0
            lookAgainUntil = now + 0.3           // the new picture can come a moment after the new number
        }
        if now < lookAgainUntil && now > nextLook {
            nextLook = now + 0.03
            kindNow = look(now: now)
        }
        return kindNow
    }

    private func look(now: Double) -> Kind {
        if now > picturesUntil {             // now and then again, in case I choose other pointers in System Settings
            picturesUntil = now + 10
            arrowPicture = NSCursor.arrow.image.tiffRepresentation
            linkPicture = NSCursor.pointingHand.image.tiffRepresentation
        }
        guard let current = NSCursor.currentSystem, let picture = current.image.tiffRepresentation else { return .other }
        if picture == arrowPicture { return .arrow }
        if picture == linkPicture { return .link }
        return .other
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
