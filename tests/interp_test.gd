extends Node
## Run: godot --headless --path . res://tests/interp_test.tscn
## Self-check: another rider at a steady 108 km/h, whose packets (30 a second) arrive unevenly (+-25 ms), is drawn
## moving the same distance every frame: no stutter.
func _ready():
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var id := 42
	Net.riders[id] = {"pos": Vector3.ZERO, "yaw": 0.0, "speed": 30.0}
	var arrivals := []  # [arrival time, sent time]
	for k in 300:
		var sent := k / 30.0
		arrivals.append([sent + 0.03 + rng.randf_range(-0.025, 0.025), sent])
	arrivals.sort_custom(func(a, b): return a[0] < b[0])
	var steps := []
	var last_x := -1.0
	var next := 0
	var t := 0.0
	for frame in 540:  # 9 s at 60 fps
		t += 1.0 / 60.0
		while next < arrivals.size() and arrivals[next][0] <= t:
			var sent: float = arrivals[next][1]
			Net._snap(Net.riders[id], sent, Vector3(sent * 30.0, 0, 0), 0.0, 30.0)
			next += 1
		var x: float = (Net.sample(id, 1.0 / 60.0)[0] as Vector3).x
		if frame > 120 and last_x >= 0:  # after settling in
			steps.append(x - last_x)
		last_x = x
	var worst := 0.0
	for st in steps:
		worst = maxf(worst, absf(st - 0.5) / 0.5)  # 30 m/s at 60 fps = 0.5 m a frame
	print("worst frame-to-frame step error: %.1f%%" % (worst * 100.0))
	assert(worst < 0.05, "remote riders move evenly")
	print("INTERP OK")
	get_tree().quit()
