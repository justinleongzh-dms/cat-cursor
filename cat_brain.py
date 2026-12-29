# Cat Cursor: what the cat does.
#
# This file only does sums: the mouse's position goes in, the cat's position and pose come out.
# It never touches Windows, so it can be tested without a screen, and a Mac version could use it too.
#
# Distances are in steps of the drawing grid (see cat_art.py), so they grow with the size of the cat.

import math
import random

HALF_CAT = 28          # from the middle of the cat to its side
BELOW = 78             # how far below the mouse its feet are
START_CHASE = 70       # the mouse must get this far away before the cat gets up, so small moves don't bother it
WORTH_A_WIGGLE = 170   # a jump this far, after a rest, gets a little bottom wiggle first
ARRIVED = 3
SLOWEST, FASTEST = 130, 3200
RUN_ABOVE = 330        # faster than this is running, slower is walking
STEP_LENGTH = {"walk": 62, "run": 150}      # distance covered in one round of leg movements

SECONDS = {"swat": 0.34, "wiggle": 0.17, "groom": 0.7, "yawn": 1.5, "dizzy": 0.8, "sleep": 3.6, "sit": 3.2}
GROOM_ROUNDS = 4
WIGGLE_ROUNDS = 2
DIZZY_FOR = 1.0
HAPPY_FOR = 0.8        # smiling eyes when it has caught up
SLEEP_AFTER = 30       # seconds without the mouse moving or clicking


