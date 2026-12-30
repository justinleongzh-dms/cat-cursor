// Cat Cursor for Mac: what the cat does.
//
// The same sums as cat_brain.py: the mouse's position goes in, the cat's position and pose come out.
// Here y goes DOWN from the top of the main screen, like on Windows. CatCursor.swift turns it around for the Mac.
//
// Distances are in steps of the drawing grid (see CatArt.swift), so they grow with the size of the cat.

import Foundation

let HALF_CAT = 28.0          // from the middle of the cat to its side
let BELOW = 78.0             // how far below the mouse its feet are
let START_CHASE = 70.0       // the mouse must get this far away before the cat gets up
let WORTH_A_WIGGLE = 170.0   // a jump this far, after a rest, gets a little bottom wiggle first
let ARRIVED = 3.0
let SLOWEST = 130.0, FASTEST = 3200.0
let RUN_ABOVE = 330.0        // faster than this is running, slower is walking
let STEP_LENGTH: [Pose: Double] = [.walk: 62, .run: 150]     // distance covered in one round of leg movements

let SECONDS: [Pose: Double] = [.swat: 0.34, .wiggle: 0.17, .groom: 0.7, .yawn: 1.5, .dizzy: 0.8, .sleep: 3.6, .sit: 3.2]
let GROOM_ROUNDS = 4.0
let WIGGLE_ROUNDS = 2.0
let DIZZY_FOR = 1.0
let HAPPY_FOR = 0.8          // smiling eyes when it has caught up
let SLEEP_AFTER = 30.0       // seconds without the mouse moving or clicking

/// Left, top, right and bottom of a screen.
struct Edges {
    var left, top, right, bottom: Double
}

final class Cat {
    var x: Double
    var y: Double
    var pose = Pose.sit
    var t = 0.0                  // how far along the movement is, 0 to 1
    var extra = Extra.face(.open, look: 0, up: 0)
    var mirror = false           // true = looking left
    var tilt = 0.0
    var moving = false
    var action: Pose?            // swat, wiggle, groom, yawn or dizzy, while it lasts

    private var side = 1.0               // which side of the mouse the cat sits on
    private var clock = 0.0
    private var quietSince = 0.0         // when the mouse last did something
    private var gaitSpeed = 0.0
    private var restedSince = 0.0        // when it last stopped walking
    private var happyUntil = 0.0
    private var actionTime = 0.0
    private var swatSide = -1
    private var nextGroom = 20.0
    private var nextBlink = 2.0
    private var speed = 0.0              // how fast the mouse moves, smoothed
    private var lastMouse: Point?
    private var turningX: Double?        // for noticing that the mouse is being shaken
    private var shakeWay = 0.0
    private var turns: [Double] = []
    private var notDizzyUntil = 0.0
    var random: (ClosedRange<Double>) -> Double = { Double.random(in: $0) }

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    // ----- One moment later -----

    /// unit = screen points per grid step. room = how much space the pointer needs on its left and right side.
    func update(seconds: Double, mouse: Point, unit: Double, screen: Edges, leftClick: Bool = false,
                rightClick: Bool = false, isPointer: Bool = false, room: (Double, Double) = (9, 9)) {
        clock += seconds
        let last = lastMouse ?? mouse
        let movedX = mouse.x - last.x, movedY = mouse.y - last.y
        lastMouse = mouse
        let distance = hypot(movedX, movedY) / unit
        if seconds > 0 {
            let blend = min(1, seconds * 12)
            speed += (distance / seconds - speed) * blend
        }

        if distance > 0 || leftClick || rightClick {
            if pose == .sleep { nextGroom = clock + 8 }
            quietSince = clock
        }
        if isShaken(mouse.x / unit) { start(.dizzy) }

        if isPointer {
            moveAsPointer(mouse, movedX, unit)
        } else {
            moveBeside(seconds, mouse, unit, screen, room)
        }

        if moving && action != .dizzy {
            action = nil
        } else if leftClick || rightClick {
            if action != .dizzy && action != .wiggle {
                swatSide = rightClick ? 1 : -1
                if !isPointer { swatSide = mouse.x > x ? 1 : -1 }     // tap at the dot, wherever it is
                start(.swat)
            }
        }
        var look = 0.0, up = 0.0
        if !isPointer {                  // its eyes follow the dot
            let aside = (mouse.x - x) / unit * (mirror ? -1 : 1)
            look = aside > 14 ? 0.5 : aside < -14 ? -0.5 : 0
            up = mouse.y < y - 60 * unit ? 1 : 0
        }
        choosePose(seconds, look, up)
    }

    /// Five quick changes of direction within a second.
    private func isShaken(_ x: Double) -> Bool {
        let turning = turningX ?? x
        turningX = turning
        if (x - turning) * shakeWay >= 0 {
            if shakeWay == 0 && abs(x - turning) > 40 { shakeWay = x > turning ? 1 : -1 }
            if shakeWay != 0 { turningX = x }
        } else if abs(x - turning) > 40 {
            shakeWay = -shakeWay
            turningX = x
            turns.append(clock)
        }
        turns = turns.filter { clock - $0 < 1.0 }
        if turns.count >= 5 && clock > notDizzyUntil {
            turns = []
            notDizzyUntil = clock + DIZZY_FOR + 2
            return true
        }
        return false
    }

    // ----- Where the cat goes -----

