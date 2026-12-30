extends Node3D
# time of day (0 day, 1 sunset, 2 night) and the player's vehicle lights

static var time := 2
static var lights := 0  # 0 auto, 1 low, 2 high, 3 off
const LENGTH := [4.82, 4.79, 4.8, 4.68, 4.37, 4.96, 5.47, 4.87]

var main: Node3D
var night: Node3D
var env: Environment
var night_sky: Material
var head: SpotLight3D
var tail := StandardMaterial3D.new()
var reverse := StandardMaterial3D.new()

func setup(m: Node3D, n: Node3D) -> void:
	main = m
	night = n
	for c in main.get_children():
		if c is WorldEnvironment:
			env = c.environment
	night_sky = env.sky.sky_material
	for c in main.car.get_children():
		if c is SpotLight3D:
			head = c
	var id: int = main.car.choice
	var spec: Array = main.car.Cars.LIST[id]
	var z: float = -LENGTH[id] / 2.0 - 0.01
	for mat in [tail, reverse]:  # own materials, nothing shared with other cars
		mat.emission_enabled = true
	tail.albedo_color = Color(0.3, 0.0, 0.0)
	tail.emission = Color(1.0, 0.02, 0.0)
	reverse.albedo_color = Color(0.4, 0.4, 0.4)
	reverse.emission = Color.WHITE
	for side in [-1.0, 1.0]:
		for part in [[0.66, tail, 0.3], [0.38, reverse, 0.14]]:
			var mi := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(part[2], 0.07, 0.03)
			box.material = part[1]
			mi.mesh = box
			mi.position = Vector3(side * part[0], -0.1 - spec[2] + spec[6] * 0.52, z)
			main.car.add_child(mi)
	apply()

func apply() -> void:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = [Color(0.22, 0.42, 0.75), Color(0.16, 0.18, 0.4), Color.BLACK][time]
	sky.sky_horizon_color = [Color(0.72, 0.78, 0.85), Color(1.0, 0.5, 0.25), Color.BLACK][time]
	sky.ground_horizon_color = sky.sky_horizon_color
	env.sky.sky_material = night_sky if time == 2 else sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = [Color(0.6, 0.65, 0.72), Color(0.6, 0.45, 0.42), Color(0.36, 0.4, 0.58)][time]
	env.ambient_light_energy = 1.0
	env.fog_light_color = [Color(0.72, 0.78, 0.85), Color(0.7, 0.4, 0.3), Color(0.08, 0.08, 0.16)][time]
	env.fog_density = [0.003, 0.004, 0.005][time]
	main.sun.light_energy = [1.1, 0.7, 0.3][time]
	main.sun.light_color = [Color(1.0, 0.95, 0.86), Color(1.0, 0.55, 0.3), Color(0.55, 0.65, 1.0)][time]
	main.sun.rotation_degrees.x = [-45.0, -12.0, -40.0][time]
	night.is_night = time == 2
	for c in night.get_children():
		if not (c is SpotLight3D):
			c.visible = time == 2

func _process(_d: float) -> void:
	var mode := lights if lights > 0 else (3 if time == 0 else 1)
	if head:
		head.visible = mode != 3
		head.spot_range = 60.0 if mode == 2 else 30.0
		head.light_energy = 6.0 if mode == 2 else 3.0
		head.rotation_degrees.x = -3.0 if mode == 2 else -8.0
	var car: VehicleBody3D = main.car
	var braking: bool = car.brake > 5.0 or car.handbraking
	tail.emission_energy_multiplier = 4.0 if braking else (1.0 if mode != 3 else 0.0)
	reverse.emission_energy_multiplier = 2.5 if car.linear_velocity.dot(car.global_basis.z) < -0.3 else 0.0