class Cat:
    def __init__(self, x, y):
        self.x = x
        self.y = y
        self.pose = "sit"
        self.t = 0.0                 # how far along the movement is, 0 to 1
        self.extra = ("open", 0, 0)
        self.mirror = False          # True = looking left
        self.tilt = 0.0
        self.moving = False
        self.side = 1                # which side of the mouse the cat sits on
        self.clock = 0.0
        self.quiet_since = 0.0       # when the mouse last did something
        self.gait_speed = 0.0
        self.rested_since = 0.0      # when it last stopped walking
        self.happy_until = 0.0
        self.action = None           # swat, wiggle, groom, yawn or dizzy, while it lasts
        self.action_time = 0.0
        self.swat_side = -1
        self.next_groom = 20.0
        self.next_blink = 2.0
        self.speed = 0.0             # how fast the mouse moves, smoothed
        self.last_mouse = None
        self.turning_x = None        # for noticing that the mouse is being shaken
        self.shake_way = 0
        self.turns = []
        self.not_dizzy_until = 0.0

    # ----- One moment later -----

    def update(self, seconds, mouse, unit, screen, left_click=False, right_click=False, is_pointer=False,
               room=(9, 9)):
        """mouse = (x, y) and screen = (left, top, right, bottom), in pixels. unit = pixels per grid step.
        room = how many pixels the pointer needs on its left and right side."""
        self.clock += seconds
        if self.last_mouse is None:
            self.last_mouse = mouse
        moved_x, moved_y = mouse[0] - self.last_mouse[0], mouse[1] - self.last_mouse[1]
        self.last_mouse = mouse
        distance = math.hypot(moved_x, moved_y) / unit
        if seconds > 0:
            blend = min(1, seconds * 12)
            self.speed += (distance / seconds - self.speed) * blend

        if distance > 0 or left_click or right_click:
            if self.pose == "sleep":
                self.next_groom = self.clock + 8
            self.quiet_since = self.clock
        if self.is_shaken(mouse[0] / unit):
            self.start("dizzy")

        if is_pointer:
            self.move_as_pointer(seconds, mouse, moved_x, unit)
        else:
            self.move_beside(seconds, mouse, unit, screen, room)

        if self.moving and self.action != "dizzy":
            self.action = None
        elif left_click or right_click:
            if self.action not in ("dizzy", "wiggle"):
                self.swat_side = 1 if right_click else -1
                if not is_pointer:       # tap at the dot, wherever it is
                    self.swat_side = 1 if mouse[0] > self.x else -1
                self.start("swat")
        look, up = 0, 0
        if not is_pointer:               # its eyes follow the dot
            aside = (mouse[0] - self.x) / unit * (-1 if self.mirror else 1)
            look = 0.5 if aside > 14 else -0.5 if aside < -14 else 0
            up = 1 if mouse[1] < self.y - 60 * unit else 0
        self.choose_pose(seconds, look, up)

    def is_shaken(self, x):
        """Five quick changes of direction within a second."""
        if self.turning_x is None:
            self.turning_x = x
        if (x - self.turning_x) * self.shake_way >= 0:
            if self.shake_way == 0 and abs(x - self.turning_x) > 40:
                self.shake_way = 1 if x > self.turning_x else -1
            if self.shake_way != 0:
                self.turning_x = x
        elif abs(x - self.turning_x) > 40:
            self.shake_way = -self.shake_way
            self.turning_x = x
            self.turns.append(self.clock)
        self.turns = [when for when in self.turns if self.clock - when < 1.0]
        if len(self.turns) >= 5 and self.clock > self.not_dizzy_until:
            self.turns = []
            self.not_dizzy_until = self.clock + DIZZY_FOR + 2
            return True
        return False

    # ----- Where the cat goes -----

    def move_beside(self, seconds, mouse, unit, screen, room):
        """The normal way: the cat runs to a spot next to the arrow."""
        left, top, right, bottom = screen
        room_right = right - mouse[0]
        if room_right < 95 * unit:
            self.side = -1
        elif room_right > 140 * unit:
            self.side = 1
        goal_x = mouse[0] + (HALF_CAT * unit + room[1] if self.side > 0 else -HALF_CAT * unit - room[0])
        goal_y = min(mouse[1] + BELOW * unit, bottom - 4 * unit)
        goal_x = max(left + 30 * unit, goal_x)
        goal_y = max(top + 92 * unit, goal_y)

        way_x, way_y = goal_x - self.x, goal_y - self.y
        distance = math.hypot(way_x, way_y) / unit
        in_my_way = abs(mouse[0] - self.x) < 26 * unit and self.y - 88 * unit < mouse[1] < self.y + 3 * unit
        if not self.moving and self.action not in ("dizzy", "wiggle"):
            if distance > WORTH_A_WIGGLE and self.clock - self.rested_since > 3 and self.pose != "sleep":
                self.mirror = way_x < 0
                self.start("wiggle")
            elif distance > START_CHASE or (in_my_way and distance > ARRIVED + 5):
                self.moving = True
        if self.moving and (distance < ARRIVED or self.action == "dizzy"):
            self.moving = False
            self.rested_since = self.clock
            self.happy_until = self.clock + HAPPY_FOR
        if not self.moving:
            self.gait_speed = 0
            return

        self.gait_speed = max(SLOWEST, min(FASTEST, distance * 6.5))
        step = min(1, self.gait_speed * seconds / distance)
        self.x += way_x * step
        self.y += way_y * step
        if abs(way_x) > 4 * unit:
            self.mirror = way_x < 0
        slope = math.degrees(math.atan2(way_y, max(abs(way_x), 1)))
        wanted = max(-28, min(28, slope * 0.6)) if distance > 20 else 0
        self.tilt += (wanted - self.tilt) * min(1, seconds * 10)

    def move_as_pointer(self, seconds, mouse, moved_x, unit):
        """The cat is the pointer: it is always exactly where the mouse is."""
        self.x, self.y = mouse
        self.gait_speed = self.speed
        self.tilt = 0
        if self.speed > 60 and self.action != "dizzy":
            self.moving = True
        if self.speed < 25 or self.action == "dizzy":
            self.moving = False
        if abs(moved_x) > 1.5 * unit:
            self.mirror = moved_x < 0

    # ----- What it looks like -----

    def start(self, action):
        self.action = action
        self.action_time = 0.0

    def advance(self, pose, seconds, length):
        """Carry on with this pose, or start it from the beginning."""
        if self.pose != pose:
            self.pose = pose
            self.t = 0.0
        else:
            self.t = (self.t + seconds / length) % 1

    def choose_pose(self, seconds, look, up):
        self.extra = None
        if self.moving:
            pose = "walk"
            if self.gait_speed > (RUN_ABOVE * 0.75 if self.pose == "run" else RUN_ABOVE):
                pose = "run"
            old_t = self.t
            rounds_per_second = min(4.2, self.gait_speed / STEP_LENGTH[pose])
            switching = self.pose in ("walk", "run") and self.pose != pose
            self.advance(pose, seconds, 1 / max(0.8, rounds_per_second))
            if switching:
                self.t = old_t           # change pace without a jump in the legs
            return

        self.tilt = 0
        quiet = self.clock - self.quiet_since
        if self.action:
            self.do_action(seconds)
            if self.action or self.moving:       # moving = the wiggle just ended and it is off
                return
        if self.pose == "sleep" and quiet > SLEEP_AFTER:
            self.advance("sleep", seconds, SECONDS["sleep"])
            return
        if quiet > SLEEP_AFTER:
            self.start("yawn")
            self.do_action(0)
            return
        if self.clock > self.next_groom and quiet > 4:
            self.next_groom = self.clock + random.uniform(25, 50)
            self.start("groom")
            self.do_action(0)
            return

        self.advance("sit", seconds, SECONDS["sit"])
        eyes = "open"
        if self.clock < self.happy_until:
            eyes = "happy"
        elif self.clock > self.next_blink:
            eyes = "closed"
            if self.clock > self.next_blink + 0.14:
                self.next_blink = self.clock + random.uniform(2, 5.5)
        self.extra = (eyes, look, up)

    def do_action(self, seconds):
        action = self.action
        self.action_time += seconds
        lasts = {"swat": SECONDS["swat"], "groom": SECONDS["groom"] * GROOM_ROUNDS, "yawn": SECONDS["yawn"],
                 "dizzy": DIZZY_FOR, "wiggle": SECONDS["wiggle"] * WIGGLE_ROUNDS}[action]
        if self.action_time >= lasts:
            self.action = None
            if action == "yawn" and self.clock - self.quiet_since > SLEEP_AFTER:
                self.pose, self.t = "sleep", 0.0
            if action == "wiggle":
                self.rested_since = self.clock      # now go, without another wiggle
                self.moving = True
            return
        # A mouse that wakes up stops the washing and yawning
        if action in ("groom", "yawn") and self.clock - self.quiet_since < 0.05:
            self.action = None
            return
        self.pose = action
        self.t = (self.action_time / SECONDS[action]) % 1
        if action == "swat":
            self.extra = self.swat_side * (-1 if self.mirror else 1)
