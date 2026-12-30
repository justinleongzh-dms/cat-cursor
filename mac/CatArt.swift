// Cat Cursor for Mac: the drawings.
//
// The same shapes as cat_art.py, painted with the Mac's own drawing tools (Core Graphics).
//
// The cat is drawn on a grid where (0, 0) is the floor under the middle of the cat.
// x goes right, y goes DOWN, so the ears are at about y = -85. The cat looks to the right.

import CoreGraphics
import Foundation

struct Point {
    var x, y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

enum Pose: String, CaseIterable { case sit, walk, run, swat, wiggle, groom, yawn, dizzy, sleep }
enum Mood: String { case open, wide, happy, blink, tap, closed, squeezed, dizzy }
enum Mouth { case smile, lick, open }

/// Something more about a pose: which way it looks, or which paw it uses.
enum Extra: Hashable {
    case none
    case face(Mood, look: Double, up: Double)
    case side(Int)
}

// The part of the grid that fits in one picture
let LEFT = -70.0, TOP = -106.0, RIGHT = 70.0, BOTTOM = 40.0

let OUTLINE = 2.6            // the light edge that keeps the cat visible on any background
let OUTLINE_COLOUR: UInt32 = 0xFFFFFFFF


// ---------- The cats and dogs ----------
// base = fur, shade = the legs further away, light = muzzle and chest, mark = stripes or patches
// dog = floppy ears and a bigger nose. rim = a thin line around fur that is nearly white.

enum Pattern { case tabby, plain, patches, points, tuxedo, dog }
enum Dog { case fluffy, smooth }

struct Coat {
    var name: String
    var pattern: Pattern
    var dog: Dog? = nil
    var base, shade, light: UInt32
    var mark: UInt32? = nil
    var mark2: UInt32 = 0
    var inner: UInt32 = 0
    var ear: UInt32 = 0
    var nose: UInt32
    var iris: UInt32? = nil
    var line: UInt32
    var rim: UInt32? = nil
    var foreheadM = false
}

let COATS = [
    Coat(name: "Tangle", pattern: .tabby, base: 0xFFF0983E, shade: 0xFFD67E2A, light: 0xFFFFE6C4, mark: 0xFFC4641A,
         inner: 0xFFF7B9A0, nose: 0xFFD9606A, line: 0xFF6B3410),
    Coat(name: "Tabby", pattern: .tabby, base: 0xFFAD8660, shade: 0xFF8C6A48, light: 0xFFF2E0C6, mark: 0xFF4B3627,
         inner: 0xFFE0AE9A, nose: 0xFFC9705F, iris: 0xFFA6CF5E, line: 0xFF38261B, foreheadM: true),
    Coat(name: "Midnight", pattern: .plain, base: 0xFF2B2A33, shade: 0xFF1D1C24, light: 0xFF383742,
         inner: 0xFF5A4A58, nose: 0xFF8A6A74, iris: 0xFFFFC83D, line: 0xFF8E8C9A),
    Coat(name: "Smoke", pattern: .tabby, base: 0xFF9AA3AE, shade: 0xFF7F8894, light: 0xFFE9EDF1, mark: 0xFF636C78,
         inner: 0xFFE8B4B4, nose: 0xFFC97880, iris: 0xFF9BD46A, line: 0xFF3F4650),
    Coat(name: "Patches", pattern: .patches, base: 0xFFFFF6EA, shade: 0xFFE6D8C6, light: 0xFFFFFFFF, mark: 0xFFEC9440,
         mark2: 0xFF3A3338, inner: 0xFFF5B8AE, nose: 0xFFE27A82, line: 0xFF6A5648),
    Coat(name: "Latte", pattern: .points, base: 0xFFF1E2CB, shade: 0xFFDCC8AB, light: 0xFFFFF5E6, mark: 0xFF6E5142,
         inner: 0xFF9A7768, nose: 0xFF4A332A, iris: 0xFF62B4F0, line: 0xFF3A2820),
    Coat(name: "Tuxedo", pattern: .tuxedo, base: 0xFF2F3038, shade: 0xFF212229, light: 0xFFFFFFFF,
         inner: 0xFFE0A0A4, nose: 0xFFE27A82, iris: 0xFF9BD46A, line: 0xFF6A6B78),
    Coat(name: "Kona", pattern: .dog, dog: .fluffy, base: 0xFFFBF6EE, shade: 0xFFE3D5C3, light: 0xFFFFFFFF,
         mark: 0xFFD9C9B5, ear: 0xFFF0DFC6, nose: 0xFF9C6A64, line: 0xFF5A4038, rim: 0xFFCDBBA6),
    Coat(name: "Golden", pattern: .dog, dog: .smooth, base: 0xFFE9B565, shade: 0xFFCB9446, light: 0xFFFBE6BE,
         mark: 0xFFC48C3E, ear: 0xFFCE9342, nose: 0xFF3A2A26, line: 0xFF5E3D1C),
]

func coatNamed(_ name: String) -> Coat { COATS.first { $0.name == name } ?? COATS[0] }


// ---------- The eyes ----------
// For each choice: what the eyes look like in each mood. A mood that isn't listed is drawn as it is.

struct Eyes {
    var name: String
    var label: String
    var moods: [Mood: Mood]
}

let EYES = [
    Eyes(name: "Round", label: "Round", moods: [.blink: .closed, .tap: .wide]),
    Eyes(name: "Squeezed", label: "> <",
         moods: [.open: .squeezed, .wide: .squeezed, .happy: .squeezed, .blink: .squeezed, .tap: .squeezed]),
    Eyes(name: "Smiling", label: "^ ^", moods: [.open: .happy, .wide: .happy, .happy: .happy, .blink: .happy, .tap: .happy]),
    Eyes(name: "Mix", label: "Mix", moods: [.blink: .closed, .tap: .squeezed, .happy: .squeezed]),
]

func eyesNamed(_ name: String) -> Eyes { EYES.first { $0.name == name } ?? EYES[0] }


// ---------- Collecting shapes ----------

final class Shape {
    let isLine: Bool
    let points: [Point]
    let colour: UInt32
    let width: Double
    let bend: Double
    let inside: Shape?           // only paint where it overlaps that shape
    let edge: Bool
    let flat: Bool

