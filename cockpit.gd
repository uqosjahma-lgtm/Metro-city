extends Node3D
# steering wheel (split from the GLB at runtime), digital cluster, skid marks

const Cars := preload("res://cars.gd")
const YT := Rect2(314, 40, 152, 180)
const MID := Vector3(-0.358, -0.03, -0.03)
const C := Vector3(-0.435, 0.22, -0.555)  # wheel center, model space
var axis := Vector3(0, 0.437, 0.9).normalized()  # points at the driver
var car: VehicleBody3D
var pivot := Node3D.new()
var cabin := Node3D.new()
var stock := true
var wheel_angle := 0.0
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
	stock = c.choice == 0  # Jaecoo-only parts
	for n in (["Object_14", "Object_26", "Object_31"] if stock else []):
		_split(model, model.find_child(n, true, false) as MeshInstance3D)
	_lift_blacks(model)
	for n in (["Object_12", "Object_15", "Object_31", "Object_32"] if stock else []):
		_trim(model, model.find_child(n, true, false) as MeshInstance3D)
	_build_screen()
	if stock:
		_build_cabin()
	else:  # other cars keep their own dashboard: no screens, just more cabin light
		screen.position += Cars.eye(c.choice) - Cars.eye(0)
		for part in screen.get_children():
			if part is MeshInstance3D:
				part.visible = false
			elif part is OmniLight3D:
				part.light_energy = 2.4
				part.omni_range = 2.4
	# the shared cluster replaces the static one, in every car
	for part in screen.get_children():
		if part is MeshInstance3D and part.mesh.material.albedo_texture == cluster.get_texture():
			part.visible = false
	var dash = preload("res://dashboard.gd").new()
	screen.add_child(dash)
	dash.setup(car, not stock)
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
	m.no_depth_test = false  # the wheel stays in front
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
	var panel := _view(Vector2i(1000, 314), _paint_panel)
	panel.transparent_bg = true
	_quad(Vector3(-0.1875, -0.015, 0.001), Vector2(0.685, 0.215), Color.WHITE, 1).albedo_texture = panel.get_texture()
	cluster = _view(Vector2i(480, 200), _paint_cluster)
	_quad(Vector3(0, 0, -0.001), Vector2(0.276, 0.115), Color.WHITE, 2).albedo_texture = cluster.get_texture()
	var mid := MID  # car center line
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

func _dial(c: Control, p: Vector2, value: float, label: String, num: String) -> void:
	var ink := Color(0.93, 0.96, 1.0)
	c.draw_circle(p, 70, Color(0.12, 0.14, 0.18))
	c.draw_arc(p, 70, 0, TAU, 48, Color(0.55, 0.62, 0.72), 3)
	for i in 11:
		var d := Vector2.from_angle(PI * (0.75 + 0.15 * i))
		c.draw_line(p + d * 58, p + d * 67, ink, 2)
	c.draw_line(p, p + Vector2.from_angle(PI * (0.75 + 1.5 * clampf(value, 0, 1))) * 56, Color(0.2, 0.75, 1.0), 4)
	c.draw_circle(p, 6, ink)
	_text(c, num, p + Vector2(0, 40), 26, ink)
	_text(c, label, p + Vector2(0, 58), 14, ink)

