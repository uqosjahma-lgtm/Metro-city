extends Node3D
# METRO CITY — main scene controller.
# Root node of main.tscn (Node3D). Owns the world, the car, the camera,
# the HUD, the FX layer, the rear camera ("mirror") and the in-car tablet.

const CarScript := preload("res://car.gd")
const HudScript := preload("res://hud.gd")
const FxScript := preload("res://fx.gd")
const RearScript := preload("res://rear.gd")
const TabletScript := preload("res://tablet.gd")

const SPAWN := Vector3(-33.5, 1.0, 0.0)  # must match the reset point in car.gd
const QUALITY_NAMES := ["LOW", "MED", "HIGH"]
const ROAD_STEP := 42.0

var car: VehicleBody3D
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var world_env: WorldEnvironment
var hud: Control
var fx: Control
var rear: Control
var tablet: Control
var ui: CanvasLayer

var quality := 1           # 0 LOW, 1 MED, 2 HIGH
var view_mode := 0         # 0 chase, 1 hood, 2 interior (driver)
var yt_focus := false      # true while the in-car tablet player owns the screen

var _link_timer := 0.0
var _chase_pos := Vector3.ZERO
var _chase_ready := false

func _ready() -> void:
	_build_world()
	_build_car()
	_build_camera()
	_build_ui()
	_apply_quality()

# --- shared API with tablet.gd (setup / link_rect / get_tablet_rect / get_rect / on_youtube_toggled)

func setup(vehicle: VehicleBody3D = null, host = null) -> void:
	if vehicle != null:
		car = vehicle
	if tablet != null and tablet.has_method("setup"):
		tablet.call("setup", car, self)

func link_rect(rect = Rect2()) -> Rect2:
	if tablet == null:
		return Rect2()
	return tablet.call("link_rect", rect)

func get_tablet_rect() -> Rect2:
	if tablet == null:
		return Rect2()
	return tablet.call("get_tablet_rect")

func get_rect() -> Rect2:
	return get_tablet_rect()

func on_youtube_toggled(is_open: bool) -> void:
	yt_focus = is_open
	if hud != null:
		hud.set_process_input(not is_open)
		hud.fingers.clear()
	if is_open:
		if view_mode != 2:
			view_mode = 2
			_chase_ready = false
		if hud != null:
			hud.look = Vector2.ZERO

# --- world -----------------------------------------------------------------

func _build_world() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnv"
	env = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.13, 0.19, 0.32)
	sky_mat.sky_horizon_color = Color(0.68, 0.62, 0.56)
	sky_mat.ground_bottom_color = Color(0.07, 0.07, 0.08)
	sky_mat.ground_horizon_color = Color(0.46, 0.42, 0.40)
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.60, 0.65, 0.72)
	env.fog_density = 0.0035
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -36.0, 0.0)
	sun.light_energy = 1.0
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 130.0
	add_child(sun)

	_build_road()
	_build_city()
	_build_roadside()

func _build_road() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600.0, 2.0, 600.0)
	cs.shape = box
	cs.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(cs)
	add_child(ground)

	# Asphalt lives on a MultiMeshInstance3D: fx.gd dresses that material.
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.16, 0.16, 0.18)
	road_mat.roughness = 1.0
	var road_mesh := PlaneMesh.new()
	road_mesh.size = Vector2(600.0, 600.0)
	road_mesh.material = road_mat
	var road_mm := MultiMesh.new()
	road_mm.transform_format = MultiMesh.TRANSFORM_3D
	road_mm.mesh = road_mesh
	road_mm.instance_count = 1
	road_mm.set_instance_transform(0, Transform3D.IDENTITY)
	var road := MultiMeshInstance3D.new()
	road.name = "Road"
	road.multimesh = road_mm
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road)

	# lane markings along every road axis
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.82, 0.82, 0.78)
	line_mat.roughness = 0.9
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(0.22, 0.02, 2.6)
	line_mesh.material = line_mat
	var line_mm := MultiMesh.new()
	line_mm.transform_format = MultiMesh.TRANSFORM_3D
	line_mm.mesh = line_mesh

	var roads: Array[float] = []
	for i in range(-4, 5):
		roads.append(float(i) * ROAD_STEP)
	var per_road := 60
	line_mm.instance_count = roads.size() * per_road * 2
	var idx := 0
	for r in roads:
		for k in range(per_road):
			var along: float = -126.0 + float(k) * 4.2
			line_mm.set_instance_transform(idx, Transform3D(Basis(), Vector3(r, 0.012, along)))
			idx += 1
			line_mm.set_instance_transform(idx, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(along, 0.012, r)))
			idx += 1
	var lines := MultiMeshInstance3D.new()
	lines.name = "LaneLines"
	lines.multimesh = line_mm
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)

