# Cat Cursor

A little cat that chases a red laser dot, which is my mouse pointer. For Windows.

![The six cats and the laser dot](cats.png)

I saw a paid cat cursor and wanted to make my own. I made this one with Claude. All the drawings are made from scratch in code, so there are no picture files to load and the cat is sharp at any size.

## What it does

- Runs after the dot, and wiggles its bottom before a big jump
- Taps at the dot when I click
- Watches the dot, washes itself, yawns, and falls asleep after 30 seconds
- Gets dizzy for a second if I shake the mouse
- Stays still for small mouse moves, and never sits on top of the pointer

## Start it

1. Install Python 3 from [python.org](https://www.python.org/downloads/) if you don't have it. Nothing else is needed.
2. On this page, click **Code**, then **Download ZIP**, and unzip it.
3. Double-click `start.pyw`.

## Change it

Right-click the cat's face next to the clock. It may be behind the little **^**.

- Six cats: Ginger, Midnight, Smoke, Patches, Latte and Tuxedo
- Four sizes
- Red laser pointer, normal arrow, or only the cat
- Start with Windows
- Hide the cat, also with Ctrl+Alt+Shift+C
- Quit

## Is it safe?

It only looks at where the mouse is and whether I clicked. It doesn't read the keyboard and doesn't go online.

It changes the arrow while it runs, and puts it back when I hide the cat or quit. If it crashes, a small helper puts the arrow back.

## The files

| File | What it is |
| --- | --- |
| `start.pyw` | Double-click this |
| `cat_art.py` | The drawings |
| `cat_brain.py` | What the cat does and where it goes |
| `cat_cursor.py` | The Windows part: the window, the pointer and the menu |

There is no Mac version yet. `cat_brain.py` would work there as it is, and `python cat_art.py some_folder` on Windows saves every picture as a PNG that a Mac version could use.

MIT licence.
