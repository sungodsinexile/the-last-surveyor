extends Node2D
## The Last Surveyor. Walk the dark Undercroft with a lamp you can put out.
## Oil burns only while the lamp is lit. In the dark you see nothing but your glow-worm marks,
## pits are invisible, and the Listener comes closer. Light drives it back.
## The lamp-off idea came from the user's playtest; see the project log.
##
## Keys: WASD or arrows to walk. Space to light or put out the lamp.
## 1 arrow, 2 danger, 3 oil, 4 dead end (a glow-worm at your feet; press again to take it back).
## Hold M or Tab for your map of marks.

const HudScript = preload("res://scripts/hud.gd")

const T := 32
const W := 90
const H := 56
const SPEED := 3.3 * T
const FLASKS := 4
const FLASK_TIME := 12.0
const DEAD_AIR_BURN := 4.0
const WORMS := 15
const MAX_RADIUS := 5.5
const MIN_RADIUS := 2.0
const BREACH := Vector2i(4, 28)
const GOAL := Vector2i(84, 48)
const LAIR := Vector2i(83, 14)

# the Listener
const L_WANDER := 1.5 * T
const L_HUNT := 2.6 * T             # slower than you: you can outrun it on a path you know
const L_HEAR := 14                  # path steps within which it hears you in the dark
const L_STALK := 24                 # steps within which it follows you, waiting past the edge of your light
const L_SCARED := 6.0               # seconds it stays away after you light the lamp in its face

const C_FLOOR := Color(0.42, 0.37, 0.31)
const C_WALL := Color(0.16, 0.14, 0.13)
const C_PIT := Color(0.02, 0.02, 0.03)
const C_AIR := Color(0.35, 0.45, 0.25)
const C_WATER := Color(0.18, 0.28, 0.40)
const C_LIGHT := Color(1.0, 0.80, 0.45)
const C_WORM := Color(0.55, 1.0, 0.75)
const C_INK := Color(0.95, 0.90, 0.80)
const C_DANGER := Color(1.0, 0.45, 0.35)

const MARKS := {KEY_1: "arrow", KEY_2: "danger", KEY_3: "oil", KEY_4: "dead"}

const NOTES := {
	Vector2i(5, 41): ["Tamsin", "I've left a lamp burning here for whoever comes after. If it's out when you find this, I've been gone longer than I meant.\n\nThe stairs down here took me twice as long as they should. Don't let anyone tell you otherwise. - T."],
	Vector2i(18, 15): ["Oriel Vance", "First count: 133 paces from the Breach. Second count: 133. The figures hold.\n\nThe fan in the hall below turns once every half minute, near enough. I mention it because it stopped once while I was counting. Then it started again. - O.V."],
	Vector2i(25, 45): ["D.", "The Watch kept this post for years before the wall fell. They knew.\n\nSomething walks the lower halls when the lamps go out. It doesn't come into the light. Remember that, if you remember nothing else. - D."],
	Vector2i(46, 15): ["Pim", "I threw a stone down the big hole and it never stopped falling.\n\nThen something threw it back up. I'm NOT making that up. - Pim"],
	Vector2i(48, 41): ["Oriel Vance", "Someone keeps these lamps lit. Hundreds of them, and it isn't us.\n\nThey're laid out in a path, leading east toward the sound. I think they were put here for something that can't bear the dark either. - O.V."],
	Vector2i(78, 23): ["The one who keeps the door", "To whoever reads this. The Listener is not cruel. It is hungry for quiet. Light hurts it the way noise hurts you.\n\nWalk dark and it will come close enough to hear your heart. Keep your heart steady."],
	Vector2i(71, 44): ["Tamsin", "The tubes still carry letters, Cartographer. I put mine in and something put one back.\n\nIt said the floor below is singing to keep the Listener asleep, and that if the singing ever stops"],
}

var grid: Array = []               # # wall . floor B breach G goal P pit A dead air W water N bridge O oil K worms
var oil_spots: Array = []
var worm_spots: Array = []
var rooms: Array = []
var seen: Array = []
var marks: Dictionary = {}         # Vector2i -> {"kind", "dir", "by"}
var named: Dictionary = {}
var notes_read: Dictionary = {}

