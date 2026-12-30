# Cat Cursor: the drawings.
#
# Every picture of the cat is drawn here from simple curves, so it stays sharp at any size.
# Nothing in this file knows about the mouse. cat_cursor.py decides which picture to show.
#
# The cat is drawn on a grid where (0, 0) is the floor under the middle of the cat.
# x goes right, y goes DOWN, so the ears are at about y = -85. The cat looks to the right.
#
# To save every picture as a PNG (for looking at them, or for a Mac version):
#   python\python.exe cat_art.py some_folder

import ctypes
import math
import os
import sys
from contextlib import contextmanager
from ctypes import wintypes as w

P = ctypes.c_void_p
F = ctypes.c_float

# The part of the grid that fits in one picture
LEFT, TOP, RIGHT, BOTTOM = -70, -106, 70, 40

SHARPNESS = 3          # draw this many times bigger, then shrink, for smooth edges
OUTLINE = 2.6          # the light edge that keeps the cat visible on any background
OUTLINE_COLOUR = 0xFFFFFFFF


# ---------- The cats and dogs ----------
# base = fur, shade = the legs further away, light = muzzle and chest, mark = stripes or patches
# dog = floppy ears and a bigger nose, "fluffy" or "smooth". rim = a thin line around fur that is nearly white.

COATS = {
    "Tangle": dict(pattern="tabby", base=0xFFF0983E, shade=0xFFD67E2A, light=0xFFFFE6C4, mark=0xFFC4641A,
                   inner=0xFFF7B9A0, nose=0xFFD9606A, iris=None, line=0xFF6B3410),
    "Tabby": dict(pattern="tabby", base=0xFFAD8660, shade=0xFF8C6A48, light=0xFFF2E0C6, mark=0xFF4B3627, forehead="M",
                  inner=0xFFE0AE9A, nose=0xFFC9705F, iris=0xFFA6CF5E, line=0xFF38261B),
    "Midnight": dict(pattern="plain", base=0xFF2B2A33, shade=0xFF1D1C24, light=0xFF383742, mark=None,
                     inner=0xFF5A4A58, nose=0xFF8A6A74, iris=0xFFFFC83D, line=0xFF8E8C9A),
    "Smoke": dict(pattern="tabby", base=0xFF9AA3AE, shade=0xFF7F8894, light=0xFFE9EDF1, mark=0xFF636C78,
                  inner=0xFFE8B4B4, nose=0xFFC97880, iris=0xFF9BD46A, line=0xFF3F4650),
    "Patches": dict(pattern="patches", base=0xFFFFF6EA, shade=0xFFE6D8C6, light=0xFFFFFFFF, mark=0xFFEC9440,
                    mark2=0xFF3A3338, inner=0xFFF5B8AE, nose=0xFFE27A82, iris=None, line=0xFF6A5648),
    "Latte": dict(pattern="points", base=0xFFF1E2CB, shade=0xFFDCC8AB, light=0xFFFFF5E6, mark=0xFF6E5142,
                  inner=0xFF9A7768, nose=0xFF4A332A, iris=0xFF62B4F0, line=0xFF3A2820),
    "Tuxedo": dict(pattern="tuxedo", base=0xFF2F3038, shade=0xFF212229, light=0xFFFFFFFF, mark=None,
                   inner=0xFFE0A0A4, nose=0xFFE27A82, iris=0xFF9BD46A, line=0xFF6A6B78),
    "Kona": dict(pattern="dog", dog="fluffy", base=0xFFFBF6EE, shade=0xFFE3D5C3, light=0xFFFFFFFF, mark=0xFFD9C9B5,
                 ear=0xFFF0DFC6, nose=0xFF9C6A64, iris=None, line=0xFF5A4038, rim=0xFFCDBBA6),
    "Golden": dict(pattern="dog", dog="smooth", base=0xFFE9B565, shade=0xFFCB9446, light=0xFFFBE6BE, mark=0xFFC48C3E,
                   ear=0xFFCE9342, nose=0xFF3A2A26, iris=None, line=0xFF5E3D1C),
}


# ---------- The eyes ----------
# For each choice: what the eyes look like in each mood. A mood that isn't listed is drawn as it is.

EYES = {
    "Round": {"blink": "closed", "tap": "wide"},
    "Squeezed": dict.fromkeys(("open", "wide", "happy", "blink", "tap"), "squeezed"),        # > <
    "Smiling": dict.fromkeys(("open", "wide", "happy", "blink", "tap"), "happy"),            # ^ ^
    "Mix": {"blink": "closed", "tap": "squeezed", "happy": "squeezed"},     # round, and > < when it taps or is happy
}


# ---------- Collecting shapes ----------