    init(isLine: Bool, points: [Point], colour: UInt32, width: Double, bend: Double, inside: Shape?, edge: Bool, flat: Bool) {
        self.isLine = isLine
        self.points = points
        self.colour = colour
        self.width = width
        self.bend = bend
        self.inside = inside
        self.edge = edge
        self.flat = flat
    }
}

/// A list of shapes. They are painted later, first their light edges and then their colours.
final class Drawing {
    let rim: UInt32?
    let moods: [Mood: Mood]
    var shapes: [Shape] = []
    var places: [(Double, Double, Double, Double, Double, Double)] = [(1, 0, 0, 1, 0, 0)]
    var earTip = Point(0, 0)

    init(eyes: String = "Round", rim: UInt32? = nil) {
        self.rim = rim
        moods = eyesNamed(eyes).moods
    }

    /// Everything drawn inside this block is moved, turned (in degrees) and stretched.
    func at(_ x: Double = 0, _ y: Double = 0, turn: Double = 0, wide: Double = 1, tall: Double = 1, _ block: () -> Void) {
        let (a, b, c, d, e, f) = places.last!
        let cosine = cos(turn * .pi / 180), sine = sin(turn * .pi / 180)
        let a2 = cosine * wide, b2 = sine * wide, c2 = -sine * tall, d2 = cosine * tall
        places.append((a * a2 + c * b2, b * a2 + d * b2, a * c2 + c * d2, b * c2 + d * d2,
                       a * x + c * y + e, b * x + d * y + f))
        block()
        places.removeLast()
    }

    func place(_ points: [Point]) -> [Point] {
        let (a, b, c, d, e, f) = places.last!
        return points.map { Point(a * $0.x + c * $0.y + e, b * $0.x + d * $0.y + f) }
    }

    private var size: Double {
        let (a, b, c, d, _, _) = places.last!
        return sqrt(abs(a * d - b * c))
    }

    /// A closed shape through these points.
    @discardableResult
    func blob(_ points: [Point], _ colour: UInt32, _ bend: Double = 0.5, inside: Shape? = nil, edge: Bool = true) -> Shape {
        let shape = Shape(isLine: false, points: place(points), colour: colour, width: 0, bend: bend, inside: inside,
                          edge: edge && inside == nil, flat: false)
        shapes.append(shape)
        return shape
    }

    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ colour: UInt32, inside: Shape? = nil, edge: Bool = true) {
        let points = (0..<12).map { i -> Point in
            let s = Double(i) * .pi / 6
            return Point(x + rx * cos(s), y + ry * sin(s))
        }
        blob(points, colour, 0.36, inside: inside, edge: edge)
    }

    func line(_ points: [Point], _ width: Double, _ colour: UInt32, inside: Shape? = nil, edge: Bool = false,
              bend: Double = 0.5, flat: Bool = false) {
        shapes.append(Shape(isLine: true, points: place(points), colour: colour, width: width * size, bend: bend,
                            inside: inside, edge: edge, flat: flat))
    }
}

/// Points along a smooth curve from start to end, bent towards the two pull points.
func curve(_ start: Point, _ pull1: Point, _ pull2: Point, _ end: Point) -> [Point] {
    let steps = 16
    return (0...steps).map { i in
        let t = Double(i) / Double(steps)
        let k = 1 - t
        let w1 = k * k * k, w2 = 3 * k * k * t, w3 = 3 * k * t * t, w4 = t * t * t
        let x = w1 * start.x + w2 * pull1.x + w3 * pull2.x + w4 * end.x
        let y = w1 * start.y + w2 * pull1.y + w3 * pull2.y + w4 * end.y
        return Point(x, y)
    }
}


// ---------- Parts of the cat ----------

func pawColour(_ coat: Coat) -> UInt32 {
    switch coat.pattern {
    case .points: return coat.mark!
    case .tuxedo: return coat.light
    default: return coat.base
    }
}

/// A feathery tail, thickest in the middle, or a fluffy one.
func drawDogTail(_ d: Drawing, _ coat: Coat, _ points: [Point]) {
    var puffs: [(Point, Double)] = []
    if coat.dog == .fluffy {
        let sizes: [(Int, Double)] = [(2, 4.2), (5, 5), (8, 5.8), (11, 6.4), (14, 6.2), (16, 4.8)]
        puffs = sizes.map { (points[$0.0], $0.1) }
    } else {
        for (i, point) in points.enumerated() {
            puffs.append((point, 3 + 3 * pow(sin(.pi * min(1, Double(i) / 17)), 0.8)))
        }
    }
    d.line(points, 8, coat.shade, edge: true)
    for (p, size) in puffs { d.oval(p.x, p.y, size + 0.8, size + 0.8, coat.shade) }
    d.line(points, 6.4, coat.base)
    for (p, size) in puffs { d.oval(p.x, p.y, size, size, coat.base, edge: false) }
}

