extends Control
# pop-up infotainment window: map, YouTube, settings

var car: VehicleBody3D
var main: Node3D
var open := false
var tab := 0  # 0 map, 1 YouTube, 2 settings
var runtime
var web_shown := false

func setup(c: VehicleBody3D, m: Node3D) -> void:
	car = c
	main = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if OS.has_feature("android") and Engine.has_singleton("AndroidRuntime"):
		runtime = Engine.get_singleton("AndroidRuntime")

func _window() -> Rect2:  # above H-BRAKE, right of the cluster
	return Rect2(250, 105, get_viewport_rect().size.x - 650, 405)  # clear of the pedals

func _icon(i: int) -> Rect2:
	return Rect2(_window().position + Vector2(8, 8 + i * 59), Vector2(64, 54))

func _button() -> Rect2:
	return Rect2(_window().position + Vector2(170, 90), Vector2(260, 80))

func _shown() -> bool:
	return open and main.hud.interior and not main.rear.view.visible

func link_rect() -> Rect2:  # where a tap means "open YouTube"
	return _button() if _shown() and tab == 1 else Rect2()

func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch and e.pressed):
		return
	if not _shown():
		if not open and car.cockpit.youtube_rect().grow(12).has_point(e.position):
			open = true
			tab = 1
		return
	for i in 3:
		if _icon(i).has_point(e.position):
			tab = i
	if _icon(3).has_point(e.position):
		open = false
	if tab == 2 and _button().has_point(e.position):
		main._set_quality((main.quality + 1) % 3)

func _process(_d: float) -> void:
	var want: bool = runtime != null and _shown() and tab == 1
	if want != web_shown:
		web_shown = want
		var view = JavaClassWrapper.wrap("com.example.metrocity.Web")  # Web.java
		if view == null:
			return
		if want:
			var k := Vector2(DisplayServer.window_get_size()) / get_viewport_rect().size
			var w := _window()
			var p := (w.position + Vector2(82, 10)) * k
			var size_px := (w.size - Vector2(92, 20)) * k
			view.show(runtime.getActivity(), int(p.x), int(p.y), int(size_px.x), int(size_px.y))
		else:
			view.hide(runtime.getActivity())
	queue_redraw()

func _box(r: Rect2, color: Color, radius: int) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.border_color = Color(1, 1, 1, 0.18)
	b.set_border_width_all(1)
	draw_style_box(b, r)

func _say(t: String, center: Vector2, size: int) -> void:
	draw_string(ThemeDB.fallback_font, center + Vector2(-150, size * 0.35), t, HORIZONTAL_ALIGNMENT_CENTER, 300, size)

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
		var area := Rect2(w.position + Vector2(180, 12), Vector2(226, 226))
		_box(area, Color(0.13, 0.15, 0.18), 6)
		for i in 6:
			var p := i / 5.0 * 210.0 + 8.0
			draw_line(area.position + Vector2(p, 8), area.position + Vector2(p, 218), Color(0.55, 0.57, 0.6), 5)
			draw_line(area.position + Vector2(8, p), area.position + Vector2(218, p), Color(0.55, 0.57, 0.6), 5)
		var g := car.global_position
		var me := area.get_center() - Vector2(g.x, g.z) * 0.7  # north is +Z
		var f := -Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
		draw_colored_polygon(PackedVector2Array([me + f * 11, me - f * 7 + f.orthogonal() * 7, me - f * 7 - f.orthogonal() * 7]), Color(0.2, 0.8, 1.0))
	elif tab == 1:
		_say("Opens in your browser" if OS.has_feature("web") else "YouTube", w.position + Vector2(300, 55), 20)
		_box(_button(), Color(0.85, 0.03, 0.03), 18)
		_say("Open YouTube" if OS.has_feature("web") else "Loading...", _button().get_center(), 28)
	else:
		_say("Graphics quality", w.position + Vector2(300, 55), 20)
		_box(_button(), Color(0.16, 0.18, 0.23), 18)
		_say(main.hud.quality_name, _button().get_center(), 30)
