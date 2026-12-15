extends Node2D
## The Last Surveyor. Walk the dark Undercroft with a lamp that is also your clock.
## There is no automatic map: only the chalk marks you leave. When a surveyor dies,
## their marks remain for the next one.
##
## Keys: WASD or arrows to walk. 1 arrow, 2 danger, 3 oil, 4 dead end (chalk at your feet;
## press again to rub it out). Hold M or Tab for your map of marks. Space to continue.

const HudScript = preload("res://scripts/hud.gd")

const T := 32
const W := 64
const H := 40
const SPEED := 3.3 * T             # pixels per second
const FLASKS := 4
const FLASK_TIME := 11.0           # seconds of light per flask
const DEAD_AIR_BURN := 4.0
const DARK_DEATH := 4.0            # seconds you last with no light
const SURVEYORS := 5
const MAX_RADIUS := 5.5            # tiles of light with a full lamp
const MIN_RADIUS := 1.8

const C_FLOOR := Color(0.42, 0.37, 0.31)
const C_WALL := Color(0.16, 0.14, 0.13)
const C_PIT := Color(0.02, 0.02, 0.03)
const C_AIR := Color(0.35, 0.45, 0.25)
const C_WATER := Color(0.18, 0.28, 0.40)
const C_LIGHT := Color(1.0, 0.80, 0.45)
const C_CHALK := Color(0.85, 0.92, 1.0)
const C_INK := Color(0.95, 0.90, 0.80)
const C_DANGER := Color(1.0, 0.45, 0.35)

const MARKS := {KEY_1: "arrow", KEY_2: "danger", KEY_3: "oil", KEY_4: "dead"}

var grid: Array = []               # "#" wall, "." floor, "B" breach, "G" goal, "P" pit, "A" dead air, "W" water, "O" oil
var oil_spots: Array = []          # where oil caches sit; they refill each time you leave the Breach
var rooms: Array = []              # {"rect": Rect2i, "name": String}
var seen: Array = []               # afterimage brightness per tile
var marks: Dictionary = {}         # Vector2i -> {"kind", "dir": Vector2i, "by": int}
var named: Dictionary = {}         # room names ever discovered (persist across surveyors)

var player := Vector2.ZERO
var facing := Vector2i(1, 0)
var oil := 0.0                     # seconds of light left
var dark_t := 0.0
var surveyor := 1
var lost := 0
var deepest := 0
var state := "title"               # title, walking, falling, dead, won, over
var state_t := 0.0
var room_flash := ""
var room_flash_t := 0.0
var msg := ""
var msg_t := 0.0
var walk_t := 0.0
var particles: Array = []
var camera: Camera2D
var hud: Control
var font: Font
var snd: Dictionary = {}
var players: Array = []
var _keys_was: Dictionary = {}
var _beat_t := 0.0
var _was_home := true
var force_map := false             # for tests: draw the map overlay without holding M


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.01, 0.01, 0.015))
	font = ThemeDB.fallback_font
	_make_map()
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	camera.zoom = Vector2(1.5, 1.5)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HudScript.new()
	hud.game = self
	layer.add_child(hud)
	_make_sounds()
	_new_surveyor()


# ---------- the Undercroft ----------