func drawTail(_ d: Drawing, _ coat: Coat, _ points: [Point], width: Double = 7.5) {
    if coat.dog != nil {
        drawDogTail(d, coat, points)
        return
    }
    let colour = coat.pattern == .points || coat.pattern == .patches ? coat.mark! : coat.base
    d.line(points, width + 1.6, coat.shade, edge: true)      // a thin darker rim, so it stands out from the body
    d.line(points, width, colour)
    if coat.pattern == .tabby {
        for start in [4, 7, 10] { d.line(Array(points[start..<start + 2]), width, coat.mark!, flat: true) }
        d.line(Array(points[14...]), width, coat.mark!)
    }
    if coat.pattern == .tuxedo { d.line(Array(points[14...]), width, coat.light) }
}

/// A leg from the hip to the foot, with a paw. far = the leg on the other side of the body.
func drawLeg(_ d: Drawing, _ coat: Coat, _ hip: Point, _ foot: Point, far: Bool = false, width: Double = 8.5, bend: Double = 2.5) {
    let colour = far ? coat.shade : coat.base
    let knee = Point((hip.x + foot.x) / 2 + bend, (hip.y + foot.y) / 2)
    d.line([hip, knee, Point(foot.x, foot.y - 3.5)], width, colour, edge: true)
    var paw = pawColour(coat)
    if far && paw == coat.base { paw = coat.shade }
    d.oval(foot.x + 1.5, foot.y - 3.4, 6, 3.8, paw)
}

func drawEye(_ d: Drawing, _ coat: Coat, _ x: Double, _ y: Double, _ rx: Double, _ mood: Mood, _ side: Double) {
    var line = coat.line
    let state = d.moods[mood] ?? mood
    if coat.pattern == .patches && side < 0 { line = 0xFFF3E4D2 }        // this eye is on the dark patch
    switch state {
    case .closed:
        d.line([Point(x - rx, y), Point(x, y + 2.6), Point(x + rx, y)], 1.7, line)
    case .happy:
        d.line([Point(x - rx, y + 2), Point(x, y - 1.6), Point(x + rx, y + 2)], 1.7, line)
    case .squeezed:
        d.line([Point(x + side * rx, y - 4.6), Point(x - side * rx * 0.75, y), Point(x + side * rx, y + 4.6)], 2.5, line, bend: 0)
    case .dizzy:
        let spiral = (0..<19).map { i -> Point in
            let n = Double(i), angle = n * 0.72
            return Point(x + side * 0.31 * n * cos(angle), y + 0.31 * n * sin(angle))
        }
        d.oval(x, y, 6.2, 6.4, 0xFFFFFFFF, edge: false)
        d.line(spiral, 1.4, 0xFF3A3338)
    default:
        let ry = state == .wide ? 7.4 : 6.5
        if let iris = coat.iris {
            d.oval(x, y, rx + 0.5, ry + 0.2, iris, edge: false)
            d.oval(x + 0.3, y, rx * (state == .wide ? 0.8 : 0.6), ry * 0.84, 0xFF17151C, edge: false)
        } else {
            d.oval(x, y, rx, ry, 0xFF2A1C18, edge: false)
        }
        d.oval(x + 1.2, y - 2.5, 2, 2.2, 0xFFFFFFFF, edge: false)
        d.oval(x - 1.5, y + 2.8, 1, 1, 0xB0FFFFFF, edge: false)
    }
}

/// The head, around its own middle. look = -1 looks left, 0 at me, 1 right. up = 1 looks up.
func drawHead(_ d: Drawing, _ coat: Coat, look: Double = 0, eyes: Mood = .open, mouth: Mouth = .smile, openWide: Double = 0, up: Double = 0) {
    d.at(wide: 1.06, tall: 1.06) { drawSkull(d, coat, look, eyes, mouth, openWide, up) }
}

/// A round shape with a wavy edge. waves = how deep.
func wavy(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, count: Int, waves: Double) -> [Point] {
    (0..<count).map { i in
        let angle = 2 * .pi * Double(i) / Double(count)
        let out = i % 2 == 0 ? 1.0 : waves
        return Point(x + rx * out * cos(angle), y + ry * out * sin(angle))
    }
}

