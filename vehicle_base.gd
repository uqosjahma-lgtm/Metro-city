# vehicle_base.gd
# سكربت أساسي اختياري للسيارات
# أضفه على VehicleBody3D أو RigidBody3D لتسهيل عمل العدادات والمقود
extends VehicleBody3D  # غيّره إلى RigidBody3D إذا لزم

## معرّف السيارة (يُستخدم في نظام العدادات)
@export var vehicle_id: String = "default"

## RPM المحرك (حدّثه من سكربت المحرك الخاص بك)
@export var engine_rpm: float = 0.0

## الغيار الحالي (N, 1, 2, 3, R ...)
@export var current_gear: String = "N"

## أقصى RPM
@export var max_rpm: float = 7000.0

func _ready() -> void:
	# يمكن إضافة منطق إضافي هنا
	pass


## دالة مساعدة لتحديث RPM بناءً على السرعة (تقدير بسيط)
func update_rpm_from_speed() -> void:
	var speed = linear_velocity.length() * 3.6  # km/h
	# تقدير بسيط - استبدله بمنطق محرك حقيقي
	engine_rpm = clampf(speed * 40.0, 800.0, max_rpm)