func _make_map() -> void:
	grid = []
	for y in H:
		var row := []
		for x in W:
			row.append("#")
		grid.append(row)
	rooms = []
	oil_spots = []
	_room(2, 17, 5, 22, "The Breach")
	_room(6, 19, 20, 20, "Long Gallery")
	_room(21, 15, 27, 24, "Fan Hall")
	_room(10, 6, 16, 11, "Dry Cistern")
	_room(22, 30, 26, 34, "Watch Post")
	_room(37, 17, 44, 22, "Pipe Gallery")
	_room(30, 4, 42, 12, "The Hollow")
	_room(45, 4, 48, 7, "Ledge Camp")
	_room(47, 15, 53, 22, "Wet Cistern")
	_room(30, 28, 36, 34, "Grinding Room")
	_room(39, 28, 45, 33, "Lamp Shrine")
	_room(49, 28, 54, 33, "Tube Junction")
	_room(56, 29, 62, 37, "Sounding Floor")
	_room(2, 30, 5, 33, "Old Storeroom")
	# passages
	_line(13, 12, 13, 18)          # gallery up to the dry cistern
	_line(24, 25, 24, 29)          # fan hall down to the watch post
	_line(28, 19, 36, 19)          # fan hall east to pipe gallery
	_line(24, 8, 24, 14)           # fan hall north...
	_line(25, 8, 29, 8)            # ...into the hollow
	_line(43, 6, 44, 6)            # hollow to ledge camp
	_line(45, 20, 46, 20)          # pipe gallery to wet cistern
	_line(27, 32, 29, 32)          # watch post to grinding room
	_line(37, 31, 38, 31)          # grinding room to lamp shrine
	_line(41, 23, 41, 27)          # pipe gallery down to lamp shrine
	_line(46, 30, 48, 30)          # lamp shrine to tube junction
	_line(50, 23, 50, 27)          # wet cistern down to tube junction
	_line(55, 31, 55, 31)          # tube junction to sounding floor
	_line(4, 23, 4, 29)            # breach down to the old storeroom
	# dead ends that look promising
	_line(36, 1, 36, 3)
	_line(41, 13, 41, 16)
	_line(17, 21, 17, 26)
	_line(58, 23, 58, 28)
	_put(58, 23, "P")
	# hazards
	for p in [Vector2i(33, 6), Vector2i(34, 6), Vector2i(37, 9), Vector2i(38, 9), Vector2i(35, 11), Vector2i(31, 10),
			Vector2i(40, 5), Vector2i(41, 13), Vector2i(32, 30), Vector2i(33, 30), Vector2i(34, 32), Vector2i(31, 33),
			Vector2i(12, 7), Vector2i(15, 10), Vector2i(17, 26)]:
		_put(p.x, p.y, "P")
	_fill(50, 24, 50, 26, "A")
	_fill(11, 8, 14, 9, "A")
	_fill(44, 29, 45, 30, "A")
	_fill(47, 15, 49, 17, "W")
	_fill(51, 20, 53, 22, "W")
	_fill(22, 22, 24, 24, "W")
	# oil caches
	oil_spots = [Vector2i(13, 7), Vector2i(3, 32), Vector2i(24, 33), Vector2i(47, 5), Vector2i(52, 16), Vector2i(43, 32)]
	_put(3, 19, "B")
	_put(60, 35, "G")


func _room(x0: int, y0: int, x1: int, y1: int, name: String) -> void:
	_fill(x0, y0, x1, y1, ".")
	rooms.append({"rect": Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1), "name": name})


func _line(x0: int, y0: int, x1: int, y1: int) -> void:
	_fill(mini(x0, x1), mini(y0, y1), maxi(x0, x1), maxi(y0, y1), ".")


func _fill(x0: int, y0: int, x1: int, y1: int, ch: String) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			grid[y][x] = ch


func _put(x: int, y: int, ch: String) -> void:
	grid[y][x] = ch


func _restock_oil() -> void:
	for s in oil_spots:
		grid[s.y][s.x] = "O"


func _new_surveyor() -> void:
	seen = []
	for y in H:
		var r := []
		for x in W:
			r.append(0.0)
		seen.append(r)
	_restock_oil()
	player = _center(Vector2i(3, 19))
	oil = FLASKS * FLASK_TIME
	dark_t = 0.0
	facing = Vector2i(1, 0)
	if camera != null:
		camera.position = player
		camera.reset_smoothing()


func _center(c: Vector2i) -> Vector2:
	return Vector2(c) * T + Vector2(T, T) * 0.5


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / T), floori(p.y / T))