/// A dog's head without its face: skull, floppy ears, muzzle. Gives back the skull.
func drawDogFur(_ d: Drawing, _ coat: Coat, _ look: Double, _ up: Double) -> Shape {
    let base = coat.base, shift = look * 7, fluffy = coat.dog == .fluffy
    let skull: Shape
    if fluffy {
        // Soft messy hair on top, then a round head with a wavy edge
        let tufts: [(Double, Double, Double)] = [(-12, 19.5, -4), (12, 19, 5), (-6, 23.5, -4.5), (7, 22.5, 5), (0, 25, 2.5)]
        for (x, height, lean) in tufts {
            d.blob([Point(x - 6.5, -10), Point(x - 5 + lean * 0.4, -height + 6), Point(x + lean, -height),
                    Point(x + 4.5 + lean * 0.4, -height + 6), Point(x + 6.5, -10)], base, 0.5)
        }
        skull = d.blob(wavy(0, -0.5, 24, 19, count: 26, waves: 0.93), base, 0.5)
        let hairs: [(Double, Double, Double)] = [(-6.5, -17, -2.5), (-0.5, -18, 2), (6.5, -16.5, 3)]
        for (x, top, way) in hairs {         // a few hairs over the forehead
            d.line([Point(x, top), Point(x + way * 0.3 + shift * 0.4, top + 4), Point(x + way + shift * 0.5, top + 7)], 1, coat.mark!)
        }
    } else {
        skull = d.blob([Point(0, -20.5), Point(12, -18.5), Point(20.5, -10), Point(22.5, 2), Point(18, 13), Point(8, 18.5),
                        Point(-8, 18.5), Point(-18, 13), Point(-22.5, 2), Point(-20.5, -10), Point(-12, -18.5)], base, 0.45)
    }

    let fluffyEar = [Point(13, -15.5), Point(21, -14), Point(28, -6), Point(31.5, 4), Point(31, 12), Point(28.5, 11),
                     Point(27.5, 17), Point(24.5, 14), Point(21.5, 17), Point(19.5, 9), Point(18.5, 0)]
    let smoothEar = [Point(13, -16.5), Point(20, -15.5), Point(25.5, -8), Point(28, 1), Point(26.5, 9.5), Point(22, 10),
                     Point(19, 3), Point(17.5, -5)]
    for side in [-1.0, 1.0] {
        let lean = -look * 3
        let shape = (fluffy ? fluffyEar : smoothEar).map { Point(side * $0.x + lean, $0.y) }
        d.line(shape + [shape[0]], 1.8, coat.shade, edge: true)
        d.blob(shape, coat.ear, 0.42)
    }

    let muzzleX = shift * 1.15, muzzleY = 10.5 - 2 * up
    if fluffy {
        let points = wavy(muzzleX, muzzleY, 13, 8, count: 18, waves: 0.86)
        d.blob(points.map { Point($0.x, $0.y + 0.6) }, coat.shade, 0.5, inside: skull)
        d.blob(points, coat.light, 0.5, inside: skull)
    } else {
        d.oval(muzzleX, muzzleY, 11.5, 8.2, coat.light, inside: skull)
        for side in [-1.0, 1.0] {            // lighter fur above the eyes
            d.oval(shift + side * 9.5, -8 - 2 * up, 4.2, 2.6, 0x80000000 | coat.light & 0xFFFFFF, inside: skull)
        }
    }
    return skull
}

/// A cat's head without its face: ears, skull and markings. Gives back the skull.
func drawCatFur(_ d: Drawing, _ coat: Coat, _ look: Double, _ up: Double) -> Shape {
    let base = coat.base, pattern = coat.pattern, shift = look * 7
    var earColours = [base, base]
    if pattern == .points { earColours = [coat.mark!, coat.mark!] }
    if pattern == .patches { earColours = [coat.mark2, coat.mark!] }

    for (side, colour) in [(-1.0, earColours[0]), (1.0, earColours[1])] {
        let lean = -look * 2
        d.blob([Point(side * 22 + lean, -3), Point(side * 20.5 + lean, -18), Point(side * 18.5 + lean, -27.5),
                Point(side * 11 + lean, -23), Point(side * 3 + lean, -15), Point(side * 10, -4)], colour, 0.28)
        d.blob([Point(side * 18.5 + lean, -11), Point(side * 17.3 + lean, -22), Point(side * 9 + lean, -16)], coat.inner, 0.15, edge: false)
    }

    let skull = d.blob([Point(0, -18.5), Point(12, -16.5), Point(21.5, -7), Point(24, 4), Point(18, 14), Point(8, 18),
                        Point(-8, 18), Point(-18, 14), Point(-24, 4), Point(-21.5, -7), Point(-12, -16.5)], base, 0.45)

    if pattern == .tabby {
        let mark = coat.mark!
        if coat.foreheadM {
            let m = [Point(-9, -7.5), Point(-6, -14.5), Point(0, -9), Point(6, -14.5), Point(9, -7.5)]
            d.line(m.map { Point($0.x + shift * 0.7, $0.y) }, 2.4, mark, inside: skull, bend: 0.12)
            d.line([Point(shift * 0.5, -21), Point(shift * 0.6, -14)], 2.6, mark, inside: skull)
        } else {
            for (x, bottom) in [(-6.0, -10.5), (0.0, -8.5), (6.0, -10.5)] {
                d.line([Point(x + shift * 0.6, -21), Point(x * 0.85 + shift * 0.7, bottom)], 2.7, mark, inside: skull)
            }
        }
        for side in [-1.0, 1.0] {
            d.line([Point(side * 26, 1), Point(side * 18.5, 2.6)], 2.4, mark, inside: skull)
            d.line([Point(side * 25, 8), Point(side * 18, 7.8)], 2.4, mark, inside: skull)
        }
    }
    if pattern == .patches {
        d.blob([Point(-28, -24), Point(-4, -24), Point(-3, -10), Point(-7, 4), Point(-18, 8), Point(-28, 6)], coat.mark2, 0.4, inside: skull)
        d.blob([Point(6, -24), Point(28, -24), Point(28, 0), Point(17, 1), Point(8, -9)], coat.mark!, 0.4, inside: skull)
    }
    if pattern == .points { d.oval(shift, 6, 14.5, 13, coat.mark!, inside: skull) }
    if pattern == .tuxedo {
        d.blob([Point(shift, -7), Point(shift + 4, 3), Point(shift + 14, 9), Point(shift + 9, 22), Point(shift - 9, 22),
                Point(shift - 14, 9), Point(shift - 4, 3)], coat.light, 0.4, inside: skull)
    } else if pattern != .points {
        d.oval(shift * 1.1, 10 - 2 * up, 10, 6.8, coat.light, inside: skull)
    }
    return skull
}