class Drawing:
    """A list of shapes. They are painted later, first their light edges and then their colours."""

    def __init__(self, eyes="Round", rim=None):
        self.rim = rim
        self.eyes = EYES[eyes]
        self.shapes = []
        self.places = [(1, 0, 0, 1, 0, 0)]
        self.ear_tip = (0, 0)

    @contextmanager
    def at(self, x=0, y=0, turn=0, wide=1, tall=1):
        """Everything drawn inside this block is moved, turned (in degrees) and stretched."""
        a, b, c, d, e, f = self.places[-1]
        cos, sin = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        a2, b2, c2, d2 = cos * wide, sin * wide, -sin * tall, cos * tall
        self.places.append((a * a2 + c * b2, b * a2 + d * b2, a * c2 + c * d2, b * c2 + d * d2,
                            a * x + c * y + e, b * x + d * y + f))
        yield
        self.places.pop()

    def place(self, points):
        a, b, c, d, e, f = self.places[-1]
        return [(a * x + c * y + e, b * x + d * y + f) for x, y in points]

    def size(self):
        a, b, c, d, _, _ = self.places[-1]
        return math.sqrt(abs(a * d - b * c))

    def blob(self, points, colour, bend=0.5, inside=None, edge=True):
        """A closed shape through these points. inside = only paint where it overlaps that shape."""
        shape = dict(kind="blob", points=self.place(points), colour=colour, bend=bend, inside=inside,
                     edge=edge and inside is None)
        self.shapes.append(shape)
        return shape

    def oval(self, x, y, rx, ry, colour, inside=None, edge=True):
        steps = [i * math.pi / 6 for i in range(12)]
        points = [(x + rx * math.cos(s), y + ry * math.sin(s)) for s in steps]
        return self.blob(points, colour, 0.36, inside, edge)

    def line(self, points, width, colour, inside=None, edge=False, bend=0.5, flat=False):
        shape = dict(kind="line", points=self.place(points), colour=colour, width=width * self.size(), bend=bend,
                     inside=inside, edge=edge, flat=flat)
        self.shapes.append(shape)
        return shape


def curve(start, pull1, pull2, end, steps=16):
    """Points along a smooth curve from start to end, bent towards the two pull points."""
    points = []
    for i in range(steps + 1):
        t = i / steps
        k = 1 - t
        weights = (k * k * k, 3 * k * k * t, 3 * k * t * t, t * t * t)
        points.append(tuple(sum(weight * p[axis] for weight, p in zip(weights, (start, pull1, pull2, end)))
                            for axis in (0, 1)))
    return points


# ---------- Parts of the cat ----------

def paw_colour(coat):
    if coat["pattern"] == "points":
        return coat["mark"]
    if coat["pattern"] == "tuxedo":
        return coat["light"]
    return coat["base"]


def draw_dog_tail(d, coat, points):
    """A feathery tail, thickest in the middle, or a fluffy one."""
    if coat["dog"] == "fluffy":
        puffs = [(points[i], size) for i, size in ((2, 4.2), (5, 5), (8, 5.8), (11, 6.4), (14, 6.2), (16, 4.8))]
    else:
        puffs = [(point, 3 + 3 * math.sin(math.pi * min(1, i / 17)) ** 0.8) for i, point in enumerate(points)]
    d.line(points, 8, coat["shade"], edge=True)
    for (x, y), size in puffs:
        d.oval(x, y, size + 0.8, size + 0.8, coat["shade"])
    d.line(points, 6.4, coat["base"])
    for (x, y), size in puffs:
        d.oval(x, y, size, size, coat["base"], edge=False)


def draw_tail(d, coat, points, width=7.5):
    if coat.get("dog"):
        draw_dog_tail(d, coat, points)
        return
    colour = coat["mark"] if coat["pattern"] == "points" else coat["base"]
    if coat["pattern"] == "patches":
        colour = coat["mark"]
    d.line(points, width + 1.6, coat["shade"], edge=True)   # a thin darker rim, so it stands out from the body
    d.line(points, width, colour)
    if coat["pattern"] == "tabby":
        for start in (4, 7, 10):
            d.line(points[start:start + 2], width, coat["mark"], flat=True)
        d.line(points[14:], width, coat["mark"])
    if coat["pattern"] == "tuxedo":
        d.line(points[14:], width, coat["light"])


def draw_leg(d, coat, hip, foot, far=False, width=8.5, bend=2.5):
    """A leg from the hip to the foot, with a paw. far = the leg on the other side of the body."""
    colour = coat["shade"] if far else coat["base"]
    knee = ((hip[0] + foot[0]) / 2 + bend, (hip[1] + foot[1]) / 2)
    d.line([hip, knee, (foot[0], foot[1] - 3.5)], width, colour, edge=True)
    paw = paw_colour(coat)
    if far and paw == coat["base"]:
        paw = coat["shade"]
    d.oval(foot[0] + 1.5, foot[1] - 3.4, 6, 3.8, paw)


def draw_eye(d, coat, x, y, rx, state, side):
    line = coat["line"]
    state = d.eyes.get(state, state)
    if coat["pattern"] == "patches" and side < 0:
        line = 0xFFF3E4D2            # this eye is on the dark patch
    if state == "closed":
        d.line([(x - rx, y), (x, y + 2.6), (x + rx, y)], 1.7, line)
    elif state == "happy":
        d.line([(x - rx, y + 2), (x, y - 1.6), (x + rx, y + 2)], 1.7, line)
    elif state == "squeezed":
        d.line([(x + side * rx, y - 4.6), (x - side * rx * 0.75, y), (x + side * rx, y + 4.6)], 2.5, line, bend=0)
    elif state == "dizzy":
        spiral = []
        for i in range(19):
            angle = i * 0.72
            spiral.append((x + side * 0.31 * i * math.cos(angle), y + 0.31 * i * math.sin(angle)))
        d.oval(x, y, 6.2, 6.4, 0xFFFFFFFF, edge=False)
        d.line(spiral, 1.4, 0xFF3A3338)
    else:
        ry = 7.4 if state == "wide" else 6.5
        if coat["iris"]:
            d.oval(x, y, rx + 0.5, ry + 0.2, coat["iris"], edge=False)
            d.oval(x + 0.3, y, rx * (0.8 if state == "wide" else 0.6), ry * 0.84, 0xFF17151C, edge=False)
        else:
            d.oval(x, y, rx, ry, 0xFF2A1C18, edge=False)
        d.oval(x + 1.2, y - 2.5, 2, 2.2, 0xFFFFFFFF, edge=False)
        d.oval(x - 1.5, y + 2.8, 1, 1, 0xB0FFFFFF, edge=False)


