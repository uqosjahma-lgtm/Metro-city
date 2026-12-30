extends Node3D
# one reusable digital cluster: speed, RPM, gear, fuel, wheel angle

var car: VehicleBody3D
var fuel := 1.0  # simulated: the game has no fuel system
var vp := SubViewport.new()
var face := Control.new()

func setup(c: VehicleBody3D, on_top: bool) -> void:
	car = c
	vp.size = Vector2i(480, 200)
	vp.disable_3d = true
	add_child(vp)
	face.size = vp.size
	face.draw.connect(_paint)
	vp.add_child(face)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = vp.get_texture()
	mat.no_depth_test = on_top
	mat.render_priority = 3
	var quad := QuadMesh.new()
	quad.size = Vector2(0.276, 0.115)
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position.z = -0.003
	mi.rotation.y = PI
	add_child(mi)

func _process(delta: float) -> void:
	if car == null:
		return
	fuel = maxf(fuel - delta * (0.0002 + car.throttle * 0.001), 0.0)
	var shown := is_visible_in_tree()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if shown:
		face.queue_redraw()

func _say(t: String, at: Vector2, size_px: int, color := Color.WHITE) -> void:
	face.draw_string(ThemeDB.fallback_font, at - Vector2(100, 0), t, HORIZONTAL_ALIGNMENT_CENTER, 200, size_px, color)

func _arc(p: Vector2, value: float, color: Color) -> void:
	face.draw_arc(p, 62, PI * 0.75, PI * 2.25, 40, Color(1, 1, 1, 0.15), 9)
	face.draw_arc(p, 62, PI * 0.75, PI * (0.75 + 1.5 * clampf(value, 0.0, 1.0)), 40, color, 9)

func _paint() -> void:
	var cyan := Color(0.3, 0.85, 1.0)
	var k = car.cockpit
	var kmh := car.linear_velocity.length() * 3.6
	face.draw_rect(Rect2(0, 0, 480, 200), Color(0.03, 0.05, 0.08))
	_arc(Vector2(84, 100), kmh / 220.0, cyan)
	_say("%d" % roundi(kmh), Vector2(84, 112), 40)
	_say("km/h", Vector2(84, 140), 16, cyan)
	_arc(Vector2(396, 100), k.rpm / 7000.0, Color(1.0, 0.35, 0.3) if k.rpm > 5500 else cyan)
	_say("%.1f" % (k.rpm / 1000.0), Vector2(396, 112), 38)
	_say("x1000 rpm", Vector2(396, 140), 14, cyan)
	_say(k.gear, Vector2(240, 82), 72)
	_say("WHEEL %d°" % roundi(rad_to_deg(car.steering * 4.0)), Vector2(240, 122), 20)
	face.draw_rect(Rect2(180, 150, 120, 12), Color(1, 1, 1, 0.15))
	face.draw_rect(Rect2(180, 150, 120 * fuel, 12), Color(1.0, 0.6, 0.15) if fuel < 0.2 else Color(0.3, 0.9, 0.5))
	_say("FUEL %d%%" % roundi(fuel * 100.0), Vector2(240, 188), 18)
