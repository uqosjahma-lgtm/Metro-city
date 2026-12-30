# car_spawner.gd
# سكربت مرافقاً لـ map_loader.gd
# ضعه على عقدة السيارة (VehicleBody3D / RigidBody3D / Node3D)
# يقوم بوضع السيارة تلقائياً فوق أقرب سطح طريق بعد تحميل الخريطة
extends Node3D

## مسار عقدة MapLoader (اتركه فارغاً ليبحث تلقائياً عن أقرب MapLoader)
@export var map_loader_path: NodePath

## موضع الـ Spawn المفضل (اتركه صفر ليستخدم موضع السيارة الحالي)
@export var preferred_spawn_position: Vector3 = Vector3.ZERO

## هل نستخدم موضع السيارة الحالي كأساس للبحث؟
@export var use_current_position_as_base: bool = true

## تأخير بسيط (بالثواني) قبل وضع السيارة (للتأكد من اكتمال توليد التصادمات)
@export var spawn_delay: float = 0.1

var map_loader: Node = null


func _ready() -> void:
	# ننتظر قليلاً حتى يكتمل تحميل الخريطة وتوليد التصادمات
	await get_tree().create_timer(spawn_delay).timeout
	_find_and_place()


func _find_and_place() -> void:
	# البحث عن MapLoader
	if map_loader_path:
		map_loader = get_node_or_null(map_loader_path)
	
	if map_loader == null:
		# بحث تلقائي في المشهد
		map_loader = _find_map_loader(get_tree().root)
	
	if map_loader == null:
		push_error("car_spawner: لم يتم العثور على MapLoader! تأكد من وجود العقدة في المشهد.")
		return

	if not map_loader.has_method("place_car_on_road"):
		push_error("car_spawner: العقدة المحددة ليست MapLoader صالحاً (لا تحتوي على place_car_on_road).")
		return

	# تحديد الموضع الأساسي للبحث
	var base_pos: Vector3
	if use_current_position_as_base:
		base_pos = global_position
	else:
		base_pos = preferred_spawn_position

	# وضع السيارة فوق الطريق
	# نمرر السيارة نفسها (هذا السكربت موجود عليها)
	map_loader.place_car_on_road(self, base_pos)


## بحث تكراري عن أول عقدة تحتوي على سكربت map_loader
func _find_map_loader(node: Node) -> Node:
	if node.has_method("place_car_on_road") and node.has_method("get_recommended_spawn_position"):
		return node
	for child in node.get_children():
		var found = _find_map_loader(child)
		if found:
			return found
	return null