def draw_head(d, coat, look=0.0, eyes="open", mouth="smile", open_wide=0.0, up=0):
    """The head, around its own middle. look = -1 looks left, 0 at me, 1 right. up = 1 looks up."""
    with d.at(wide=1.06, tall=1.06):
        draw_skull(d, coat, look, eyes, mouth, open_wide, up)


def draw_dog_fur(d, coat, look, up):
    """A dog's head without its face: skull, floppy ears, muzzle. Gives back the skull."""
    base, shift, fluffy = coat["base"], look * 7, coat["dog"] == "fluffy"
    if fluffy:
        # Soft messy hair on top, then a round head with a wavy edge
        for x, height, lean in ((-12, 19.5, -4), (12, 19, 5), (-6, 23.5, -4.5), (7, 22.5, 5), (0, 25, 2.5)):
            d.blob([(x - 6.5, -10), (x - 5 + lean * 0.4, -height + 6), (x + lean, -height), (x + 4.5 + lean * 0.4, -height + 6),
                    (x + 6.5, -10)], base, 0.5)
        points = []
        for i in range(26):
            angle = 2 * math.pi * i / 26
            out = 1.0 if i % 2 == 0 else 0.93
            points.append((24 * out * math.cos(angle), -0.5 + 19 * out * math.sin(angle)))
        skull = d.blob(points, base, 0.5)
        for x, top, way in ((-6.5, -17, -2.5), (-0.5, -18, 2), (6.5, -16.5, 3)):     # a few hairs over the forehead
            d.line([(x, top), (x + way * 0.3 + shift * 0.4, top + 4), (x + way + shift * 0.5, top + 7)], 1, coat["mark"],
                   edge=False)
    else:
        skull = d.blob([(0, -20.5), (12, -18.5), (20.5, -10), (22.5, 2), (18, 13), (8, 18.5), (-8, 18.5), (-18, 13),
                        (-22.5, 2), (-20.5, -10), (-12, -18.5)], base, 0.45)

    for side in (-1, 1):
        lean = -look * 3
        if fluffy:
            shape = [(13, -15.5), (21, -14), (28, -6), (31.5, 4), (31, 12), (28.5, 11), (27.5, 17), (24.5, 14), (21.5, 17),
                     (19.5, 9), (18.5, 0)]
        else:
            shape = [(13, -16.5), (20, -15.5), (25.5, -8), (28, 1), (26.5, 9.5), (22, 10), (19, 3), (17.5, -5)]
        shape = [(side * x + lean, y) for x, y in shape]
        d.line(shape + shape[:1], 1.8, coat["shade"], edge=True)
        d.blob(shape, coat["ear"], 0.42)

    muzzle_x, muzzle_y = shift * 1.15, 10.5 - 2 * up
    if fluffy:
        points = []
        for i in range(18):
            angle = 2 * math.pi * i / 18
            out = 1.0 if i % 2 == 0 else 0.86
            points.append((muzzle_x + 13 * out * math.cos(angle), muzzle_y + 8 * out * math.sin(angle)))
        d.blob([(x, y + 0.6) for x, y in points], coat["shade"], 0.5, inside=skull)
        d.blob(points, coat["light"], 0.5, inside=skull)
    else:
        d.oval(muzzle_x, muzzle_y, 11.5, 8.2, coat["light"], inside=skull)
        for side in (-1, 1):                 # lighter fur above the eyes
            d.oval(shift + side * 9.5, -8 - 2 * up, 4.2, 2.6, 0x80000000 | coat["light"] & 0xFFFFFF, inside=skull)
    return skull


