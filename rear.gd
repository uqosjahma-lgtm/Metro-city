extends Control
# reverse camera inset with steering-dependent guide lines

# rear camera looks backwards -> one horizontal flip for the 2D inset
const MIRROR_FLIP := true

var car: VehicleBody3D
var vp := SubViewport.new()
var cam := Camera3D.new()
var view := TextureRect.new()
var lines := Control.new()
var manual := false

func setup(c: VehicleBody3D) -> void:
	car = c
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp.size = Vector2i(420, 236)
	add_child(vp)
	cam.fov = 80.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vp.add_child(cam)
	cam.current = true
	view.texture = vp.get_texture()
	view.flip_h = MIRROR_FLIP
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.draw.connect(_draw_lines)
	add_child(lines)

func get_rear_rect() -> Rect2:
	return Rect2(view.position, view.size)

func _process(_d: float) -> void:
	var v := car.linear_velocity.dot(car.global_basis.z)
	if v > 1.0:
		manual = false
	var on := v < -0.3 or (manual and v < 0.5)
	view.visible = on
	lines.visible = on
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if car.cockpit != null:
		car.cockpit.show_rear(vp.get_texture() if on else null)
	if not on:
		return
	var t := car.get_global_transform_interpolated()
	cam.global_position = t * Vector3(0.0, 1.0, -2.55)
	cam.look_at(t * Vector3(0, 0.1, -6.0))
	view.position = Vector2((get_viewport_rect().size.x - 420) / 2.0, 110)
	lines.position = view.position
	lines.queue_redraw()

func _draw_lines() -> void:
	var colors := [Color.RED, Color.YELLOW, Color.GREEN]
	for side in [-1.0, 1.0]:
		var prev := Vector2(210 + side * 160, 232)
		for i in range(1, 4):
			var k := i / 3.0
			var p := Vector2(210 + side * (160 - 95 * k) - car.steering * 260.0 * k * k, 232 - 130 * k)
			lines.draw_line(prev, p, colors[i - 1], 4.0)
			lines.draw_line(p, p - Vector2(side * 24, 0), colors[i - 1], 4.0)
			prev = p
