extends Node3D
# steering wheel (split from the GLB at runtime), digital cluster, skid marks

const C := Vector3(-0.435, 0.22, -0.555)  # wheel center, model space
var axis := Vector3(0, 0.437, 0.9).normalized()  # points at the driver
var car: VehicleBody3D
var pivot := Node3D.new()
var screen := Node3D.new()
var big: Label3D
var info: Label3D
var skids := MultiMesh.new()
var next := 0

func setup(c: VehicleBody3D, model: Node3D) -> void:
	car = c
	pivot.position = C
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.add_child(pivot)
	for n in ["Object_14", "Object_26", "Object_31"]:
		_split(model, model.find_child(n, true, false) as MeshInstance3D)
	_build_screen()
	_build_skids()

func _split(model: Node3D, mi: MeshInstance3D) -> void:
	if mi == null:
		return
	var to_model := model.global_transform.affine_inverse() * mi.global_transform
	var rest := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		if a.is_empty() or a[Mesh.ARRAY_INDEX] == null:
			return
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var inside := PackedByteArray()
		for v in verts:
			var d: Vector3 = to_model * v - C
			var h := d.dot(axis)
			inside.append(1 if h > -0.06 and h < 0.07 and (d - axis * h).length() < 0.215 else 0)
		var keep := PackedInt32Array()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var moved := 0
		for i in range(0, idx.size(), 3):
			if inside[idx[i]] and inside[idx[i + 1]] and inside[idx[i + 2]]:
				for k in 3:
					st.set_normal((to_model.basis * normals[idx[i + k]]).normalized())
					st.add_vertex(to_model * verts[idx[i + k]] - C)
				moved += 1
			else:
				keep.append_array(idx.slice(i, i + 3))
		var mat := mi.get_active_material(s)
		if moved > 0:
			var part := MeshInstance3D.new()
			part.mesh = st.commit()
			part.material_override = mat
			pivot.add_child(part)
		if keep.size() > 0:
			a[Mesh.ARRAY_INDEX] = keep
			rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			rest.surface_set_material(rest.get_surface_count() - 1, mat)
	mi.mesh = rest

func _label(pos: Vector3, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.position = pos
	l.rotation.y = PI
	l.font_size = size
	l.pixel_size = 0.0008
	l.modulate = color
	l.outline_size = 0
	l.no_depth_test = true
	l.render_priority = 3
	screen.add_child(l)
	return l

func _build_screen() -> void:
	screen.position = Vector3(0.378, 0.8, 0.66)
	car.add_child(screen)
	var panel := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.27, 0.11)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.01, 0.02, 0.05, 0.92)
	m.no_depth_test = true
	m.render_priority = 2
	q.material = m
	panel.mesh = q
	panel.rotation.y = PI
	screen.add_child(panel)
	big = _label(Vector3(0, 0.014, -0.002), 64, Color(0.9, 0.97, 1.0))
	info = _label(Vector3(0, -0.032, -0.002), 22, Color(0.3, 0.85, 1.0))

func _build_skids() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(0.24, 0.6)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.02, 0.02, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = m
	skids.transform_format = MultiMesh.TRANSFORM_3D
	skids.mesh = mesh
	skids.instance_count = 240
	skids.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = skids
	node.top_level = true  # marks stay on the road
	node.custom_aabb = AABB(Vector3(-200, -1, -200), Vector3(400, 2, 400))
	add_child(node)

func _physics_process(_d: float) -> void:
	if car == null:
		return
	var side := absf(car.linear_velocity.dot(car.global_basis.x))
	var hand: bool = car.handbraking
	if side < 2.5 and not (hand and car.linear_velocity.length() > 4.0):
		return
	for w in car.get_children():
		if w is VehicleWheel3D and w.use_as_traction and w.is_in_contact():
			var p: Vector3 = w.global_position
			p.y = 0.04
			var dir := atan2(car.linear_velocity.x, car.linear_velocity.z)
			skids.set_instance_transform(next, Transform3D(Basis(Vector3.UP, dir), p))
			next = (next + 1) % skids.instance_count
			skids.visible_instance_count = maxi(skids.visible_instance_count, next if next > 0 else skids.instance_count)

func _process(delta: float) -> void:
	if car == null:
		return
	pivot.basis = Basis(axis, car.steering * 4.0)  # left is counter-clockwise
	var v := car.linear_velocity.dot(car.global_basis.z)
	var kmh := car.linear_velocity.length() * 3.6
	var gear := "N"
	if kmh < 1.0 and car.handbraking:
		gear = "P"
	elif v < -0.5:
		gear = "R"
	elif v > 0.5:
		gear = "D"
	var rpm: float = 800.0 + fmod(kmh, 35.0) / 35.0 * 3500.0 + car.throttle * 900.0  # simulated
	big.text = "%d" % roundi(kmh)
	var line := "P R N D".replace(gear, "[" + gear + "]")
	info.text = "km/h   %s\nRPM %d %s" % [line, roundi(rpm / 100.0) * 100, "  BRAKE" if car.brake > 5.0 or car.handbraking else ""]