def draw_cat_fur(d, coat, look, up):
    """A cat's head without its face: ears, skull and markings. Gives back the skull."""
    base, pattern = coat["base"], coat["pattern"]
    shift = look * 7
    ear_colours = [base, base]
    if pattern == "points":
        ear_colours = [coat["mark"], coat["mark"]]
    if pattern == "patches":
        ear_colours = [coat["mark2"], coat["mark"]]

    for side, colour in ((-1, ear_colours[0]), (1, ear_colours[1])):
        lean = -look * 2
        d.blob([(side * 22 + lean, -3), (side * 20.5 + lean, -18), (side * 18.5 + lean, -27.5),
                (side * 11 + lean, -23), (side * 3 + lean, -15), (side * 10, -4)], colour, 0.28)
        d.blob([(side * 18.5 + lean, -11), (side * 17.3 + lean, -22), (side * 9 + lean, -16)], coat["inner"], 0.15,
               edge=False)

    skull = d.blob([(0, -18.5), (12, -16.5), (21.5, -7), (24, 4), (18, 14), (8, 18), (-8, 18), (-18, 14), (-24, 4),
                    (-21.5, -7), (-12, -16.5)], base, 0.45)

    if pattern == "tabby":
        if coat.get("forehead") == "M":
            m = [(-9, -7.5), (-6, -14.5), (0, -9), (6, -14.5), (9, -7.5)]
            d.line([(x + shift * 0.7, y) for x, y in m], 2.4, coat["mark"], inside=skull, bend=0.12)
            d.line([(shift * 0.5, -21), (shift * 0.6, -14)], 2.6, coat["mark"], inside=skull)
        for x, bottom in ((-6, -10.5), (0, -8.5), (6, -10.5)) if "forehead" not in coat else ():
            d.line([(x + shift * 0.6, -21), (x * 0.85 + shift * 0.7, bottom)], 2.7, coat["mark"], inside=skull)
        for side in (-1, 1):
            d.line([(side * 26, 1), (side * 18.5, 2.6)], 2.4, coat["mark"], inside=skull)
            d.line([(side * 25, 8), (side * 18, 7.8)], 2.4, coat["mark"], inside=skull)
    if pattern == "patches":
        d.blob([(-28, -24), (-4, -24), (-3, -10), (-7, 4), (-18, 8), (-28, 6)], coat["mark2"], 0.4, inside=skull)
        d.blob([(6, -24), (28, -24), (28, 0), (17, 1), (8, -9)], coat["mark"], 0.4, inside=skull)
    if pattern == "points":
        d.oval(shift, 6, 14.5, 13, coat["mark"], inside=skull)
    if pattern == "tuxedo":
        d.blob([(shift, -7), (shift + 4, 3), (shift + 14, 9), (shift + 9, 22), (shift - 9, 22), (shift - 14, 9),
                (shift - 4, 3)], coat["light"], 0.4, inside=skull)
    elif pattern != "points":
        d.oval(shift * 1.1, 10 - 2 * up, 10, 6.8, coat["light"], inside=skull)

    return skull


def draw_skull(d, coat, look, eyes, mouth, open_wide, up):
    pattern, shift, dog = coat["pattern"], look * 7, coat.get("dog")
    skull = (draw_dog_fur if dog else draw_cat_fur)(d, coat, look, up)

    # Pink cheeks. The eye further away looks a little narrower when the head is turned
    for side in (-1, 1):
        d.oval(shift + side * 16.6, 8.8 - 2 * up, 3.9, 2.4, 0x78FF7480, inside=skull)
        away = max(0, side * look)
        draw_eye(d, coat, shift + side * 10.5, 1 - 2.4 * up, 5.3 - away * 1.3, eyes, side)

    nose_x, nose_y = shift * 1.25, 7.6 - 2 * up
    line = coat["line"]
    if pattern in ("tuxedo", "patches"):
        line = 0xFF6A5648
    if pattern == "points":
        line = 0xFFE8D6BC
    if mouth == "open":
        size = max(0.15, open_wide)
        d.oval(nose_x, nose_y + 3 + 3.6 * size, 3 + 2.2 * size, 1.2 + 4.6 * size, 0xFF7A2A36, edge=False)
        d.oval(nose_x, nose_y + 4 + 5.6 * size, 2 + 1.2 * size, 0.6 + 2 * size, 0xFFF08C98, edge=False)
    else:
        if dog == "smooth" and mouth == "smile" and eyes != "closed":       # tongue out
            d.oval(nose_x, nose_y + 7, 2.9, 3.7, 0xFFD9606E, edge=False)
            d.oval(nose_x, nose_y + 6.8, 2.3, 3.2, 0xFFF58E9A, edge=False)
        d.line([(nose_x - 4.4, nose_y + 3.4), (nose_x - 2, nose_y + 5), (nose_x, nose_y + 2.4)], 1.3, line)
        d.line([(nose_x + 4.4, nose_y + 3.4), (nose_x + 2, nose_y + 5), (nose_x, nose_y + 2.4)], 1.3, line)
    if mouth == "lick":
        d.oval(nose_x, nose_y + 5.8, 2.2, 2.9, 0xFFF08C98, edge=False)
    if dog:
        d.oval(nose_x, nose_y - 0.6, 4, 2.9, coat["nose"], edge=False)
        d.oval(nose_x - 1.2, nose_y - 1.7, 1.2, 0.6, 0x90FFFFFF, edge=False)
    else:
        d.blob([(nose_x - 2.5, nose_y - 1), (nose_x + 2.5, nose_y - 1), (nose_x, nose_y + 1.9)], coat["nose"], 0.25,
               edge=False)
    d.ear_tip = d.place([(0, -21)])[0]


