# steering_wheel.gd
# مكون مشترك لحركة عجلة القيادة (Steering Wheel) لأي سيارة
# ضعه على عقدة السيارة أو على عقدة المقود نفسها
extends Node3D

## مسار عقدة المقود داخل السيارة (اتركه فارغاً ليبحث تلقائياً)
@export var steering_wheel_path: NodePath

## أقصى زاوية دوران للمقود بالدرجات (واقعية ≈ 90-180)
@export var max_steer_angle: float = 120.0

## سرعة الـ lerp (أعلى = أسرع استجابة)
@export var steer_smoothness: float = 8.0

## عكس اتجاه الدوران إذا كان محور النموذج معكوساً
@export var invert_steering: bool = false

## محور الدوران (X أو Y أو Z)
@export_enum("X", "Y", "Z") var rotation_axis: String = "Z"

## اسم إجراء الإدخال للتوجيه (Input Map)
@export var steer_action_left: String = "steer_left"
@export var steer_action_right: String = "steer_right"

## هل نقرأ التوجيه من VehicleBody3D مباشرة؟
@export var use_vehicle_steering: bool = true

var steering_wheel: Node3D = null
var current_steer: float = 0.0
var target_steer: float = 0.0
var parent_vehicle: Node3D = null


func _ready() -> void:
	_find_steering_wheel()
	parent_vehicle = _find_parent_vehicle()


func _process(delta: float) -> void:
	if steering_wheel == null or not is_instance_valid(steering_wheel):
		_find_steering_wheel()
		if steering_wheel == null:
			return

	_update_target_steer()
	_apply_steering(delta)


func _find_steering_wheel() -> void:
	if steering_wheel_path:
		steering_wheel = get_node_or_null(steering_wheel_path) as Node3D
		if steering_wheel:
			return

	# بحث تلقائي بأسماء شائعة
	var possible_names = ["SteeringWheel", "steering_wheel", "SteerWheel", "Wheel", "steering"]
	for n in possible_names:
		steering_wheel = find_child(n, true, false) as Node3D
		if steering_wheel:
			print("تم العثور على المقود تلقائياً: ", steering_wheel.name)
			return

	# بحث أعمق من الأب
	if get_parent():
		for n in possible_names:
			steering_wheel = get_parent().find_child(n, true, false) as Node3D
			if steering_wheel:
				print("تم العثور على المقود من الأب: ", steering_wheel.name)
				return


func _find_parent_vehicle() -> Node3D:
	var node = get_parent()
	while node:
		if node is VehicleBody3D or node is RigidBody3D:
			return node as Node3D
		node = node.get_parent()
	return null


func _update_target_steer() -> void:
	var input_steer: float = 0.0

	# قراءة من VehicleBody3D إن وُجد
	if use_vehicle_steering and parent_vehicle is VehicleBody3D:
		var vb = parent_vehicle as VehicleBody3D
		# steering في VehicleBody3D يكون بين -1 و 1 تقريباً
		input_steer = vb.steering
	else:
		# قراءة من Input Map
		if Input.is_action_pressed(steer_action_left):
			input_steer -= 1.0
		if Input.is_action_pressed(steer_action_right):
			input_steer += 1.0

		# دعم أذرع التحكم
		input_steer += Input.get_axis(steer_action_left, steer_action_right)

	input_steer = clampf(input_steer, -1.0, 1.0)

	if invert_steering:
		input_steer = -input_steer

	target_steer = input_steer * deg_to_rad(max_steer_angle)


func _apply_steering(delta: float) -> void:
	current_steer = lerpf(current_steer, target_steer, steer_smoothness * delta)

	match rotation_axis:
		"X":
			steering_wheel.rotation.x = current_steer
		"Y":
			steering_wheel.rotation.y = current_steer
		"Z":
			steering_wheel.rotation.z = current_steer
		_:
			steering_wheel.rotation.z = current_steer
