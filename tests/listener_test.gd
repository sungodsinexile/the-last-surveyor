extends SceneTree
## The Listener's promises:
## 1. With the lamp lit, it never enters the light, wherever you stand.
## 2. With the lamp lit, it comes back: it follows you and waits near the edge of the light.
## 3. With the lamp out, it finds a surveyor who stands still.
## 4. Lighting the lamp in its face drives it away.
##   godot --headless --path . -s tests/listener_test.gd

const DT := 1.0 / 30.0


func _game():
	var g = load("res://scripts/game.gd").new()
	g._make_map()
	g._new_surveyor()
	g.state = "walking"
	return g


func _initialize() -> void:
	# 1 and 2: a lit surveyor moves room to room for ten minutes
	var g = _game()
	var stops := [Vector2i(26, 28), Vector2i(40, 28), Vector2i(52, 28), Vector2i(64, 24), Vector2i(50, 43), Vector2i(62, 42), Vector2i(73, 41), Vector2i(40, 12)]
	var worst := 999.0
	var near_time := 0.0
	var encounters := 0
	var was_near := false
	for i in int(600.0 / DT):
		g.player = g._center(stops[int(i * DT / 75.0) % stops.size()])
		g.oil = g.FLASKS * g.FLASK_TIME
		g._listener(DT)
		var d: float = g.lis_pos.distance_to(g.player) / g.T - g.light_radius()
		worst = minf(worst, d)
		var near: bool = d < 4.0
		if near:
			near_time += DT
		if near and not was_near:
			encounters += 1
		was_near = near
	g.free()
	print("Lamp lit, ten minutes moving between rooms:")
	print("  closest to the edge of the light: %.2f tiles (must stay above 0)" % worst)
	print("  times it arrived near the light: %d, total time lurking there: %.0f s" % [encounters, near_time])
	# 3: lamp out, standing still
	for s in [Vector2i(40, 28), Vector2i(50, 43), Vector2i(73, 41), Vector2i(26, 28)]:
		g = _game()
		g.player = g._center(s)
		g.lamp_on = false
		var t := 0.0
		while g.state == "walking" and t < 600.0:
			g._listener(DT)
			t += DT
		print("Lamp out at %s: %s after %.0f s" % [s, "taken" if g.state == "dead" else "never found", t])
		g.free()
	# 4: it is close in the dark, and the lamp is lit in its face
	g = _game()
	g.player = g._center(Vector2i(40, 28))
	g.lamp_on = false
	g.lis_pos = g._center(Vector2i(46, 28))
	g._toggle_lamp()
	for i in int(3.0 / DT):
		g._listener(DT)
	print("Flare test: 3 s after lighting the lamp it is %.1f tiles away (it started 6 away)" % (g.lis_pos.distance_to(g.player) / g.T))
	g.free()
	quit(0)