    /// The normal way: the cat runs to a spot next to the pointer.
    private func moveBeside(_ seconds: Double, _ mouse: Point, _ unit: Double, _ screen: Edges, _ room: (Double, Double)) {
        let roomRight = screen.right - mouse.x
        if roomRight < 95 * unit {
            side = -1
        } else if roomRight > 140 * unit {
            side = 1
        }
        var goalX = mouse.x + (side > 0 ? HALF_CAT * unit + room.1 : -HALF_CAT * unit - room.0)
        var goalY = min(mouse.y + BELOW * unit, screen.bottom - 4 * unit)
        goalX = max(screen.left + 30 * unit, goalX)
        goalY = max(screen.top + 92 * unit, goalY)

        let wayX = goalX - x, wayY = goalY - y
        let distance = hypot(wayX, wayY) / unit
        let inMyWay = abs(mouse.x - x) < 26 * unit && y - 88 * unit < mouse.y && mouse.y < y + 3 * unit
        if !moving && action != .dizzy && action != .wiggle {
            if distance > WORTH_A_WIGGLE && clock - restedSince > 3 && pose != .sleep {
                mirror = wayX < 0
                start(.wiggle)
            } else if distance > START_CHASE || (inMyWay && distance > ARRIVED + 5) {
                moving = true
            }
        }
        if moving && (distance < ARRIVED || action == .dizzy) {
            moving = false
            restedSince = clock
            happyUntil = clock + HAPPY_FOR
        }
        if !moving {
            gaitSpeed = 0
            return
        }

        gaitSpeed = max(SLOWEST, min(FASTEST, distance * 6.5))
        let step = min(1, gaitSpeed * seconds / distance)
        x += wayX * step
        y += wayY * step
        if abs(wayX) > 4 * unit { mirror = wayX < 0 }
        let slope = atan2(wayY, max(abs(wayX), 1)) * 180 / .pi
        let wanted = distance > 20 ? max(-28, min(28, slope * 0.6)) : 0
        tilt += (wanted - tilt) * min(1, seconds * 10)
    }

    /// The cat is the pointer: it is always exactly where the mouse is.
    private func moveAsPointer(_ mouse: Point, _ movedX: Double, _ unit: Double) {
        x = mouse.x
        y = mouse.y
        gaitSpeed = speed
        tilt = 0
        if speed > 60 && action != .dizzy { moving = true }
        if speed < 25 || action == .dizzy { moving = false }
        if abs(movedX) > 1.5 * unit { mirror = movedX < 0 }
    }

    // ----- What it looks like -----

    private func start(_ what: Pose) {
        action = what
        actionTime = 0
    }

    /// Carry on with this pose, or start it from the beginning.
    private func advance(_ next: Pose, _ seconds: Double, _ length: Double) {
        if pose != next {
            pose = next
            t = 0
        } else {
            t = (t + seconds / length).truncatingRemainder(dividingBy: 1)
        }
    }

    private func choosePose(_ seconds: Double, _ look: Double, _ up: Double) {
        extra = .none
        if moving {
            let next: Pose = gaitSpeed > (pose == .run ? RUN_ABOVE * 0.75 : RUN_ABOVE) ? .run : .walk
            let oldT = t
            let roundsPerSecond = min(4.2, gaitSpeed / STEP_LENGTH[next]!)
            let switching = (pose == .walk || pose == .run) && pose != next
            advance(next, seconds, 1 / max(0.8, roundsPerSecond))
            if switching { t = oldT }        // change pace without a jump in the legs
            return
        }

        tilt = 0
        let quiet = clock - quietSince
        if action != nil {
            doAction(seconds)
            if action != nil || moving { return }        // moving = the wiggle just ended and it is off
        }
        if pose == .sleep && quiet > SLEEP_AFTER {
            advance(.sleep, seconds, SECONDS[.sleep]!)
            return
        }
        if quiet > SLEEP_AFTER {
            start(.yawn)
            doAction(0)
            return
        }
        if clock > nextGroom && quiet > 4 {
            nextGroom = clock + random(25...50)
            start(.groom)
            doAction(0)
            return
        }

        advance(.sit, seconds, SECONDS[.sit]!)
        var eyes = Mood.open
        if clock < happyUntil {
            eyes = .happy
        } else if clock > nextBlink {
            eyes = .blink
            if clock > nextBlink + 0.14 { nextBlink = clock + random(2...5.5) }
        }
        extra = .face(eyes, look: look, up: up)
    }

    private func doAction(_ seconds: Double) {
        guard let now = action else { return }
        actionTime += seconds
        let lasts: Double
        switch now {
        case .groom: lasts = SECONDS[.groom]! * GROOM_ROUNDS
        case .wiggle: lasts = SECONDS[.wiggle]! * WIGGLE_ROUNDS
        case .dizzy: lasts = DIZZY_FOR
        default: lasts = SECONDS[now]!
        }
        if actionTime >= lasts {
            action = nil
            if now == .yawn && clock - quietSince > SLEEP_AFTER {
                pose = .sleep
                t = 0
            }
            if now == .wiggle {
                restedSince = clock          // now go, without another wiggle
                moving = true
            }
            return
        }
        // A mouse that wakes up stops the washing and yawning
        if (now == .groom || now == .yawn) && clock - quietSince < 0.05 {
            action = nil
            return
        }
        pose = now
        t = (actionTime / SECONDS[now]!).truncatingRemainder(dividingBy: 1)
        if now == .swat { extra = .side(swatSide * (mirror ? -1 : 1)) }
    }
}