func drawSkull(_ d: Drawing, _ coat: Coat, _ look: Double, _ eyes: Mood, _ mouth: Mouth, _ openWide: Double, _ up: Double) {
    let shift = look * 7
    let skull = coat.dog != nil ? drawDogFur(d, coat, look, up) : drawCatFur(d, coat, look, up)

    // Pink cheeks. The eye further away looks a little narrower when the head is turned
    for side in [-1.0, 1.0] {
        d.oval(shift + side * 16.6, 8.8 - 2 * up, 3.9, 2.4, 0x78FF7480, inside: skull)
        let away = max(0, side * look)
        drawEye(d, coat, shift + side * 10.5, 1 - 2.4 * up, 5.3 - away * 1.3, eyes, side)
    }

    let noseX = shift * 1.25, noseY = 7.6 - 2 * up
    var line = coat.line
    if coat.pattern == .tuxedo || coat.pattern == .patches { line = 0xFF6A5648 }
    if coat.pattern == .points { line = 0xFFE8D6BC }
    if mouth == .open {
        let size = max(0.15, openWide)
        d.oval(noseX, noseY + 3 + 3.6 * size, 3 + 2.2 * size, 1.2 + 4.6 * size, 0xFF7A2A36, edge: false)
        d.oval(noseX, noseY + 4 + 5.6 * size, 2 + 1.2 * size, 0.6 + 2 * size, 0xFFF08C98, edge: false)
    } else {
        if coat.dog == .smooth && mouth == .smile && eyes != .closed {       // tongue out
            d.oval(noseX, noseY + 7, 2.9, 3.7, 0xFFD9606E, edge: false)
            d.oval(noseX, noseY + 6.8, 2.3, 3.2, 0xFFF58E9A, edge: false)
        }
        d.line([Point(noseX - 4.4, noseY + 3.4), Point(noseX - 2, noseY + 5), Point(noseX, noseY + 2.4)], 1.3, line)
        d.line([Point(noseX + 4.4, noseY + 3.4), Point(noseX + 2, noseY + 5), Point(noseX, noseY + 2.4)], 1.3, line)
    }
    if mouth == .lick { d.oval(noseX, noseY + 5.8, 2.2, 2.9, 0xFFF08C98, edge: false) }
    if coat.dog != nil {
        d.oval(noseX, noseY - 0.6, 4, 2.9, coat.nose, edge: false)
        d.oval(noseX - 1.2, noseY - 1.7, 1.2, 0.6, 0x90FFFFFF, edge: false)
    } else {
        d.blob([Point(noseX - 2.5, noseY - 1), Point(noseX + 2.5, noseY - 1), Point(noseX, noseY + 1.9)], coat.nose, 0.25, edge: false)
    }
    d.earTip = d.place([Point(0, -21)])[0]
}

/// Sitting and facing me. An arm is the spot its paw reaches for; nil = standing on it.
func drawSittingBody(_ d: Drawing, _ coat: Coat, _ tailSwing: Double, leftArm: Bool = false, rightArm: Bool = false) {
    drawTail(d, coat, curve(Point(12, -6), Point(30, 2), Point(43, -8), Point(36 + 5 * tailSwing, -27 - 3 * tailSwing)))

    let body = d.blob([Point(0, -47), Point(11, -41), Point(16, -27), Point(21, -11), Point(18, -1.5), Point(0, 0),
                       Point(-18, -1.5), Point(-21, -11), Point(-16, -27), Point(-11, -41)], coat.base, 0.42)
    if coat.pattern == .tabby {
        for y in [-27.0, -20, -13] {
            for side in [-1.0, 1.0] {
                d.line([Point(side * 26, y - 1), Point(side * 14.5, y + 1.2)], 2.5, coat.mark!, inside: body)
            }
        }
    }
    if coat.pattern == .patches {
        d.blob([Point(8, -40), Point(28, -36), Point(28, -10), Point(15, -9), Point(10, -22)], coat.mark2, 0.45, inside: body)
        d.blob([Point(-28, -22), Point(-14, -20), Point(-13, -6), Point(-28, 2)], coat.mark!, 0.45, inside: body)
    }
    if coat.dog != nil {
        d.blob([Point(-10, -42), Point(10, -42), Point(11.5, -29), Point(7.5, -20), Point(5, -22), Point(0, -15), Point(-5, -22),
                Point(-7.5, -20), Point(-11.5, -29)], coat.light, 0.3, inside: body)
    } else if coat.pattern != .plain {
        d.oval(0, -29, coat.pattern == .tuxedo ? 11 : 8.5, 14, coat.light, inside: body)
    }

    // Back feet peeking out, then the front legs
    let seam = coat.mark ?? coat.line
    for side in [-1.0, 1.0] { d.oval(side * 15.5, -2.8, 6.4, 3.8, pawColour(coat)) }
    for (side, lifted) in [(-1.0, leftArm), (1.0, rightArm)] where !lifted {
        d.line([Point(side * 5.4, -21), Point(side * 5.6, -5)], 8.6, coat.base)
        d.oval(side * 5.7, -2.9, 5.7, 4, pawColour(coat))
        d.line([Point(side * 10, -17), Point(side * 10.6, -6)], 1.1, seam)
    }
    d.line([Point(0, -14), Point(0, -2)], 1.1, seam)
}

/// A lifted front leg, in front of everything else.
func drawArm(_ d: Drawing, _ coat: Coat, _ side: Double, _ reach: Point) {
    let shoulder = Point(side * 11, -31)
    let elbow = Point((shoulder.x + reach.x) / 2 + side * 3.5, (shoulder.y + reach.y) / 2 + 4)
    d.line([shoulder, elbow, reach], 10.6, coat.shade, edge: true)
    d.oval(reach.x, reach.y, 7, 6.6, coat.shade)
    d.line([shoulder, elbow, reach], 9, coat.base)
    if coat.pattern == .tabby {
        d.line([Point(elbow.x - 3, elbow.y - 2), Point(elbow.x + 3, elbow.y + 2)], 2.2, coat.mark!)
    }
    d.oval(reach.x, reach.y, 6.2, 5.8, pawColour(coat))
}