var player := Vector2.ZERO
var facing := Vector2i(1, 0)
var oil := 0.0
var lamp_on := true
var worms := WORMS
var surveyor := 1
var lost := 0
var deepest := 0
var state := "title"               # title, walking, reading, falling, dead, won
var state_t := 0.0
var reading := Vector2i(-1, -1)
var death_msg := ""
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
var breath: AudioStreamPlayer
var _keys_was: Dictionary = {}
var _beat_t := 0.0
var _was_home := true
var force_map := false
var _draft_t := 0.0
var lis_scared := 0.0
var lis_stalk_t := 0.0             # how long it has been watching you
var lis_bored := 0.0               # while above zero it has lost interest and roams elsewhere
var hum: AudioStreamPlayer2D

# the Listener's state
var lis_pos := Vector2.ZERO
var lis_path: Array = []
var lis_mode := "wander"           # wander, hunt, flee
var lis_think := 0.0
var lis_dist := 999                # path distance to the player, in steps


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
	_room(2, 26, 6, 30, "The Breach")
	_room(7, 27, 22, 28, "Long Gallery")
	_room(23, 22, 30, 33, "Fan Hall")
	_line(15, 17, 15, 26)
	_room(12, 10, 19, 16, "Dry Cistern")
	_line(4, 31, 4, 39)
	_room(2, 40, 6, 44, "Old Storeroom")
	_line(26, 34, 26, 40)
	_room(24, 41, 29, 46, "Watch Post")
	_line(31, 28, 37, 28)
	_room(38, 26, 42, 30, "The Four Ways")
	_line(43, 28, 47, 28)
	_room(48, 24, 56, 31, "Pipe Gallery")
	_line(40, 17, 40, 25)
	_room(34, 6, 48, 16, "The Hollow")
	_line(26, 8, 26, 21)            # a second way into the Hollow, from the Fan Hall
	_line(27, 8, 33, 8)
	_line(49, 6, 51, 6)
	_fill(49, 6, 51, 6, "N")        # a plank bridge to the Ledge Camp
	_room(52, 4, 56, 8, "Ledge Camp")
	_line(57, 25, 59, 25)
	_room(60, 20, 67, 27, "Wet Cistern")
	_line(40, 31, 40, 39)
	_room(34, 40, 41, 47, "Grinding Room")
	_line(42, 43, 46, 43)
	_room(47, 40, 54, 46, "Lamp Shrine")
	_line(52, 32, 52, 39)           # pipe gallery down to the lamp shrine: a loop
	_line(55, 42, 59, 42)
	_room(60, 40, 64, 44, "The Five Ways")
	_line(65, 42, 69, 42)
	_room(70, 38, 76, 45, "Tube Junction")
	_line(64, 28, 64, 39)           # wet cistern down to the five ways
	_line(68, 24, 69, 24)
	_room(70, 22, 78, 30, "Drowned Gallery")
	_line(74, 11, 74, 21)
	_fill(74, 15, 74, 17, "N")
	_line(75, 14, 79, 14)
	_room(80, 10, 86, 18, "Rib Vault")
	_line(73, 46, 73, 49)
	_line(74, 49, 79, 49)
	_fill(74, 49, 79, 49, "N")      # the long bridge to the Sounding Floor
	_room(80, 44, 87, 52, "Sounding Floor")
	# dead ends that look like ways on
	_line(62, 45, 62, 52)
	_line(20, 29, 20, 36)
	_line(55, 32, 55, 36)
	_line(36, 1, 36, 5)
	for p in [Vector2i(62, 52), Vector2i(20, 36), Vector2i(55, 36),
			Vector2i(36, 9), Vector2i(37, 9), Vector2i(41, 12), Vector2i(42, 12), Vector2i(45, 8), Vector2i(44, 14),
			Vector2i(38, 14), Vector2i(47, 11), Vector2i(36, 42), Vector2i(37, 42), Vector2i(39, 45), Vector2i(35, 46),
			Vector2i(40, 41), Vector2i(13, 15), Vector2i(17, 11)]:
		grid[p.y][p.x] = "P"
	_fill(13, 12, 16, 13, "A")
	_fill(64, 31, 64, 35, "A")
	_fill(75, 38, 76, 39, "A")
	_fill(60, 20, 62, 22, "W")
	_fill(70, 22, 73, 26, "W")
	_fill(75, 27, 78, 30, "W")
	oil_spots = [Vector2i(13, 11), Vector2i(3, 43), Vector2i(28, 45), Vector2i(55, 5), Vector2i(66, 21), Vector2i(77, 29), Vector2i(85, 11)]
	worm_spots = [Vector2i(29, 23), Vector2i(55, 30), Vector2i(53, 45)]
	grid[BREACH.y][BREACH.x] = "B"
	grid[GOAL.y][GOAL.x] = "G"