func _tile(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= W or c.y >= H:
		return "#"
	return grid[c.y][c.x]


func _walkable(c: Vector2i) -> bool:
	return _tile(c) != "#"


# ---------- loop ----------

func _process(delta: float) -> void:
	var space := _pressed(KEY_SPACE)
	state_t += delta
	match state:
		"title":
			if space:
				state = "walking"
		"walking":
			_walk(delta)
		"falling":
			if state_t > 1.2:
				_die("fell into a pit")
		"dead":
			if space:
				if lost >= SURVEYORS:
					state = "over"
				else:
					surveyor += 1
					_new_surveyor()
					state = "walking"
		"won", "over":
			if space:
				marks = {}
				named = {}
				surveyor = 1
				lost = 0
				deepest = 0
				_new_surveyor()
				state = "walking"
	_effects(delta)
	if camera != null:
		camera.position = player
	queue_redraw()


func _pressed(k: int) -> bool:
	var now := Input.is_key_pressed(k)
	var was: bool = _keys_was.get(k, false)
	_keys_was[k] = now
	return now and not was


func _walk(delta: float) -> void:
	var c := _cell(player)
	var t := _tile(c)
	# lamp oil is the clock
	var burn := DEAD_AIR_BURN if t == "A" else 1.0
	oil = maxf(0.0, oil - delta * burn)
	if oil <= 0.0:
		dark_t += delta
		if dark_t >= DARK_DEATH:
			_die("was lost in the dark")
			return
	_move(delta, 0.5 if t == "W" else 1.0)
	for k in MARKS:
		if _pressed(k):
			_chalk(MARKS[k])
	c = _cell(player)
	t = _tile(c)
	if t == "P":
		state = "falling"
		state_t = 0.0
		_play("fall")
		return
	if t == "O":
		grid[c.y][c.x] = "."
		oil = minf(oil + 2 * FLASK_TIME, FLASKS * FLASK_TIME + 2 * FLASK_TIME)
		dark_t = 0.0
		_say("Oil! Two more flasks.")
		_play("oil")
		_burst(player, C_LIGHT, 20)
	var home := t == "B"
	if home and not _was_home:
		oil = maxf(oil, FLASKS * FLASK_TIME)
		dark_t = 0.0
		_restock_oil()
		_say("Back at the Breach. Lamp refilled.")
		_play("home")
	_was_home = home
	if t == "G":
		state = "won"
		state_t = 0.0
		_play("win")
		return
	deepest = maxi(deepest, c.x - 3 + absi(c.y - 19))
	# room names
	for r in rooms:
		if r["rect"].has_point(c) and r["name"] != room_flash:
			if not named.has(r["name"]):
				named[r["name"]] = r["rect"].get_center()
				room_flash = r["name"]
				room_flash_t = 2.5
				_play("room")
	# heartbeat when the light is nearly gone
	if oil < FLASK_TIME:
		_beat_t -= delta
		if _beat_t <= 0.0:
			_beat_t = 0.45 + oil / FLASK_TIME * 0.6
			_play("beat")


func _move(delta: float, slow: float) -> void:
	var d := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		d.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		d.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		d.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		d.y += 1
	if d == Vector2.ZERO:
		return
	if absf(d.x) >= absf(d.y):
		facing = Vector2i(int(d.x), 0)
	else:
		facing = Vector2i(0, int(d.y))
	walk_t += delta
	move_by(d.normalized() * SPEED * slow * delta)


## Moves with wall sliding and corner assist (slides into openings you are slightly off from).
func move_by(step: Vector2) -> void:
	for axis in [0, 1]:
		var amt: float = step.x if axis == 0 else step.y
		if amt == 0.0:
			continue
		var moved := player + (Vector2(amt, 0) if axis == 0 else Vector2(0, amt))
		if _fits(moved):
			player = moved
			continue
		var dir := Vector2i(int(signf(amt)), 0) if axis == 0 else Vector2i(0, int(signf(amt)))
		var here := _cell(player)
		var best = null
		var best_d := INF
		for off in [-1, 0, 1]:
			var cand := here + (Vector2i(0, off) if axis == 0 else Vector2i(off, 0))
			if _walkable(cand) and _walkable(cand + dir):
				var dd := player.distance_to(_center(cand))
				if dd < best_d and dd < T * 0.9:
					best_d = dd
					best = cand
		if best != null:
			var target := _center(best)
			if axis == 0:
				player.y = move_toward(player.y, target.y, absf(amt) * 1.6)
			else:
				player.x = move_toward(player.x, target.x, absf(amt) * 1.6)


func _fits(p: Vector2) -> bool:
	var r := 9.0
	for o in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		if not _walkable(_cell(p + o)):
			return false
	return true


func _chalk(kind: String) -> void:
	var c := _cell(player)
	if marks.has(c) and marks[c]["kind"] == kind and (kind != "arrow" or marks[c]["dir"] == facing):
		marks.erase(c)
		_play("rub")
		return
	marks[c] = {"kind": kind, "dir": facing, "by": surveyor}
	_play("chalk")
	_burst(_center(c), C_CHALK, 6)


func _die(how: String) -> void:
	lost += 1
	state = "dead"
	state_t = 0.0
	msg = "Surveyor %d %s." % [surveyor, how]
	_play("dead")


func _say(t: String) -> void:
	msg = t
	msg_t = 2.5


# ---------- light ----------

func light_radius() -> float:
	if oil <= 0.0:
		return 0.9
	var frac := clampf(oil / (FLASKS * FLASK_TIME), 0.0, 1.0)
	return lerpf(MIN_RADIUS, MAX_RADIUS, sqrt(frac))


func _visible(c: Vector2i, radius: float) -> bool:
	var pc := _cell(player)
	if Vector2(c - pc).length() > radius:
		return false
	# walls block light: walk a line from the player and stop at the first wall
	var steps := maxi(absi(c.x - pc.x), absi(c.y - pc.y))
	for i in range(1, steps):
		var p := Vector2(pc).lerp(Vector2(c), float(i) / steps)
		if _tile(Vector2i(roundi(p.x), roundi(p.y))) == "#":
			return false
	return true


func _effects(delta: float) -> void:
	var r := light_radius()
	var pc := _cell(player)
	var ri := ceili(r) + 1
	for y in range(pc.y - ri, pc.y + ri + 1):
		for x in range(pc.x - ri, pc.x + ri + 1):
			if x < 0 or y < 0 or x >= W or y >= H:
				continue
			if _visible(Vector2i(x, y), r):
				seen[y][x] = 1.0
	# what you saw fades behind you: there is no automatic map
	for y in H:
		for x in W:
			if seen[y][x] > 0.0:
				seen[y][x] = maxf(0.0, seen[y][x] - delta * 0.35)
	for p in particles:
		p["pos"] += p["vel"] * delta
		p["vel"] *= 0.9
		p["life"] -= delta
	particles = particles.filter(func(p): return p["life"] > 0.0)
	room_flash_t = maxf(0.0, room_flash_t - delta)
	msg_t = maxf(0.0, msg_t - delta)
	if state == "walking" and walk_t > 0.28:
		walk_t = 0.0
		particles.append({"pos": player + Vector2(randf_range(-4, 4), 8), "vel": Vector2(randf_range(-10, 10), -6),
				"life": 0.5, "color": Color(0.6, 0.55, 0.45), "size": 1.5})


func _burst(p: Vector2, col: Color, n: int) -> void:
	for k in n:
		var a := randf() * TAU
		particles.append({"pos": p, "vel": Vector2(cos(a), sin(a)) * randf_range(40, 140), "life": randf_range(0.3, 0.7),
				"color": col, "size": randf_range(1.5, 3.0)})


# ---------- drawing ----------

func _draw() -> void:
	var r := light_radius()
	var flick := 1.0 + 0.04 * sin(Time.get_ticks_msec() * 0.013) + 0.03 * sin(Time.get_ticks_msec() * 0.031)
	var pc := _cell(player)
	var view := Rect2i(pc - Vector2i(28, 16), Vector2i(57, 33))
	for y in range(maxi(view.position.y, 0), mini(view.end.y, H)):
		for x in range(maxi(view.position.x, 0), mini(view.end.x, W)):
			var b: float = seen[y][x]
			if b <= 0.0:
				continue
			var dist := Vector2(Vector2i(x, y) - pc).length()
			var lit := clampf(1.0 - dist / (r * flick), 0.0, 1.0)
			var bright := maxf(lit, b * 0.18)   # a faint afterimage of what you just saw
			var rect := Rect2(Vector2(x, y) * T, Vector2(T, T))
			var col := _tile_color(grid[y][x], x, y)
			draw_rect(rect, col * Color(bright, bright, bright) + Color(0.08, 0.05, 0.0, 0) * lit)
			if grid[y][x] == "O" and lit > 0.0:
				draw_rect(Rect2(rect.position + Vector2(10, 8), Vector2(12, 16)), Color(C_LIGHT, lit))
			if grid[y][x] == "G" and lit > 0.0:
				draw_circle(rect.get_center(), 10, Color(0.6, 0.8, 1.0, lit))
	# chalk marks glow faintly even in the dark
	for c in marks:
		var m: Dictionary = marks[c]
		if not view.has_point(c):
			continue
		var dist := Vector2(c - pc).length()
		var a := clampf(1.0 - dist / (r + 1.0), 0.25, 1.0)
		_draw_mark(_center(c), m, a, 1.0)
	# the surveyor
	if state != "falling" or state_t < 1.0:
		var s := 1.0 if state != "falling" else maxf(0.0, 1.0 - state_t)
		var bob := sin(walk_t * 20.0) * 1.5
		draw_circle(player + Vector2(0, bob), 9.0 * s, Color(0.25, 0.30, 0.45))
		draw_circle(player + Vector2(0, bob - 11) * s, 5.5 * s, Color(0.85, 0.75, 0.65))
		draw_circle(player + Vector2(facing) * 8 + Vector2(0, bob - 2), 3.5 * s, C_LIGHT if oil > 0 else Color(0.3, 0.3, 0.3))
	for p in particles:
		draw_circle(p["pos"], p["size"], Color(p["color"], clampf(p["life"] * 2.0, 0.0, 1.0)))


func _tile_color(t: String, x: int, y: int) -> Color:
	var n := float((x * 73 + y * 151) % 7) / 60.0   # a little stone texture
	match t:
		"#":
			return C_WALL + Color(n, n, n, 0)
		"P":
			return C_PIT
		"A":
			return C_AIR + Color(n, n, n, 0)
		"W":
			return C_WATER + Color(n, n, n, 0)
		"B":
			return Color(0.60, 0.52, 0.38)
		"G":
			return Color(0.30, 0.35, 0.45)
	return C_FLOOR + Color(n, n, n, 0)


func _draw_mark(p: Vector2, m: Dictionary, a: float, scale: float, on: CanvasItem = self) -> void:
	var col := Color(C_CHALK, a)
	if m["kind"] == "danger":
		col = Color(C_DANGER, a)
	elif m["kind"] == "oil":
		col = Color(C_LIGHT, a)
	var w := 2.5 * scale
	match m["kind"]:
		"arrow":
			var d := Vector2(m["dir"])
			var side := Vector2(-d.y, d.x)
			on.draw_line(p - d * 10 * scale, p + d * 10 * scale, col, w)
			on.draw_line(p + d * 10 * scale, p + (d * 3 + side * 6) * scale, col, w)
			on.draw_line(p + d * 10 * scale, p + (d * 3 - side * 6) * scale, col, w)
		"danger":
			on.draw_line(p + Vector2(0, -10) * scale, p + Vector2(0, 3) * scale, col, w)
			on.draw_circle(p + Vector2(0, 8) * scale, 1.8 * scale, col)
		"oil":
			on.draw_arc(p, 8 * scale, 0, TAU, 16, col, w)
		"dead":
			on.draw_line(p + Vector2(-8, -8) * scale, p + Vector2(8, 8) * scale, col, w)
			on.draw_line(p + Vector2(-8, 8) * scale, p + Vector2(8, -8) * scale, col, w)


## Screen-space drawing: HUD, map, and cards. Called by the HUD layer.
func draw_hud(c: Control) -> void:
	var sz := c.size
	# oil flasks
	c.draw_string(font, Vector2(30, 40), "Lamp oil", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, C_INK)
	var max_flasks := ceili((FLASKS * FLASK_TIME + 2 * FLASK_TIME) / FLASK_TIME)
	for k in maxi(FLASKS, ceili(oil / FLASK_TIME)):
		var fill := clampf(oil / FLASK_TIME - k, 0.0, 1.0)
		var r := Rect2(Vector2(120 + k * 26, 24), Vector2(18, 22))
		c.draw_rect(r, Color(C_INK, 0.15))
		c.draw_rect(Rect2(r.position + Vector2(0, r.size.y * (1.0 - fill)), Vector2(r.size.x, r.size.y * fill)), C_LIGHT)
	c.draw_string(font, Vector2(30, 76), "Surveyor %d of %d" % [mini(surveyor, SURVEYORS), SURVEYORS], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_INK)
	c.draw_string(font, Vector2(30, 100), "Deepest reached: %d" % deepest, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(C_INK, 0.7))
	c.draw_string(font, Vector2(30, sz.y - 24),
			"WASD walk   1 arrow   2 danger   3 oil   4 dead end   (press again to rub out)   hold M for your map",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(C_INK, 0.55))
	if oil <= 0.0 and state == "walking":
		c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, clampf(dark_t / DARK_DEATH, 0, 1) * 0.8))
		c.draw_string(font, Vector2(sz.x / 2 - 120, sz.y / 2 - 60), "Your lamp is out.", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, C_DANGER)
	if room_flash_t > 0.0:
		var a := clampf(room_flash_t, 0.0, 1.0)
		c.draw_string(font, Vector2(sz.x / 2 - 200, 120), room_flash, HORIZONTAL_ALIGNMENT_CENTER, 400, 30, Color(C_INK, a))
	if msg_t > 0.0 and state == "walking":
		c.draw_string(font, Vector2(sz.x / 2 - 250, sz.y - 80), msg, HORIZONTAL_ALIGNMENT_CENTER, 500, 18, Color(C_LIGHT, clampf(msg_t, 0, 1)))
	if force_map or Input.is_key_pressed(KEY_M) or Input.is_key_pressed(KEY_TAB):
		_draw_map(c)
	match state:
		"title":
			_card(c, "The Last Surveyor", "The Undercroft lies beneath the Commons, and nobody who mapped it came back.\n\nYour lamp is your clock. When the oil runs out, the dark takes you. Find oil in the depths, or turn back to the Breach to refill.\n\nThere is no map but the one you chalk on the floor. What you see fades behind you. Mark the way with the number keys, and hold M to see your marks.\n\nYou have five surveyors. When one is lost, their marks remain for the next.\n\nFind the Sounding Floor.\n\nPress Space.")
		"dead":
			var left := SURVEYORS - lost
			var body := msg + "\n\nTheir chalk marks remain where they drew them."
			body += ("\n\n%d surveyor%s left. Press Space to send the next." % [left, "" if left == 1 else "s"]) if left > 0 else "\n\nNo one is left to send. Press Space."
			_card(c, "Lost", body)
		"won":
			_card(c, "The Sounding Floor", "Surveyor %d reached the Sounding Floor. The floor hums underfoot like something breathing.\n\nThe survey is complete. %d surveyor%s were lost along the way.\n\nPress Space to begin a new survey." % [surveyor, lost, "" if lost == 1 else "s"])
		"over":
			_card(c, "The survey is abandoned", "Five surveyors went down, and none reached the Sounding Floor.\n\nPress Space to begin again, with a clean floor.")


