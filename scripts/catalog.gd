class_name Catalog
## The six pickable bikes (models and wheel layout from ../BikeRaceUE/Tools/prepare_bikes.py and pose_riders.py;
## numbers in metres) and the CC BY credits the licence asks for. Ride stats: "top" speed in km/h, "torque" and
## "handling" multiply the base pull and grip. Every bike gives something up: no bike is best at everything.

const BIKES := [
	{"id": "GrandPrix", "name": "Grand Prix", "credit": "\"Ducati Lenovo Team - MotoGP26\" by Kenny Vertex", "front": [0.720, 0.309], "rear": [-0.720, 0.317], "engine": "V4", "pitch": 1.0, "motor": "1000cc V4", "top": 118, "torque": 0.98, "handling": 0.90},
	{"id": "Superbike", "name": "Superbike 750", "credit": "\"Honda NR750 1994\" by Comrade1280", "front": [0.698, 0.290], "rear": [-0.698, 0.300], "engine": "Four", "pitch": 1.0, "motor": "750cc inline four", "top": 114, "torque": 0.95, "handling": 1.00},
	{"id": "Naked", "name": "Naked Triple", "credit": "\"Three Cylinder Naked Street Bike\" by Jamie Hamel-Smith", "front": [0.725, 0.295], "rear": [-0.725, 0.305], "engine": "Triple", "pitch": 1.0, "motor": "900cc triple", "top": 107, "torque": 1.15, "handling": 0.98},
	{"id": "Street", "name": "Street 125", "credit": "\"125cc Naked Motorcycle\" by Peter Tilley", "front": [0.610, 0.285], "rear": [-0.610, 0.290], "engine": "Single", "pitch": 1.0, "motor": "125cc single", "top": 100, "torque": 0.92, "handling": 1.22},
	{"id": "Enduro", "name": "Enduro", "credit": "\"Enduro bike\" by Zaborchik", "front": [0.750, 0.365], "rear": [-0.750, 0.365], "engine": "Thumper", "pitch": 1.0, "motor": "450cc single", "top": 102, "torque": 1.12, "handling": 1.10},
	{"id": "Classic", "name": "Classic 750", "credit": "\"Honda CB 750 F Super Sport 1970\" by Alex.Ka.", "front": [0.725, 0.345], "rear": [-0.725, 0.350], "engine": "Classic", "pitch": 1.0, "motor": "750cc inline four", "top": 110, "torque": 1.06, "handling": 0.94},
]
const RIDER_CREDIT := "Rider: \"Just man\" by vrimen, \"Motor Helmet\" by Tom Verbeeck. CC BY 4.0"

const PLAYER_COLORS := [Color(0.8, 0.02, 0.02), Color(0.02, 0.25, 0.9), Color(1, 0.5, 0), Color(0.4, 0.05, 0.75),
	Color(0, 0.65, 0.35), Color(1, 0.85, 0), Color(1, 0, 0.45), Color(0.9, 0.9, 0.9)]


static func scene(kind: String, i: int, part := "") -> PackedScene:
	return load("res://assets/bikes/SM_%s_%s%s.glb" % [kind, BIKES[i].id, part])


## Base ride for a bike, or the plain 110 km/h one when none is picked yet.
static func stats(i: int) -> Dictionary:
	if i < 0 or i >= BIKES.size():
		return {"top": 110, "torque": 1.0, "handling": 1.0}
	return BIKES[i]


static func color(number: int) -> Color:
	return PLAYER_COLORS[abs(number) % PLAYER_COLORS.size()]