func _room(x0: int, y0: int, x1: int, y1: int, name: String) -> void:
	_fill(x0, y0, x1, y1, ".")
	rooms.append({"rect": Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1), "name": name})


func _line(x0: int, y0: int, x1: int, y1: int) -> void:
	_fill(mini(x0, x1), mini(y0, y1), maxi(x0, x1), maxi(y0, y1), ".")


func _fill(x0: int, y0: int, x1: int, y1: int, ch: String) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			grid[y][x] = ch


func _restock() -> void:
	for s in oil_spots:
		grid[s.y][s.x] = "O"
	for s in worm_spots:
		grid[s.y][s.x] = "K"


func _new_surveyor() -> void:
	seen = []
	for y in H:
		var r := []
		for x in W:
			r.append(0.0)
		seen.append(r)
	_restock()
	player = _center(BREACH)
	oil = FLASKS * FLASK_TIME
	lamp_on = true
	worms = WORMS
	facing = Vector2i(1, 0)
	lis_pos = _center(LAIR)
	lis_path = []
	lis_mode = "wander"
	lis_scared = 0.0
	lis_stalk_t = 0.0
	lis_bored = 0.0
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


func _in_breach_room(c: Vector2i) -> bool:
	return rooms[0]["rect"].has_point(c)


# ---------- loop ----------

func _process(delta: float) -> void:
	var space := _pressed(KEY_SPACE)
	state_t += delta
	match state:
		"title":
			if space:
				state = "walking"
		"walking":
			if space:
				_toggle_lamp()
			_walk(delta)
			_listener(delta)
		"reading":
			if space:
				state = "walking"
		"falling":
			if state_t > 1.2:
				_die(death_msg)
		"dead":
			if space:
				surveyor += 1
				_new_surveyor()
				state = "walking"
		"won":
			if space:
				marks = {}
				named = {}
				notes_read = {}
				surveyor = 1
				lost = 0
				deepest = 0
				_new_surveyor()
				state = "walking"
	_effects(delta)
	_update_breath(delta)
	if camera != null:
		camera.position = player
	queue_redraw()


func _pressed(k: int) -> bool:
	var now := Input.is_key_pressed(k)
	var was: bool = _keys_was.get(k, false)
	_keys_was[k] = now
	return now and not was


func _toggle_lamp() -> void:
	if not lamp_on and oil <= 0.0:
		_say("Your lamp is empty. Find oil, or feel your way back to the Breach.")
		_play("empty")
		return
	lamp_on = not lamp_on
	_play("lamp_on" if lamp_on else "lamp_off")
	if lamp_on:
		_burst(player, C_LIGHT, 10)
		# light flared in its face: it bolts and keeps away for a while
		if lis_pos.distance_to(player) / T < light_radius() + 5.0:
			lis_scared = L_SCARED
			_play("shriek")


func _walk(delta: float) -> void:
	var c := _cell(player)
	var t := _tile(c)
	if lamp_on:
		oil = maxf(0.0, oil - delta * (DEAD_AIR_BURN if t == "A" else 1.0))
		if oil <= 0.0:
			lamp_on = false
			_say("Your lamp gutters out.")
			_play("lamp_off")
	_move(delta, 0.5 if t == "W" else 1.0)
	for k in MARKS:
		if _pressed(k):
			_place(MARKS[k])
	c = _cell(player)
	t = _tile(c)
	if t == "P":
		_fall("fell into a pit in the dark" if not lamp_on else "fell into a pit")
		return
	if t == "N" and not lamp_on:
		_fall("stepped off a bridge in the dark")
		return
	if t == "O":
		grid[c.y][c.x] = "."
		oil = minf(oil + 2 * FLASK_TIME, (FLASKS + 2) * FLASK_TIME)
		_say("Oil! Two more flasks.")
		_play("oil")
		_burst(player, C_LIGHT, 20)
	if t == "K":
		grid[c.y][c.x] = "."
		worms += 6
		_say("A jar of glow-worms. Six more marks.")
		_play("worms")
		_burst(player, C_WORM, 20)
	if NOTES.has(c) and not notes_read.has(c):
		notes_read[c] = true
		reading = c
		state = "reading"
		_play("note")
		return
	var home := _in_breach_room(c)
	if home and not _was_home:
		oil = maxf(oil, FLASKS * FLASK_TIME)
		worms = maxi(worms, WORMS)
		_restock()
		_say("Back at the Breach. Lamp filled, worms restocked.")
		_play("home")
	_was_home = home
	if t == "G":
		state = "won"
		state_t = 0.0
		_play("win")
		return
	deepest = maxi(deepest, absi(c.x - BREACH.x) + absi(c.y - BREACH.y))
	for r in rooms:
		if r["rect"].has_point(c) and not named.has(r["name"]):
			named[r["name"]] = r["rect"].get_center()
			room_flash = r["name"]
			room_flash_t = 2.5
			_play("room")
	# in the dark, a drop nearby breathes cold air: a faint shimmer and a thin whistle
	if not lamp_on and _draft_near(c):
		_draft_t -= delta
		if _draft_t <= 0.0:
			_draft_t = 1.1
			_play("draft")
	if lamp_on and oil < FLASK_TIME:
		_beat_t -= delta
		if _beat_t <= 0.0:
			_beat_t = 0.45 + oil / FLASK_TIME * 0.6
			_play("beat")