func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230

	var body := StaticBody3D.new()
	body.name = "Buildings"
	add_child(body)

	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.80, 0.82, 0.86)
	bmat.vertex_color_use_as_albedo = true
	bmat.roughness = 0.82
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(1.0, 1.0, 1.0)
	bmesh.material = bmat

	var bmm := MultiMesh.new()
	bmm.transform_format = MultiMesh.TRANSFORM_3D
	bmm.use_colors = true
	bmm.mesh = bmesh

	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var spawn_xz := Vector2(SPAWN.x, SPAWN.z)

	for gx in range(-4, 5):
		for gz in range(-4, 5):
			var bx: float = float(gx) * ROAD_STEP + ROAD_STEP * 0.5
			var bz: float = float(gz) * ROAD_STEP + ROAD_STEP * 0.5
			for i in 2:
				for j in 2:
					if rng.randf() < 0.25:
						continue
					var w := rng.randf_range(5.0, 7.0)
					var d := rng.randf_range(5.0, 7.0)
					var h := rng.randf_range(10.0, 46.0)
					var px: float = bx + (float(i) - 0.5) * 15.0 + rng.randf_range(-0.8, 0.8)
					var pz: float = bz + (float(j) - 0.5) * 15.0 + rng.randf_range(-0.8, 0.8)
					if Vector2(px, pz).distance_to(spawn_xz) < 24.0:
						continue  # keep the spawn plaza clear
					xforms.append(Transform3D(Basis().scaled(Vector3(w, h, d)), Vector3(px, h * 0.5, pz)))
					var g := rng.randf_range(0.34, 0.64)
					colors.append(Color(g * 0.94, g * 0.98, g * 1.08))

					var cs := CollisionShape3D.new()
					var cbox := BoxShape3D.new()
					cbox.size = Vector3(w, h, d)
					cs.shape = cbox
					cs.position = Vector3(px, h * 0.5, pz)
					body.add_child(cs)

	bmm.instance_count = xforms.size()
	for k in xforms.size():
		bmm.set_instance_transform(k, xforms[k])
		bmm.set_instance_color(k, colors[k])
	var bmmi := MultiMeshInstance3D.new()
	bmmi.name = "BuildingsMM"
	bmmi.multimesh = bmm
	add_child(bmmi)