// ---------- Poses ----------
// Each pose gets t, how far along the movement is, from 0 to 1.

func wave(_ t: Double) -> Double { sin(2 * .pi * t) }

func poseSit(_ d: Drawing, _ coat: Coat, _ t: Double, _ eyes: Mood, _ look: Double, _ up: Double) {
    drawSittingBody(d, coat, wave(coat.dog != nil ? 2 * t : t))      // dogs wag
    d.at(0, -57 + 0.5 * wave(t), turn: look * 3) { drawHead(d, coat, look: look, eyes: eyes, up: up) }
}

/// side = -1 for the left paw, 1 for the right one. The paw goes up and taps forward.
func poseSwat(_ d: Drawing, _ coat: Coat, _ t: Double, _ side: Double) {
    let lift = sin(.pi * min(1, t * 1.15))
    let tap = max(0, sin(2 * .pi * (t - 0.25)))
    let reach = Point(side * (7 + 22 * lift + 5 * tap), -6 - 58 * lift + 14 * tap)
    drawSittingBody(d, coat, 0.6, leftArm: side < 0, rightArm: side > 0)
    d.at(side * 2.5 * lift, -57, turn: side * 7 * lift) { drawHead(d, coat, look: side * 0.7 * lift, eyes: .tap, up: lift) }
    drawArm(d, coat, side, reach)
}

func poseGroom(_ d: Drawing, _ coat: Coat, _ t: Double) {
    let lick = wave(t)
    drawSittingBody(d, coat, 0.3 * wave(t), leftArm: true)
    d.at(-1.5, -56 - 0.8 * lick, turn: -9 + 3 * lick) { drawHead(d, coat, look: -0.15, eyes: .closed, mouth: .lick) }
    drawArm(d, coat, -1, Point(-7, -44 - 3.5 * lick))
}

func poseYawn(_ d: Drawing, _ coat: Coat, _ t: Double) {
    let amount = t > 0 && t < 1 ? pow(sin(.pi * t), 0.7) : 0
    drawSittingBody(d, coat, 0.2)
    d.at(0, -57 - 2 * amount, turn: -8 * amount) { drawHead(d, coat, look: 0.1, eyes: .closed, mouth: .open, openWide: amount) }
}

func poseDizzy(_ d: Drawing, _ coat: Coat, _ t: Double) {
    drawSittingBody(d, coat, wave(t))
    let around = 2 * .pi * t
    d.at(3 * cos(around), -56 + 1.5 * sin(around), turn: 6 * cos(around)) {
        drawHead(d, coat, eyes: .dizzy, mouth: .open, openWide: 0.25)
    }
    for i in 0..<3 {
        let angle = around + Double(i) * 2 * .pi / 3
        let x = 25 * cos(angle), y = -89 + 6 * sin(angle)
        let star = (0..<10).map { corner -> Point in
            let radius = corner % 2 == 0 ? 4.6 : 2.1
            let spin = Double(corner) * .pi / 5 - .pi / 2
            return Point(x + radius * cos(spin), y + radius * sin(spin))
        }
        d.blob(star, 0xFFFFC83D, 0.05)
    }
}

