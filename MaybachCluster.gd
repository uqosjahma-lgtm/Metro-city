# res://scripts/MaybachCluster.gd
extends Node3D

@export var vehicle: Node3D

@export_group("Maybach scene paths")
@export var speed_needle_path: NodePath = ^"Dashboard/Speedometer/Needle"
@export var rpm_needle_path: NodePath = ^"Dashboard/RPM/Needle"
@export var display_path: NodePath = ^"Dashboard/DigitalDisplay"
@export var steering_wheel_path: NodePath = ^"Interior/SteeringWheel"

@export_group("Gauge tuning")
@export var max_speed_kmh := 260.0
@export var max_rpm := 8000.0
@export var needle_min_degrees := 0.0
@export var needle_max_degrees := 240.0
@export var smoothing := 9.0
@export var max_steering_degrees := 450.0
@export var display_emission_energy := 1.0

var _speed_needle: Node3D
var _rpm_needle: Node3D
var _display: Node
var _steering_wheel: Node3D
var _speed_ratio := 0.0
var _rpm_ratio := 0.0
var _steering_value := 0.0


func _ready() -> void:
	if not is_instance_valid(vehicle):
		vehicle = get_parent() as Node3D

	_speed_needle = get_node_or_null(speed_needle_path) as Node3D
	_rpm_needle = get_node_or_null(rpm_needle_path) as Node3D
	_display = get_node_or_null(display_path)
	_steering_wheel = get_node_or_null(steering_wheel_path) as Node3D
	_isolate_display_material()


func _process(delta: float) -> void:
	if not is_instance_valid(vehicle):
		return

	var speed_kmh := _speed_kmh()
	var rpm := _engine_rpm(speed_kmh)
	var gear := _gear()
	var blend := 1.0 - exp(-smoothing * delta)

	_speed_ratio = lerpf(
		_speed_ratio,
		clampf(speed_kmh / maxf(max_speed_kmh, 1.0), 0.0, 1.0),
		blend
	)
	_rpm_ratio = lerpf(
		_rpm_ratio,
		clampf(rpm / maxf(max_rpm, 1.0), 0.0, 1.0),
		blend
	)

	_set_needle(_speed_needle, _speed_ratio)
	_set_needle(_rpm_needle, _rpm_ratio)
	_set_steering(delta)
	_set_display(speed_kmh, gear, rpm)


func _speed_kmh() -> float:
	var velocity := _read_vector3(vehicle, "linear_velocity")
	if velocity == Vector3.ZERO:
		velocity = _read_vector3(vehicle, "velocity")
	return velocity.length() * 3.6


func _engine_rpm(speed_kmh: float) -> float:
	var actual := _read_number(vehicle, ["engine_rpm", "rpm", "current_rpm"], -1.0)
	if actual >= 0.0:
		return clampf(actual, 0.0, max_rpm)

	# Fallback for vehicles without exposed engine telemetry.
	var throttle := _read_number(vehicle, ["throttle", "throttle_input", "accelerator"], 0.0)
	var ratio := clampf(speed_kmh / maxf(max_speed_kmh, 1.0), 0.0, 1.0)
	return clampf(850.0 + ratio * 5600.0 + throttle * 1200.0, 0.0, max_rpm)


func _gear() -> String:
	var value := _read_value(vehicle, ["current_gear", "gear", "gear_name"])
	if value == null:
		return "D1"

	var text := str(value).to_upper()
	if text in ["P", "R", "N"]:
		return text
	if text.is_valid_int():
		var number := int(text)
		if number < 0:
			return "R"
		if number == 0:
			return "N"
		return "D%d" % clampi(number, 1, 9)
	return text


func _set_needle(needle: Node3D, ratio: float) -> void:
	if not is_instance_valid(needle):
		return
	var degrees := lerpf(needle_min_degrees, needle_max_degrees, ratio)
	needle.rotation.z = deg_to_rad(-degrees)


func _set_steering(delta: float) -> void:
	if not is_instance_valid(_steering_wheel):
		return

Keep the shared `CarCluster.gd` unchanged. Add `res://scripts/MaybachCluster.gd` and attach it **only** to a node in `maybach.tscn`. Set the exported paths in the Inspector if the GLB hierarchy differs. Missing gauge nodes are safely skipped.