func _build_roadside() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	var spawn_xz := Vector2(SPAWN.x, SPAWN.z)
	var roads: Array[float] = []
	for i in range(-4, 5):
		roads.append(float(i) * ROAD_STEP)

	# trees (fx.gd swaps the mesh for a sphere crown on this exact colour)
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.18, 0.42, 0.2)
	tmat.roughness = 0.9
	var tmesh := SphereMesh.new()
	tmesh.radius = 0.6
	tmesh.height = 1.2
	tmesh.radial_segments = 10
	tmesh.rings = 6
	tmesh.material = tmat
	var tmm := MultiMesh.new()
	tmm.transform_format = MultiMesh.TRANSFORM_3D
	tmm.mesh = tmesh

	# street lamps (fx.gd turns this exact colour into an emissive lamp)
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(1.0, 0.93, 0.7)
	lmat.roughness = 0.5
	var lmesh := BoxMesh.new()
	lmesh.size = Vector3(0.18, 4.6, 0.18)
	lmesh.material = lmat
	var lmm := MultiMesh.new()
	lmm.transform_format = MultiMesh.TRANSFORM_3D
	lmm.mesh = lmesh

	var tx: Array[Transform3D] = []
	var lx: Array[Transform3D] = []

	for r in roads:
		for k in range(-17, 18):
			var along: float = float(k) * 7.5
			for side in [-1.0, 1.0]:
				var off: float = 9.0 * float(side)
				# trees on both sides of the Z road (x = r) and of the X road (z = r)
				if rng.randf() < 0.55:
					var s := rng.randf_range(1.3, 2.0)
					var p := Vector3(r + off, 0.6 * s + 0.1, along + rng.randf_range(-1.0, 1.0))
					if Vector2(p.x, p.z).distance_to(spawn_xz) > 16.0:
						tx.append(Transform3D(Basis().scaled(Vector3(s, s, s)), p))
				if rng.randf() < 0.55:
					var s2 := rng.randf_range(1.3, 2.0)
					var p2 := Vector3(along + rng.randf_range(-1.0, 1.0), 0.6 * s2 + 0.1, r + off)
					if Vector2(p2.x, p2.z).distance_to(spawn_xz) > 16.0:
						tx.append(Transform3D(Basis().scaled(Vector3(s2, s2, s2)), p2))
			if (k % 2) == 0:
				for side in [-1.0, 1.0]:
					var o: float = 8.0 * float(side)
					var lp := Vector3(r + o, 2.3, along)
					if Vector2(lp.x, lp.z).distance_to(spawn_xz) > 9.0:
						lx.append(Transform3D(Basis(), lp))
					var lp2 := Vector3(along, 2.3, r + o)
					if Vector2(lp2.x, lp2.z).distance_to(spawn_xz) > 9.0:
						lx.append(Transform3D(Basis(), lp2))

	tmm.instance_count = tx.size()
	for k in tx.size():
		tmm.set_instance_transform(k, tx[k])
	var tmmi := MultiMeshInstance3D.new()
	tmmi.name = "TreesMM"
	tmmi.multimesh = tmm
	add_child(tmmi)

	lmm.instance_count = lx.size()
	for k in lx.size():
		lmm.set_instance_transform(k, lx[k])
	var lmmi := MultiMeshInstance3D.new()
	lmmi.name = "LampsMM"
	lmmi.multimesh = lmm
	lmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lmmi)

# --- car / camera ----------------------------------------------------------

func _build_car() -> void:
	car = CarScript.new()
	car.name = "Car"
	add_child(car)
	car.global_transform = Transform3D(Basis(), SPAWN)

func _build_camera() -> void:
	cam = Camera3D.new()
	cam.name = "MainCam"
	cam.fov = 68.0
	cam.near = 0.06
	cam.far = 420.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	cam.current = true
	cam.global_position = SPAWN + Vector3(0.0, 3.0, -7.0)
	cam.look_at(SPAWN + Vector3(0.0, 1.0, 0.0), Vector3.UP)

# --- UI (HUD + FX + rear "mirror" + tablet) --------------------------------

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.name = "UI"
	ui.layer = 10
	add_child(ui)

	hud = HudScript.new()
	hud.name = "HUD"
	ui.add_child(hud)
	hud.camera_pressed.connect(_on_camera_pressed)
	hud.quality_pressed.connect(_on_quality_pressed)
	hud.rev_pressed.connect(_on_rev_pressed)
	hud.rain_pressed.connect(_on_rain_pressed)
	hud.interior = false
	hud.rev_on = false
	hud.quality_name = QUALITY_NAMES[quality]

	fx = FxScript.new()
	fx.name = "FX"
	ui.add_child(fx)
	fx.setup(self)

	rear = RearScript.new()
	rear.name = "Rear"
	ui.add_child(rear)
	rear.setup(car)

	tablet = TabletScript.new()
	tablet.name = "Tablet"
	ui.add_child(tablet)
	tablet.youtube_state_changed.connect(_on_tablet_youtube_changed)
	tablet.setup(car, self)

# --- per-frame -------------------------------------------------------------

func _process(delta: float) -> void:
	if car == null or hud == null:
		return
	hud.speed = car.linear_velocity.length() * 3.6
	hud.quality_name = QUALITY_NAMES[quality]
	hud.interior = view_mode == 2
	if car.cockpit != null:
		car.cockpit.set_interior(view_mode == 2)
	_update_camera(delta)

	_link_timer -= delta
	if _link_timer <= 0.0:
		_link_timer = 0.05
		# link the tablet to the centre console screen (3D -> screen space)
		if tablet != null:
			tablet.link_rect(get_screen_rect())

