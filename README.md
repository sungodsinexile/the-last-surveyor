# The Last Surveyor

Walk the dark Undercroft with a lamp you can put out. Oil burns only while it is lit.
In the dark you see only your glow-worm marks, pits and bridges are invisible, and the Listener comes closer.
When a surveyor is lost, their marks remain for the next. Find the Sounding Floor.

Design and code: Claude. The lamp-off mechanic was proposed by the user after the first playtest.
Surveyors are unlimited: the exploration is the game. Follow the hum to find the Sounding Floor.
Godot 4.7.

Play: open `project.godot` and press F5.
WASD or arrows to walk. Space to light or put out the lamp. 1 arrow, 2 danger, 3 oil, 4 dead end
(press again to take a glow-worm back). Hold M or Tab for your map.

Tests (`godot --headless --path . -s tests/NAME.gd`):
- `map_test.gd`: everything reachable without crossing a pit; route length against a full lamp.
- `listener_test.gd`: the Listener never enters lamplight, comes back while you explore, finds a surveyor standing in the dark, and flees a lamp lit in its face.
- `audio_test.gd`: no clicks in generated sounds.
- `screenshot.gd`: renders key moments to /tmp (needs a display; use `xvfb-run`).
