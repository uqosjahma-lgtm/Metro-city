extends Node3D

const Cars := preload("res://cars.gd")
const CarScript := preload("res://car.gd")
const BLOCK := 60.0
const ROAD := 14.0
const N := 5

var car: VehicleBody3D
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var hud
var cam_mode := 0
var quality := 1
var batches := {}
var yaw := 0.0
var rear
var tablet
var yt_css := ""

func _ready() -> void:
	_build_city()
	car = preload("res://car.gd").new()
	car.position = Vector3(-33.5, 1.0, 0)
	add_child(car)
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.near = 0.05
	add_child(cam)
	sun.rotation_degrees = Vector3(-35, 55, 0)
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.75)
	sky_mat.sky_horizon_color = Color(0.72, 0.78, 0.85)
	sky_mat.ground_horizon_color = Color(0.55, 0.55, 0.55)
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.78, 0.85)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	hud = preload("res://hud.gd").new()
	hud.camera_pressed.connect(func(): cam_mode = (cam_mode + 1) % 3)
	hud.quality_pressed.connect(func(): _set_quality((quality + 1) % 3))
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	rear = preload("res://rear.gd").new()
	layer.add_child(rear)
	rear.setup(car)
	hud.rev_pressed.connect(func(): rear.manual = not rear.manual)
	tablet = preload("res://tablet.gd").new()
	layer.add_child(tablet)
	tablet.setup(car, self)
	var traffic = preload("res://cars.gd").new()
	add_child(traffic)
	traffic.setup(car, Cars.COUNTS[Cars.level])
	var night = preload("res://night.gd").new()
	add_child(night)
	night.setup(self, traffic)
	var world = preload("res://world.gd").new()
	add_child(world)
	world.setup(self, night)
	hud.car = car
	hud.time = world.time
	hud.lights_name = ["AUTO", "LOW", "HIGH", "OFF"][world.lights]
	hud.traffic_name = Cars.NAMES[Cars.level]
	hud.time_pressed.connect(func(t: int):
		world.time = t
		hud.time = t
		world.apply())
	hud.lights_pressed.connect(func():
		world.lights = (world.lights + 1) % 4
		hud.lights_name = ["AUTO", "LOW", "HIGH", "OFF"][world.lights])
	hud.traffic_pressed.connect(func():
		Cars.level = (Cars.level + 1) % 3
		get_tree().reload_current_scene())
	hud.car_name = Cars.LIST[CarScript.choice][1]
	hud.car_pressed.connect(func():
		CarScript.choice = (CarScript.choice + 1) % Cars.LIST.size()
		get_tree().reload_current_scene())
	_set_quality(0 if OS.get_processor_count() <= 4 else (1 if OS.has_feature("web") else 2))

func _set_quality(q: int) -> void:
	quality = q
	get_viewport().scaling_3d_scale = [0.6, 0.8, 1.0][q]
	sun.shadow_enabled = q > 0
	Engine.max_fps = 30 if q == 0 else 60
	cam.far = [250.0, 400.0, 600.0][q]
	hud.quality_name = ["LOW", "MED", "HIGH"][q]

func _box(size: Vector3, pos: Vector3, color: Color, solid := false) -> void:
	if not batches.has(color):
		batches[color] = []
	batches[color].append(Transform3D(Basis.from_scale(size), pos))
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		body.position = pos
		add_child(body)

