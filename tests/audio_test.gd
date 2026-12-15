extends SceneTree
## Measures clicks: the worst sudden change in slope (second difference) in every generated sound.
##   godot --headless --path . -s tests/audio_test.gd

func _check(data: PackedByteArray) -> Array:
	var n := data.size() / 2
	var worst := 0
	var peak := 1
	for i in range(2, n):
		var a := data.decode_s16(i * 2)
		worst = maxi(worst, absi(a - 2 * data.decode_s16((i - 1) * 2) + data.decode_s16((i - 2) * 2)))
		peak = maxi(peak, absi(a))
	return [worst, peak, absi(data.decode_s16((n - 1) * 2)), absi(data.decode_s16(0) - data.decode_s16((n - 1) * 2))]


func _initialize() -> void:
	var g = load("res://scripts/game.gd").new()
	g._make_sounds()
	for k in g.snd:
		var r := _check(g.snd[k].data)
		print("sfx %-9s worst click %5d of peak %5d, ends at %4d" % [k, r[0], r[1], r[2]])
	var b := _check(g.breath.stream.data)
	print("breathing     worst click %5d of peak %5d, loop seam %4d" % [b[0], b[1], b[3]])
	g.free()
	quit(0)
