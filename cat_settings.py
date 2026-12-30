# Cat Cursor: the settings window.
#
# One small window: on/off, which cat or dog, which eyes, how big, which pointer.
# Every choice works straight away. Closing the window leaves the cat as it is.

import ctypes
from ctypes import wintypes as w

import cat_art
from cat_art import INT, F, P, declare, gdiplus

WIDTH, HEIGHT = 460, 662         # inside the window, at 100% scaling
EDGE = 24                        # empty space at the sides
GAP = 8

BACKGROUND = 0xFF1B1B1F
CARD = 0xFF29292F
CARD_HOVER = 0xFF35353D
WHITE = 0xFFF4F4F6
GREY = 0xFFA9A9B4
ORANGE = 0xFFF0983E
DARK = 0xFF1B1B1F

EYE_NAMES = {"Round": "Round", "Squeezed": "> <", "Smiling": "^ ^", "Mix": "Mix"}

user32 = ctypes.WinDLL("user32")
kernel32 = ctypes.WinDLL("kernel32")
dwmapi = ctypes.WinDLL("dwmapi")
LRESULT = ctypes.c_ssize_t
WNDPROC = ctypes.WINFUNCTYPE(LRESULT, w.HWND, w.UINT, w.WPARAM, w.LPARAM)


class WNDCLASS(ctypes.Structure):
    _fields_ = [("style", w.UINT), ("proc", WNDPROC), ("extra1", INT), ("extra2", INT), ("instance", w.HINSTANCE),
                ("icon", w.HICON), ("cursor", w.HANDLE), ("brush", w.HBRUSH), ("menu", w.LPCWSTR), ("name", w.LPCWSTR)]


class PAINTSTRUCT(ctypes.Structure):
    _fields_ = [("dc", w.HDC), ("erase", w.BOOL), ("area", w.RECT), ("restore", w.BOOL), ("update", w.BOOL),
                ("reserved", ctypes.c_byte * 32)]


class MONITORINFO(ctypes.Structure):
    _fields_ = [("size", w.DWORD), ("whole", w.RECT), ("work", w.RECT), ("flags", w.DWORD)]


class RECTF(ctypes.Structure):
    _fields_ = [("x", F), ("y", F), ("width", F), ("height", F)]


