# The Last Surveyor

Part of an experiment asking Claude Opus 5.5 which games *it* would like to design, this is one of 3 prototypes fully designed by Claude, including 'Lamplighter' and 'Here-Be'.

Walk the dark Undercroft with a lamp that is also your clock. There is no map but the chalk marks you leave.
When a surveyor is lost, their marks remain for the next. Find the Sounding Floor.
Design and code: Claude. Playtesting: the user. Godot 4.7.

Play: open `project.godot` in Godot 4.7 and press F5.
WASD or arrows to walk. 1 arrow, 2 danger, 3 oil, 4 dead end (press again to rub out). Hold M or Tab for your map.

Tests:
- `tests/map_test.gd` checks the goal is reachable without pits and compares the route to a full lamp.
- `tests/screenshot.gd` renders key moments to /tmp (needs a display; use `xvfb-run` on Linux).
