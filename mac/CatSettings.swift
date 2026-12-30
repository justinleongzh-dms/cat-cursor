// Cat Cursor for Mac: the settings window.
//
// One small window: on/off, which cat or dog, which eyes, how big, which pointer.
// Every choice works straight away. Closing the window leaves the cat as it is.

import AppKit

private let WIDTH = 460.0, HEIGHT = 662.0
private let EDGE = 24.0              // empty space at the sides
private let GAP = 8.0

private func colour(_ c: UInt32) -> NSColor { NSColor(cgColor: cgColour(c))! }
private let BACKGROUND = colour(0xFF1B1B1F)
private let CARD = colour(0xFF29292F)
private let CARD_HOVER = colour(0xFF35353D)
private let WHITE = colour(0xFFF4F4F6)
private let GREY = colour(0xFFA9A9B4)
private let ORANGE = colour(0xFFF0983E)

private func fillBox(_ box: NSRect, _ colour: NSColor, _ corner: Double) {
    colour.setFill()
    NSBezierPath(roundedRect: box, xRadius: corner, yRadius: corner).fill()
}

private func write(_ words: String, in box: NSRect, size: Double, _ colour: NSColor, bold: Bool = false, middle: Bool = false) {
    let layout = NSMutableParagraphStyle()
    layout.alignment = middle ? .center : .left
    layout.lineBreakMode = .byClipping
    let font = NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    let text = NSAttributedString(string: words, attributes: [.font: font, .foregroundColor: colour, .paragraphStyle: layout])
    let height = text.size().height
    text.draw(in: NSRect(x: box.minX, y: box.midY - height / 2, width: box.width, height: height))
}

/// A button that is drawn here: a plain one with words, or a tile with a face.
private final class PetButton: NSButton {
    var chosen = false { didSet { needsDisplay = true } }
    var face: (coat: String, eyes: String, mood: Mood)? { didSet { needsDisplay = true } }
    var faceSize = 48.0
    var onCard = false                   // "Turn off" sits on a card, so it needs its own shade
    var press: () -> Void = {}
    private var hovered = false { didSet { needsDisplay = true } }
    private static var faces: [String: NSImage] = [:]

    init(_ words: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double, press: @escaping () -> Void) {
        super.init(frame: NSRect(x: x, y: y, width: width, height: height))
        title = words
        self.press = press
        isBordered = false
        focusRingType = .none
        target = self
        action = #selector(pressed)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    @objc private func pressed() { press() }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirty: NSRect) {
        guard let face else {
            var back = chosen ? ORANGE : hovered ? CARD_HOVER : CARD
            if onCard && !chosen { back = colour(hovered ? 0xFF4A4A54 : 0xFF3C3C45) }
            fillBox(bounds, back, 9)
            write(title, in: bounds, size: onCard ? 14 : 13, chosen ? BACKGROUND : WHITE, bold: chosen, middle: true)
            return
        }
        if chosen {
            fillBox(bounds, ORANGE, 10)
            fillBox(bounds.insetBy(dx: 2, dy: 2), colour(0xFF3A3029), 8)
        } else {
            fillBox(bounds, hovered ? CARD_HOVER : CARD, 10)
        }
        let picture = PetButton.picture(face.coat, face.eyes, face.mood, faceSize)
        picture.draw(in: NSRect(x: (bounds.width - faceSize) / 2, y: 6, width: faceSize, height: faceSize), from: .zero,
                     operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        write(title, in: NSRect(x: 0, y: bounds.height - 25, width: bounds.width, height: 20), size: 12, chosen ? WHITE : GREY,
              bold: chosen, middle: true)
    }

    /// Small cat faces, drawn once.
    private static func picture(_ coat: String, _ eyes: String, _ mood: Mood, _ size: Double) -> NSImage {
        let key = "\(coat) \(eyes) \(mood) \(size)"
        if let kept = faces[key] { return kept }
        let drawn = NSImage(cgImage: drawFace(coatNamed(coat), pixels: Int(size * 2), eyes: eyes, mood: mood), size: NSSize(width: size, height: size))
        faces[key] = drawn
        return drawn
    }
}

private final class SettingsView: NSView {
    var words: () -> (title: String, below: String) = { ("", "") }
    var labels: [(String, Double)] = []
    override var isFlipped: Bool { true }

    override func draw(_ dirty: NSRect) {
        BACKGROUND.setFill()
        bounds.fill()
        fillBox(NSRect(x: EDGE, y: 20, width: WIDTH - 2 * EDGE, height: 68), CARD, 12)
        let (title, below) = words()
        write(title, in: NSRect(x: EDGE + 18, y: 30, width: 240, height: 24), size: 16, WHITE, bold: true)
        write(below, in: NSRect(x: EDGE + 18, y: 55, width: 270, height: 20), size: 12, GREY)
        for (label, y) in labels { write(label, in: NSRect(x: EDGE, y: y, width: 200, height: 20), size: 13, GREY) }
    }
}

/// Esc and Cmd+W close it.
private final class ClosableWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(nil) }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class SettingsWindow {
    private unowned let app: CatApp
    private let view = SettingsView(frame: NSRect(x: 0, y: 0, width: WIDTH, height: HEIGHT))
    private let window: NSWindow
    private var refreshers: [() -> Void] = []        // each button's own way to look right again
    private var mixShows = Mood.open                 // the "Mix" face takes turns
    private var mixTimer: Timer?