func _mat(color: Color, metal := 0.0, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	return m

func _part(size: Vector3, pos: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = m
	mi.mesh = box
	mi.position = pos
	cabin.add_child(mi)

func _knob(radius: float, height: float, pos: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.material = m
	mi.mesh = c
	mi.position = pos
	cabin.add_child(mi)

# the GLB has almost no dashboard, so these parts are added (interior view only)
func _build_cabin() -> void:
	car.add_child(cabin)
	var black := _mat(Color(0.11, 0.11, 0.12), 0.0, 0.9)
	var tan := _mat(Color(0.68, 0.48, 0.3), 0.0, 0.6)
	var steel := _mat(Color(0.7, 0.71, 0.73), 0.85, 0.3)
	var gloss := _mat(Color(0.03, 0.03, 0.035), 0.3, 0.1)
	var stitch := _mat(Color(0.95, 0.85, 0.65))
	var light := _mat(Color(0.2, 0.7, 1.0))
	light.emission_enabled = true
	light.emission = Color(0.2, 0.7, 1.0)
	_part(Vector3(1.56, 0.05, 0.34), Vector3(0, 0.69, 0.84), black)  # dash top
	_part(Vector3(1.56, 0.1, 0.06), Vector3(0, 0.64, 0.69), black)
	_part(Vector3(1.56, 0.045, 0.02), Vector3(0, 0.575, 0.655), steel)  # metal strip
	_part(Vector3(1.56, 0.006, 0.012), Vector3(0, 0.548, 0.65), light)  # ambient light
	_part(Vector3(1.56, 0.2, 0.08), Vector3(0, 0.44, 0.7), tan)  # lower dash
	_part(Vector3(1.5, 0.004, 0.006), Vector3(0, 0.52, 0.656), stitch)
	_part(Vector3(0.4, 0.12, 0.012), Vector3(-0.47, 0.44, 0.655), black)  # glovebox
	_part(Vector3(0.38, 0.11, 0.012), Vector3(-0.47, 0.44, 0.65), tan)
	_part(Vector3(0.1, 0.016, 0.014), Vector3(-0.47, 0.475, 0.642), steel)
	for x in [0.69, 0.11, -0.11, -0.69]:  # air vents
		_part(Vector3(0.14, 0.075, 0.02), Vector3(x, 0.635, 0.65), steel)
		_part(Vector3(0.12, 0.058, 0.022), Vector3(x, 0.635, 0.647), gloss)
		for k in [-0.018, 0.0, 0.018]:
			_part(Vector3(0.118, 0.004, 0.006), Vector3(x, 0.635 + k, 0.634), steel)
		_knob(0.008, 0.02, Vector3(x, 0.635, 0.628), steel)
	_part(Vector3(0.28, 0.2, 1.0), Vector3(0, 0.34, 0.14), black)  # center console
	for x in [-0.14, 0.14]:
		_part(Vector3(0.012, 0.014, 0.98), Vector3(x, 0.445, 0.14), steel)
	_part(Vector3(0.18, 0.008, 0.16), Vector3(0, 0.444, 0.52), gloss)  # phone pad
	_part(Vector3(0.22, 0.008, 0.28), Vector3(0, 0.444, 0.26), gloss)
	_knob(0.042, 0.035, Vector3(0, 0.465, 0.31), steel)  # drive selector
	_knob(0.03, 0.01, Vector3(0, 0.488, 0.31), gloss)
	for z in [0.08, -0.02]:
		_knob(0.04, 0.006, Vector3(0, 0.444, z), steel)
		_knob(0.033, 0.008, Vector3(0, 0.445, z), black)
	_part(Vector3(0.26, 0.08, 0.34), Vector3(0, 0.48, -0.24), tan)  # armrest
	_part(Vector3(1.6, 0.03, 2.1), Vector3(0, 0.14, -0.05), black)  # floor
	for side in [-1.0, 1.0]:  # door trims
		_part(Vector3(0.05, 0.46, 1.25), Vector3(side * 0.81, 0.4, 0.05), tan)
		_part(Vector3(0.06, 0.1, 1.25), Vector3(side * 0.8, 0.66, 0.05), black)
		_part(Vector3(0.012, 0.035, 1.2), Vector3(side * 0.768, 0.595, 0.05), steel)
		_part(Vector3(0.11, 0.05, 0.55), Vector3(side * 0.75, 0.47, -0.02), black)  # armrest
		_part(Vector3(0.018, 0.022, 0.13), Vector3(side * 0.77, 0.55, 0.27), steel)  # handle
		_knob(0.075, 0.012, Vector3(side * 0.78, 0.33, 0.45), steel)
		for y in [0.27, 0.34]:
			_part(Vector3(0.004, 0.004, 1.1), Vector3(side * 0.783, y, 0.05), stitch)

func _paint_panel(c: Control) -> void:  # one curved glass panel for both screens
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.08, 0.1)
	box.set_corner_radius_all(70)
	box.border_color = Color(0.3, 0.32, 0.36)
	box.set_border_width_all(4)
	c.draw_style_box(box, Rect2(0, 0, 1000, 314))

func _paint_cluster(c: Control) -> void:
	var ink := Color(0.02, 0.02, 0.03)
	var dim := Color(0.34, 0.38, 0.45)
	c.draw_rect(Rect2(0, 0, 480, 200), Color(0.07, 0.08, 0.1))
	_dial(c, Vector2(82, 108), kmh / 220.0, "km/h", "%d" % roundi(kmh))
	_dial(c, Vector2(398, 108), rpm / 6000.0, "RPM x1000", "%.1f" % (rpm / 1000.0))
	for i in 4:
		var g: String = "PRND"[i]
		_text(c, g, Vector2(192 + i * 32, 38), 30, Color(0.3, 0.85, 1.0) if g == gear else dim)
	var red: bool = car.handbraking or car.brake > 5.0
	var body := PackedVector2Array([Vector2(176, 140), Vector2(178, 116), Vector2(205, 108), Vector2(222, 88), Vector2(278, 88), Vector2(300, 112), Vector2(306, 140)])
	c.draw_colored_polygon(body, Color(0.62, 0.67, 0.75))
	for x in [204.0, 280.0]:
		c.draw_circle(Vector2(x, 141), 13, ink)
	c.draw_rect(Rect2(176, 118, 8, 10), Color(1, 0.1, 0.05) if red else Color(0.5, 0.2, 0.2))
	var blink := Time.get_ticks_msec() % 700 < 400
	_text(c, "<<", Vector2(175, 76), 26, Color(0, 0.55, 0.2) if car.steering > 0.12 and blink else dim)
	_text(c, ">>", Vector2(305, 76), 26, Color(0, 0.55, 0.2) if car.steering < -0.12 and blink else dim)
	if red:
		_text(c, "BRAKE", Vector2(240, 182), 24, Color(0.8, 0.05, 0.05))

func _paint_menu(c: Control) -> void:
	var ink := Color(0.93, 0.96, 1.0)
	c.draw_rect(Rect2(0, 0, 480, 300), Color(0.07, 0.08, 0.1))
	for x in [14.0, 164.0]:
		c.draw_rect(Rect2(x, 40, 140, 180), Color(0.15, 0.17, 0.22))
	var f := car.global_basis.z
	_text(c, ["N", "W", "S", "E"][posmod(roundi(atan2(f.x, f.z) / (PI / 2)) + 2, 4)], Vector2(84, 140), 64, ink)
	_text(c, "HEADING", Vector2(84, 200), 18, ink)
	_text(c, Time.get_time_string_from_system().left(5), Vector2(234, 140), 40, ink)
	_text(c, "TIME", Vector2(234, 200), 18, ink)
	c.draw_rect(YT, Color(0.15, 0.17, 0.22))
	c.draw_rect(Rect2(YT.position + Vector2(30, 50), Vector2(92, 62)), Color(0.85, 0.02, 0.02))
	var o := YT.position + Vector2(64, 64)
	c.draw_colored_polygon(PackedVector2Array([o, o + Vector2(30, 17), o + Vector2(0, 34)]), Color.WHITE)
	_text(c, "YouTube", YT.position + Vector2(76, 160), 26, ink)

# screen-space rectangle of the YouTube card, empty when it is not showing
func youtube_rect() -> Rect2:
	if not stock:  # a small button beside the readout
		var v := get_viewport().get_visible_rect().size
		return Rect2(v.x * 0.5 + 140, v.y * 0.36 - 40, 90, 60) if screen.visible else Rect2()
	return _project(YT)

func center_rect() -> Rect2:  # the whole in-car screen, in view coordinates
	if not stock:  # video floats right of the road
		var v := get_viewport().get_visible_rect().size
		return Rect2(v.x - 500, 108, 470, 250) if screen.visible else Rect2()
	return _project(Rect2(0, 0, 480, 300))

func _project(area: Rect2) -> Rect2:
	var cam := get_viewport().get_camera_3d()
	if not screen.visible or center.albedo_texture != menu.get_texture() or cam == null:
		return Rect2()
	var t := screen.get_global_transform_interpolated()
	if cam.is_position_behind(t * MID):
		return Rect2()
	var r := Rect2()
	for i in 2:
		var px: Vector2 = area.position + area.size * i
		var local := MID + Vector3((0.5 - px.x / 480.0) * 0.305, (0.5 - px.y / 300.0) * 0.185, 0)
		var p := cam.unproject_position(t * local)
		r = Rect2(p, Vector2.ZERO) if i == 0 else r.expand(p)
	return r

# tan leather low, brushed metal strip, matte black top
func _trim(model: Node3D, mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	var to_model := model.global_transform.affine_inverse() * mi.global_transform
	var mats := []
	for spec in [[Color(0.72, 0.52, 0.32), 0.0, 0.65], [Color(0.6, 0.6, 0.62), 0.8, 0.38], [Color(0.09, 0.09, 0.095), 0.0, 0.95]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[0]
		m.metallic = spec[1]
		m.roughness = spec[2]
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats.append(m)
	var out := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		if a.is_empty() or a[Mesh.ARRAY_INDEX] == null:
			return
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var bands := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
		for i in range(0, idx.size(), 3):
			var y := (to_model * ((verts[idx[i]] + verts[idx[i + 1]] + verts[idx[i + 2]]) / 3.0)).y
			var b := 0 if y < 0.08 or mi.name == "Object_15" else (1 if y < 0.15 else 2)
			bands[b].append_array(idx.slice(i, i + 3))
		for b in 3:
			if bands[b].size() > 0:
				a[Mesh.ARRAY_INDEX] = bands[b]
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
				out.surface_set_material(out.get_surface_count() - 1, mats[b])
	mi.mesh = out

func set_interior(on: bool) -> void:
	screen.visible = on
	cabin.visible = on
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
	wheel_angle = lerpf(wheel_angle, car.steering * 4.0, 1.0 - exp(-18.0 * delta))
	pivot.basis = Basis(axis, wheel_angle)  # left is counter-clockwise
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
		menu.get_child(0).queue_redraw()