def draw_sitting_body(d, coat, tail_swing, left_arm=None, right_arm=None):
    """Sitting and facing me. An arm is the spot its paw reaches for; None = standing on it."""
    tail = curve((12, -6), (30, 2), (43, -8), (36 + 5 * tail_swing, -27 - 3 * tail_swing))
    draw_tail(d, coat, tail)

    body = d.blob([(0, -47), (11, -41), (16, -27), (21, -11), (18, -1.5), (0, 0), (-18, -1.5), (-21, -11),
                   (-16, -27), (-11, -41)], coat["base"], 0.42)
    if coat["pattern"] == "tabby":
        for y in (-27, -20, -13):
            for side in (-1, 1):
                d.line([(side * 26, y - 1), (side * 14.5, y + 1.2)], 2.5, coat["mark"], inside=body)
    if coat["pattern"] == "patches":
        d.blob([(8, -40), (28, -36), (28, -10), (15, -9), (10, -22)], coat["mark2"], 0.45, inside=body)
        d.blob([(-28, -22), (-14, -20), (-13, -6), (-28, 2)], coat["mark"], 0.45, inside=body)
    if coat["pattern"] != "plain":
        if coat.get("dog"):
            d.blob([(-10, -42), (10, -42), (11.5, -29), (7.5, -20), (5, -22), (0, -15), (-5, -22), (-7.5, -20), (-11.5, -29)],
                   coat["light"], 0.3, inside=body)
        else:
            d.oval(0, -29, 8.5 if coat["pattern"] != "tuxedo" else 11, 14, coat["light"], inside=body)

    # Back feet peeking out, then the front legs
    for side in (-1, 1):
        d.oval(side * 15.5, -2.8, 6.4, 3.8, paw_colour(coat))
    for side, arm in ((-1, left_arm), (1, right_arm)):
        if arm is None:
            d.line([(side * 5.4, -21), (side * 5.6, -5)], 8.6, coat["base"])
            d.oval(side * 5.7, -2.9, 5.7, 4, paw_colour(coat))
            d.line([(side * 10, -17), (side * 10.6, -6)], 1.1, coat["mark"] or coat["line"])
    d.line([(0, -14), (0, -2)], 1.1, coat["mark"] or coat["line"])


def draw_arm(d, coat, side, reach):
    """A lifted front leg, in front of everything else."""
    shoulder = (side * 11, -31)
    elbow = ((shoulder[0] + reach[0]) / 2 + side * 3.5, (shoulder[1] + reach[1]) / 2 + 4)
    d.line([shoulder, elbow, reach], 10.6, coat["shade"], edge=True)
    d.oval(reach[0], reach[1], 7, 6.6, coat["shade"])
    d.line([shoulder, elbow, reach], 9, coat["base"])
    if coat["pattern"] == "tabby":
        d.line([(elbow[0] - 3, elbow[1] - 2), (elbow[0] + 3, elbow[1] + 2)], 2.2, coat["mark"])
    d.oval(reach[0], reach[1], 6.2, 5.8, paw_colour(coat))


# ---------- Poses ----------
# Each pose gets t, how far along the movement is, from 0 to 1.

def wave(t):
    return math.sin(2 * math.pi * t)


def pose_sit(d, coat, t, extra):
    """extra = eyes, look and up, such as ("open", 0, 0)."""
    eyes, look, up = extra
    draw_sitting_body(d, coat, wave(2 * t if coat.get("dog") else t))      # dogs wag
    with d.at(0, -57 + 0.5 * wave(t), turn=look * 3):
        draw_head(d, coat, look, eyes, up=up)


def pose_swat(d, coat, t, extra):
    """extra = -1 for the left paw, 1 for the right one. The paw goes up and taps forward."""
    side = extra
    lift = math.sin(math.pi * min(1, t * 1.15))
    tap = max(0, math.sin(2 * math.pi * (t - 0.25)))
    reach = (side * (7 + 22 * lift + 5 * tap), -6 - 58 * lift + 14 * tap)
    draw_sitting_body(d, coat, 0.6, left_arm=reach if side < 0 else None, right_arm=reach if side > 0 else None)
    with d.at(side * 2.5 * lift, -57, turn=side * 7 * lift):
        draw_head(d, coat, side * 0.7 * lift, "tap", up=lift)
    draw_arm(d, coat, side, reach)


def pose_groom(d, coat, t, extra):
    lick = wave(t)
    reach = (-7, -44 - 3.5 * lick)
    draw_sitting_body(d, coat, 0.3 * wave(t), left_arm=reach)
    with d.at(-1.5, -56 - 0.8 * lick, turn=-9 + 3 * lick):
        draw_head(d, coat, -0.15, "closed", "lick")
    draw_arm(d, coat, -1, reach)


def pose_yawn(d, coat, t, extra):
    amount = math.sin(math.pi * t) ** 0.7 if 0 < t < 1 else 0
    draw_sitting_body(d, coat, 0.2)
    with d.at(0, -57 - 2 * amount, turn=-8 * amount):
        draw_head(d, coat, 0.1, "closed", "open", amount)


def pose_dizzy(d, coat, t, extra):
    draw_sitting_body(d, coat, wave(t))
    around = 2 * math.pi * t
    with d.at(3 * math.cos(around), -56 + 1.5 * math.sin(around), turn=6 * math.cos(around)):
        draw_head(d, coat, 0, "dizzy", "open", 0.25)
    for i in range(3):
        angle = around + i * 2 * math.pi / 3
        x, y = 25 * math.cos(angle), -89 + 6 * math.sin(angle)
        points = []
        for corner in range(10):
            radius = 4.6 if corner % 2 == 0 else 2.1
            spin = corner * math.pi / 5 - math.pi / 2
            points.append((x + radius * math.cos(spin), y + radius * math.sin(spin)))
        d.blob(points, 0xFFFFC83D, 0.05)