func _physics_process(delta: float) -> void:
	if car == null or hud == null:
		return
	if yt_focus:
		car.drive(0.0, false, false, true, delta)
		return
	car.drive(hud.steer(), hud.held("gas"), hud.held("brake"), hud.held("hand"), delta)
	if Input.is_key_pressed(KEY_R):
		car.global_transform = Transform3D(Basis(), SPAWN)
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.reset_physics_interpolation()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_C:
			_on_camera_pressed()
		elif key == KEY_G:
			_on_quality_pressed()
		elif key == KEY_T:
			if tablet != null:
				tablet.call("on_youtube_toggled", not tablet.yt_open)
		elif key == KEY_Y:
			_on_rain_pressed()

func _update_camera(delta: float) -> void:
	if car == null or cam == null or hud == null:
		return
	var t: Transform3D = car.get_global_transform_interpolated()
	match view_mode:
		2:
			# driver eye, looks through the windscreen; hud.look = (yaw, pitch)
			var eye: Vector3 = t * Vector3(0.378, 1.00, 0.20)
			var yaw: float = -hud.look.x
			var pitch: float = hud.look.y
			var b: Basis = t.basis.orthonormalized() * Basis(Vector3.UP, PI)
			b = Basis(Vector3.UP, yaw) * b
			b = b * Basis(Vector3.RIGHT, pitch)
			cam.global_transform = Transform3D(b.orthonormalized(), eye)
		1:
			# hood camera
			var eye2: Vector3 = t * Vector3(0.0, 1.02, 0.95)
			var b2: Basis = t.basis.orthonormalized() * Basis(Vector3.UP, PI)
			cam.global_transform = Transform3D(b2, eye2)
		_:
			# chase camera (smoothed)
			var target: Vector3 = t.origin - t.basis.z * 7.0 + Vector3.UP * 2.6
			var look_at_pos: Vector3 = t.origin + t.basis.z * 3.0 + Vector3.UP * 1.0
			if not _chase_ready:
				_chase_ready = true
				_chase_pos = target
			_chase_pos = _chase_pos.lerp(target, 1.0 - exp(-6.0 * delta))
			cam.global_position = _chase_pos
			cam.look_at(look_at_pos, Vector3.UP)

# --- button / tablet callbacks ---------------------------------------------

func _on_camera_pressed() -> void:
	view_mode = (view_mode + 1) % 3
	_chase_ready = false
	if hud != null:
		hud.look = Vector2.ZERO

func _on_quality_pressed() -> void:
	quality = (quality + 1) % 3
	_apply_quality()

func _on_rev_pressed() -> void:
	if rear == null or hud == null:
		return
	rear.manual = not rear.manual
	hud.rev_on = rear.manual

func _on_rain_pressed() -> void:
	if fx != null:
		fx.next_level()

func _on_tablet_youtube_changed(is_open: bool) -> void:
	on_youtube_toggled(is_open)

func _apply_quality() -> void:
	if cam != null:
		cam.far = 420.0 if quality == 2 else (300.0 if quality == 1 else 200.0)
	if sun != null:
		sun.shadow_enabled = quality == 2
	if hud != null:
		hud.quality_name = QUALITY_NAMES[quality]
	if fx != null:
		fx.last_quality = -1  # forces fx.gd to re-apply glow / fog / rain
	if env != null and quality == 0:
		env.glow_enabled = false
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = 1.0 if quality == 2 else (0.85 if quality == 1 else 0.7)

# --- helpers ---------------------------------------------------------------

func get_screen_rect() -> Rect2:
	if car == null or car.cockpit == null:
		return Rect2()
	return car.cockpit.youtube_rect()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if tablet != null and (tablet.yt_open or tablet.is_open):
			tablet.call("_set_youtube_open", false)
			tablet.is_open = false
			tablet.call("_sync_mouse_filter")
		else:
			get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if hud != null:
			hud.fingers.clear()