func _draft_near(c: Vector2i) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var t := _tile(c + d)
		if t == "P" or t == "N":
			return true
	return false


func _fall(how: String) -> void:
	state = "falling"
	state_t = 0.0
	death_msg = how
	_play("fall")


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


## Lays a glow-worm mark, or takes one back (and returns the worm) if the same mark is here.
func _place(kind: String) -> void:
	var c := _cell(player)
	if marks.has(c) and marks[c]["kind"] == kind and (kind != "arrow" or marks[c]["dir"] == facing):
		marks.erase(c)
		worms += 1
		_play("rub")
		return
	if worms <= 0:
		_say("No glow-worms left. Find a jar, or go back to the Breach.")
		_play("empty")
		return
	if not marks.has(c):
		worms -= 1
	marks[c] = {"kind": kind, "dir": facing, "by": surveyor}
	_play("chalk")
	_burst(_center(c), C_WORM, 6)


func _die(how: String) -> void:
	lost += 1
	state = "dead"
	state_t = 0.0
	msg = "Surveyor %d %s." % [surveyor, how]
	_play("dead")


func _say(t: String) -> void:
	msg = t
	msg_t = 3.0


# ---------- the Listener ----------

## Shortest walking distance from `from` to every cell within `limit` steps (pits and walls excluded).
func _steps_from(from: Vector2i, limit: int, avoid_light: bool) -> Dictionary:
	var dist := {from: 0}
	var q := [from]
	var r := light_radius()
	var pc := _cell(player)
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if dist[c] >= limit:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			var t := _tile(n)
			if t == "#" or t == "P" or dist.has(n) or _in_breach_room(n):
				continue
			if avoid_light and lamp_on and Vector2(n - pc).length() <= r + 0.5:
				continue
			dist[n] = dist[c] + 1
			q.append(n)
	return dist


func _path_to(from: Vector2i, to: Vector2i, avoid_light: bool) -> Array:
	var prev := {from: from}
	var q := [from]
	var r := light_radius()
	var pc := _cell(player)
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c == to:
			var out := [c]
			while out[0] != from:
				out.push_front(prev[out[0]])
			return out
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			var t := _tile(n)
			if t == "#" or t == "P" or prev.has(n) or _in_breach_room(n):
				continue
			if avoid_light and lamp_on and Vector2(n - pc).length() <= r + 0.5:
				continue
			prev[n] = c
			q.append(n)
	return []


