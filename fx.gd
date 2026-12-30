extends Control
# textures, glow, grading, fog and rain (Compatibility renderer)

var main: Node3D
var env: Environment
var level := 0  # rain: 0 off, 1 light, 2 heavy
var asphalt: StandardMaterial3D
var rain := CPUParticles3D.new()
var spray := CPUParticles3D.new()
var drops := []
var last_quality := -1

func setup(m: Node3D) -> void:
	main = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in main.get_children():
		if n is WorldEnvironment:
			env = n.environment
		elif n is MultiMeshInstance3D:
			_dress_city(n.multimesh)
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	env.fog_sun_scatter = 0.25
	_dress_car(main.car)
	_drops_setup()

func _noise_tex(freq: float, normal: bool) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.as_normal_map = normal
	t.bump_strength = 4.0
	var n := FastNoiseLite.new()
	n.frequency = freq
	t.noise = n
	return t

func _surface(m: StandardMaterial3D, normal: Texture2D, tiles: float, strength: float) -> void:
	m.normal_enabled = true
	m.normal_texture = normal
	m.normal_scale = strength
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * tiles

func _perforated() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for x in 64:
		for y in 64:
			if Vector2(x % 16 - 8, y % 16 - 8).length() < 3.0:
				img.set_pixel(x, y, Color(0.35, 0.35, 0.35))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _dress_city(mm: MultiMesh) -> void:
	var m: StandardMaterial3D = mm.mesh.material
	var c := m.albedo_color
	if c.is_equal_approx(Color(0.16, 0.16, 0.18)):
		asphalt = m
		_surface(m, _noise_tex(0.25, true), 0.25, 0.6)
		m.uv1_world_triplanar = true
		m.roughness_texture = _noise_tex(0.02, false)
		m.roughness = 1.0
	elif c.is_equal_approx(Color(0.18, 0.42, 0.2)):  # round tree crowns
		var s := SphereMesh.new()
		s.radial_segments = 10
		s.rings = 6
		s.radius = 0.6
		s.height = 1.2
		s.material = m
		mm.mesh = s
	elif c.is_equal_approx(Color(1.0, 0.93, 0.7)):  # street lamps
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 1.8

func _dress_car(car: Node3D) -> void:
	var holes := _perforated()
	var leather := _noise_tex(0.12, true)
	var brushed := _noise_tex(0.4, true)
	var done := {}
	for mi in car.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as StandardMaterial3D
			if m == null or done.has(m):
				continue
			done[m] = true
			var c := m.albedo_color
			if m.resource_name.begins_with("headlight") or m.resource_name.begins_with("taillight"):
				m.emission_enabled = true
				m.emission = Color(1.0, 0.95, 0.85) if m.resource_name.begins_with("head") else Color(1.0, 0.03, 0.02)
				m.emission_energy_multiplier = 2.0
			elif c.r > 0.6 and c.r < 0.75 and c.b < 0.4 or c.is_equal_approx(Color(0.72, 0.52, 0.32)):  # tan leather
				_surface(m, leather, 6.0, 0.35)
				m.albedo_texture = holes
			elif m.metallic > 0.7:  # brushed: noise stretched along x
				_surface(m, brushed, 4.0, 0.25)
				m.uv1_scale = Vector3(0.5, 12.0, 12.0)
			elif c.v < 0.14 and m.roughness > 0.85:  # matte black grain
				_surface(m, leather, 9.0, 0.3)

func _make(p: CPUParticles3D, amount: int, life: float, mesh_size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = mesh_size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = m
	p.mesh = box
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func _drops_setup() -> void:
	_make(rain, 700, 0.7, Vector3(0.012, 0.45, 0.012), Color(0.75, 0.82, 0.95, 0.35))
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(18, 1, 18)
	rain.direction = Vector3.DOWN
	rain.spread = 2.0
	rain.initial_velocity_min = 18.0
	rain.initial_velocity_max = 22.0
	main.add_child(rain)
	_make(spray, 80, 0.5, Vector3(0.05, 0.05, 0.05), Color(0.85, 0.88, 0.92, 0.3))
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(0.9, 0.05, 0.2)
	spray.direction = Vector3(0, 1, -1)
	spray.initial_velocity_min = 2.0
	spray.initial_velocity_max = 4.0
	spray.position = Vector3(0, -0.3, -2.0)
	main.car.add_child(spray)
	for i in 70:
		drops.append(Vector3(randf(), randf(), randf_range(2.0, 5.0)))  # x, y, radius

func next_level() -> void:
	level = (level + 1) % 3
	_apply()

func _apply() -> void:
	var low: bool = main.quality == 0
	rain.emitting = level > 0
	rain.amount = (150 if low else 350) * maxi(level, 1)
	env.glow_enabled = not low
	env.fog_density = 0.0035 + 0.003 * level
	main.sun.light_energy = 1.0 - 0.25 * level
	if asphalt:  # wet road: smooth and reflective
		asphalt.roughness = 1.0 if level == 0 else 0.3 - 0.1 * level
		asphalt.metallic = 0.2 * level

func _process(delta: float) -> void:
	if main.quality != last_quality:
		last_quality = main.quality
		_apply()
	var at: Vector3 = main.cam.global_position + Vector3.UP * 9.0
	if main.hud.interior:  # start beyond the cabin so streaks stay outside
		at += main.car.global_basis.z * 20.0
	rain.global_position = at
	spray.emitting = level > 0 and main.car.linear_velocity.length() > 6.0
	var run: float = main.car.linear_velocity.length() * 0.004
	for i in drops.size():
		var d: Vector3 = drops[i]
		d.y += delta * (0.03 + run)
		if d.y > 1.0:
			d = Vector3(randf(), 0.0, d.z)
		drops[i] = d
	queue_redraw()

func _draw() -> void:  # drops on the windscreen, interior view only
	if level == 0 or not main.hud.interior:
		return
	var s := get_viewport_rect().size
	for i in drops.size() if level == 2 else drops.size() / 2:
		var d: Vector3 = drops[i]
		var p := Vector2(d.x * s.x, d.y * s.y * 0.52)
		draw_circle(p, d.z, Color(0.75, 0.82, 0.95, 0.22))
		draw_circle(p - Vector2(1, 1), d.z * 0.35, Color(1, 1, 1, 0.5))
