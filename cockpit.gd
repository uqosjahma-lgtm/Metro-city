extends Node3D
# steering wheel (split from the GLB at runtime), digital cluster, skid marks

const C := Vector3(-0.435, 0.22, -0.555)  # wheel center, model space
var axis := Vector3(0, 0.437, 0.9).normalized()  # points at the driver
var car: VehicleBody3D
var pivot := Node3D.new()
var screen := Node3D.new()
var cluster: SubViewport
var menu: SubViewport
var center: StandardMaterial3D
var kmh := 0.0
var rpm := 800.0
var gear := "N"
var skids := MultiMesh.new()
var next := 0

func setup(c: VehicleBody3D, model: Node3D) -> void:
	car = c
	pivot.position = C
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.add_child(pivot)
	for n in ["Object_14", "Object_26", "Object_31"]:
		_split(model, model.find_child(n, true, false) as MeshInstance3D)
	_lift_blacks(model)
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

func _quad(pos: Vector3, size: Vector2, color: Color, priority: int) -> StandardMaterial3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.no_depth_test = true
	m.render_priority = priority
	q.material = m
	mi.mesh = q
	mi.position = pos
	mi.rotation.y = PI
	screen.add_child(mi)
	return m

func _view(size: Vector2i, painter: Callable) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.disable_3d = true
	add_child(vp)
	var c := Control.new()
	c.size = size
	c.draw.connect(painter.bind(c))
	vp.add_child(c)
	return vp

func _build_screen() -> void:
	screen.position = Vector3(0.378, 0.8, 0.66)
	car.add_child(screen)
	_quad(Vector3.ZERO, Vector2(0.29, 0.125), Color(0.25, 0.27, 0.3), 1)  # frame
	cluster = _view(Vector2i(480, 200), _paint_cluster)
	_quad(Vector3(0, 0, -0.001), Vector2(0.276, 0.115), Color.WHITE, 2).albedo_texture = cluster.get_texture()
	var mid := Vector3(-0.358, -0.03, -0.03)  # car center line
	_quad(mid, Vector2(0.32, 0.2), Color(0.25, 0.27, 0.3), 1)
	menu = _view(Vector2i(480, 300), _paint_menu)
	center = _quad(mid + Vector3(0, 0, -0.001), Vector2(0.305, 0.185), Color.WHITE, 2)
	center.albedo_texture = menu.get_texture()
	var fill := OmniLight3D.new()  # soft cabin bounce light
	fill.position = Vector3(-0.3, 0.45, -0.5)
	fill.omni_range = 1.9
	fill.light_energy = 0.8
	fill.light_color = Color(1.0, 0.93, 0.85)
	screen.add_child(fill)

func _lift_blacks(model: Node3D) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m and m.albedo_color.v < 0.2 and not m.resource_name.begins_with("wheel") and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				m.albedo_color = Color(0.24, 0.23, 0.22)  # sRGB dark grey, not pure black
				m.roughness = 0.6

func _text(c: Control, t: String, pos: Vector2, size: int, color := Color.WHITE) -> void:
	c.draw_string(ThemeDB.fallback_font, pos - Vector2(150, 0), t, HORIZONTAL_ALIGNMENT_CENTER, 300, size, color)

func _paint_cluster(c: Control) -> void:
	var cyan := Color(0.3, 0.85, 1.0)
	var dim := Color(0.15, 0.2, 0.26)
	c.draw_rect(Rect2(0, 0, 480, 200), Color(0.01, 0.02, 0.05))
	for side in [[80.0, clampf(kmh / 220.0, 0, 1), "SPEED"], [400.0, clampf(rpm / 6000.0, 0, 1), "POWER"]]:
		var p := Vector2(side[0], 105)
		c.draw_arc(p, 62, PI * 0.75, PI * 2.25, 40, dim, 10)
		c.draw_arc(p, 62, PI * 0.75, PI * (0.75 + 1.5 * side[1]), 40, cyan, 10)
		_text(c, side[2], p + Vector2(0, 8), 20, cyan)
	_text(c, "%d" % roundi(kmh), Vector2(240, 112), 84)
	_text(c, "km/h", Vector2(240, 138), 18, cyan)
	for i in 4:
		var g: String = "PRND"[i]
		_text(c, g, Vector2(186 + i * 36, 182), 34, Color.WHITE if g == gear else dim)
	var blink := Time.get_ticks_msec() % 700 < 400
	_text(c, "<<", Vector2(170, 36), 34, Color.GREEN if car.steering > 0.12 and blink else dim)
	_text(c, ">>", Vector2(310, 36), 34, Color.GREEN if car.steering < -0.12 and blink else dim)
	if car.handbraking or car.brake > 5.0:
		_text(c, "BRAKE", Vector2(240, 36), 24, Color(1, 0.25, 0.2))

func _paint_menu(c: Control) -> void:
	c.draw_rect(Rect2(0, 0, 480, 300), Color(0.03, 0.05, 0.09))
	_text(c, "JAECOO", Vector2(240, 60), 34)
	c.draw_rect(Rect2(140, 110, 200, 90), Color(0.8, 0.05, 0.05))
	_text(c, "YouTube", Vector2(240, 167), 40)
	_text(c, "R = rear camera", Vector2(240, 260), 24, Color(0.5, 0.7, 0.9))

func set_interior(on: bool) -> void:
	screen.visible = on
	cluster.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED

func show_rear(tex: Texture2D) -> void:  # null restores the menu
	center.albedo_texture = tex if tex else menu.get_texture()
	center.uv1_scale.x = -1.0 if tex else 1.0  # mirrored like a real camera
	center.uv1_offset.x = 1.0 if tex else 0.0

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
	kmh = lerpf(kmh, car.linear_velocity.length() * 3.6, 1.0 - exp(-12.0 * delta))
	gear = "N"
	if kmh < 1.0 and car.handbraking:
		gear = "P"
	elif v < -0.3:
		gear = "R"
	elif v > 0.5:
		gear = "D"
	var target: float = 800.0 + fmod(kmh, 35.0) / 35.0 * 3500.0 + car.throttle * 900.0  # simulated
	rpm = lerpf(rpm, target, 1.0 - exp(-8.0 * delta))
	if screen.visible:
		cluster.get_child(0).queue_redraw()