func _flush() -> void:  # one draw batch per color
	for color in batches:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.15 if color.b > color.r * 1.8 else 0.9  # glass vs matte
		mat.metallic = 0.6 if mat.roughness < 0.5 else 0.0
		var mesh := BoxMesh.new()
		mesh.material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = batches[color].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, batches[color][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		add_child(node)

func _build_city() -> void:
	var total := N * BLOCK
	var half := total / 2.0
	var inner := BLOCK - ROAD
	var white := Color(0.85, 0.85, 0.85)
	var yellow := Color(0.9, 0.7, 0.15)
	_box(Vector3(total + 40, 1, total + 40), Vector3(0, -0.5, 0), Color(0.16, 0.16, 0.18), true)
	for i in N + 1:
		var p := -half + i * BLOCK
		for s in N:
			var mid := -half + (s + 0.5) * BLOCK
			for side in [-0.2, 0.2]:  # double center line, gap at junctions
				_box(Vector3(0.12, 0.02, inner - 8), Vector3(p + side, 0.01, mid), yellow)
				_box(Vector3(inner - 8, 0.02, 0.12), Vector3(mid, 0.01, p + side), yellow)
			for end in [-1.0, 1.0]:  # crosswalks
				var q: float = mid + end * (inner / 2.0 - 1.5)
				for k in range(-5, 6, 2):
					_box(Vector3(0.6, 0.02, 2.5), Vector3(p + k, 0.012, q), white)
					_box(Vector3(2.5, 0.02, 0.6), Vector3(q, 0.012, p + k), white)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var walls := [Color(0.45, 0.55, 0.65), Color(0.75, 0.68, 0.58), Color(0.62, 0.38, 0.3), Color(0.8, 0.8, 0.78)]
	var glass := Color(0.12, 0.18, 0.26)
	for x in N:
		for z in N:
			var c := Vector3(-half + (x + 0.5) * BLOCK, 0, -half + (z + 0.5) * BLOCK)
			_box(Vector3(inner, 0.04, inner), c + Vector3(0, 0.01, 0), Color(0.56, 0.55, 0.52))
			for k in [-15.0, 0.0, 15.0]:  # trees and lamps along the sidewalk
				for edge in [-1.0, 1.0]:
					var t := c + Vector3(edge * (inner / 2.0 - 1.2), 0, k)
					_box(Vector3(0.4, 2.0, 0.4), t + Vector3(0, 1, 0), Color(0.35, 0.22, 0.12), true)
					_box(Vector3(2.0, 1.8, 2.0), t + Vector3(0, 2.8, 0), Color(0.18, 0.42, 0.2))
					var l := c + Vector3(k + 7.0, 0, edge * (inner / 2.0 - 0.6))
					_box(Vector3(0.18, 5.0, 0.18), l + Vector3(0, 2.5, 0), Color(0.25, 0.26, 0.28), true)
					_box(Vector3(0.5, 0.2, 0.9), l + Vector3(0, 5.0, edge * 0.35), Color(1.0, 0.93, 0.7))
			if x == 1 and z == 2:  # parking lot
				for k in 9:
					_box(Vector3(0.15, 0.02, 6), c + Vector3(-16 + k * 4, 0.04, 0), white)
				continue
			var downtown: bool = absi(x - 2) <= 1 and absi(z - 2) <= 1
			for ox in [-10.0, 10.0]:
				for oz in [-10.0, 10.0]:
					var h := rng.randf_range(18, 42) if downtown else rng.randf_range(6.5, 11)
					var w := 15.0 if downtown else 12.0
					var pos := c + Vector3(ox, 0, oz)
					_box(Vector3(w, h, w), pos + Vector3(0, h / 2.0, 0), walls[rng.randi() % walls.size()], true)
					_box(Vector3(w + 0.5, 0.5, w + 0.5), pos + Vector3(0, h, 0), Color(0.3, 0.3, 0.32))
					for f in int((h - 1.0) / 3.2):
						_box(Vector3(w + 0.1, 1.5, w + 0.1), pos + Vector3(0, 2.0 + f * 3.2, 0), glass)
	for side in [-1.0, 1.0]:
		_box(Vector3(total + 40, 2, 1), Vector3(0, 1, side * (half + 19)), Color.GRAY, true)
		_box(Vector3(1, 2, total + 40), Vector3(side * (half + 19), 1, 0), Color.GRAY, true)
	_flush()

func _physics_process(delta: float) -> void:
	car.drive(hud.steer(), hud.held("gas"), hud.held("brake"), hud.held("hand"), delta)
	hud.speed = car.linear_velocity.length() * 3.6

func _process(delta: float) -> void:
	hud.interior = cam_mode == 2
	car.cockpit.set_interior(hud.interior)
	var k = car.cockpit
	hud.readout = [roundi(k.kmh), k.gear, roundi(k.rpm / 100.0) * 100] if hud.interior and not k.stock else []
	var t := car.get_global_transform_interpolated()
	var fwd := t.basis.z
	if cam_mode == 2:  # inside
		cam.global_position = t * Cars.eye(CarScript.choice)
		var aim := Basis(Vector3.UP, hud.look.x) * Basis(Vector3.RIGHT, -hud.look.y)
		cam.look_at(cam.global_position + t.basis * (aim * Vector3(0, -0.14, 1)), t.basis.y)
		cam.fov = 75.0
		_place_youtube()
		return
	_place_youtube()
	var kmh: float = hud.speed
	yaw = lerp_angle(yaw, atan2(fwd.x, fwd.z), 1.0 - exp(-5.0 * delta))
	var back := Vector3(sin(yaw + hud.look.x), 0, cos(yaw + hud.look.x)) * (-1.0 if cam_mode == 0 else 1.0)
	cam.global_position = t.origin + back * 7.2 + Vector3.UP * 2.7
	cam.look_at(t.origin + Vector3.UP * 0.9)
	cam.fov = lerpf(cam.fov, 68.0 + minf(kmh, 150.0) * 0.08, 1.0 - exp(-3.0 * delta))

# invisible real link lying over the YouTube card (not blocked like a scripted popup)
func _place_youtube() -> void:
	var r: Rect2 = tablet.link_rect()
	hud.rev_on = rear.view.visible
	if not OS.has_feature("web"):
		return
	var v := get_viewport().get_visible_rect().size
	var css := "display:none"
	if r.has_area():
		css = "position:fixed;z-index:10;left:%.1f%%;top:%.1f%%;width:%.1f%%;height:%.1f%%" % [r.position.x / v.x * 100, r.position.y / v.y * 100, r.size.x / v.x * 100, r.size.y / v.y * 100]
	if css == yt_css:
		return
	yt_css = css
	JavaScriptBridge.eval("""
		var a = document.getElementById('yt');
		if (!a) {
			a = document.createElement('a');
			a.id = 'yt'; a.href = 'https://www.youtube.com'; a.target = '_blank'; a.rel = 'noopener noreferrer';
			a.setAttribute('aria-label', 'YouTube');
			document.body.appendChild(a);
		}
		a.style.cssText = '""" + css + """';
	""", true)
