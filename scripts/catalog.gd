class_name Catalog
## The six pickable bikes (models and wheel layout from ../BikeRaceUE/Tools/prepare_bikes.py and pose_riders.py;
## numbers in metres) and the CC BY credits the licence asks for. Ride stats: "top" speed in km/h, "torque" and
## "handling" multiply the base pull and grip. Every bike gives something up: no bike is best at everything.

const BIKES := [
	{"id": "GrandPrix", "name": "Grand Prix", "credit": "\"Ducati Lenovo Team - MotoGP26\" by Kenny Vertex", "front": [0.720, 0.288], "rear": [-0.720, 0.321], "engine": "V4", "pitch": 1.0, "motor": "1000cc V4", "top": 118, "torque": 0.98, "handling": 0.90, "lamp": Vector3(0.82, 0.78, 0), "tail": Vector3(-1.0, 0.97, 0)},
	{"id": "Superbike", "name": "Superbike 750", "credit": "\"Honda NR750 1994\" by Comrade1280", "front": [0.696, 0.288], "rear": [-0.696, 0.316], "engine": "Four", "pitch": 1.0, "motor": "750cc inline four", "top": 114, "torque": 0.95, "handling": 1.00, "lamp": Vector3(0.86, 0.76, 0), "tail": Vector3(-1.09, 0.87, 0)},
	{"id": "Naked", "name": "Naked Triple", "credit": "\"Three Cylinder Naked Street Bike\" by Jamie Hamel-Smith", "front": [0.731, 0.298], "rear": [-0.731, 0.306], "engine": "Triple", "pitch": 1.0, "motor": "900cc triple", "top": 107, "torque": 1.15, "handling": 0.98, "lamp": Vector3(0.68, 0.92, 0), "tail": Vector3(-0.87, 0.88, 0)},
	{"id": "Street", "name": "Street 125", "credit": "\"125cc Naked Motorcycle\" by Peter Tilley", "front": [0.610, 0.287], "rear": [-0.610, 0.286], "engine": "Single", "pitch": 1.0, "motor": "125cc single", "top": 100, "torque": 0.92, "handling": 1.22, "lamp": Vector3(0.57, 0.84, 0), "tail": Vector3(-0.95, 0.75, 0)},
	{"id": "Enduro", "name": "Enduro", "credit": "\"Enduro bike\" by Zaborchik", "front": [0.743, 0.357], "rear": [-0.743, 0.357], "engine": "Thumper", "pitch": 1.0, "motor": "450cc single", "top": 102, "torque": 1.12, "handling": 1.10, "lamp": Vector3(0.48, 1.05, 0), "tail": Vector3(-1.06, 0.98, 0)},
	{"id": "Classic", "name": "Classic 750", "credit": "\"Honda CB 750 F Super Sport 1970\" by Alex.Ka.", "front": [0.719, 0.342], "rear": [-0.719, 0.342], "engine": "Classic", "pitch": 1.0, "motor": "750cc inline four", "top": 110, "torque": 1.06, "handling": 0.94, "lamp": Vector3(0.64, 0.96, 0), "tail": Vector3(-1.15, 0.8, 0)},
]
## Joints of each rider: base of the neck, hips, then the right leg's hip, knee and ankle. Printed by tools/pose_riders.py.
const JOINTS := [
	[Vector3(0.122, 1.201, 0.000), Vector3(-0.310, 0.910, 0.000), Vector3(-0.352, 0.878, 0.088), Vector3(-0.099, 0.698, 0.355), Vector3(-0.414, 0.599, 0.177)],
	[Vector3(0.072, 1.197, 0.000), Vector3(-0.330, 0.860, 0.000), Vector3(-0.371, 0.826, 0.088), Vector3(-0.114, 0.672, 0.368), Vector3(-0.431, 0.535, 0.222)],
	[Vector3(-0.019, 1.448, 0.000), Vector3(-0.220, 0.950, 0.000), Vector3(-0.252, 0.908, 0.088), Vector3(-0.070, 0.649, 0.347), Vector3(-0.387, 0.511, 0.202)],
	[Vector3(-0.207, 1.396, 0.000), Vector3(-0.360, 0.880, 0.000), Vector3(-0.391, 0.837, 0.088), Vector3(-0.002, 0.791, 0.209), Vector3(-0.177, 0.469, 0.132)],
	[Vector3(-0.107, 1.562, 0.000), Vector3(-0.300, 1.060, 0.000), Vector3(-0.332, 1.018, 0.088), Vector3(-0.153, 0.730, 0.317), Vector3(-0.445, 0.529, 0.197)],
	[Vector3(-0.091, 1.448, 0.000), Vector3(-0.350, 0.980, 0.000), Vector3(-0.385, 0.940, 0.088), Vector3(-0.048, 0.793, 0.268), Vector3(-0.281, 0.508, 0.202)],
]
const RIDER_CREDIT := "Rider: \"Just man\" by vrimen. CC BY 4.0"

const PLAYER_COLORS := [Color(0.9, 0.9, 0.9), Color(0.02, 0.25, 0.9), Color(1, 0.5, 0), Color(0.4, 0.05, 0.75),
	Color(0, 0.65, 0.35), Color(1, 0.85, 0), Color(1, 0, 0.45), Color(0.8, 0.02, 0.02)]


static func scene(kind: String, i: int, part := "") -> PackedScene:
	return load("res://assets/bikes/SM_%s_%s%s.glb" % [kind, BIKES[i].id, part])


## Base ride for a bike, or the plain 110 km/h one when none is picked yet.
static func stats(i: int) -> Dictionary:
	if i < 0 or i >= BIKES.size():
		return {"top": 110, "torque": 1.0, "handling": 1.0}
	return BIKES[i]


static func color(number: int) -> Color:
	return PLAYER_COLORS[abs(number) % PLAYER_COLORS.size()]
