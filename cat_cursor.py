# Cat Cursor for Windows: a little cat that follows the mouse.
#
#   cat_art.py    = the drawings
#   cat_brain.py  = what the cat does and where it goes
#   cat_settings.py = the settings window
#   cat_cursor.py = this file: shows the cat on the screen, and the icon next to the clock
#
# The cat runs after the mouse, taps when I click, washes itself, yawns and falls asleep.
# Shake the mouse left and right and it gets dizzy.
#
# Starting it again while it runs opens the settings, and so does a click on the cat's face next to the clock.
# Ctrl+Alt+Shift+C turns the cat off (normal mouse) and on again.
#
# What it reads: where the mouse is, and whether a mouse button was pressed. Not the keyboard, no internet.
# What it changes: the arrow. It becomes a red laser dot, or see-through with "Only the pet". Text, resize and
# waiting pointers stay normal. Hiding or closing the cat brings the arrow back. If this program ever crashes,
# a small helper brings it back. Windows also does that at the next sign-in, because the change is never saved.
#
# It talks to Windows directly through ctypes, so it needs nothing but Python itself.

import ctypes
import json
import math
import os
import subprocess
import sys
import tempfile
import time
import traceback
import winreg
from collections import OrderedDict
from ctypes import wintypes as w
from xml.sax.saxutils import escape

HOME = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HOME)

import cat_art
from cat_brain import Cat
from cat_settings import SettingsWindow

SETTINGS = os.path.join(HOME, "settings.json")
LOG = os.path.join(HOME, "problem.txt")
TASK = "CatCursor"           # its name in Windows' Task Scheduler
RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"

SIZES = [("Tiny", 34), ("Small", 44), ("Medium", 60), ("Large", 84)]       # height at 100% scaling
POINTERS = [("Red laser pointer", "laser"), ("Normal arrow", "arrow"), ("Only the pet", "cat")]
ROOM = {"laser": (12, 12), "arrow": (4, 15), "cat": (0, 0)}      # space the pointer needs on its left and right
CAT_HEIGHT = 87              # the same height in steps of the drawing grid
TILT_STEP = 14               # the cat leans in steps of this many degrees
PICTURES_KEPT = 220          # older pictures are thrown away and drawn again when needed

FAST_TICK, CALM_TICK = 15, 33        # thousandths of a second between pictures

# The Start menu and similar Windows panels always cover the cat, so the arrow must show there
PANELS = {"Windows.UI.Core.CoreWindow", "XamlExplorerHostIslandWindow", "Shell_InputSwitchTopLevelWindow"}
# Deskflow shares one mouse between computers. While the mouse is on the other one, it parks the mouse here in the
# middle of the main screen, under this little window. The cat must not run there.
PARKING = "DeskflowDesk"
ARROWS = [32512, 32649, 32650]       # the normal arrow, the link hand, the arrow with a circle


# ---------- Windows functions (what goes in, what comes out) ----------

user32 = ctypes.WinDLL("user32")
gdi32 = ctypes.WinDLL("gdi32")
kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
shcore = ctypes.WinDLL("shcore")
shell32 = ctypes.WinDLL("shell32")
gdiplus = cat_art.gdiplus
declare = cat_art.declare