def pose_sleep(d, coat, t, extra):
    breath = 0.5 + 0.5 * wave(t)
    top = -30 - 2.2 * breath
    body = d.blob([(-4, top), (14, top + 3), (27, -16), (28, -5), (18, 0), (-18, 0), (-30, -5), (-29, -17), (-19, top + 4)],
                  coat["base"], 0.45)
    if coat["pattern"] == "tabby":
        for x in (-19, -11, -3):
            d.line([(x - 1, top - 4), (x + 1.5, top + 10)], 2.7, coat["mark"], inside=body)
    if coat["pattern"] == "patches":
        d.blob([(-34, -34), (-12, -36), (-10, -20), (-22, -12), (-36, -14)], coat["mark2"], 0.45, inside=body)
    with d.at(13, -16 - 0.5 * breath, turn=7, wide=0.9, tall=0.9):
        draw_head(d, coat, 0.1, "closed")
    draw_tail(d, coat, curve((-25, -8), (-22, 1), (-8, 0), (2, -4)), 7.5)

    # Two little Zs that float up
    for i in range(2):
        age = (t + i * 0.5) % 1
        size = 2.4 + 2.2 * age
        x, y = 31 + 9 * age + 2 * wave(age), -38 - 24 * age
        alpha = round(255 * math.sin(math.pi * age))
        if alpha > 25:
            z = [(x - size, y - size), (x + size, y - size), (x - size, y + size), (x + size, y + size)]
            d.line(z, 4.4, alpha << 24 | 0xFFFFFF, bend=0)
            d.line(z, 1.9, alpha << 24 | 0x5B6B8C, bend=0)


def draw_moving(d, coat, t, stride, lift, bounce, stretch, starts, head_y, tail_up):
    """Walking and running are the same drawing with different numbers. starts = when each leg steps."""
    far_back, near_back, far_front, near_front = starts
    height = -30 - bounce * (0.5 + 0.5 * math.sin(4 * math.pi * t if stretch == 0 else 2 * math.pi * t))
    longer = stretch * math.cos(2 * math.pi * t)

    def foot(home, start):
        angle = 2 * math.pi * (t + start)
        return home + stride * math.cos(angle), -lift * max(0, math.sin(-angle))

    tail = curve((-21 - longer, height - 3), (-34 - longer, height - 2), (-37, height - tail_up * 0.6),
                 (-41 + 4 * wave(t), height - tail_up + 3 * wave(t + 0.2)))
    draw_leg(d, coat, (-15 - longer, height + 6), foot(-14 - longer, far_back), far=True, bend=-3)
    draw_leg(d, coat, (13 + longer, height + 6), foot(15 + longer, far_front), far=True)
    draw_tail(d, coat, tail)

    long, thick = 25 + longer, 13.5 - longer * 0.35
    body = d.blob([(-long, height - 1), (-long + 6, height - thick + 2), (0, height - thick + 1.5),
                   (long - 6, height - thick), (long, height), (long - 5, height + thick - 2), (0, height + thick - 1),
                   (-long + 6, height + thick - 1)], coat["base"], 0.45)
    if coat["pattern"] == "tabby":
        for x in (-15, -8, -1):
            d.line([(x - 1.5, height - thick - 3), (x + 1, height - 1)], 2.8, coat["mark"], inside=body)
    if coat["pattern"] == "patches":
        d.blob([(-20, height - 20), (0, height - 20), (1, height - 4), (-9, height + 3), (-19, height - 3)],
               coat["mark2"], 0.45, inside=body)
    if coat["pattern"] != "plain":
        d.oval(6, height + thick, 17, 5.5, coat["light"], inside=body)

    draw_leg(d, coat, (-16 - longer, height + 5), foot(-15 - longer, near_back), width=9.5, bend=-3)
    draw_leg(d, coat, (12 + longer, height + 6), foot(14 + longer, near_front))
    with d.at(22 + longer * 0.8, height + head_y, turn=3 * wave(t), wide=0.88, tall=0.88):
        draw_head(d, coat, 0.75, "open")


def pose_walk(d, coat, t, extra):
    draw_moving(d, coat, t, stride=8, lift=5, bounce=1.4, stretch=0, starts=(0.5, 0, 0, 0.5), head_y=-17, tail_up=24)


def pose_wiggle(d, coat, t, extra):
    """Down low with its bottom up, wiggling, just before it jumps after something."""
    sway = 2.6 * wave(t)
    tail = curve((-21 + sway, -30), (-33 + sway, -34), (-37 + sway, -50), (-31 + 6 * wave(t + 0.2), -63))
    draw_leg(d, coat, (-13 + sway, -20), (-10, 0), far=True, bend=-4)
    draw_leg(d, coat, (13, -13), (29, 0), far=True, bend=-3)
    draw_tail(d, coat, tail)
    with d.at(sway * 0.6, -22, turn=17):
        body = d.blob([(-26, 0), (-20, -12), (0, -12.5), (19, -12), (26, 0), (19, 11), (0, 12), (-20, 13)],
                      coat["base"], 0.45)
        if coat["pattern"] == "tabby":
            for x in (-15, -8, -1):
                d.line([(x - 1.5, -17), (x + 1, -1)], 2.8, coat["mark"], inside=body)
        if coat["pattern"] == "patches":
            d.blob([(-20, -20), (0, -20), (1, -4), (-9, 3), (-19, -3)], coat["mark2"], 0.45, inside=body)
    draw_leg(d, coat, (-15 + sway, -19), (-15, 0), width=10.5, bend=-5)
    draw_leg(d, coat, (11, -12), (25, 0), bend=-3)
    with d.at(23, -26, turn=3, wide=0.88, tall=0.88):
        draw_head(d, coat, 0.75, "wide")