func _listener(delta: float) -> void:
	var lc := _cell(lis_pos)
	var pc := _cell(player)
	lis_scared = maxf(0.0, lis_scared - delta)
	lis_bored = maxf(0.0, lis_bored - delta)
	if lis_mode == "stalk":
		lis_stalk_t += delta
		if lis_stalk_t > 20.0:
			lis_stalk_t = 0.0
			lis_bored = randf_range(40.0, 70.0)   # it loses interest, for now
			lis_path = []
	lis_think -= delta
	if lis_think <= 0.0:
		lis_think = 0.35
		var from_player := _steps_from(pc, 40, false)
		lis_dist = from_player.get(lc, 999)
		var r := light_radius()
		if (lamp_on and Vector2(lc - pc).length() <= r + 1.5) or lis_scared > 0.0:
			# light hurts it: back away to wherever is farthest from you nearby
			lis_mode = "flee"
			var best := lc
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = lc + d
				var t := _tile(n)
				if t != "#" and t != "P" and not _in_breach_room(n) and from_player.get(n, 999) > from_player.get(best, 999):
					best = n
			lis_path = [lc, best]
		elif not lamp_on and lis_dist <= L_HEAR:
			lis_mode = "hunt"
			lis_path = _path_to(lc, pc, false)
		elif lamp_on and lis_dist <= L_STALK and lis_bored <= 0.0:
			# follow, waiting just past the edge of the light
			lis_mode = "stalk"
			var best = null
			var best_steps := 999
			for cell in from_player:
				var e := Vector2(cell - pc).length()
				if e > r + 1.2 and e < r + 2.6 and from_player[cell] < best_steps:
					best_steps = from_player[cell]
					best = cell
			if best != null and best != lc:
				lis_path = _path_to(lc, best, true)
			elif best == lc:
				lis_path = []
		else:
			if lis_mode != "wander" or lis_path.size() <= 1:
				lis_mode = "wander"
				# drift toward wherever you are: one of the three rooms nearest you
				var options: Array = []
				for room in rooms.slice(2):
					options.append(room["rect"].get_center())
				options.sort_custom(func(x, y): return Vector2(x - pc).length() < Vector2(y - pc).length())
				var target: Vector2i = options[randi() % mini(3, options.size())]
				if lis_bored > 0.0:
					target = options[options.size() - 1 - randi() % mini(5, options.size())]   # bored: somewhere far from you
				lis_path = _path_to(lc, target, true)
	if lis_path.size() > 1:
		var next := _center(lis_path[1])
		var speed := L_WANDER if lis_mode == "wander" else L_HUNT
		if lis_mode == "flee" and lis_scared > 0.0:
			speed = L_HUNT * 1.3
		lis_pos = lis_pos.move_toward(next, speed * delta)
		if lis_pos.distance_to(next) < 1.0:
			lis_path.pop_front()
			if lamp_on and lis_path.size() > 1 and Vector2(Vector2i(lis_path[1]) - pc).length() <= light_radius():
				lis_path = []
	if not lamp_on and lis_pos.distance_to(player) < T * 0.6:
		_die("was taken by the Listener in the dark")
		_play("taken")


func listener_closeness() -> float:
	var d := lis_pos.distance_to(player) / T
	return clampf(1.0 - d / 16.0, 0.0, 1.0)


func _update_breath(delta: float) -> void:
	if breath == null:
		return
	var target := -60.0
	if state == "walking" or state == "reading":
		var c := listener_closeness()
		target = lerpf(-40.0, -2.0, c) if c > 0.0 else -60.0
		if lamp_on:
			target -= 8.0
	breath.volume_db = move_toward(breath.volume_db, target, delta * 40.0)


# ---------- light ----------

func light_radius() -> float:
	if not lamp_on:
		return 0.0
	var frac := clampf(oil / (FLASKS * FLASK_TIME), 0.0, 1.0)
	return lerpf(MIN_RADIUS, MAX_RADIUS, sqrt(frac))


func _visible(c: Vector2i, radius: float) -> bool:
	var pc := _cell(player)
	if Vector2(c - pc).length() > radius:
		return false
	var steps := maxi(absi(c.x - pc.x), absi(c.y - pc.y))
	for i in range(1, steps):
		var p := Vector2(pc).lerp(Vector2(c), float(i) / steps)
		if _tile(Vector2i(roundi(p.x), roundi(p.y))) == "#":
			return false
	return true