func poseSleep(_ d: Drawing, _ coat: Coat, _ t: Double) {
    let breath = 0.5 + 0.5 * wave(t)
    let top = -30 - 2.2 * breath
    let body = d.blob([Point(-4, top), Point(14, top + 3), Point(27, -16), Point(28, -5), Point(18, 0), Point(-18, 0),
                       Point(-30, -5), Point(-29, -17), Point(-19, top + 4)], coat.base, 0.45)
    if coat.pattern == .tabby {
        for x in [-19.0, -11, -3] { d.line([Point(x - 1, top - 4), Point(x + 1.5, top + 10)], 2.7, coat.mark!, inside: body) }
    }
    if coat.pattern == .patches {
        d.blob([Point(-34, -34), Point(-12, -36), Point(-10, -20), Point(-22, -12), Point(-36, -14)], coat.mark2, 0.45, inside: body)
    }
    d.at(13, -16 - 0.5 * breath, turn: 7, wide: 0.9, tall: 0.9) { drawHead(d, coat, look: 0.1, eyes: .closed) }
    drawTail(d, coat, curve(Point(-25, -8), Point(-22, 1), Point(-8, 0), Point(2, -4)))

    // Two little Zs that float up
    for i in 0..<2 {
        let age = (t + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
        let size = 2.4 + 2.2 * age
        let x = 31 + 9 * age + 2 * wave(age), y = -38 - 24 * age
        let alpha = UInt32((255 * sin(.pi * age)).rounded(.toNearestOrEven))
        if alpha > 25 {
            let z = [Point(x - size, y - size), Point(x + size, y - size), Point(x - size, y + size), Point(x + size, y + size)]
            d.line(z, 4.4, alpha << 24 | 0xFFFFFF, bend: 0)
            d.line(z, 1.9, alpha << 24 | 0x5B6B8C, bend: 0)
        }
    }
}

/// How walking and running differ. The four numbers in starts say when each leg steps.
struct Gait {
    var stride, lift, bounce, stretch: Double
    var starts: (farBack: Double, nearBack: Double, farFront: Double, nearFront: Double)
    var headY, tailUp: Double
}

let WALK = Gait(stride: 8, lift: 5, bounce: 1.4, stretch: 0, starts: (0.5, 0, 0, 0.5), headY: -17, tailUp: 24)
let RUN = Gait(stride: 15, lift: 10, bounce: 6, stretch: 3.5, starts: (0.1, 0, 0.6, 0.5), headY: -14, tailUp: 13)

func poseMoving(_ d: Drawing, _ coat: Coat, _ t: Double, _ gait: Gait) {
    let height = -30 - gait.bounce * (0.5 + 0.5 * sin((gait.stretch == 0 ? 4 : 2) * .pi * t))
    let longer = gait.stretch * cos(2 * .pi * t)

    func foot(_ home: Double, _ start: Double) -> Point {
        let angle = 2 * .pi * (t + start)
        return Point(home + gait.stride * cos(angle), -gait.lift * max(0, sin(-angle)))
    }

    let tail = curve(Point(-21 - longer, height - 3), Point(-34 - longer, height - 2), Point(-37, height - gait.tailUp * 0.6),
                     Point(-41 + 4 * wave(t), height - gait.tailUp + 3 * wave(t + 0.2)))
    drawLeg(d, coat, Point(-15 - longer, height + 6), foot(-14 - longer, gait.starts.farBack), far: true, bend: -3)
    drawLeg(d, coat, Point(13 + longer, height + 6), foot(15 + longer, gait.starts.farFront), far: true)
    drawTail(d, coat, tail)

    let long = 25 + longer, thick = 13.5 - longer * 0.35
    let body = d.blob([Point(-long, height - 1), Point(-long + 6, height - thick + 2), Point(0, height - thick + 1.5),
                       Point(long - 6, height - thick), Point(long, height), Point(long - 5, height + thick - 2),
                       Point(0, height + thick - 1), Point(-long + 6, height + thick - 1)], coat.base, 0.45)
    if coat.pattern == .tabby {
        for x in [-15.0, -8, -1] {
            d.line([Point(x - 1.5, height - thick - 3), Point(x + 1, height - 1)], 2.8, coat.mark!, inside: body)
        }
    }
    if coat.pattern == .patches {
        d.blob([Point(-20, height - 20), Point(0, height - 20), Point(1, height - 4), Point(-9, height + 3), Point(-19, height - 3)],
               coat.mark2, 0.45, inside: body)
    }
    if coat.pattern != .plain { d.oval(6, height + thick, 17, 5.5, coat.light, inside: body) }

    drawLeg(d, coat, Point(-16 - longer, height + 5), foot(-15 - longer, gait.starts.nearBack), width: 9.5, bend: -3)
    drawLeg(d, coat, Point(12 + longer, height + 6), foot(14 + longer, gait.starts.nearFront))
    d.at(22 + longer * 0.8, height + gait.headY, turn: 3 * wave(t), wide: 0.88, tall: 0.88) { drawHead(d, coat, look: 0.75) }
}

/// Down low with its bottom up, wiggling, just before it jumps after something.
func poseWiggle(_ d: Drawing, _ coat: Coat, _ t: Double) {
    let sway = 2.6 * wave(t)
    drawLeg(d, coat, Point(-13 + sway, -20), Point(-10, 0), far: true, bend: -4)
    drawLeg(d, coat, Point(13, -13), Point(29, 0), far: true, bend: -3)
    drawTail(d, coat, curve(Point(-21 + sway, -30), Point(-33 + sway, -34), Point(-37 + sway, -50), Point(-31 + 6 * wave(t + 0.2), -63)))
    d.at(sway * 0.6, -22, turn: 17) {
        let body = d.blob([Point(-26, 0), Point(-20, -12), Point(0, -12.5), Point(19, -12), Point(26, 0), Point(19, 11),
                           Point(0, 12), Point(-20, 13)], coat.base, 0.45)
        if coat.pattern == .tabby {
            for x in [-15.0, -8, -1] { d.line([Point(x - 1.5, -17), Point(x + 1, -1)], 2.8, coat.mark!, inside: body) }
        }
        if coat.pattern == .patches {
            d.blob([Point(-20, -20), Point(0, -20), Point(1, -4), Point(-9, 3), Point(-19, -3)], coat.mark2, 0.45, inside: body)
        }
    }
    drawLeg(d, coat, Point(-15 + sway, -19), Point(-15, 0), width: 10.5, bend: -5)
    drawLeg(d, coat, Point(11, -12), Point(25, 0), bend: -3)
    d.at(23, -26, turn: 3, wide: 0.88, tall: 0.88) { drawHead(d, coat, look: 0.75, eyes: .wide) }
}

/// How many pictures each movement has.
let FRAMES: [Pose: Int] = [.sit: 16, .walk: 12, .run: 12, .swat: 10, .wiggle: 8, .groom: 12, .yawn: 16, .dizzy: 16, .sleep: 24]


// ---------- Painting ----------

func cgColour(_ c: UInt32) -> CGColor {
    CGColor(srgbRed: Double(c >> 16 & 255) / 255, green: Double(c >> 8 & 255) / 255, blue: Double(c & 255) / 255, alpha: Double(c >> 24) / 255)
}

/// A smooth line through the points, the way Windows' drawing tools do it. bend = how round the corners are.
func makePath(_ shape: Shape) -> CGPath {
    let p = shape.points, n = p.count, path = CGMutablePath(), closed = !shape.isLine
    func point(_ i: Int) -> Point { closed ? p[(i + n) % n] : p[max(0, min(n - 1, i))] }
    func pull(_ i: Int, _ way: Double) -> CGPoint {
        let before = point(i - 1), after = point(i + 1), here = point(i)
        return CGPoint(x: here.x + way * shape.bend / 3 * (after.x - before.x), y: here.y + way * shape.bend / 3 * (after.y - before.y))
    }
    path.move(to: CGPoint(x: p[0].x, y: p[0].y))
    for i in 0..<(closed ? n : n - 1) {
        let next = point(i + 1)
        path.addCurve(to: CGPoint(x: next.x, y: next.y), control1: pull(i, 1), control2: pull(closed ? (i + 1) % n : i + 1, -1))
    }
    if closed { path.closeSubpath() }
    return path
}

/// Turn a drawing into a picture. scale = pixels per grid step.
func paint(_ drawing: Drawing, scale: Double, left: Double, top: Double, width gridWidth: Double, height gridHeight: Double) -> CGImage {
    let width = Int((gridWidth * scale).rounded(.up)), height = Int((gridHeight * scale).rounded(.up))
    let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    canvas.translateBy(x: 0, y: Double(height))          // from here on, y goes down
    canvas.scaleBy(x: scale, y: -scale)
    canvas.translateBy(x: -left, y: -top)
    canvas.setLineJoin(.round)

    func stroke(_ path: CGPath, _ width: Double, _ colour: UInt32, flat: Bool = false) {
        canvas.setLineCap(flat ? .butt : .round)
        canvas.setLineWidth(width)
        canvas.setStrokeColor(cgColour(colour))
        canvas.addPath(path)
        canvas.strokePath()
    }

    let paths = drawing.shapes.map(makePath)
    for (shape, path) in zip(drawing.shapes, paths) where shape.edge {       // first the light edge around everything
        stroke(path, shape.width + 2 * OUTLINE, OUTLINE_COLOUR)
    }
    if let rim = drawing.rim {
        for (shape, path) in zip(drawing.shapes, paths) where shape.edge { stroke(path, shape.width + 1.8, rim) }
    }
    for (shape, path) in zip(drawing.shapes, paths) {                        // then the colours
        canvas.saveGState()
        if let inside = shape.inside {
            canvas.addPath(makePath(inside))
            canvas.clip()
        }
        if shape.isLine {
            stroke(path, shape.width, shape.colour, flat: shape.flat)
        } else {
            canvas.setFillColor(cgColour(shape.colour))
            canvas.addPath(path)
            canvas.fillPath()
        }
        canvas.restoreGState()
    }
    return canvas.makeImage()!
}

/// The shapes of one picture of the cat.
func catDrawing(_ coat: Coat, _ pose: Pose, _ frame: Int, _ extra: Extra, mirror: Bool = false, tilt: Double = 0, eyes: String = "Round") -> Drawing {
    let d = Drawing(eyes: eyes, rim: coat.rim), t = Double(frame) / Double(FRAMES[pose]!)
    d.at(wide: mirror ? -1 : 1) {
        d.at(0, -25, turn: tilt) {
            d.at(0, 25) {
                switch pose {
                case .sit:
                    if case let .face(mood, look, up) = extra { poseSit(d, coat, t, mood, look, up) } else { poseSit(d, coat, t, .open, 0, 0) }
                case .swat:
                    if case let .side(side) = extra { poseSwat(d, coat, t, Double(side)) } else { poseSwat(d, coat, t, -1) }
                case .walk: poseMoving(d, coat, t, WALK)
                case .run: poseMoving(d, coat, t, RUN)
                case .wiggle: poseWiggle(d, coat, t)
                case .groom: poseGroom(d, coat, t)
                case .yawn: poseYawn(d, coat, t)
                case .dizzy: poseDizzy(d, coat, t)
                case .sleep: poseSleep(d, coat, t)
                }
            }
        }
    }
    return d
}

/// One picture of the cat. Also gives the spot between the ears, in grid steps from the picture's corner.
func drawCat(_ coat: Coat, _ pose: Pose, _ frame: Int, _ extra: Extra, scale: Double, mirror: Bool, tilt: Double, eyes: String) -> (CGImage, Point) {
    let drawing = catDrawing(coat, pose, frame, extra, mirror: mirror, tilt: tilt, eyes: eyes)
    let picture = paint(drawing, scale: scale, left: LEFT, top: TOP, width: RIGHT - LEFT, height: BOTTOM - TOP)
    return (picture, Point(drawing.earTip.x - LEFT, drawing.earTip.y - TOP))
}

/// Only the head, for the menu bar, the settings and the app's icon.
func drawFace(_ coat: Coat, pixels: Int, eyes: String = "Round", mood: Mood = .open) -> CGImage {
    let drawing = Drawing(eyes: eyes, rim: coat.rim)
    drawHead(drawing, coat, eyes: mood)
    let side = coat.dog != nil ? 77.0 : 60.0, top = coat.dog != nil ? -42.0 : -35.0      // floppy ears need more room
    return paint(drawing, scale: Double(pixels) / side, left: -side / 2, top: top, width: side, height: side)
}

/// The red dot. The middle of the picture is where I click. link = with a ring, for things I can click.
func drawLaser(pixels: Int, link: Bool = false) -> CGImage {
    let d = Drawing()
    if link {
        let ring = (0..<17).map { Point(9 * cos(Double($0) * .pi / 8), 9 * sin(Double($0) * .pi / 8)) }
        d.line(ring, 3, 0x70FFFFFF)
        d.line(ring, 1.7, 0xFFFF1A1A)
    } else {
        for i in 0..<16 {                    // a soft glow, stronger towards the middle
            let radius = 12.5 - Double(i) * 0.5
            d.oval(0, 0, radius, radius, 0x0EFF1A1A, edge: false)
        }
    }
    d.oval(0, 0, 5, 5, 0x70FFFFFF, edge: false)      // a faint light rim, so it shows on red things too
    d.oval(0, 0, 4.4, 4.4, 0xFFFF1A1A, edge: false)
    return paint(d, scale: Double(pixels) / 32, left: -16, top: -16, width: 32, height: 32)
}
