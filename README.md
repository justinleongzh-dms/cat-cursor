# Cat Cursor

A little cat (or dog) that chases a red laser dot, which is my mouse pointer. For Windows and Mac.

![Seven cats, two dogs and the laser dot](cats.png)

I saw a paid cat cursor and wanted to make my own. I made this one with Claude. All the drawings are made from scratch in code, so there are no picture files to load and the cat is sharp at any size.

## What it does

- Runs after the dot, and wiggles its bottom before a big jump
- Taps at the dot when I click
- Watches the dot, washes itself, yawns, and falls asleep after 30 seconds
- Gets dizzy for a second if I shake the mouse
- Stays still for small mouse moves, and never sits on top of the pointer
- Waits where it is when I take the mouse to my MacBook with Deskflow

## Start it on Windows

1. Install Python 3 from [python.org](https://www.python.org/downloads/) if you don't have it. Nothing else is needed.
2. On this page, click **Code**, then **Download ZIP**, and unzip it.
3. Double-click `start.pyw`.

## Start it on a Mac

1. On this page, click **Code**, then **Download ZIP**, and unzip it.
2. Open the Terminal app, type `bash ` (with a space), drag the file `mac/install.sh` into the window, and press Return. If it asks for Apple's command line tools, run `xcode-select --install` first and try again.
3. The cat's face appears in the menu bar, with Settings, Turn off and Quit. The app is in the Applications folder in your home folder.

## Change it

Open `start.pyw` again, or click the cat's face next to the clock (it may be behind the little **^**). On a Mac, open Cat Cursor again, or click the cat's face in the menu bar and then Settings. That opens the settings:

<img src="settings.png" width="420" alt="The settings window">

- **Turn off** gives me my normal mouse back. Ctrl+Alt+Shift+C does the same (Control+Option+Shift+C on a Mac), and turns the cat on again.
- Seven cats: Tangle, Tabby, Midnight, Smoke, Patches, Latte and Tuxedo
- Two dogs: Kona, a fluffy white dog I know, and Golden, a golden retriever. They wag their tails
- Four kinds of eyes, four sizes
- Red laser pointer, normal arrow, or only the pet
- **Start with Windows** starts it as soon as I sign in
- Every choice works right away, and closing the window keeps it

## Is it safe?

It only looks at where the mouse is and whether I clicked. It doesn't read the keyboard and doesn't go online.

It changes the arrow while it runs, and puts it back when I turn the cat off or quit. If it crashes, a small helper puts the arrow back.

**Start with Windows** adds one task called CatCursor to Windows' Task Scheduler. Clicking it again takes the task out.

On a Mac it only hides the arrow and draws the dot in its place, so macOS brings the arrow back by itself when the program is gone, also after a crash. It needs no permissions. The way it hides the arrow is not an official Mac feature, so a future macOS could stop it. Then the normal arrow just stays.

## The files

| File | What it is |
| --- | --- |
| `start.pyw` | Double-click this |
| `cat_art.py` | The drawings |
| `cat_brain.py` | What the cat does and where it goes |
| `cat_settings.py` | The settings window |
| `cat_cursor.py` | The Windows part: the cat on the screen and the pointer |

The Mac version is in the `mac` folder, written in Swift with the same drawings and behaviour:

| File | What it is |
| --- | --- |
| `install.sh` | Builds the app and starts it |
| `CatArt.swift` | The drawings |
| `CatBrain.swift` | What the cat does and where it goes |
| `CatPointer.swift` | Hides the arrow and gives it back |
| `CatSettings.swift` | The settings window |
| `CatCursor.swift` | The cat on the screen and the menu bar icon |
| `main.swift`, `Info.plist` | The start of the program, and its name and version |

MIT licence.
