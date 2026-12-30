# vehicle_dashboard.gd
# نظام لوحة عدادات رقمية ديناميكية حسب اسم/معرّف السيارة
# ضعه على CanvasLayer أو Control رئيسي للـ HUD
extends CanvasLayer

## مسار السيارة الحالية (اتركه فارغاً ليبحث تلقائياً عن أول VehicleBody3D / RigidBody3D)
@export var current_car_path: NodePath

## معرّف السيارة الافتراضي إذا لم يُعثر على اسم مطابق
@export var default_vehicle_id: String = "default"

## قاموس ربط اسم السيارة بتصميم العدادات
## المفتاح = اسم السيارة أو vehicle_id
## القيمة = مسار مشهد العدادات (PackedScene) أو اسم مجموعة Control
@export var dashboard_map: Dictionary = {
	"default": "res://ui/dashboards/default_dashboard.tscn",
	# أضف هنا سياراتك:
	# "SportsCar": "res://ui/dashboards/sports_dashboard.tscn",
	# "Truck": "res://ui/dashboards/truck_dashboard.tscn",
}

## سرعة التحديث (مرات في الثانية)
@export var update_rate: float = 20.0

var current_car: Node3D = null
var current_dashboard: Control = null
var update_timer: float = 0.0

# مراجع عناصر العدادات داخل الشاشة الحالية
var speed_label: Label = null
var rpm_label: Label = null
var gear_label: Label = null
var unit_label: Label = null


func _ready() -> void:
	_find_current_car()
	_load_dashboard_for_car()


func _process(delta: float) -> void:
	update_timer += delta
	if update_timer < (1.0 / update_rate):
		return
	update_timer = 0.0

	if current_car == null or not is_instance_valid(current_car):
		_find_current_car()
		if current_car:
			_load_dashboard_for_car()
		return

	_update_dashboard_values()


func _find_current_car() -> void:
	if current_car_path:
		current_car = get_node_or_null(current_car_path) as Node3D
		if current_car:
			return

	# بحث تلقائي
	current_car = _find_first_vehicle(get_tree().root)


func _find_first_vehicle(node: Node) -> Node3D:
	if node is VehicleBody3D or (node is RigidBody3D and node.name.to_lower().contains("car")):
		return node as Node3D
	for child in node.get_children():
		var found = _find_first_vehicle(child)
		if found:
			return found
	return null


func _load_dashboard_for_car() -> void:
	if current_car == null:
		return

	# تحديد معرّف السيارة
	var vehicle_id: String = default_vehicle_id
	if current_car.has_method("get") and current_car.get("vehicle_id") != null:
		vehicle_id = str(current_car.get("vehicle_id"))
	elif current_car.name != "":
		vehicle_id = current_car.name

	# البحث في القاموس
	var dashboard_path: String = dashboard_map.get(vehicle_id, dashboard_map.get(default_vehicle_id, ""))

	# حذف الشاشة القديمة
	if current_dashboard:
		current_dashboard.queue_free()
		current_dashboard = null

	if dashboard_path == "" or not ResourceLoader.exists(dashboard_path):
		# إنشاء شاشة افتراضية بسيطة برمجياً
		_create_fallback_dashboard()
		print("تم تحميل شاشة عدادات افتراضية للسيارة: ", vehicle_id)
		return

	var packed = load(dashboard_path) as PackedScene
	if packed:
		current_dashboard = packed.instantiate() as Control
		add_child(current_dashboard)
		_cache_dashboard_labels()
		print("تم تحميل شاشة عدادات خاصة بالسيارة: ", vehicle_id)
	else:
		_create_fallback_dashboard()


func _create_fallback_dashboard() -> void:
	var panel = PanelContainer.new()
	panel.name = "FallbackDashboard"
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size = Vector2(280, 140)

	var vbox = VBoxContainer.new()
	panel.add_child(vbox)

	speed_label = Label.new()
	speed_label.text = "0 km/h"
	speed_label.add_theme_font_size_override("font_size", 32)
	vbox.add_child(speed_label)

	rpm_label = Label.new()
	rpm_label.text = "RPM: 0"
	rpm_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(rpm_label)

	gear_label = Label.new()
	gear_label.text = "Gear: N"
	gear_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(gear_label)

	unit_label = Label.new()
	unit_label.text = ""
	vbox.add_child(unit_label)

	add_child(panel)
	current_dashboard = panel


func _cache_dashboard_labels() -> void:
	if current_dashboard == null:
		return
	# محاولة العثور على عناصر بأسماء شائعة
	speed_label = current_dashboard.find_child("SpeedLabel", true, false) as Label
	rpm_label = current_dashboard.find_child("RPMLabel", true, false) as Label
	gear_label = current_dashboard.find_child("GearLabel", true, false) as Label
	unit_label = current_dashboard.find_child("UnitLabel", true, false) as Label


func _update_dashboard_values() -> void:
	if current_car == null:
		return

	var speed_kmh: float = 0.0
	var rpm: float = 0.0
	var gear: String = "N"

	# قراءة السرعة من RigidBody3D / VehicleBody3D
	if current_car is RigidBody3D:
		var rb = current_car as RigidBody3D
		speed_kmh = rb.linear_velocity.length() * 3.6  # m/s → km/h
	elif current_car is VehicleBody3D:
		var vb = current_car as VehicleBody3D
		speed_kmh = vb.linear_velocity.length() * 3.6

	# محاولة قراءة RPM و Gear إن وُجدت متغيرات مخصصة
	if current_car.get("engine_rpm") != null:
		rpm = float(current_car.get("engine_rpm"))
	if current_car.get("current_gear") != null:
		gear = str(current_car.get("current_gear"))

	# تحديث الواجهة
	if speed_label:
		speed_label.text = "%d km/h" % int(speed_kmh)
	if rpm_label:
		rpm_label.text = "RPM: %d" % int(rpm)
	if gear_label:
		gear_label.text = "Gear: %s" % gear


## استدعِ هذه الدالة عند تبديل السيارة
func switch_to_car(car: Node3D) -> void:
	current_car = car
	_load_dashboard_for_car()
