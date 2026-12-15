extends SceneTree
## Renders key moments to /tmp (needs a display; use xvfb-run on Linux).

var g
var frames := 0


func _initialize() -> void:
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)


func _walk_to(c: Vector2i) -> void:
	# teleport-walk along a path so light and afterimages build up naturally
	g.player = g._center(c)
	g._effects(0.05)


func _process(_delta: float) -> bool:
	frames += 1
	match frames:
		4: root.get_texture().get_image().save_png("/tmp/s1_title.png")
		5:
			g.state = "walking"
			for x in range(3, 24):
				_walk_to(Vector2i(x, 19))
				if x % 4 == 0:
					g.facing = Vector2i(1, 0)
					g._chalk("arrow")
			g._chalk("arrow")
			g.facing = Vector2i(0, -1)
			_walk_to(Vector2i(24, 16))
			g.room_flash = "Fan Hall"
			g.room_flash_t = 2.0
		9: root.get_texture().get_image().save_png("/tmp/s2_fanhall.png")
		10:
			for y in range(14, 7, -1):
				_walk_to(Vector2i(24, y))
			for x in range(25, 33):
				_walk_to(Vector2i(x, 8))
			g._chalk("danger")
			g.oil = 6.0
		14: root.get_texture().get_image().save_png("/tmp/s3_hollow_lowoil.png")
		15: g.force_map = true
		18:
			root.get_texture().get_image().save_png("/tmp/s4_map.png")
			return true
	return false