func _effects(delta: float) -> void:
	var r := light_radius()
	var pc := _cell(player)
	if r > 0.0:
		var ri := ceili(r) + 1
		for y in range(pc.y - ri, pc.y + ri + 1):
			for x in range(pc.x - ri, pc.x + ri + 1):
				if x >= 0 and y >= 0 and x < W and y < H and _visible(Vector2i(x, y), r):
					seen[y][x] = 1.0
	var ry := 14
	var rx := 22
	for y in range(maxi(pc.y - ry, 0), mini(pc.y + ry, H)):
		for x in range(maxi(pc.x - rx, 0), mini(pc.x + rx, W)):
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
		if lamp_on:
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
	var view := Rect2i(pc - Vector2i(20, 12), Vector2i(41, 25))
	for y in range(maxi(view.position.y, 0), mini(view.end.y, H)):
		for x in range(maxi(view.position.x, 0), mini(view.end.x, W)):
			var c := Vector2i(x, y)
			var b: float = seen[y][x]
			var lit := 0.0
			if r > 0.0:
				lit = clampf(1.0 - Vector2(c - pc).length() / (r * flick), 0.0, 1.0)
				if lit > 0.0 and not _visible(c, r):
					lit = 0.0
			# a glow-worm lights the floor it lies on, and a little around it
			var worm := 0.0
			for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if marks.has(c + d):
					worm = maxf(worm, 0.30 if d == Vector2i.ZERO else 0.12)
			var bright := maxf(maxf(lit, b * 0.18), worm)
			var near_drop: bool = lit <= 0.0 and (grid[y][x] == "P" or grid[y][x] == "N") and state == "walking" and Vector2(c - pc).length() < 1.6
			if near_drop:
				bright = maxf(bright, 0.22)
			if bright <= 0.0:
				continue
			var rect := Rect2(Vector2(x, y) * T, Vector2(T, T))
			var t: String = grid[y][x]
			var draft := near_drop   # in the dark you can't see a drop, but you can feel the draft beside it
			if lit <= 0.0 and (t == "P" or t == "N"):
				t = "."
			var col := _tile_color(t, x, y)
			if worm > lit:
				col = col.lerp(C_WORM * 0.6, 0.25)
			draw_rect(rect, col * Color(bright, bright, bright) + Color(0.08, 0.05, 0.0, 0) * lit)
			if draft:
				var w := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006 + x * 1.7 + y)
				for k in 3:
					var yy := rect.position.y + 8 + k * 8 + 2 * w
					draw_line(Vector2(rect.position.x + 5, yy), Vector2(rect.end.x - 5, yy - 2), Color(0.6, 0.75, 0.95, 0.25 + 0.2 * w), 1.5)
			if lit > 0.0:
				match grid[y][x]:
					"O":
						draw_rect(Rect2(rect.position + Vector2(10, 8), Vector2(12, 16)), Color(C_LIGHT, lit))
					"K":
						draw_circle(rect.get_center(), 7, Color(C_WORM, lit * 0.8))
					"G":
						draw_circle(rect.get_center(), 10, Color(0.6, 0.8, 1.0, lit))
					"N":
						for k in 4:
							draw_line(rect.position + Vector2(3 + k * 8, 2), rect.position + Vector2(3 + k * 8, T - 2), Color(0.25, 0.18, 0.1, lit), 4.0)
			if NOTES.has(c) and lit > 0.0:
				var a := lit * (0.4 if notes_read.has(c) else 1.0)
				draw_rect(Rect2(rect.position + Vector2(8, 10), Vector2(16, 12)), Color(0.9, 0.85, 0.7, a))
	for c in marks:
		if view.has_point(c):
			_draw_mark(_center(c), marks[c], 1.0, 1.0)
	_draw_listener(r)
	if state != "falling" or state_t < 1.0:
		var s := 1.0 if state != "falling" else maxf(0.0, 1.0 - state_t)
		var bob := sin(walk_t * 20.0) * 1.5
		var body := Color(0.25, 0.30, 0.45) if lamp_on else Color(0.18, 0.20, 0.26)
		draw_circle(player + Vector2(0, bob), 9.0 * s, body)
		draw_circle(player + Vector2(0, bob - 11) * s, 5.5 * s, Color(0.85, 0.75, 0.65) * (1.0 if lamp_on else 0.5))
		draw_circle(player + Vector2(facing) * 8 + Vector2(0, bob - 2), 3.5 * s, C_LIGHT if lamp_on else Color(0.25, 0.22, 0.2))
	for p in particles:
		draw_circle(p["pos"], p["size"], Color(p["color"], clampf(p["life"] * 2.0, 0.0, 1.0)))


## The Listener is never drawn, only its eyes: close in the dark, or just beyond your light.
func _draw_listener(r: float) -> void:
	if state != "walking" and state != "reading":
		return
	var d := lis_pos.distance_to(player) / T
	var show := 0.0
	if not lamp_on and d < 9.0:
		show = clampf(1.0 - d / 9.0, 0.15, 1.0)
	elif lamp_on and d < r + 3.0:
		show = 0.8
	if show <= 0.0:
		return
	var blink := 1.0 if fmod(Time.get_ticks_msec() * 0.001, 4.0) > 0.15 else 0.0
	var eye := Color(0.85, 0.9, 0.8, show * blink)
	draw_circle(lis_pos + Vector2(-6, -4), 3.0, eye)
	draw_circle(lis_pos + Vector2(6, -4), 3.0, eye)


