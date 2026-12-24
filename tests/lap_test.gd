extends Node
## Run: godot --headless --path . res://tests/lap_test.tscn
## Self-check of the host's lap counting: the first crossing from the grid starts lap 1, riding back over the line
## takes a lap off and can't time a fake one, lap 1 sets no best lap, joining after GO costs no lap, and the race ends
## after the last lap.

var track: Track
var r: Dictionary


func _ready() -> void:
	track = Track.new()
	add_child(track)
	Net.track = track
	Net.play_solo()
	Net.laps = 2
	Net.start_race()
	Net.start_time = Net.now() - 0.1  # lights out
	r = Net.riders[1]
	var L := track.length

	await at(L - 12.0)  # on the grid, behind the line
	assert(r.lap == 0, "on the grid: lap 0")
	await at(5.0)
	assert(r.lap == 1 and r.best < 0, "first crossing starts lap 1, no lap time yet")
	await at(L - 5.0)
	assert(r.lap == 0, "riding back over the line takes the lap off")
	await at(5.0)
	assert(r.lap == 1 and r.best < 0, "crossing again doesn't time a fake lap")
	await at(L * 0.5)
	await at(L - 5.0)
	await at(5.0)
	assert(r.lap == 2 and r.best > 0 and r.finish < 0, "a full lap: lap 2, best lap set, still racing")
	var best: float = r.best
	Net._add_rider(2, "LATE", 0)  # joins after GO: the referee looks before their bike has reported in
	Net._referee()
	r = Net.riders[2]
	await at(L - 12.0)
	assert(r.lap == 0, "a late joiner on the grid: lap 0")
	await at(5.0)
	assert(r.lap == 1, "a late joiner's first crossing starts lap 1")
	Net.riders.erase(2)
	r = Net.riders[1]
	await at(L * 0.5)
	await at(L - 5.0)
	await at(5.0)
	assert(r.lap == 3 and r.finish > 0, "after the last lap the rider has finished")
	assert(Net.phase == Net.Phase.FINISHED, "everyone done: the race is over")
	assert(r.best > 0 and r.best <= best + 1.0, "best lap kept")
	print("laps %d, best %.2f s, finish %.2f s" % [r.lap, r.best, r.finish])
	print("LAPS OK")
	get_tree().quit()


## Put the rider d metres into the lap and let the referee run.
func at(d: float) -> void:
	r.pos = track.frame(d)[0]
	await get_tree().create_timer(0.05).timeout
	Net._referee()
