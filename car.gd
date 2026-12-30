extends VehicleBody3D

const MODEL := "res://jaecoo_j8.glb"
const SCALE := 0.87  # makes the car 4.82 m long
const RADIUS := 0.378
const WHEELS := {  # wheel meshes inside the GLB
	"fl": ["Object_2", "Object_3", "Object_18"], "fr": ["Object_28", "Object_32", "Object_21"],
	"rl": ["Object_4", "Object_5", "Object_19"], "rr": ["Object_6", "Object_7", "Object_20"]}
const POWER := 3800.0
var throttle := 0.0
static var choice := 0
const Cars := preload("res://cars.gd")
var handbraking := false
var cockpit

func _ready() -> void:
	mass = 1300.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.3, 0)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 0.9, 4.7)
	cs.shape = shape
	cs.position.y = 0.4
	add_child(cs)
	var spec: Array = Cars.LIST[choice]
	if not ResourceLoader.exists("res://%s.glb" % spec[0]):
		choice = 0
		spec = Cars.LIST[0]
	var model: Node3D = load("res://%s.glb" % spec[0]).instantiate()
	if choice == 0:
		model.scale = Vector3.ONE * SCALE
		model.rotation.y = PI  # this model faces -Z
		model.position = Vector3(0, 0.457, -0.026)
	else:  # prepared files: real size, facing +Z, standing on y = 0
		model.position.y = -0.1 - spec[2]
	add_child(model)
	for id in WHEELS:
		_add_wheel(id, model)
	cockpit = preload("res://cockpit.gd").new()
	add_child(cockpit)
	cockpit.setup(self, model)

func _add_wheel(id: String, model: Node3D) -> void:
	var front: bool = id[0] == "f"
	var w := VehicleWheel3D.new()
	var spec: Array = Cars.LIST[choice]
	w.wheel_radius = spec[2]
	w.wheel_rest_length = 0.15
	w.suspension_travel = 0.2
	w.suspension_stiffness = 40.0
	w.suspension_max_force = 12000.0
	w.damping_compression = 2.3
	w.damping_relaxation = 3.5
	w.wheel_friction_slip = 3.0
	w.wheel_roll_influence = 0.2
	w.use_as_steering = front
	w.use_as_traction = not front
	var center := Vector3(spec[3] if id[1] == "l" else -spec[3], -0.1, spec[4] if front else spec[5])
	w.position = center + Vector3.UP * w.wheel_rest_length
	add_child(w)
	var pivot := Node3D.new()
	pivot.position.y = -w.wheel_rest_length  # exact wheel center
	w.add_child(pivot)
	for part_name in (WHEELS[id] if choice == 0 else ["wheel_" + id]):
		var part := model.find_child(part_name, true, false) as Node3D
		if part:
			part.reparent(pivot)
		else:
			push_error("Missing wheel mesh: " + part_name)
	pivot.position = Vector3.ZERO

func drive(turn: float, gas: bool, brk: bool, hand: bool, delta: float) -> void:
	handbraking = hand
	var v := linear_velocity.dot(global_basis.z)
	var limit := lerpf(0.55, 0.12, clampf(absf(v) / 35.0, 0.0, 1.0))
	var rate := 2.6 if turn == 0.0 or turn * steering < 0.0 else 1.2  # quick return and reversal
	steering = move_toward(steering, turn * limit, rate * delta)
	throttle = move_toward(throttle, 1.0 if gas else 0.0, (2.0 if gas else 6.0) * delta)
	var force := POWER * throttle * clampf(1.0 - v / 55.0, 0.0, 1.0)
	var braking := 0.0 if gas or brk else 3.0  # engine braking
	if brk:
		if v > 1.0:
			braking = move_toward(brake, 28.0, 90.0 * delta)
			force = 0.0
			throttle = 0.0
		else:
			force = -POWER * 0.4 if v > -8.0 else 0.0
	apply_central_force(Vector3.DOWN * v * v * 1.5)  # downforce
	engine_force = force
	brake = braking
	for w in get_children():
		if w is VehicleWheel3D and w.use_as_traction:
			w.wheel_friction_slip = 1.2 if hand else 3.0
			if hand:
				w.brake = 15.0
				w.engine_force = 0.0
	if global_position.y < -5 or (global_basis.y.y < 0.2 and linear_velocity.length() < 1.0):
		global_transform = Transform3D(Basis(), Vector3(-33.5, 1.0, 0))
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		reset_physics_interpolation()