func _tile_color(t: String, x: int, y: int) -> Color:
	var n := float((x * 73 + y * 151) % 7) / 60.0
	match t:
		"#":
			return C_WALL + Color(n, n, n, 0)
		"P", "N":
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
	var col := Color(C_WORM, a)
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
	if state == "title":
		_card(c, "The Last Surveyor", "The Undercroft lies beneath the Commons. Nobody who mapped it came back.\n\nWASD or the arrow keys to walk.\nSpace lights your lamp or puts it out. It burns oil while it's lit.\n1, 2, 3 and 4 lay a glow-worm at your feet: an arrow, a warning, oil, a dead end. Glow-worms shine in the dark.\nHold M to see your marks.\n\nPress Space to go down.")
		return
	c.draw_string(font, Vector2(30, 40), "Lamp oil", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, C_INK)
	for k in maxi(FLASKS, ceili(oil / FLASK_TIME)):
		var fill := clampf(oil / FLASK_TIME - k, 0.0, 1.0)
		var r := Rect2(Vector2(120 + k * 26, 24), Vector2(18, 22))
		c.draw_rect(r, Color(C_INK, 0.15))
		c.draw_rect(Rect2(r.position + Vector2(0, r.size.y * (1.0 - fill)), Vector2(r.size.x, r.size.y * fill)), C_LIGHT)
	c.draw_string(font, Vector2(30, 76), "Lamp: %s" % ("LIT" if lamp_on else "OUT"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			C_LIGHT if lamp_on else Color(C_INK, 0.6))
	c.draw_string(font, Vector2(30, 100), "Glow-worms: %d" % worms, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_WORM)
	c.draw_string(font, Vector2(30, 124), "Surveyor %d" % surveyor, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_INK)
	c.draw_string(font, Vector2(30, 148), "Notes found: %d of %d" % [notes_read.size(), NOTES.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(C_INK, 0.7))
	c.draw_string(font, Vector2(30, sz.y - 24),
			"WASD walk   Space lamp   1 arrow   2 danger   3 oil   4 dead end   (again to take back)   hold M for your map",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(C_INK, 0.55))
	if room_flash_t > 0.0:
		c.draw_string(font, Vector2(sz.x / 2 - 200, 120), room_flash, HORIZONTAL_ALIGNMENT_CENTER, 400, 30, Color(C_INK, clampf(room_flash_t, 0.0, 1.0)))
	if msg_t > 0.0 and state == "walking":
		c.draw_string(font, Vector2(sz.x / 2 - 350, sz.y - 80), msg, HORIZONTAL_ALIGNMENT_CENTER, 700, 18, Color(C_LIGHT, clampf(msg_t, 0, 1)))
	if force_map or Input.is_key_pressed(KEY_M) or Input.is_key_pressed(KEY_TAB):
		_draw_map(c)
	match state:
		"reading":
			var n: Array = NOTES[reading]
			_card(c, "A note, signed " + n[0], n[1] + "\n\nPress Space.")
		"dead":
			_card(c, "Lost", msg + "\n\nTheir glow-worms still shine where they were laid.\n\nPress Space to send the next surveyor.")
		"won":
			_card(c, "The Sounding Floor", "The floor hums under your boots. Far below, something vast breathes in time with it.\n\nAs long as the floor sings, the Listener sleeps.\n\nSurveyor %d lays the last glow-worm here. %d went before and did not come back. You found %d of %d notes.\n\nPress Space to begin a new survey." % [surveyor, lost, notes_read.size(), NOTES.size()])


func _draw_map(c: Control) -> void:
	var sz := c.size
	var scale := 16.0
	var origin := (sz - Vector2(W, H) * scale) / 2.0
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.05, 0.07, 0.94))
	c.draw_string(font, origin + Vector2(0, -16), "Your marks. Only what has been marked is known.", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(C_INK, 0.7))
	for name in named:
		var p: Vector2 = origin + (Vector2(named[name]) + Vector2(0.5, 0.5)) * scale
		c.draw_string(font, p - Vector2(60, 0), name, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color(C_INK, 0.45))
	for m in marks:
		var a := 1.0 if marks[m]["by"] == surveyor else 0.55
		_draw_mark(origin + (Vector2(m) + Vector2(0.5, 0.5)) * scale, marks[m], a, 0.5, c)
	var bp := origin + (Vector2(BREACH) + Vector2(0.5, 0.5)) * scale
	c.draw_circle(bp, 6, Color(0.6, 0.52, 0.38))
	c.draw_string(font, bp + Vector2(10, 5), "Breach", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_INK)
	var me := origin + player / T * scale
	c.draw_circle(me, 5 + sin(Time.get_ticks_msec() * 0.01) * 1.5, C_LIGHT)


