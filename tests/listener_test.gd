extends SceneTree
## The Listener's two promises:
## 1. With the lamp lit, it never enters the light, wherever you stand.
## 2. With the lamp out, it finds a surveyor who stands still.
##   godot --headless --path . -s tests/listener_test.gd

const DT := 1.0 / 30.0


func _initialize() -> void:
	var spots := [Vector2i(40, 28), Vector2i(52, 28), Vector2i(50, 43), Vector2i(73, 41), Vector2i(64, 24)]
	var worst := 999.0
	for s in spots:
		var g = load("res://scripts/game.gd").new()
		g._make_map()
		g._new_surveyor()
		g.state = "walking"
		g.player = g._center(s)
		g.lis_pos = g._center(s + Vector2i(6, 0)) if g._walkable(s + Vector2i(6, 0)) else g._center(g.LAIR)
		for i in int(90.0 / DT):
			g.oil = g.FLASKS * g.FLASK_TIME   # keep the lamp full and lit
			g._listener(DT)
			var d: float = g.lis_pos.distance_to(g.player) / g.T
			if i > 30:
				worst = minf(worst, d - g.light_radius())
		g.free()
	print("Lamp lit: closest the Listener came to the edge of the light: %.2f tiles (must be >= 0)" % worst)
	for s in spots:
		var g = load("res://scripts/game.gd").new()
		g._make_map()
		g._new_surveyor()
		g.state = "walking"
		g.player = g._center(s)
		g.lamp_on = false
		var t := 0.0
		while g.state == "walking" and t < 600.0:
			g._listener(DT)
			t += DT
		print("Lamp out at %s: %s after %.0f s" % [s, "taken" if g.state == "dead" else "never found", t])
		g.free()
	quit(0)
