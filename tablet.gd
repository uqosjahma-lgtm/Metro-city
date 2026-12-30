extends Control

var main = null
var car: VehicleBody3D = null
var runtime = null
var open := false
var tab := 0
var pip := false
var web_state := 0

func _ready() -> void:
	if main == null:
		main = get_tree().current_scene
	if car == null and main != null and "car" in main:
		car = main.car
	if OS.has_feature("android") and Engine.has_singleton("GodotApp"):
		runtime = Engine.get_singleton("GodotApp")

func _shown() -> bool:
	return open

func _window() -> Rect2:
	var vs := get_viewport_rect().size
	var w := minf(560.0, vs.x * 0.78)
	var h := minf(300.0, vs.y * 0.78)
	return Rect2((vs.x - w) * 0.5, (vs.y - h) * 0.5, w, h)

func _icon(i: int) -> Rect2:
	var w := _window()
	var gap := 8.0
	var iw := (w.size.x - 24.0 - gap * 3.0) / 4.0
	return Rect2(w.position + Vector2(12.0 + i * (iw + gap), 10.0), Vector2(iw, 42.0))

func _button() -> Rect2:
	var w := _window()
	var bw := 200.0
	var bh := 62.0
	return Rect2(w.position + Vector2((w.size.x - bw) * 0.5, w.size.y - bh - 26.0), Vector2(bw, bh))

func _screen() -> Rect2:
	return Rect2(get_viewport_rect().size.x - 500, 108, 470, 250)

func _mini(i: int) -> Rect2:
	return Rect2(_screen().position + Vector2(-64, i * 62), Vector2(56, 54))

func _open_youtube() -> void:
	OS.shell_open("https://www.youtube.com")
	open = false
	queue_redraw()

func _process(_d: float) -> void:
	web_state = 0
	queue_redraw()

func _input(e: InputEvent) -> void:
	if not _shown():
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

	if _icon(3).has_point(pos):
		open = false
		tab = 0
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	if _icon(0).has_point(pos):
		tab = 0
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	if _icon(1).has_point(pos):
		tab = 1
		_open_youtube()
		get_viewport().set_input_as_handled()
		return

	if _icon(2).has_point(pos):
		tab = 2
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	if tab == 1 and _button().has_point(pos):
		_open_youtube()
		get_viewport().set_input_as_handled()
		return

	if tab == 2 and _button().has_point(pos):
		if main != null and "quality" in main and main.has_method("_set_quality"):
			main._set_quality((main.quality + 1) % 3)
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
	if not _shown():
		return

	var w := _window()
	_box(w, Color(0.06, 0.07, 0.1, 0.94), 22)

	var names := ["MAP", "YouTube", "SET", "X"]
	for i in 4:
		_box(_icon(i), Color(0.2, 0.45, 0.8) if i == tab else Color(0.16, 0.18, 0.23), 12)
		_say(names[i], _icon(i).get_center(), 14 if i < 3 else 24)

	if tab == 0:
		var area := Rect2(w.position + Vector2(12, 64), Vector2(w.size.x - 24, w.size.y - 78))
		_box(area, Color(0.13, 0.15, 0.18), 6)
		for i in 6:
			var p := i / 5.0 * (area.size.x - 16.0) + 8.0
			draw_line(area.position + Vector2(p, 8), area.position + Vector2(p, area.size.y - 8), Color(0.55, 0.57, 0.6), 1.0)
			draw_line(area.position + Vector2(8, p), area.position + Vector2(area.size.x - 8, p), Color(0.55, 0.57, 0.6), 1.0)
		if car != null:
			var g := car.global_position
			var me := area.get_center() - Vector2(g.x, g.z) * 0.7
			var f := -Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
			draw_colored_polygon(PackedVector2Array([
				me + f * 11,
				me - f * 7 + f.orthogonal() * 7,
				me - f * 7 - f.orthogonal() * 7
			]), Color(0.95, 0.35, 0.25))
	elif tab == 1:
		_say("YouTube", w.position + Vector2(w.size.x * 0.5, 92), 24)
		_box(_button(), Color(0.85, 0.03, 0.03), 18)
		_say("Open YouTube", _button().get_center(), 26)
	else:
		_say("Graphics quality", w.position + Vector2(w.size.x * 0.5, 92), 22)
		_box(_button(), Color(0.16, 0.18, 0.23), 18)
		var qname := "Normal"
		if main != null and main.hud != null and "quality_name" in main.hud:
			qname = str(main.hud.quality_name)
		_say(qname, _button().get_center(), 28)
		