```gdscript
# res://scripts/MaybachCluster.gd
extends Node3D

@export var vehicle: Node3D

@export\_group("Maybach scene paths")
@export var speed\_needle\_path: NodePath = ^"Dashboard/Speedometer/Needle"
@export var rpm\_needle\_path: NodePath = ^"Dashboard/RPM/Needle"
@export var display\_path: NodePath = ^"Dashboard/DigitalDisplay"
@export var steering\_wheel\_path: NodePath = ^"Interior/SteeringWheel"

@export\_group("Gauge tuning")
@export var max\_speed\_kmh := 260.0
@export var max\_rpm := 8000.0
@export var needle\_min\_degrees := 0.0
@export var needle\_max\_degrees := 240.0
@export var smoothing := 9.0
@export var max\_steering\_degrees := 450.0
@export var display\_emission\_energy := 1.0

var _speed\_needle: Node3D
var _rpm\_needle: Node3D
var _display: Node
var _steering\_wheel: Node3D
var _speed\_ratio := 0.0
var _rpm\_ratio := 0.0
var _steering\_value := 0.0


func _ready() -> void:
	if not is\_instance\_valid(vehicle):
		vehicle = get\_parent() as Node3D

	_speed\_needle = get\_node\_or\_null(speed\_needle\_path) as Node3D
	_rpm\_needle = get\_node\_or\_null(rpm\_needle\_path) as Node3D
	_display = get\_node\_or\_null(display\_path)
	_steering\_wheel = get\_node\_or\_null(steering\_wheel\_path) as Node3D
	_isolate\_display\_material()


func _process(delta: float) -> void:
	if not is\_instance\_valid(vehicle):
		return

	var speed\_kmh := _speed\_kmh()
	var rpm := _engine\_rpm(speed\_kmh)
	var gear := _gear()
	var blend := 1.0 - exp(-smoothing * delta)

	_speed\_ratio = lerpf(
		_speed\_ratio,
		clampf(speed\_kmh / maxf(max\_speed\_kmh, 1.0), 0.0, 1.0),
		blend
	)
	_rpm\_ratio = lerpf(
		_rpm\_ratio,
		clampf(rpm / maxf(max\_rpm, 1.0), 0.0, 1.0),
		blend
	)

	_set\_needle(_speed\_needle, _speed\_ratio)
	_set\_needle(_rpm\_needle, _rpm\_ratio)
	_set\_steering(delta)
	_set\_display(speed\_kmh, gear, rpm)


func _speed\_kmh() -> float:
	var velocity := _read\_vector3(vehicle, "linear\_velocity")
	if velocity == Vector3.ZERO:
		velocity = _read\_vector3(vehicle, "velocity")
	return velocity.length() * 3.6


func _engine\_rpm(speed\_kmh: float) -> float:
	var actual := _read\_number(vehicle, ["engine\_rpm", "rpm", "current\_rpm"], -1.0)
	if actual >= 0.0:
		return clampf(actual, 0.0, max\_rpm)

	# Fallback estimate if the vehicle script exposes no engine RPM property.
	var throttle := _read\_number(vehicle, ["throttle", "throttle\_input", "accelerator"], 0.0)
	var ratio := clampf(speed\_kmh / maxf(max\_speed\_kmh, 1.0), 0.0, 1.0)
	return clampf(850.0 + ratio * 5600.0 + throttle * 1200.0, 0.0, max\_rpm)


func _gear() -> String:
	var value: Variant = _read\_value(vehicle, ["current\_gear", "gear", "gear\_name"])
	if value == null:
		return "D1"

	var text := str(value).to\_upper()
	if text in ["P", "R", "N"]:
		return text
	if text.is\_valid\_int():
		var number := int(text)
		if number < 0:
			return "R"
		if number == 0:
			return "N"
		return "D%d" % clampi(number, 1, 9)
	return text


func _set\_needle(needle: Node3D, ratio: float) -> void:
	if not is\_instance\_valid(needle):
		return
	var degrees := lerpf(needle\_min\_degrees, needle\_max\_degrees, ratio)
	needle.rotation.z = deg\_to\_rad(-degrees)


func _set\_steering(delta: float) -> void:
	if not is\_instance\_valid(_steering\_wheel):
		return

	var steering := _read\_number(vehicle, ["steering", "steering\_input", "steer"], 0.0)
	var target := clampf(steering, -1.0, 1.0) * max\_steering\_degrees
	var blend := 1.0 - exp(-smoothing * delta)
	_steering\_value = lerpf(_steering\_value, target, blend)
	_steering\_wheel.rotation.z = deg\_to\_rad(_steering\_value)


func _set\_display(speed\_kmh: float, gear: String, rpm: float) -> void:
	if not is\_instance\_valid(_display):
		return

	var text := "SPEED %03d km/h\nGEAR %s\nRPM %04d" % [
		int(round(speed\_kmh)),
		gear,
		int(round(rpm))
	]

	if _display is Label3D:
		(_display as Label3D).text = text
	elif _display is Label:
		(_display as Label).text = text
	elif _display is MeshInstance3D:
		var label := _display.get\_node\_or\_null(^"Label3D") as Label3D
		if is\_instance\_valid(label):
			label.text = text


func _isolate\_display\_material() -> void:
	if not is\_instance\_valid(_display) or not (_display is MeshInstance3D):
		return

	var mesh := _display as MeshInstance3D
	var material := mesh.get\_active\_material(0)
	if material is StandardMaterial3D:
		var isolated := (material as StandardMaterial3D).duplicate() as StandardMaterial3D
		isolated.emission\_enabled = true
		isolated.emission\_energy\_multiplier = display\_emission\_energy
		mesh.set\_surface\_override\_material(0, isolated)


func _read\_vector3(source: Object, property\_name: String) -> Vector3:
	var value: Variant = _read\_value(source, [property\_name])
	return value if value is Vector3 else Vector3.ZERO


func _read\_number(source: Object, property\_names: Array, fallback: float) -> float:
	var value: Variant = _read\_value(source, property\_names)
	if value is int or value is float:
		return float(value)
	return fallback


func _read\_value(source: Object, property\_names: Array) -> Variant:
	if not is\_instance\_valid(source):
		return null

	var property\_list := source.get\_property\_list()
	for property\_name in property\_names:
		for property\_info in property\_list:
			if str(property\_info.get("name", "")) == str(property\_name):
				return source.get(property\_name)
	return null