LRESULT = ctypes.c_ssize_t
WNDPROC = ctypes.WINFUNCTYPE(LRESULT, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
P = ctypes.c_void_p
INT = ctypes.c_int


class WNDCLASS(ctypes.Structure):
    _fields_ = [("style", w.UINT), ("proc", WNDPROC), ("extra1", INT), ("extra2", INT), ("instance", w.HINSTANCE),
                ("icon", w.HICON), ("cursor", w.HANDLE), ("brush", w.HBRUSH), ("menu", w.LPCWSTR), ("name", w.LPCWSTR)]


class BLEND(ctypes.Structure):
    _fields_ = [("op", w.BYTE), ("flags", w.BYTE), ("alpha", w.BYTE), ("format", w.BYTE)]


class MONITORINFO(ctypes.Structure):
    _fields_ = [("size", w.DWORD), ("whole", w.RECT), ("work", w.RECT), ("flags", w.DWORD)]


class ICONINFO(ctypes.Structure):
    _fields_ = [("is_icon", w.BOOL), ("x", w.DWORD), ("y", w.DWORD), ("mask", w.HBITMAP), ("colour", w.HBITMAP)]


class TRAYICON(ctypes.Structure):
    _fields_ = [("size", w.DWORD), ("window", w.HWND), ("id", w.UINT), ("flags", w.UINT), ("message", w.UINT),
                ("icon", w.HICON), ("tip", w.WCHAR * 128), ("state", w.DWORD), ("state_mask", w.DWORD),
                ("info", w.WCHAR * 256), ("version", w.UINT), ("title", w.WCHAR * 64), ("info_flags", w.DWORD),
                ("guid", ctypes.c_byte * 16), ("balloon", w.HICON)]


declare(user32, "DefWindowProcW", LRESULT, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
declare(user32, "CreateWindowExW", w.HWND, w.DWORD, w.LPCWSTR, w.LPCWSTR, w.DWORD, INT, INT, INT, INT, w.HWND,
        w.HMENU, w.HINSTANCE, P)
declare(user32, "LoadCursorW", w.HANDLE, w.HINSTANCE, P)
declare(user32, "ShowWindow", w.BOOL, w.HWND, INT)
declare(user32, "SetWindowPos", w.BOOL, w.HWND, w.HWND, INT, INT, INT, INT, w.UINT)
declare(user32, "SetTimer", P, w.HWND, P, w.UINT, P)
declare(user32, "DestroyWindow", w.BOOL, w.HWND)
declare(user32, "GetDC", w.HDC, w.HWND)
declare(user32, "ReleaseDC", INT, w.HWND, w.HDC)
declare(user32, "UpdateLayeredWindow", w.BOOL, w.HWND, w.HDC, P, P, w.HDC, P, w.DWORD, P, w.DWORD)
declare(user32, "SetForegroundWindow", w.BOOL, w.HWND)
declare(user32, "MonitorFromPoint", w.HMONITOR, w.POINT, w.DWORD)
declare(user32, "GetMonitorInfoW", w.BOOL, w.HMONITOR, P)
declare(user32, "CreatePopupMenu", w.HMENU)
declare(user32, "AppendMenuW", w.BOOL, w.HMENU, w.UINT, ctypes.c_size_t, w.LPCWSTR)
declare(user32, "TrackPopupMenu", INT, w.HMENU, w.UINT, INT, INT, INT, w.HWND, P)
declare(user32, "DestroyMenu", w.BOOL, w.HMENU)
declare(user32, "SetProcessDpiAwarenessContext", w.BOOL, P)
declare(user32, "GetMessageW", INT, P, w.HWND, w.UINT, w.UINT)
declare(user32, "DispatchMessageW", LRESULT, P)
declare(user32, "GetCursorPos", w.BOOL, P)
declare(user32, "GetAsyncKeyState", ctypes.c_short, INT)
declare(user32, "GetSystemMetrics", INT, INT)
declare(user32, "RegisterHotKey", w.BOOL, w.HWND, INT, w.UINT, w.UINT)
declare(user32, "RegisterWindowMessageW", w.UINT, w.LPCWSTR)
declare(user32, "WindowFromPoint", w.HWND, w.POINT)
declare(user32, "GetAncestor", w.HWND, w.HWND, w.UINT)
declare(user32, "GetClassNameW", INT, w.HWND, w.LPWSTR, INT)
declare(user32, "OpenInputDesktop", w.HANDLE, w.DWORD, w.BOOL, w.DWORD)
declare(user32, "CloseDesktop", w.BOOL, w.HANDLE)
declare(user32, "CreateCursor", w.HANDLE, w.HINSTANCE, INT, INT, INT, INT, P, P)
declare(user32, "SetSystemCursor", w.BOOL, w.HANDLE, w.DWORD)
declare(user32, "SystemParametersInfoW", w.BOOL, w.UINT, w.UINT, P, w.UINT)
declare(user32, "DestroyIcon", w.BOOL, w.HICON)
declare(user32, "FindWindowW", w.HWND, w.LPCWSTR, w.LPCWSTR)
declare(user32, "IsWindowVisible", w.BOOL, w.HWND)
declare(user32, "GetWindowRect", w.BOOL, w.HWND, P)
declare(user32, "PostMessageW", w.BOOL, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
declare(user32, "AllowSetForegroundWindow", w.BOOL, w.DWORD)
declare(user32, "GetIconInfo", w.BOOL, w.HANDLE, P)
declare(user32, "CreateIconIndirect", w.HANDLE, P)
declare(shcore, "GetDpiForMonitor", ctypes.c_long, w.HMONITOR, INT, P, P)
declare(shell32, "Shell_NotifyIconW", w.BOOL, w.DWORD, P)
declare(shell32, "SHQueryUserNotificationState", ctypes.c_long, P)
declare(gdi32, "CreateCompatibleDC", w.HDC, w.HDC)
declare(gdi32, "SelectObject", w.HANDLE, w.HDC, w.HANDLE)
declare(gdi32, "DeleteObject", w.BOOL, w.HANDLE)
declare(gdi32, "DeleteDC", w.BOOL, w.HDC)
declare(kernel32, "CreateMutexW", w.HANDLE, P, w.BOOL, w.LPCWSTR)
declare(kernel32, "GetModuleHandleW", w.HMODULE, w.LPCWSTR)
declare(kernel32, "OpenProcess", w.HANDLE, w.DWORD, w.BOOL, w.DWORD)
declare(kernel32, "WaitForSingleObject", w.DWORD, w.HANDLE, w.DWORD)
declare(gdiplus, "GdipCreateHBITMAPFromBitmap", INT, P, P, w.DWORD)
declare(gdiplus, "GdipCreateHICONFromBitmap", INT, P, P)


# ---------- The mouse and the screen ----------

def mouse_position():
    point = w.POINT()
    user32.GetCursorPos(ctypes.byref(point))
    return point.x, point.y


def mouse_clicks():
    """Was the left or right button pressed since the last time I looked?"""
    swapped = user32.GetSystemMetrics(23)
    first, second = bool(user32.GetAsyncKeyState(1) & 1), bool(user32.GetAsyncKeyState(2) & 1)
    return (second, first) if swapped else (first, second)


def screen_at(x, y):
    """The screen this spot is on (left, top, right, bottom) and its scaling (96 = 100%)."""
    monitor = user32.MonitorFromPoint(w.POINT(int(x), int(y)), 2)
    info = MONITORINFO()
    info.size = ctypes.sizeof(info)
    user32.GetMonitorInfoW(monitor, ctypes.byref(info))
    dpi_x, dpi_y = w.UINT(96), w.UINT(96)
    shcore.GetDpiForMonitor(monitor, 0, ctypes.byref(dpi_x), ctypes.byref(dpi_y))
    area = info.whole
    return (area.left, area.top, area.right, area.bottom), dpi_x.value


def something_fills_the_screen():
    """A full-screen video, game or slideshow."""
    state = INT(0)
    shell32.SHQueryUserNotificationState(ctypes.byref(state))
    return state.value in (2, 3, 4)


def on_a_locked_screen():
    """The lock screen, or the dark "do you want to allow this app" question. The cat can't show there."""
    desktop = user32.OpenInputDesktop(0, False, 0x0100)
    if desktop:
        user32.CloseDesktop(desktop)
    return not desktop


def over_a_windows_panel(mouse):
    window = user32.GetAncestor(user32.WindowFromPoint(w.POINT(*mouse)), 2)
    name = ctypes.create_unicode_buffer(100)
    user32.GetClassNameW(window, name, 100)
    return name.value in PANELS


def is_parked(mouse, parking):
    """Is the mouse on another computer now? parking = Deskflow's window, if there is one."""
    if not parking:
        return False
    if user32.IsWindowVisible(parking):
        return True
    spot = w.RECT()                  # the mouse can get there a moment before the window shows
    user32.GetWindowRect(parking, ctypes.byref(spot))
    return spot.right - spot.left < 5 and abs(mouse[0] - spot.left) < 3 and abs(mouse[1] - spot.top) < 3


# ---------- The arrow ----------

def hide_arrow():
    nothing = (ctypes.c_ubyte * 128)(*[0] * 128)
    see_through = (ctypes.c_ubyte * 128)(*[255] * 128)
    for arrow in ARROWS:
        blank = user32.CreateCursor(kernel32.GetModuleHandleW(None), 0, 0, 32, 32, see_through, nothing)
        user32.SetSystemCursor(blank, arrow)


def laser_pointer(link):
    """The red dot as a Windows pointer, with the clicking spot in its middle."""
    pixels = user32.GetSystemMetrics(13)
    picture, icon, info = cat_art.draw_laser(pixels, link), P(), ICONINFO()
    gdiplus.GdipCreateHICONFromBitmap(picture, ctypes.byref(icon))
    gdiplus.GdipDisposeImage(picture)
    user32.GetIconInfo(icon, ctypes.byref(info))
    info.is_icon = False
    info.x = info.y = pixels // 2
    pointer = user32.CreateIconIndirect(ctypes.byref(info))
    gdi32.DeleteObject(info.mask)
    gdi32.DeleteObject(info.colour)
    user32.DestroyIcon(icon)
    return pointer


def show_laser():
    for arrow in ARROWS:
        user32.SetSystemCursor(laser_pointer(link=arrow == 32649), arrow)


def bring_back_arrow():
    """Windows loads all its normal pointers again."""
    user32.SystemParametersInfoW(0x57, 0, None, 0)


def guard(process_id):
    """The helper: wait until the cat's program is gone, for whatever reason, then bring the arrow back."""
    process = kernel32.OpenProcess(0x00100000, False, process_id)
    if process:
        kernel32.WaitForSingleObject(process, 0xFFFFFFFF)
    bring_back_arrow()


# ---------- Start with Windows ----------

# A task in Windows' Task Scheduler starts the cat as soon as I sign in. The usual list of startup programs is only
# the backup: Windows opens those one by one, so there the cat can come minutes late.

TASK_FORM = """<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <Triggers><LogonTrigger><UserId>{user}</UserId></LogonTrigger></Triggers>
  <Principals><Principal id="Author">
    <UserId>{user}</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel>
  </Principal></Principals>
  <Settings>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <Priority>5</Priority>
  </Settings>
  <Actions Context="Author"><Exec><Command>{program}</Command><Arguments>{arguments}</Arguments></Exec></Actions>
</Task>"""


def task_scheduler(*what):
    """Ask Windows' Task Scheduler something. True = it worked."""
    program = os.path.join(os.environ["SystemRoot"], "System32", "schtasks.exe")
    return subprocess.run([program, *what], capture_output=True, stdin=subprocess.DEVNULL,
                          creationflags=0x08000000).returncode == 0


def in_startup_list():
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as key:
            winreg.QueryValueEx(key, "CatCursor")
        return True
    except OSError:
        return False


def starts_with_windows():
    return in_startup_list() or task_scheduler("/query", "/tn", TASK)


def make_task():
    form = TASK_FORM.format(user=escape(os.environ["USERDOMAIN"] + "\\" + os.environ["USERNAME"]),
                            program=escape(sys.executable), arguments=escape(f'-I "{os.path.abspath(__file__)}" --quiet'))
    file = os.path.join(tempfile.gettempdir(), TASK + ".xml")
    with open(file, "w", encoding="utf-16") as f:
        f.write(form)
    made = task_scheduler("/create", "/tn", TASK, "/xml", file, "/f")
    os.remove(file)
    return made


def set_starts_with_windows(on):
    if on:
        made = make_task()
    else:
        made = False
        task_scheduler("/delete", "/tn", TASK, "/f")
    with winreg.CreateKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as key:
        if on and not made:
            command = f'"{sys.executable}" -I "{os.path.abspath(__file__)}" --quiet'
            winreg.SetValueEx(key, "CatCursor", 0, winreg.REG_SZ, command)
        elif in_startup_list():
            winreg.DeleteValue(key, "CatCursor")


# ---------- The cat on the screen ----------

class CatWindow:
    def __init__(self):
        self.normal_look()
        self.load_settings()

        self.hidden = False          # turned off by me
        self.away = False            # hidden for a full-screen video or a locked screen
        self.on_screen = False
        self.pointer_now = "arrow"   # what Windows is showing at this moment
        self.helper = None
        self.pictures = OrderedDict()
        self.pictures_for = None     # the coat and size the kept pictures belong to
        self.last_shown = None
        self.last_time = time.perf_counter()
        self.next_check = 0.0
        self.tick_length = None
        self.icon = None
        self.menu_open = False
        self.settings = None
        self.starts = None           # with Windows? Asked once, because asking is slow

        self.parking = None          # Deskflow's window
        self.mouse = x, y = mouse_position()         # where the mouse was last on this computer
        self.cat = Cat(x + 60, y + 90)

        self.procedure = WNDPROC(self.on_message)
        window_class = WNDCLASS()
        window_class.proc = self.procedure
        window_class.instance = kernel32.GetModuleHandleW(None)
        window_class.cursor = user32.LoadCursorW(None, 32512)
        window_class.name = "CatCursor"
        user32.RegisterClassW(ctypes.byref(window_class))

        # See-through, no taskbar button, above other windows, never takes the keyboard, clicks go through it
        style = 0x00080000 | 0x00000080 | 0x00000008 | 0x08000000 | 0x00000020
        self.window = user32.CreateWindowExW(style, "CatCursor", "Cat Cursor", 0x80000000, 0, 0, 0, 0, None, None,
                                             window_class.instance, None)
        self.taskbar_restarted = user32.RegisterWindowMessageW("TaskbarCreated")
        user32.RegisterHotKey(self.window, 1, 0x4007, ord("C"))
        self.show_icon()
        self.settings = SettingsWindow(self, SIZES, POINTERS)
        mouse_clicks()               # forget clicks from before the cat was here
        self.set_tick(FAST_TICK)

    # ----- Settings -----

    def normal_look(self):
        self.coat = "Tangle"
        self.eyes = "Round"
        self.size = 44
        self.pointer = "laser"       # or "arrow", or "cat" for only the cat

    def reset(self):
        self.normal_look()
        self.changed()

    def choose(self, what, value):
        """what = coat, eyes, size or pointer."""
        setattr(self, what, value)
        self.changed()

    def changed(self):
        self.cat.moving = False
        self.cat.tilt = 0
        self.show_icon()
        self.save_settings()

    def turn(self, on):
        self.hidden = not on
        self.tick()                  # right away, not at the next tick
        self.settings.repaint()

    def starts_with_windows(self):
        if self.starts is None:
            self.starts = starts_with_windows()
        return self.starts

    def set_starts_with_windows(self, on):
        set_starts_with_windows(on)
        self.starts = None           # look again what Windows says

    def quit(self):
        user32.DestroyWindow(self.window)

    def load_settings(self):
        try:
            with open(SETTINGS, encoding="utf-8") as f:
                saved = json.load(f)
            if saved.get("coat") in cat_art.COATS:
                self.coat = saved["coat"]
            if saved.get("eyes") in cat_art.EYES:
                self.eyes = saved["eyes"]
            if saved.get("size") in [size for _, size in SIZES]:
                self.size = saved["size"]
            if saved.get("pointer") in [pointer for _, pointer in POINTERS]:
                self.pointer = saved["pointer"]
        except (OSError, ValueError, AttributeError):
            pass                     # first time, or a damaged file: use the normal settings

    def save_settings(self):
        with open(SETTINGS, "w", encoding="utf-8") as f:
            json.dump({"coat": self.coat, "eyes": self.eyes, "size": self.size, "pointer": self.pointer}, f, indent=1)

    # ----- Many times a second -----

    def set_tick(self, length):
        if length != self.tick_length:
            self.tick_length = length
            user32.SetTimer(self.window, 1, length, None)

    def tick(self):
        now = time.perf_counter()
        seconds = min(0.1, now - self.last_time)
        self.last_time = now
        left_click, right_click = mouse_clicks()
        self.settings.tick(now)

        if now > self.next_check:    # four times a second
            self.next_check = now + 0.25
            self.parking = user32.FindWindowW(PARKING, None)
            self.away = something_fills_the_screen() or on_a_locked_screen()
            if self.on_screen:       # stay above windows and menus that opened later
                user32.SetWindowPos(self.window, w.HWND(-1), 0, 0, 0, 0, 0x0213)

        mouse = mouse_position()
        if is_parked(mouse, self.parking):
            mouse, left_click, right_click = self.mouse, False, False        # stay where the mouse left
        self.mouse = mouse

        visible = not self.hidden and not self.away
        pointer = "arrow" if self.hidden else self.pointer
        if pointer == "cat" and (self.away or over_a_windows_panel(mouse)):
            pointer = "arrow"        # the cat can't be seen here, so there must be something to point with
        self.change_pointer(pointer)
        if not visible:
            if self.on_screen:
                user32.ShowWindow(self.window, 0)
                self.on_screen = False
            self.set_tick(CALM_TICK * 4)
            return

        screen, _ = screen_at(*mouse)
        _, dpi = screen_at(self.cat.x, self.cat.y)
        unit = self.size / CAT_HEIGHT * dpi / 96
        room = [pixels * dpi / 96 for pixels in ROOM[self.pointer]]
        only_cat = self.pointer == "cat"
        self.cat.update(seconds, mouse, unit, screen, left_click, right_click, only_cat, room)
        self.show(unit)
        if not self.on_screen:
            user32.ShowWindow(self.window, 4)
            self.on_screen = True
        busy = self.cat.moving or only_cat or self.cat.action in ("swat", "wiggle", "dizzy")
        self.set_tick(FAST_TICK if busy else CALM_TICK)

    def change_pointer(self, pointer):
        if pointer == self.pointer_now:
            return
        self.pointer_now = pointer
        if pointer == "arrow":
            bring_back_arrow()
        else:
            if self.helper is None:
                self.helper = subprocess.Popen([sys.executable, "-I", os.path.abspath(__file__), "--guard",
                                                str(os.getpid())], creationflags=0x08000000)
            if pointer == "laser":
                show_laser()
            else:
                hide_arrow()

    # ----- Drawing -----

    def picture(self, unit):
        """The right picture of the cat, drawn once and then kept."""
        if self.pictures_for != (self.coat, self.eyes, unit):
            self.forget_pictures()
            self.pictures_for = (self.coat, self.eyes, unit)
        cat = self.cat
        frames = cat_art.POSES[cat.pose][1]
        tilt = round(cat.tilt / TILT_STEP) * TILT_STEP
        key = (cat.pose, int(cat.t * frames) % frames, cat.extra, cat.mirror, tilt)
        if key in self.pictures:
            self.pictures.move_to_end(key)
        else:
            drawn, width, height, tip = cat_art.draw_cat(self.coat, *key[:3], unit, cat.mirror, tilt, self.eyes)
            bitmap = P()
            gdiplus.GdipCreateHBITMAPFromBitmap(drawn, ctypes.byref(bitmap), 0)
            gdiplus.GdipDisposeImage(drawn)
            self.pictures[key] = (bitmap.value, width, height, tip)
            if len(self.pictures) > PICTURES_KEPT:
                _, oldest = self.pictures.popitem(last=False)
                gdi32.DeleteObject(oldest[0])
        return key, self.pictures[key]

    def forget_pictures(self):
        for bitmap, *_ in self.pictures.values():
            gdi32.DeleteObject(bitmap)
        self.pictures.clear()
        self.last_shown = None

    def show(self, unit):
        key, (bitmap, width, height, tip) = self.picture(unit)
        if self.pointer == "cat":    # the spot between the ears is where I click
            x, y = round(self.cat.x - tip[0]), round(self.cat.y - tip[1])
        else:
            x, y = round(self.cat.x + cat_art.LEFT * unit), round(self.cat.y + cat_art.TOP * unit)
        if (key, x, y) == self.last_shown:
            return
        self.last_shown = (key, x, y)
        screen = user32.GetDC(None)
        memory = gdi32.CreateCompatibleDC(screen)
        old = gdi32.SelectObject(memory, bitmap)
        user32.UpdateLayeredWindow(self.window, screen, ctypes.byref(w.POINT(x, y)), ctypes.byref(w.SIZE(width, height)),
                                   memory, ctypes.byref(w.POINT(0, 0)), 0, ctypes.byref(BLEND(0, 0, 255, 1)), 2)
        gdi32.SelectObject(memory, old)
        gdi32.DeleteDC(memory)
        user32.ReleaseDC(None, screen)

    # ----- The icon next to the clock, and its menu -----

    def tray(self, action):
        data = TRAYICON()
        data.size = ctypes.sizeof(data)
        data.window = self.window
        data.id = 1
        data.flags = 1 | 2 | 4
        data.message = 0x8001
        data.icon = self.icon
        data.tip = "Cat Cursor"
        return shell32.Shell_NotifyIconW(action, ctypes.byref(data))

    def show_icon(self):
        old = self.icon
        face, icon = cat_art.draw_face(self.coat, 32, self.eyes), P()
        gdiplus.GdipCreateHICONFromBitmap(face, ctypes.byref(icon))
        gdiplus.GdipDisposeImage(face)
        self.icon = icon.value
        if not self.tray(1):         # change the icon, or add it if it isn't there yet
            self.tray(0)
        if self.settings:
            self.settings.show_icon(self.icon)
        if old:
            user32.DestroyIcon(old)

    def show_menu(self):
        if self.menu_open:
            return
        self.menu_open = True
        menu = user32.CreatePopupMenu()
        user32.AppendMenuW(menu, 0, 1, "Settings")
        user32.AppendMenuW(menu, 0, 2, ("Turn on" if self.hidden else "Turn off") + "\tCtrl+Alt+Shift+C")
        user32.AppendMenuW(menu, 0, 3, "Quit")
        user32.SetForegroundWindow(self.window)      # so the menu closes when I click somewhere else
        x, y = mouse_position()
        choice = user32.TrackPopupMenu(menu, 0x0100 | 0x0002, x, y, 0, self.window, None)
        user32.DestroyMenu(menu)
        self.menu_open = False
        if choice == 1:
            self.settings.open()
        elif choice == 2:
            self.turn(on=self.hidden)
        elif choice == 3:
            self.quit()

    # ----- Messages from Windows -----

    def on_message(self, window, message, wparam, lparam):
        try:
            return self.handle(window, message, wparam, lparam)
        except Exception:
            self.stop_after_problem()
            return 0

    def stop_after_problem(self):
        """Something is wrong in this program: write it down, tidy up and stop."""
        bring_back_arrow()
        with open(LOG, "w", encoding="utf-8") as f:
            traceback.print_exc(file=f)
        user32.PostQuitMessage(1)

    def handle(self, window, message, wparam, lparam):
        if message == 0x0113:                                    # timer
            self.tick()
        elif message == 0x8001:                                  # the icon next to the clock
            if lparam & 0xFFFF == 0x0202:                        # left click
                self.settings.open()
            if lparam & 0xFFFF == 0x0205:                        # right click
                self.show_menu()
        elif message == 0x8002:                                  # started again while already running
            self.settings.open()
        elif message == 0x0312:                                  # Ctrl+Alt+Shift+C
            self.turn(on=self.hidden)
        elif message == 0x0021:                                  # never take the keyboard
            return 3
        elif message == 0x0002:                                  # closed
            self.change_pointer("arrow")
            self.hidden = True
            self.tray(2)
            user32.PostQuitMessage(0)
        elif message == 0x007E or (message == 0x001A and wparam == 0x57):
            self.pointer_now = None                              # screens or pointers changed: set mine again
        elif message == getattr(self, "taskbar_restarted", None):
            self.tray(0)
        else:
            return user32.DefWindowProcW(window, message, wparam, lparam)
        return 0


def run(quiet=False):
    """Show the cat until it is closed. quiet = without opening the settings."""
    user32.SetProcessDpiAwarenessContext(P(-4))      # stay sharp on screens with different scaling
    cat_art.start_drawing_tools()
    cat_window = CatWindow()
    if in_startup_list():            # from an older version: move it to the quick way
        set_starts_with_windows(True)
    if not quiet:
        cat_window.settings.open()
    message = w.MSG()
    try:
        while user32.GetMessageW(ctypes.byref(message), None, 0, 0) > 0:
            user32.DispatchMessageW(ctypes.byref(message))
    finally:
        if cat_window.pointer_now != "arrow":
            bring_back_arrow()
        cat_window.tray(2)


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--guard":
        guard(int(sys.argv[2]))
        return
    only_one = kernel32.CreateMutexW(None, False, "Local\\CatCursor")
    if ctypes.get_last_error() == 183:
        # A cat is already on the screen: open its settings, unless it was Windows that started this one
        if "--quiet" in sys.argv:
            return
        user32.AllowSetForegroundWindow(0xFFFFFFFF)
        user32.PostMessageW(user32.FindWindowW("CatCursor", None), 0x8002, 0, 0)
        return
    run(quiet="--quiet" in sys.argv)


if __name__ == "__main__":
    main()
