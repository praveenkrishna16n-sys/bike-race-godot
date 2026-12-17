class_name Profile
## What a rider keeps between races, on this device: total points and the best lap on each track.

const PATH := "user://profile.cfg"


static func _cfg() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(PATH)  # a missing file just means a new rider
	return cfg


static func total_points() -> int:
	return int(_cfg().get_value("rider", "points", 0))


static func add_points(n: int) -> void:
	var cfg := _cfg()
	cfg.set_value("rider", "points", int(cfg.get_value("rider", "points", 0)) + n)
	cfg.save(PATH)


## Best lap on a track in seconds, or -1 if none yet.
static func best_lap(track: int) -> float:
	return float(_cfg().get_value("best_lap", str(track), -1.0))


## Keep lap_time if it beats the record; true when it does.
static func offer_lap(track: int, lap_time: float) -> bool:
	if lap_time <= 0:
		return false
	var old := best_lap(track)
	if old > 0 and lap_time >= old:
		return false
	var cfg := _cfg()
	cfg.set_value("best_lap", str(track), lap_time)
	cfg.save(PATH)
	return true


## The rider's saved name and bike, or default when not saved yet.
static func rider(key: String, default: Variant) -> Variant:
	return _cfg().get_value("rider", key, default)


static func set_rider(key: String, value: Variant) -> void:
	var cfg := _cfg()
	cfg.set_value("rider", key, value)
	cfg.save(PATH)
