extends Node
## Run: godot --headless --path . res://tests/speed_test.tscn
## Self-check: a 150cc feel (110 km/h top, 0-60 in a few seconds), and turning that gets harder with speed.
func _ready():
	var track := Track.new()
	add_child(track)
	Net.play_solo()
	Net.phase = Net.Phase.RACING  # bikes only ride in a race
	var bike := Bike.new()
	bike.local = true
	add_child(bike)
	bike.place(track.point_at(100))
	var t := 0.0
	var t60 := -1.0
	var t100 := -1.0
	while t < 40.0:
		bike.position = track.point_at(100).origin  # stay on the straight; only speed matters here
		bike.rotation = track.point_at(100).basis.get_euler()
		bike.ride(1.0 / 60.0, 1.0, 0.0, track)
		t += 1.0 / 60.0
		if t60 < 0 and bike.speed * 3.6 >= 60: t60 = t
		if t100 < 0 and bike.speed * 3.6 >= 100: t100 = t
	print("0-60 %.1fs  0-100 %.1fs  top %.1f km/h" % [t60, t100, bike.speed * 3.6])
	assert(absf(bike.speed * 3.6 - 110.0) < 1.0, "tops out at 110")
	assert(t100 - t60 > t60, "60-100 takes longer than 0-60")
	assert(t60 > 4.0 and t60 < 7.0, "0-60 like a 150cc, not a race bike")
	# Full lock at walking pace turns tight; at top speed the same input barely bends (grip limit), like a real bike.
	var radius := func(v: float) -> float:
		bike.speed = v
		bike.rotation.y = 0.0
		for k in 60:  # one second, holding speed, full lock (the handlebar eases in first)
			bike.speed = v
			bike.ride(1.0 / 60.0, 0.0, 1.0, track)
		return v / maxf(absf(bike.rotation.y), 1e-3)
	var slow: float = radius.call(8.0)
	var fast: float = radius.call(30.0)
	print("full-lock turn radius: %.0f m at 29 km/h, %.0f m at 108 km/h" % [slow, fast])
	assert(fast > 10.0 * slow and fast > 180.0, "turning gets much harder at speed")
	# Bike stats: the 125 tops out lower than the Grand Prix but turns tighter at speed; the Naked pulls harder.
	var street := Bike.new()
	var gp := Bike.new()
	var naked := Bike.new()
	street.tune(3)
	gp.tune(0)
	naked.tune(2)
	assert(street.top_speed < gp.top_speed and street.grip > gp.grip, "small bike: slower, nimbler")
	assert(naked.pull > gp.pull, "the triple has more torque")
	for b in [street, gp, naked]:
		b.free()
	print("SPEED OK")
	get_tree().quit()
