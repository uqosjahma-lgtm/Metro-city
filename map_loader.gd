# map_loader.gd
# سكربت تحميل خريطة مدينة من ملف GLB مع ضبط المقياس وتوليد التصادمات تلقائياً
# Godot 4 - GDScript
extends Node3D

## مقياس الخريطة (يمكن تعديله من الـ Inspector)
@export var map_scale: float = 0.01

## مسار ملف الخريطة
@export var map_path: String = "res://maps/map.glb"

## طبقات التصادم (عدّلها حسب إعدادات سيارتك)
@export var collision_layer: int = 1
@export var collision_mask: int = 1

## ارتفاع إضافي لنقطة انطلاق السيارة فوق سطح الطريق
@export var spawn_height_offset: float = 1.0

## ارتفاع بداية الشعاع للبحث عن الأرض
@export var ray_start_height: float = 200.0

var map_instance: Node3D = null
var is_map_loaded: bool = false


func _ready() -> void:
	load_and_setup_map()


func load_and_setup_map() -> void:
	# تجنب تكرار تحميل الخريطة إذا كانت موجودة مسبقاً
	if is_map_loaded and map_instance != null and is_instance_valid(map_instance):
		print("الخريطة محمّلة مسبقاً، تم تخطي إعادة التحميل.")
		return

	# حذف أي نسخة قديمة إن وُجدت
	var existing = get_node_or_null("CityMap")
	if existing:
		existing.queue_free()
		await get_tree().process_frame  # انتظار إطار واحد لضمان الحذف

	# تحميل المشهد من ملف GLB
	var packed_scene = load(map_path) as PackedScene
	if packed_scene == null:
		push_error("فشل تحميل ملف الخريطة: " + map_path)
		return

	map_instance = packed_scene.instantiate()
	map_instance.name = "CityMap"
	add_child(map_instance)

	# تطبيق المقياس الموحد
	map_instance.scale = Vector3.ONE * map_scale

	# حذف أي كاميرا مستوردة من SketchUp/Sketchfab
	_remove_imported_cameras(map_instance)

	# توليد التصادمات لكل MeshInstance3D صالح
	_generate_collisions_recursive(map_instance)

	is_map_loaded = true
	print("تم تحميل الخريطة بنجاح مع المقياس: ", map_scale)


## يحذف أي Camera3D مستوردة (مثل skp_camera_Last_Saved_SketchUp_View)
func _remove_imported_cameras(node: Node) -> void:
	var cameras_to_remove: Array[Node] = []
	_collect_cameras(node, cameras_to_remove)

	for cam in cameras_to_remove:
		print("حذف كاميرا مستوردة: ", cam.name)
		cam.queue_free()


func _collect_cameras(node: Node, result: Array[Node]) -> void:
	if node is Camera3D:
		result.append(node)
	for child in node.get_children():
		_collect_cameras(child, result)


## يمر بشكل تكراري ويولّد StaticBody3D + CollisionShape3D من نوع Trimesh
func _generate_collisions_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		_try_create_trimesh_collision(node as MeshInstance3D)

	for child in node.get_children():
		_generate_collisions_recursive(child)


## يتحقق من صلاحية الميش ثم يولّد تصادم Trimesh
func _try_create_trimesh_collision(mesh_instance: MeshInstance3D) -> void:
	var mesh: Mesh = mesh_instance.mesh
	if mesh == null:
		return

	# تجنب الميشات غير المثلثية (Lines / Points) بأمان
	if not _is_valid_triangle_mesh(mesh):
		# يمكن تفعيل هذا السطر للتشخيص
		# print("تم تجاهل ميش غير مثلثي: ", mesh_instance.name)
		return

	# تجنب تكرار التصادم إذا كان موجوداً مسبقاً
	for child in mesh_instance.get_children():
		if child is StaticBody3D:
			return

	# إنشاء StaticBody3D + CollisionShape3D
	var static_body := StaticBody3D.new()
	static_body.name = "CollisionBody"
	static_body.collision_layer = collision_layer
	static_body.collision_mask = collision_mask

	var collision_shape := CollisionShape3D.new()
	collision_shape.name = "CollisionShape"

	# إنشاء شكل التصادم من الميش (Trimesh)
	var shape := mesh.create_trimesh_shape()
	if shape == null:
		# بعض الميشات تفشل في إنشاء الشكل
		static_body.queue_free()
		return

	collision_shape.shape = shape
	static_body.add_child(collision_shape)
	mesh_instance.add_child(static_body)


## يتحقق أن الميش يحتوي على أسطح مثلثية صالحة
func _is_valid_triangle_mesh(mesh: Mesh) -> bool:
	for i in range(mesh.get_surface_count()):
		var arrays = mesh.surface_get_arrays(i)
		if arrays.is_empty():
			continue

		var vertices = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]

		if vertices == null or vertices.size() < 3:
			continue

		# إذا كان هناك indices فيجب أن تكون مضاعفات 3 (مثلثات)
		if indices != null and indices.size() > 0:
			if indices.size() % 3 != 0:
				return false
		else:
			# بدون indices: عدد الرؤوس يجب أن يكون مضاعف 3
			if vertices.size() % 3 != 0:
				return false

	return true


## دالة مساعدة لوضع السيارة فوق سطح الطريق باستخدام Raycast
## تُرجع الموضع النهائي الآمن
func get_recommended_spawn_position(base_position: Vector3 = Vector3.ZERO) -> Vector3:
	if not is_map_loaded:
		push_warning("الخريطة لم تُحمّل بعد، سيتم استخدام الموضع الاحتياطي.")
		return base_position + Vector3(0, spawn_height_offset, 0)

	var space_state = get_world_3d().direct_space_state
	var from = base_position + Vector3(0, ray_start_height, 0)
	var to = base_position + Vector3(0, -ray_start_height * 2.0, 0)

	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = collision_layer
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result = space_state.intersect_ray(query)

	if result:
		var hit_pos: Vector3 = result.position
		var final_pos = hit_pos + Vector3(0, spawn_height_offset, 0)
		print("تم العثور على سطح الطريق عند: ", hit_pos, " → وضع السيارة عند: ", final_pos)
		return final_pos
	else:
		push_warning("لم يتم العثور على سطح طريق تحت الموضع المطلوب! سيتم استخدام موضع احتياطي آمن.")
		return base_position + Vector3(0, spawn_height_offset + 5.0, 0)  # ارتفاع أعلى قليلاً كاحتياط


## دالة جاهزة لوضع أي سيارة (VehicleBody3D / RigidBody3D / Node3D) فوق الطريق
func place_car_on_road(car: Node3D, preferred_position: Vector3 = Vector3.ZERO) -> void:
	if car == null or not is_instance_valid(car):
		push_error("place_car_on_road: السيارة غير صالحة")
		return

	var spawn_pos = get_recommended_spawn_position(preferred_position)
	car.global_position = spawn_pos

	# تصفير السرعات إذا كانت RigidBody3D أو VehicleBody3D
	if car is RigidBody3D:
		var rb = car as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.sleeping = false
	elif car is VehicleBody3D:
		var vb = car as VehicleBody3D
		vb.linear_velocity = Vector3.ZERO
		vb.angular_velocity = Vector3.ZERO
		vb.sleeping = false

	print("تم وضع السيارة بنجاح عند: ", spawn_pos)
