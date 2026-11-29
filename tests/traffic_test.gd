extends Node
## Run: godot --headless --path . res://tests/traffic_test.tscn
## Self-check: a car closing on a stopped rider in its lane stops short of them; one in another lane drives on;
## riding slowly into a car only bumps, fast crashes.
func _ready():
	await get_tree().process_frame
	var track := Track.new()
	add_child(track)
	await get_tree().process_frame
	var net = Net
	net.home = false
	net.play_solo()
	var car: Dictionary = track.cars[0]
	var other: Dictionary = track.cars[1]
	car.d = 1500.0
	other.d = 1500.0
	var fr: Array = track.frame(1530.0)
	net.riders[1].pos = fr[0] + fr[2] * ((car.lane - 1) * Track.LANE_WIDTH)
	net.riders[1].speed = 0.0
	for i in 600:
		track.drive_traffic(1.0 / 60.0)
	var gap: float = 1530.0 - car.d - car.half_len
	print("lane car stopped ", car.v, " gap ", gap, "  other lane car speed ", other.v, " at ", other.d)
	assert(car.v < 0.1 and gap > 0.5, "car must stop behind the rider")
	assert(other.v > 9.0, "other lanes keep moving")
	# Riding into a stopped car: a slow knock only bumps, a fast hit crashes.
	net.phase = net.Phase.RACING
	var hit_at := func(v: float) -> bool:
		car.v = 0.0
		var bike := Bike.new()
		bike.local = true
		add_child(bike)
		var xf: Transform3D = track.car_at(car)[0]
		bike.place(Transform3D(xf.basis, xf.origin - xf.basis.x * (car.half_len + 0.35)))
		bike.speed = v
		for k in 3:
			bike.ride(1.0 / 60.0, 0.0, 0.0, track)
		var crashed := bike.invincible_until > 0.0
		bike.queue_free()
		return crashed
	var slow: bool = hit_at.call(11.1)
	var fast: bool = hit_at.call(20.0)
	print("crash at 40 km/h: ", slow, "  at 72 km/h: ", fast)
	assert(not slow and fast, "slow knocks bump, fast hits crash")
	print("TRAFFIC OK")
	get_tree().quit()
