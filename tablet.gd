extends Control
# pop-up infotainment panel: map, YouTube, settings

var car: VehicleBody3D
var rear
var hud
var open := false
var tab := 1

func _shown() -> bool:
	return open and hud.interior and not rear.view.visible

func _panel() -> Rect2:
	return Rect2(get_viewport_rect().size.x - 500, 110, 470, 250)

func _close() -> Rect2:
	return Rect2(_panel().end.x - 56, _panel().position.y + 6, 50, 50)

func _button() -> Rect2:
	return Rect2(_panel().position + Vector2(120, 140), Vector2(310, 70))

func link_rect() -> Rect2:
	return _button() if _shown() and tab == 1 else Rect2()

func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch and e.pressed and _shown() and _panel().has_point(e.position)):
		return
	var p: Vector2 = e.position - _panel().position
	if _close().has_point(e.position):
		open = false
	elif p.x < 80:
		tab = clampi(int(p.y / 83.0), 0, 2)
	elif _button().has_point(e.position):
		if tab == 1 and not OS.has_feature("web"):
			OS.shell_open("https://www.youtube.com")
		elif tab == 2:
			hud.quality_pressed.emit()
	get_viewport().set_input_as_handled()

func _process(_d: float) -> void:
	queue_redraw()

func _box(r: Rect2, color: Color, radius := 18) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	draw_style_box(s, r)

func _label(t: String, center: Vector2, size: int) -> void:
	draw_string(ThemeDB.fallback_font, center + Vector2(-160, size / 3.0), t, HORIZONTAL_ALIGNMENT_CENTER, 320, size)

func _draw() -> void:
	if not _shown():
		return
	var r := _panel()
	var o := r.position
	_box(r, Color(0.07, 0.09, 0.12, 0.95))
	var names := ["MAP", "YouTube", "SET"]
	for i in 3:
		var b := Rect2(o + Vector2(8, 8 + i * 80), Vector2(70, 72))
		_box(b, Color(0.15, 0.45, 0.8) if i == tab else Color(0.16, 0.19, 0.24), 12)
		_label(names[i], b.get_center(), 16)
	_box(_close(), Color(0.3, 0.32, 0.36), 25)
	_label("X", _close().get_center(), 26)
	if tab == 0:
		var mid := o + Vector2(260, 125)
		for i in 6:
			var k := (-150.0 + i * 60.0) * 0.7
			draw_line(mid + Vector2(k, -105), mid + Vector2(k, 105), Color(0.4, 0.45, 0.52), 5)
			draw_line(mid + Vector2(-105, k), mid + Vector2(105, k), Color(0.4, 0.45, 0.52), 5)
		var pos := mid - Vector2(car.global_position.x, car.global_position.z) * 0.7
		var f := -Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
		var side := f.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([pos + f * 13.0, pos - f * 8.0 + side, pos - f * 8.0 - side]), Color(0.2, 0.8, 1.0))
		return
	_label("YouTube" if tab == 1 else "Settings", o + Vector2(275, 55), 30)
	_label("Opens in your browser" if tab == 1 else "No game audio yet", o + Vector2(275, 105), 18)
	_box(_button(), Color(0.8, 0.05, 0.05) if tab == 1 else Color(0.2, 0.4, 0.6))
	_label("Open YouTube" if tab == 1 else "Graphics: " + hud.quality_name, _button().get_center(), 26)
