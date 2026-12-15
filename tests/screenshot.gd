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
		3: _shot("w1_title")
		4:
			g.state = "walking"
			# in the Hollow, lamp out, standing beside a pit at (37, 9)
			for x in range(30, 39):
				_walk_to(Vector2i(x, 8))
			g.lamp_on = false
			for k in 60:
				g._effects(0.05)
			g.lis_pos = g._center(Vector2i(60, 40))
		8: _shot("w2_draft")
		9:
			# lamp lit at the Four Ways, the Listener waiting just past the light
			g.lamp_on = true
			_walk_to(Vector2i(40, 28))
			g.lis_pos = g._center(Vector2i(47, 28))
		13:
			_shot("w3_stalk")
			return true
	return false