func _draw_map(c: Control) -> void:
	var sz := c.size
	var scale := 20.0
	var origin := (sz - Vector2(W, H) * scale) / 2.0
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.05, 0.07, 0.93))
	c.draw_string(font, origin + Vector2(0, -16), "Your marks. Only what has been chalked is known.", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(C_INK, 0.7))
	for name in named:
		var p: Vector2 = origin + (Vector2(named[name]) + Vector2(0.5, 0.5)) * scale
		c.draw_string(font, p - Vector2(60, 0), name, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color(C_INK, 0.45))
	for m in marks:
		var a := 1.0 if marks[m]["by"] == surveyor else 0.55   # older surveyors' marks are fainter
		_draw_mark(origin + (Vector2(m) + Vector2(0.5, 0.5)) * scale, marks[m], a, 0.55, c)
	var bp := origin + Vector2(3.5, 19.5) * scale
	c.draw_circle(bp, 6, Color(0.6, 0.52, 0.38))
	c.draw_string(font, bp + Vector2(10, 5), "Breach", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_INK)
	var me := origin + player / T * scale
	c.draw_circle(me, 5 + sin(Time.get_ticks_msec() * 0.01) * 1.5, C_LIGHT)


func _card(c: Control, title: String, body: String) -> void:
	var r := Rect2(c.size / 2 - Vector2(380, 270), Vector2(760, 540))
	c.draw_rect(r, Color(0.06, 0.05, 0.07, 0.95))
	c.draw_rect(r, Color(C_LIGHT, 0.5), false, 2.0)
	c.draw_string(font, r.position + Vector2(40, 64), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, C_LIGHT)
	c.draw_multiline_string(font, r.position + Vector2(40, 110), body, HORIZONTAL_ALIGNMENT_LEFT, 680, 17, -1, C_INK)