func _card(c: Control, title: String, body: String) -> void:
	var r := Rect2(c.size / 2 - Vector2(400, 280), Vector2(800, 560))
	c.draw_rect(r, Color(0.06, 0.05, 0.07, 0.95))
	c.draw_rect(r, Color(C_LIGHT, 0.5), false, 2.0)
	c.draw_string(font, r.position + Vector2(40, 64), title, HORIZONTAL_ALIGNMENT_LEFT, 720, 30, C_LIGHT)
	c.draw_multiline_string(font, r.position + Vector2(40, 110), body, HORIZONTAL_ALIGNMENT_LEFT, 720, 18, -1, C_INK)


# ---------- sound ----------

func _make_sounds() -> void:
	snd["chalk"] = _tone([1200.0, 1500.0], 0.08, 0.10)
	snd["rub"] = _tone([700.0], 0.08, 0.08)
	snd["oil"] = _tone([660.0, 880.0, 1100.0], 0.4, 0.3)
	snd["worms"] = _tone([880.0, 1175.0], 0.3, 0.2)
	snd["home"] = _tone([523.0, 659.0, 784.0], 0.7, 0.3)
	snd["room"] = _tone([330.0, 495.0], 0.6, 0.18)
	snd["note"] = _tone([392.0, 494.0], 0.5, 0.2)
	snd["beat"] = _tone([60.0, 50.0], 0.18, 0.6)
	snd["fall"] = _tone([400.0, 300.0, 200.0, 120.0], 1.0, 0.35)
	snd["dead"] = _tone([110.0, 82.0], 1.2, 0.4)
	snd["taken"] = _tone([70.0, 55.0, 41.0], 1.4, 0.6)
	snd["win"] = _tone([392.0, 523.0, 659.0, 784.0], 1.6, 0.3)
	snd["lamp_on"] = _tone([300.0, 450.0], 0.15, 0.2)
	snd["lamp_off"] = _tone([450.0, 300.0], 0.15, 0.2)
	snd["empty"] = _tone([180.0], 0.12, 0.25)
	snd["draft"] = _tone([1900.0, 1750.0], 0.7, 0.035)
	snd["shriek"] = _tone([620.0, 410.0, 260.0], 0.5, 0.15)
	for k in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	# the Listener's breathing: slow, filtered noise that rises and falls
	var rate := 16000
	var length := 4.0
	var n := int(rate * length)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	var lp2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in n:
		var t := float(i) / rate
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.03      # two passes of low-pass filtering turn noise
		lp2 += (lp - lp2) * 0.03                            # into a low, dark breath instead of a hiss
		var cycle := 0.5 - 0.5 * cos(TAU * t / length)       # one breath per loop, silent at the seam
		data.encode_s16(i * 2, int(clampf(lp2 * 5.0 * cycle, -1.0, 1.0) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	breath = AudioStreamPlayer.new()
	breath.stream = w
	breath.volume_db = -60.0
	add_child(breath)
	if is_inside_tree():
		breath.play()
	# the Sounding Floor: a low hum placed in the world, so it pans and grows as you near it
	var hn := int(rate * 8.0)
	var hd := PackedByteArray()
	hd.resize(hn * 2)
	for i in hn:
		var t := float(i) / rate
		var swell := 0.75 + 0.25 * sin(TAU * t / 8.0)
		var v := (sin(TAU * 55.0 * t) + 0.6 * sin(TAU * 82.5 * t) + 0.3 * sin(TAU * 110.25 * t)) * swell * 0.22
		hd.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000))
	var hw := AudioStreamWAV.new()
	hw.format = AudioStreamWAV.FORMAT_16_BITS
	hw.mix_rate = rate
	hw.data = hd
	hw.loop_mode = AudioStreamWAV.LOOP_FORWARD
	hw.loop_end = hn
	hum = AudioStreamPlayer2D.new()
	hum.stream = hw
	hum.position = _center(GOAL)
	hum.max_distance = 60.0 * T
	hum.attenuation = 1.6
	hum.volume_db = 2.0
	add_child(hum)
	if is_inside_tree():
		hum.play()


## A soft bell: each frequency in turn, decaying, with the phase carried across pitch changes
## and a short fade in and out, so nothing clicks.
func _tone(freqs: Array, length: float, volume: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * length)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		var f: float = freqs[mini(int(t / length * freqs.size()), freqs.size() - 1)]
		phase += TAU * f / rate
		var env := exp(-4.0 * t / length) * clampf(t / 0.008, 0.0, 1.0) * clampf((length - t) / 0.02, 0.0, 1.0)
		data.encode_s16(i * 2, int(clampf(sin(phase) * env * volume, -1.0, 1.0) * 32000))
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