    init(app: CatApp) {
        self.app = app
        window = ClosableWindow(contentRect: view.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        window.title = "Cat Cursor"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = BACKGROUND
        window.isReleasedWhenClosed = false
        window.contentView = view
        addButtons()
    }

    func open() {
        if !window.isVisible {
            let mouse = NSEvent.mouseLocation
            let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.screens[0]).visibleFrame
            window.setFrameOrigin(NSPoint(x: area.midX - window.frame.width / 2, y: max(area.minY, area.midY - window.frame.height / 2)))
        }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        if mixTimer == nil {
            mixTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in self?.nextMixFace() }
        }
    }

    func refresh() {
        refreshers.forEach { $0() }
        view.needsDisplay = true
    }

    private func nextMixFace() {
        guard window.isVisible else {
            mixTimer?.invalidate()
            mixTimer = nil
            return
        }
        mixShows = mixShows == .open ? .happy : .open
        refresh()
    }

    private func add(_ button: PetButton, _ refresh: @escaping (PetButton) -> Void) {
        view.addSubview(button)
        refreshers.append { refresh(button) }
    }

    private func addButtons() {
        let app = self.app, inside = WIDTH - 2 * EDGE
        view.words = {
            app.off ? ("\(app.look.coat) is off", "Your normal pointer is back")
                    : ("\(app.look.coat) is on", "Control+Option+Shift+C does the same")
        }
        let turn = PetButton("", EDGE + inside - 122, 34, 106, 40) { app.turn(on: app.off) }
        turn.onCard = true
        add(turn) {
            $0.title = app.off ? "Turn on" : "Turn off"
            $0.chosen = app.off
        }

        var y = 104.0
        view.labels.append(("Pet", y))
        var tile = (inside - 4 * GAP) / 5
        for (i, coat) in COATS.enumerated() {
            let x = EDGE + Double(i % 5) * (tile + GAP), row = Double(i / 5)
            let button = PetButton(coat.name, x, y + 24 + row * (82 + GAP), tile, 82) { app.change { $0.coat = coat.name } }
            button.faceSize = coat.dog != nil ? 58 : 48
            add(button) {
                $0.face = (coat.name, app.look.eyes, .open)
                $0.chosen = app.look.coat == coat.name
            }
        }
        y += 212
        view.labels.append(("Eyes", y))
        tile = (inside - 3 * GAP) / 4
        for (i, eyes) in EYES.enumerated() {
            let button = PetButton(eyes.label, EDGE + Double(i) * (tile + GAP), y + 24, tile, 92) { app.change { $0.eyes = eyes.name } }
            button.faceSize = 58
            add(button) { [unowned self] in
                $0.face = (app.look.coat, eyes.name, eyes.name == "Mix" ? self.mixShows : .open)
                $0.chosen = app.look.eyes == eyes.name
            }
        }
        y += 132
        view.labels.append(("Size", y))
        for (i, (name, size)) in SIZES.enumerated() {
            add(PetButton(name, EDGE + Double(i) * (tile + GAP), y + 24, tile, 36) { app.change { $0.size = size } }) {
                $0.chosen = app.look.size == size
            }
        }
        y += 76
        view.labels.append(("Pointer", y))
        tile = (inside - 2 * GAP) / 3
        for (i, (name, pointer)) in POINTERS.enumerated() {
            add(PetButton(name, EDGE + Double(i) * (tile + GAP), y + 24, tile, 36) { app.change { $0.pointer = pointer } }) {
                $0.chosen = app.look.pointer == pointer
            }
        }
        y += 78
        add(PetButton("", EDGE, y, 170, 36) { StartWithMac.isOn.toggle(); app.settings.refresh() }) {
            $0.title = StartWithMac.isOn ? "Starts with my Mac" : "Start with my Mac"
            $0.chosen = StartWithMac.isOn
        }
        add(PetButton("Reset look", EDGE + 170 + GAP, y, 146, 36) { app.change { $0 = Look() } }) { _ in }
        add(PetButton("Quit", EDGE + 316 + 2 * GAP, y, inside - 316 - 2 * GAP, 36) { NSApp.terminate(nil) }) { _ in }
    }

    #if TESTING
    func press(_ name: String) {
        view.subviews.compactMap { $0 as? PetButton }.first { $0.title == name }!.performClick(nil)
    }

    /// A picture of the window, made by the window itself.
    func savePicture(_ path: String) {
        refresh()
        let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: picture)
        try? picture.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
    #endif
}