declare(user32, "DefWindowProcW", LRESULT, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
declare(user32, "CreateWindowExW", w.HWND, w.DWORD, w.LPCWSTR, w.LPCWSTR, w.DWORD, INT, INT, INT, INT, w.HWND,
        w.HMENU, w.HINSTANCE, P)
declare(user32, "ShowWindow", w.BOOL, w.HWND, INT)
declare(user32, "IsWindowVisible", w.BOOL, w.HWND)
declare(user32, "SetForegroundWindow", w.BOOL, w.HWND)
declare(user32, "SetWindowPos", w.BOOL, w.HWND, w.HWND, INT, INT, INT, INT, w.UINT)
declare(user32, "InvalidateRect", w.BOOL, w.HWND, P, w.BOOL)
declare(user32, "BeginPaint", w.HDC, w.HWND, P)
declare(user32, "EndPaint", w.BOOL, w.HWND, P)
declare(user32, "LoadCursorW", w.HANDLE, w.HINSTANCE, P)
declare(user32, "SetCursor", w.HANDLE, w.HANDLE)
declare(user32, "GetCursorPos", w.BOOL, P)
declare(user32, "ScreenToClient", w.BOOL, w.HWND, P)
declare(user32, "MonitorFromPoint", w.HMONITOR, w.POINT, w.DWORD)
declare(user32, "GetMonitorInfoW", w.BOOL, w.HMONITOR, P)
declare(user32, "GetDpiForWindow", w.UINT, w.HWND)
declare(user32, "AdjustWindowRectExForDpi", w.BOOL, P, w.DWORD, w.BOOL, w.DWORD, w.UINT)
declare(user32, "SendMessageW", LRESULT, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
declare(kernel32, "GetModuleHandleW", w.HMODULE, w.LPCWSTR)
declare(dwmapi, "DwmSetWindowAttribute", ctypes.c_long, w.HWND, w.DWORD, P, w.DWORD)
declare(gdiplus, "GdipCreateFromHDC", INT, w.HDC, P)
declare(gdiplus, "GdipAddPathArc", INT, P, F, F, F, F, F, F)
declare(gdiplus, "GdipClosePathFigure", INT, P)
declare(gdiplus, "GdipSetTextRenderingHint", INT, P, INT)
declare(gdiplus, "GdipCreateFontFamilyFromName", INT, w.LPCWSTR, P, P)
declare(gdiplus, "GdipDeleteFontFamily", INT, P)
declare(gdiplus, "GdipCreateFont", INT, P, F, INT, INT, P)
declare(gdiplus, "GdipDeleteFont", INT, P)
declare(gdiplus, "GdipCreateStringFormat", INT, INT, w.LANGID, P)
declare(gdiplus, "GdipSetStringFormatAlign", INT, P, INT)
declare(gdiplus, "GdipSetStringFormatLineAlign", INT, P, INT)
declare(gdiplus, "GdipDeleteStringFormat", INT, P)
declare(gdiplus, "GdipDrawString", INT, P, w.LPCWSTR, INT, P, P, P, P)

STYLE = 0x00C80000 | 0x00020000          # a title bar with minimise and close


class SettingsWindow:
    def __init__(self, app, sizes, pointers):
        self.app = app                   # the CatWindow from cat_cursor.py
        self.sizes = sizes
        self.pointers = pointers
        self.window = None
        self.dpi = 96
        self.buttons = []                # (left, top, width, height, what happens on a click)
        self.hover = None                # the number of the button under the mouse
        self.faces = {}                  # small cat faces, drawn once
        self.mix_shows = "open"          # the "Mix" face takes turns
        self.next_turn = 0.0

    # ----- Opening -----

    def open(self):
        if self.window is None:
            self.create()
        if not user32.IsWindowVisible(self.window):
            self.go_to_middle()
        user32.ShowWindow(self.window, 9)        # also when it was minimised
        user32.SetForegroundWindow(self.window)
        self.repaint()

    def create(self):
        self.procedure = WNDPROC(self.on_message)
        window_class = WNDCLASS()
        window_class.proc = self.procedure
        window_class.instance = kernel32.GetModuleHandleW(None)
        window_class.cursor = user32.LoadCursorW(None, 32512)
        window_class.name = "CatCursorSettings"
        user32.RegisterClassW(ctypes.byref(window_class))
        self.window = user32.CreateWindowExW(0, "CatCursorSettings", "Cat Cursor", STYLE, 0, 0, 100, 100, None, None,
                                             window_class.instance, None)
        dark = INT(1)
        dwmapi.DwmSetWindowAttribute(self.window, 20, ctypes.byref(dark), 4)
        self.show_icon(self.app.icon)

    def show_icon(self, icon):
        """The cat's face in the title bar and the taskbar."""
        if self.window:
            for size in (0, 1):
                user32.SendMessageW(self.window, 0x0080, size, icon)

    def go_to_middle(self):
        """The middle of the screen the mouse is on."""
        mouse = w.POINT()
        user32.GetCursorPos(ctypes.byref(mouse))
        info = MONITORINFO()
        info.size = ctypes.sizeof(info)
        user32.GetMonitorInfoW(user32.MonitorFromPoint(mouse, 2), ctypes.byref(info))
        area = info.work
        user32.SetWindowPos(self.window, None, area.left + 50, area.top + 50, 0, 0, 0x0015)      # to learn its scaling
        self.dpi = user32.GetDpiForWindow(self.window)
        width, height = self.outer_size()
        x = (area.left + area.right - width) // 2
        y = max(area.top, (area.top + area.bottom - height) // 2)
        user32.SetWindowPos(self.window, None, x, y, width, height, 0x0014)

    def outer_size(self):
        box = w.RECT(0, 0, round(WIDTH * self.dpi / 96), round(HEIGHT * self.dpi / 96))
        user32.AdjustWindowRectExForDpi(ctypes.byref(box), STYLE, False, 0, self.dpi)
        return box.right - box.left, box.bottom - box.top

    def repaint(self):
        if self.window:
            user32.InvalidateRect(self.window, None, False)

    def tick(self, now):
        if self.window and now > self.next_turn and user32.IsWindowVisible(self.window):
            self.next_turn = now + 1.2
            self.mix_shows = "happy" if self.mix_shows == "open" else "open"
            self.repaint()

    # ----- Drawing. Everything is in steps of 1/96 inch, "s" turns that into pixels -----

    def paint(self):
        s = self.dpi / 96
        width, height = round(WIDTH * s), round(HEIGHT * s)
        picture, self.canvas = cat_art.new_picture(width, height)
        gdiplus.GdipSetTextRenderingHint(self.canvas, 3)
        self.scale = s
        self.buttons = []
        self.box(-5, -5, WIDTH + 10, HEIGHT + 10, BACKGROUND, 0)
        self.draw_everything()

        info, screen = PAINTSTRUCT(), P()
        dc = user32.BeginPaint(self.window, ctypes.byref(info))
        gdiplus.GdipCreateFromHDC(dc, ctypes.byref(screen))
        gdiplus.GdipDrawImageRectI(screen, picture, 0, 0, width, height)
        gdiplus.GdipDeleteGraphics(screen)
        user32.EndPaint(self.window, ctypes.byref(info))
        gdiplus.GdipDeleteGraphics(self.canvas)
        gdiplus.GdipDisposeImage(picture)

    def draw_everything(self):
        app, inside = self.app, WIDTH - 2 * EDGE

        # On and off
        on = not app.hidden
        self.box(EDGE, 20, inside, 68, CARD, 12)
        self.text(app.coat + (" is on" if on else " is off"), EDGE + 18, 30, 240, 24, 16, WHITE, bold=True)
        self.text("Ctrl+Alt+Shift+C does the same" if on else "Your normal mouse is back", EDGE + 18, 55, 240, 20, 12, GREY)
        self.button(EDGE + inside - 122, 34, 106, 40, "Turn off" if on else "Turn on", not on, lambda: app.turn(app.hidden),
                    size=14)

        y = 104
        self.text("Pet", EDGE, y, 200, 20, 13, GREY)
        tile = (inside - 4 * GAP) / 5
        for i, coat in enumerate(cat_art.COATS):
            row, column = divmod(i, 5)
            self.tile(EDGE + column * (tile + GAP), y + 24 + row * (82 + GAP), tile, 82, coat, coat == app.coat,
                      (coat, app.eyes, "open"), 58 if cat_art.COATS[coat].get("dog") else 48,
                      lambda coat=coat: app.choose("coat", coat))
        y += 212
        self.text("Eyes", EDGE, y, 200, 20, 13, GREY)
        tile = (inside - 3 * GAP) / 4
        for i, eyes in enumerate(cat_art.EYES):
            mood = self.mix_shows if eyes == "Mix" else "open"
            self.tile(EDGE + i * (tile + GAP), y + 24, tile, 92, EYE_NAMES[eyes], eyes == app.eyes, (app.coat, eyes, mood), 58,
                      lambda eyes=eyes: app.choose("eyes", eyes))
        y += 132
        self.text("Size", EDGE, y, 200, 20, 13, GREY)
        for i, (name, size) in enumerate(self.sizes):
            self.button(EDGE + i * (tile + GAP), y + 24, tile, 36, name, size == app.size,
                        lambda size=size: app.choose("size", size))
        y += 76
        self.text("Pointer", EDGE, y, 200, 20, 13, GREY)
        tile = (inside - 2 * GAP) / 3
        for i, (name, pointer) in enumerate(self.pointers):
            self.button(EDGE + i * (tile + GAP), y + 24, tile, 36, name, pointer == app.pointer,
                        lambda pointer=pointer: app.choose("pointer", pointer))
        y += 78

        starts = app.starts_with_windows()
        self.button(EDGE, y, 170, 36, "Starts with Windows" if starts else "Start with Windows", starts,
                    lambda: app.set_starts_with_windows(not starts))
        self.button(EDGE + 170 + GAP, y, 146, 36, "Reset look", False, app.reset)
        self.button(EDGE + 316 + 2 * GAP, y, inside - 316 - 2 * GAP, 36, "Quit", False, app.quit)

    def is_hovered(self):
        """Is the mouse on the button that is being added now?"""
        return self.hover == len(self.buttons)

    def button(self, x, y, width, height, words, chosen, action, size=13):
        colour = ORANGE if chosen else CARD_HOVER if self.is_hovered() else CARD
        if not chosen and size == 14:            # "Turn off" sits on a card, so it needs its own shade
            colour = 0xFF4A4A54 if self.is_hovered() else 0xFF3C3C45
        self.box(x, y, width, height, colour, 9)
        self.text(words, x, y, width, height, size, DARK if chosen else WHITE, bold=chosen, middle=True)
        self.buttons.append((x, y, width, height, action))

    def tile(self, x, y, width, height, words, chosen, face, face_size, action):
        if chosen:
            self.box(x, y, width, height, ORANGE, 10)
            self.box(x + 2, y + 2, width - 4, height - 4, 0xFF3A3029, 8)
        else:
            self.box(x, y, width, height, CARD_HOVER if self.is_hovered() else CARD, 10)
        pixels = round(face_size * self.scale)
        key = face + (pixels,)
        if key not in self.faces:
            self.faces[key] = cat_art.draw_face(face[0], pixels, face[1], face[2])
        left, top = round((x + (width - face_size) / 2) * self.scale), round((y + 6) * self.scale)
        gdiplus.GdipDrawImageRectI(self.canvas, self.faces[key], left, top, pixels, pixels)
        self.text(words, x, y + height - 25, width, 20, 12, WHITE if chosen else GREY, bold=chosen, middle=True)
        self.buttons.append((x, y, width, height, action))

    def box(self, x, y, width, height, colour, corner):
        s = self.scale
        x, y, width, height, d = x * s, y * s, width * s, height * s, max(0.1, 2 * corner * s)
        path = P()
        gdiplus.GdipCreatePath(0, ctypes.byref(path))
        gdiplus.GdipAddPathArc(path, x, y, d, d, 180, 90)
        gdiplus.GdipAddPathArc(path, x + width - d, y, d, d, 270, 90)
        gdiplus.GdipAddPathArc(path, x + width - d, y + height - d, d, d, 0, 90)
        gdiplus.GdipAddPathArc(path, x, y + height - d, d, d, 90, 90)
        gdiplus.GdipClosePathFigure(path)
        cat_art.fill(self.canvas, path, colour)
        gdiplus.GdipDeletePath(path)

    def text(self, words, x, y, width, height, size, colour, bold=False, middle=False):
        s = self.scale
        family, font, layout, brush = P(), P(), P(), P()
        gdiplus.GdipCreateFontFamilyFromName("Segoe UI", None, ctypes.byref(family))
        gdiplus.GdipCreateFont(family, size * s, 1 if bold else 0, 2, ctypes.byref(font))
        gdiplus.GdipCreateStringFormat(0x1000, 0, ctypes.byref(layout))      # one line, never wrapped
        gdiplus.GdipSetStringFormatAlign(layout, 1 if middle else 0)
        gdiplus.GdipSetStringFormatLineAlign(layout, 1)
        gdiplus.GdipCreateSolidFill(colour, ctypes.byref(brush))
        if not middle:
            x -= size / 6                # Windows adds a little space before the first letter
        gdiplus.GdipDrawString(self.canvas, words, -1, font, ctypes.byref(RECTF(x * s, y * s, width * s, height * s)),
                               layout, brush)
        gdiplus.GdipDeleteBrush(brush)
        gdiplus.GdipDeleteStringFormat(layout)
        gdiplus.GdipDeleteFont(font)
        gdiplus.GdipDeleteFontFamily(family)

    # ----- Mouse -----

    def button_at(self, x, y):
        x, y = x * 96 / self.dpi, y * 96 / self.dpi
        for number, (left, top, width, height, _) in enumerate(self.buttons):
            if left <= x < left + width and top <= y < top + height:
                return number
        return None

    def mouse_spot(self, lparam):
        return ctypes.c_short(lparam & 0xFFFF).value, ctypes.c_short(lparam >> 16 & 0xFFFF).value

    def on_message(self, window, message, wparam, lparam):
        try:
            return self.handle(window, message, wparam, lparam)
        except Exception:
            self.app.stop_after_problem()
            return 0

    def handle(self, window, message, wparam, lparam):
        if message == 0x000F:                                    # draw yourself
            self.paint()
        elif message == 0x0014:                                  # no flicker: paint() covers everything
            return 1
        elif message == 0x0200:                                  # mouse moved
            now = self.button_at(*self.mouse_spot(lparam))
            if now != self.hover:
                self.hover = now
                self.repaint()
        elif message == 0x0020 and lparam & 0xFFFF == 1:         # which pointer: the link one on buttons
            spot = w.POINT()
            user32.GetCursorPos(ctypes.byref(spot))
            user32.ScreenToClient(window, ctypes.byref(spot))
            over_button = self.button_at(spot.x, spot.y) is not None
            user32.SetCursor(user32.LoadCursorW(None, 32649 if over_button else 32512))
            return 1
        elif message == 0x0201:                                  # clicked
            number = self.button_at(*self.mouse_spot(lparam))
            if number is not None:
                self.buttons[number][4]()
                self.repaint()
        elif message == 0x0100 and wparam == 0x1B:               # Esc
            user32.ShowWindow(window, 0)
        elif message == 0x0010:                                  # the X: only hide, the cat stays
            user32.ShowWindow(window, 0)
        elif message == 0x02E0:                                  # moved to a screen with other scaling
            self.dpi = wparam & 0xFFFF
            box = ctypes.cast(lparam, ctypes.POINTER(w.RECT)).contents
            width, height = self.outer_size()
            user32.SetWindowPos(window, None, box.left, box.top, width, height, 0x0014)
            self.repaint()
        else:
            return user32.DefWindowProcW(window, message, wparam, lparam)
        return 0
