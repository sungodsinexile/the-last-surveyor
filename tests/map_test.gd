extends SceneTree
## Checks the Undercroft: goal reachable without pits, route length against a full lamp, caches reachable.
##   godot --headless --path . -s tests/map_test.gd

func _initialize() -> void:
	var g = load("res://scripts/game.gd").new()
	g._make_map()
	g._restock_oil()
	var start := Vector2i(3, 19)
	var dist := {start: 0}
	var q := [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			var t: String = g._tile(n)
			if t == "#" or t == "P" or dist.has(n):
				continue
			dist[n] = dist[c] + 1
			q.append(n)
	var goal := Vector2i(60, 35)
	var seconds_per_tile: float = float(g.T) / g.SPEED
	var full: float = g.FLASKS * g.FLASK_TIME
	print("Goal reachable: %s, shortest %d tiles = %.1f s of a %.0f s lamp" % [dist.has(goal), dist.get(goal, -1),
			dist.get(goal, 0) * seconds_per_tile, full])
	for s in g.oil_spots:
		print("  oil at %s: %s, %d tiles from the Breach" % [s, "reachable" if dist.has(s) else "UNREACHABLE", dist.get(s, -1)])
	for r in g.rooms:
		var c: Vector2i = r["rect"].get_center()
		var any := false
		for y in range(r["rect"].position.y, r["rect"].end.y):
			for x in range(r["rect"].position.x, r["rect"].end.x):
				if dist.has(Vector2i(x, y)):
					any = true
		if not any:
			print("  room unreachable: ", r["name"])
	g.free()
	quit(0)
