extends Node
## Run: godot --headless --path . res://tests/speed_test.tscn
## Self-check: a 150cc feel: tops out at 110 km/h, 0-60 takes a few seconds, and the top end is slower still.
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
	# Holding full lock: the bike settles far below top speed.
	for i in 1200:
		bike.position = track.point_at(100).origin
		bike.rotation = track.point_at(100).basis.get_euler()
		bike.ride(1.0 / 60.0, 1.0, 1.0, track)
	print("full lock steady speed %.1f km/h" % (bike.speed * 3.6))
	assert(bike.speed * 3.6 < 75.0 and bike.speed * 3.6 > 35.0, "bends cost speed, but not all of it")
	print("SPEED OK")
	get_tree().quit()