# ---------- sound ----------

func _make_sounds() -> void:
	snd["chalk"] = _tone([2200.0, 1800.0], 0.06, 0.12, true)
	snd["rub"] = _tone([900.0], 0.08, 0.10, true)
	snd["oil"] = _tone([660.0, 880.0, 1100.0], 0.4, 0.3)
	snd["home"] = _tone([523.0, 659.0, 784.0], 0.7, 0.3)
	snd["room"] = _tone([330.0, 495.0], 0.6, 0.18)
	snd["beat"] = _tone([60.0, 50.0], 0.18, 0.6)
	snd["fall"] = _tone([400.0, 300.0, 200.0, 120.0], 1.0, 0.35)
	snd["dead"] = _tone([110.0, 82.0], 1.2, 0.4)
	snd["win"] = _tone([392.0, 523.0, 659.0, 784.0], 1.6, 0.3)
	for k in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)


func _tone(freqs: Array, length: float, volume: float, noisy: bool = false) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * length)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var f: float = freqs[mini(int(t / length * freqs.size()), freqs.size() - 1)]
		var env := exp(-4.0 * t / length) * minf(1.0, t * 300.0)
		var s := sin(TAU * f * t)
		if noisy:
			s = s * 0.4 + randf_range(-0.6, 0.6)
		data.encode_s16(i * 2, int(clampf(s * env * volume, -1.0, 1.0) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


func _play(name: String) -> void:
	if not snd.has(name):
		return
	for p in players:
		if not p.playing:
			p.stream = snd[name]
			p.play()
			return