def pose_run(d, coat, t, extra):
    draw_moving(d, coat, t, stride=15, lift=10, bounce=6, stretch=3.5, starts=(0.1, 0, 0.6, 0.5), head_y=-14, tail_up=13)


# Name: (how to draw it, how many pictures the movement has)
POSES = {
    "sit": (pose_sit, 16),
    "walk": (pose_walk, 12),
    "run": (pose_run, 12),
    "swat": (pose_swat, 10),
    "wiggle": (pose_wiggle, 8),
    "groom": (pose_groom, 12),
    "yawn": (pose_yawn, 16),
    "dizzy": (pose_dizzy, 16),
    "sleep": (pose_sleep, 24),
}


# ---------- Painting with Windows' own drawing tools ----------

class POINTF(ctypes.Structure):
    _fields_ = [("x", F), ("y", F)]


class GDIPLUSINPUT(ctypes.Structure):
    _fields_ = [("version", w.UINT), ("debug", P), ("no_thread", w.BOOL), ("no_codecs", w.BOOL)]


gdiplus = ctypes.WinDLL("gdiplus")


def declare(library, name, result, *arguments):
    function = getattr(library, name)
    function.restype = result
    function.argtypes = arguments


INT = ctypes.c_int
declare(gdiplus, "GdiplusStartup", INT, P, P, P)
declare(gdiplus, "GdipCreateBitmapFromScan0", INT, INT, INT, INT, INT, P, P)
declare(gdiplus, "GdipGetImageGraphicsContext", INT, P, P)
declare(gdiplus, "GdipSetSmoothingMode", INT, P, INT)
declare(gdiplus, "GdipSetPixelOffsetMode", INT, P, INT)
declare(gdiplus, "GdipSetInterpolationMode", INT, P, INT)
declare(gdiplus, "GdipCreateSolidFill", INT, w.DWORD, P)
declare(gdiplus, "GdipDeleteBrush", INT, P)
declare(gdiplus, "GdipCreatePath", INT, INT, P)
declare(gdiplus, "GdipDeletePath", INT, P)
declare(gdiplus, "GdipAddPathClosedCurve2", INT, P, P, INT, F)
declare(gdiplus, "GdipAddPathCurve2", INT, P, P, INT, F)
declare(gdiplus, "GdipFillPath", INT, P, P, P)
declare(gdiplus, "GdipDrawPath", INT, P, P, P)
declare(gdiplus, "GdipCreatePen1", INT, w.DWORD, F, INT, P)
declare(gdiplus, "GdipSetPenLineJoin", INT, P, INT)
declare(gdiplus, "GdipSetPenLineCap197819", INT, P, INT, INT, INT)
declare(gdiplus, "GdipDeletePen", INT, P)
declare(gdiplus, "GdipSetClipPath", INT, P, P, INT)
declare(gdiplus, "GdipResetClip", INT, P)
declare(gdiplus, "GdipDrawImageRectI", INT, P, P, INT, INT, INT, INT)
declare(gdiplus, "GdipDeleteGraphics", INT, P)
declare(gdiplus, "GdipDisposeImage", INT, P)
declare(gdiplus, "GdipSaveImageToFile", INT, P, w.LPCWSTR, P, P)


def start_drawing_tools():
    token = P()
    gdiplus.GdiplusStartup(ctypes.byref(token), ctypes.byref(GDIPLUSINPUT(1, None, False, False)), None)


def new_picture(width, height):
    """An empty see-through picture and the canvas to draw on it."""
    picture, canvas = P(), P()
    gdiplus.GdipCreateBitmapFromScan0(width, height, 0, 0x000E200B, None, ctypes.byref(picture))
    gdiplus.GdipGetImageGraphicsContext(picture, ctypes.byref(canvas))
    gdiplus.GdipSetSmoothingMode(canvas, 4)
    gdiplus.GdipSetPixelOffsetMode(canvas, 4)
    gdiplus.GdipSetInterpolationMode(canvas, 7)
    return picture, canvas


def make_path(shape, scale, left, top):
    points = shape["points"]
    array = (POINTF * len(points))(*[((x - left) * scale, (y - top) * scale) for x, y in points])
    path = P()
    gdiplus.GdipCreatePath(1, ctypes.byref(path))
    add = gdiplus.GdipAddPathClosedCurve2 if shape["kind"] == "blob" else gdiplus.GdipAddPathCurve2
    add(path, array, len(points), shape["bend"])
    return path


def stroke(canvas, path, width, colour, flat=False):
    pen = P()
    gdiplus.GdipCreatePen1(colour, width, 2, ctypes.byref(pen))
    gdiplus.GdipSetPenLineJoin(pen, 2)
    if not flat:
        gdiplus.GdipSetPenLineCap197819(pen, 2, 2, 0)
    gdiplus.GdipDrawPath(canvas, pen, path)
    gdiplus.GdipDeletePen(pen)


def fill(canvas, path, colour):
    brush = P()
    gdiplus.GdipCreateSolidFill(colour, ctypes.byref(brush))
    gdiplus.GdipFillPath(canvas, brush, path)
    gdiplus.GdipDeleteBrush(brush)


