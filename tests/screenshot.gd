extends SceneTree
## Renders key moments to /tmp (needs a display; use xvfb-run on Linux).

var g
var frames := 0


func _initialize() -> void:
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)


func _walk_to(c: Vector2i) -> void:
	g.player = g._center(c)
	g._effects(0.05)


func _shot(n: String) -> void:
	root.get_texture().get_image().save_png("/tmp/" + n + ".png")


func _process(_delta: float) -> bool:
	frames += 1
	match frames:
		3: _shot("v1_title")
		4:
			g.state = "walking"
			for x in range(4, 31):
				_walk_to(Vector2i(x, 28))
				if x % 5 == 0:
					g.facing = Vector2i(1, 0)
					g._place("arrow")
			for x in range(31, 39):
				_walk_to(Vector2i(x, 28))
			g.facing = Vector2i(1, 0)
			g._place("arrow")
			_walk_to(Vector2i(40, 28))
		8: _shot("v2_lit")
		9:
			# lamp out, the Listener three tiles away in the dark
			g.lamp_on = false
			g.lis_pos = g._center(Vector2i(43, 28))
			for k in 40:
				g._effects(0.05)
		13: _shot("v3_dark")
		14:
			g.reading = Vector2i(48, 41)
			g.notes_read[Vector2i(48, 41)] = true
			g.state = "reading"
		17: _shot("v4_note")
		18:
			g.state = "walking"
			g.force_map = true
		21:
			_shot("v5_map")
			return true
	return false
