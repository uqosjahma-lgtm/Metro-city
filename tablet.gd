extends Control

var open := false
var tab := 0
var _car: VehicleBody3D = null

func _ready() -> void:
	# البحث عن السيارة بأمان دون افتراض وجودها
	_car = get_tree().current_scene.find_child("Car", true, false) as VehicleBody3D

func _screen() -> Rect2:
	var vs := get_viewport_rect().size
	var w := minf(560.0, vs.x * 0.78)
	var h := minf(300.0, vs.y * 0.78)
	return Rect2((vs.x - w) * 0.5, (vs.y - h) * 0.5, w, h)

func _icon(i: int) -> Rect2:
	var w := _screen()
	var gap := 8.0
	var iw := (w.size.x - 24.0 - gap * 3.0) / 4.0
	return Rect2(w.position + Vector2(12.0 + i * (iw + gap), 10.0), Vector2(iw, 42.0))

func _button() -> Rect2:
	var w := _screen()
	return Rect2(w.position + Vector2(w.size.x * 0.5 - 100.0, w.size.y - 88.0), Vector2(200, 62))

func _input(e: InputEvent) -> void:
	if not open:
		return
	var pos := Vector2.ZERO
	if e is InputEventMouseButton:
		if not e.pressed or e.button_index != MOUSE_BUTTON_LEFT:
			return
		pos = e.position
	elif e is InputEventScreenTouch:
		if not e.pressed:
			return
		pos = e.position
	else:
		return

	# زر الإغلاق X
	if _icon(3).has_point(pos):
		open = false
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# التبويبات
	if _icon(0).has_point(pos):
		tab = 0
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if _icon(1).has_point(pos):
		tab = 1
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if _icon(2).has_point(pos):
		tab = 2
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# زر فتح يوتيوب
	if tab == 1 and _button().has_point(pos):
		OS.shell_open("https://www.youtube.com")
		open = false
		queue_redraw()
		get_viewport().set_input_as_handled()

func _box(r: Rect2, color: Color, radius: int) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.border_color = Color(1, 1, 1, 0.18)
	b.set_border_width_all(1)
	draw_style_box(b, r)

func _say(t: String, center: Vector2, size: int) -> void:
	draw_string(ThemeDB.fallback_font, center + Vector2(-180, size * 0.35), t, HORIZONTAL_ALIGNMENT_CENTER, 360, size)

func _draw() -> void:
	if not open:
		return
	var w := _screen()
	_box(w, Color(0.06, 0.07, 0.1, 0.94), 22)
	var names := ["MAP", "YouTube", "SET", "X"]
	for i in 4:
		_box(_icon(i), Color(0.2, 0.45, 0.8) if i == tab else Color(0.16, 0.18, 0.23), 12)
		_say(names[i], _icon(i).get_center(), 14 if i < 3 else 24)

	if tab == 1:
		_say("YouTube", w.position + Vector2(w.size.x * 0.5, 92), 24)
		_box(_button(), Color(0.85, 0.03, 0.03), 18)
		_say("Open YouTube", _button().get_center(), 26)
