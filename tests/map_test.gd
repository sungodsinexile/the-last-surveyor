extends SceneTree
## Checks the Undercroft: goal, rooms, notes, oil and worm jars reachable without crossing a pit;
## shortest route to the Sounding Floor against a full lamp.
##   godot --headless --path . -s tests/map_test.gd

func _initialize() -> void:
	var g = load("res://scripts/game.gd").new()
	g._make_map()
	g._restock()
	var start: Vector2i = g.BREACH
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
	var spt: float = float(g.T) / g.SPEED
	var full: float = g.FLASKS * g.FLASK_TIME
	print("Sounding Floor reachable: %s, shortest %d tiles = %.1f s of lamp (a full lamp is %.0f s)" % [
			dist.has(g.GOAL), dist.get(g.GOAL, -1), dist.get(g.GOAL, 0) * spt, full])
	var bad := []
	for s in g.oil_spots + g.worm_spots + g.NOTES.keys():
		if not dist.has(s):
			bad.append(s)
	for r in g.rooms:
		var any := false
		for y in range(r["rect"].position.y, r["rect"].end.y):
			for x in range(r["rect"].position.x, r["rect"].end.x):
				if dist.has(Vector2i(x, y)):
					any = true
		if not any:
			bad.append(r["name"])
	print("Unreachable items or rooms: ", bad if not bad.is_empty() else "none")
	print("Rooms: %d, notes: %d, oil caches: %d, worm jars: %d" % [g.rooms.size(), g.NOTES.size(), g.oil_spots.size(), g.worm_spots.size()])
	g.free()
	quit(0)
