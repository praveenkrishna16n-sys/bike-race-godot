extends Node
## Run: godot --headless --path . res://tests/ghost_test.tscn
## Self-check: a recorded lap saves, loads back the same, and replays positions blended between samples.
func _ready():
	var data := PackedFloat32Array()
	for i in 50:  # a 4.9 s lap: 10 m/s straight along x, samples ~0.1 s apart
		var t := i * 0.1 + (0.003 if i % 2 else 0.0)
		data.append_array([t, t * 10.0, 2.0, 0.5, 10.0])
	var track := 99  # a slot no real track uses
	Ghost.save_lap(track, data)
	var back := Ghost.load_lap(track)
	assert(back == data, "saved lap loads back unchanged")
	assert(absf(Ghost.lap_time(back) - 4.9) < 0.01, "lap time is the last sample's time")
	var s: Array = Ghost.sample(back, 2.05)
	assert(absf((s[0] as Vector3).x - 20.5) < 0.05 and absf((s[0] as Vector3).z - 2.0) < 1e-4, "blends between samples")
	assert(absf((Ghost.sample(back, 99.0)[0] as Vector3).x - 49.0) < 0.05, "past the end: the last place")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Ghost.path(track)))
	print("GHOST OK")
	get_tree().quit()