def paint(drawing, scale, box):
    """Turn a drawing into a picture. scale = pixels per grid step, box = (left, top, width, height) of the grid."""
    left, top, grid_width, grid_height = box
    width, height = math.ceil(grid_width * scale), math.ceil(grid_height * scale)
    big = scale * SHARPNESS
    picture, canvas = new_picture(width * SHARPNESS, height * SHARPNESS)

    paths = [make_path(shape, big, left, top) for shape in drawing.shapes]
    for shape, path in zip(drawing.shapes, paths):       # first the light edge around everything
        if shape["edge"]:
            extra = shape["width"] if shape["kind"] == "line" else 0
            stroke(canvas, path, (extra + 2 * OUTLINE) * big, OUTLINE_COLOUR)
    for shape, path in zip(drawing.shapes, paths):
        if shape["edge"] and drawing.rim:
            extra = shape["width"] if shape["kind"] == "line" else 0
            stroke(canvas, path, (extra + 1.8) * big, drawing.rim)
    for shape, path in zip(drawing.shapes, paths):       # then the colours
        if shape["inside"] is not None:
            limit = make_path(shape["inside"], big, left, top)
            gdiplus.GdipSetClipPath(canvas, limit, 0)
            gdiplus.GdipDeletePath(limit)
        if shape["kind"] == "line":
            stroke(canvas, path, shape["width"] * big, shape["colour"], shape["flat"])
        else:
            fill(canvas, path, shape["colour"])
        if shape["inside"] is not None:
            gdiplus.GdipResetClip(canvas)
    for path in paths:
        gdiplus.GdipDeletePath(path)
    gdiplus.GdipDeleteGraphics(canvas)

    small, small_canvas = new_picture(width, height)
    gdiplus.GdipDrawImageRectI(small_canvas, picture, 0, 0, width, height)
    gdiplus.GdipDeleteGraphics(small_canvas)
    gdiplus.GdipDisposeImage(picture)
    return small, width, height


def draw_cat(coat_name, pose, frame, extra, scale, mirror=False, tilt=0, eyes="Round"):
    """One picture of the cat. Also gives the spot between the ears, in pixels from the picture's corner."""
    function, count = POSES[pose]
    drawing = Drawing(eyes, COATS[coat_name].get("rim"))
    with drawing.at(0, 0, turn=0, wide=-1 if mirror else 1):
        with drawing.at(0, -25, turn=tilt):
            with drawing.at(0, 25):
                function(drawing, COATS[coat_name], frame / count, extra)
    box = (LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP)
    picture, width, height = paint(drawing, scale, box)
    tip_x, tip_y = drawing.ear_tip
    return picture, width, height, ((tip_x - LEFT) * scale, (tip_y - TOP) * scale)


def draw_face(coat_name, pixels, eyes="Round", mood="open"):
    """Only the head, for the icon next to the clock and the settings."""
    coat = COATS[coat_name]
    drawing = Drawing(eyes, coat.get("rim"))
    draw_head(drawing, coat, eyes=mood)
    side, top = (77, -42) if coat.get("dog") else (60, -35)       # floppy ears need more room
    return paint(drawing, pixels / side, (-side / 2, top, side, side))[0]


def draw_laser(pixels, link=False):
    """The red dot. The middle of the picture is where I click. link = with a ring, for things I can click."""
    d = Drawing()
    if link:
        ring = [(9 * math.cos(i * math.pi / 8), 9 * math.sin(i * math.pi / 8)) for i in range(17)]
        d.line(ring, 3, 0x70FFFFFF)
        d.line(ring, 1.7, 0xFFFF1A1A)
    else:
        for i in range(16):                  # a soft glow, stronger towards the middle
            radius = 12.5 - i * 0.5
            d.oval(0, 0, radius, radius, 0x0EFF1A1A, edge=False)
    d.oval(0, 0, 5, 5, 0x70FFFFFF, edge=False)         # a faint light rim, so it shows on red things too
    d.oval(0, 0, 4.4, 4.4, 0xFFFF1A1A, edge=False)
    return paint(d, pixels / 32, (-16, -16, 32, 32))[0]


# ---------- Saving pictures ----------

class GUID(ctypes.Structure):
    _fields_ = [("a", w.DWORD), ("b", w.WORD), ("c", w.WORD), ("d", ctypes.c_ubyte * 8)]


PNG = GUID(0x557CF406, 0x1A04, 0x11D3, (ctypes.c_ubyte * 8)(0x9A, 0x73, 0, 0, 0xF8, 0x1E, 0xF3, 0x2E))


def save_png(picture, path):
    return gdiplus.GdipSaveImageToFile(picture, path, ctypes.byref(PNG), None)


EXTRAS = {"sit": [(eyes, look, up) for eyes in ("open", "blink", "happy") for look in (0, -0.5, 0.5) for up in (0, 1)],
          "swat": [-1, 1]}


def save_everything(folder, scale=3):
    for coat in COATS:
        os.makedirs(os.path.join(folder, coat), exist_ok=True)
        for pose, (_, count) in POSES.items():
            for number, extra in enumerate(EXTRAS.get(pose, [None])):
                for frame in range(count):
                    picture = draw_cat(coat, pose, frame, extra, scale)[0]
                    save_png(picture, os.path.join(folder, coat, f"{pose}{number}_{frame:02}.png"))
                    gdiplus.GdipDisposeImage(picture)


if __name__ == "__main__":
    start_drawing_tools()
    save_everything(sys.argv[1])
