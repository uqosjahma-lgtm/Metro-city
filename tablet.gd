extends Control

signal youtube_requested(url: String)
signal pip_toggled(enabled: bool)

var main = null
var car: VehicleBody3D = null
var runtime = null

var open: bool = false
var tab: int = 0
var pip: bool = false
var web_state: int = 0 # 0: closed, 1: loading, 2: active
var linked_rect: Rect2 = Rect2()
var linked_url: String = ""

const YOUTUBE_URL := "https://www.youtube.com"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if main == null:
		main = get_tree().current_scene
	if car == null:
		var root := get_tree().current_scene
		if root != null:
			car = root.find_child("Car", true, false) as VehicleBody3D

# دوال احتياطية لو ملفات ثانية تنادي عليها
func setup(_m = null, _c = null, _r = null) -> void:
	if _m != null:
		main = _m
	if _c != null and _c is VehicleBody3D:
		car = _c
	if _r != null:
		runtime = _r

func link_rect(rect: Rect2, url: String = YOUTUBE_URL) -> void:
	linked_rect = rect
	if url != "":
		linked_url = url
	queue_redraw()

func toggle() -> void:
	open = not open
	if not open:
		pip = false
		web_state = 0
	queue_redraw()

func open_tab(t: int = 1) -> void:
	tab = clampi(t, 0, 2)
	open = true
	pip = false
	queue_redraw()

func minimize_to_pip() -> void:
	pip = not pip
	emit_signal("pip_toggled", pip)
	queue_redraw()

func _screen() -> Rect2:
	var vs := get_viewport_rect().size
	if pip:
		var pw := minf(260.0, vs.x * 0.42)
		var ph := minf(150.0, vs.y * 0.28)
		return Rect2(vs.x - pw - 16.0, vs.y - ph - 16.0, pw, ph)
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
	return Rect2(w.position + Vector2(w.size.x * 0.5 - 100.0, w.size.y - 88.0), Vector2(200.0, 62.0))

func _process(_d: float) -> void:
	if open or pip:
		queue_redraw()

func _input(e: InputEvent) -> void:
	if not open and not pip:
		return

	var pos := Vector2.ZERO
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		pos = mb.position
	elif e is InputEventScreenTouch:
		var st := e as InputEventScreenTouch
		if not st.pressed:
			return
		pos = st.position
	else:
		return

	var win := _screen()
	if not win.has_point(pos):
		return

	# زر الإغلاق X
	if _icon(3).has_point(pos):
		open = false
		pip = false
		web_state = 0
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	if pip:
		minimize_to_pip()
		get_viewport().set_input_as_handled()
		return

	# التبويبات
	for i in range(3):
		if _icon(i).has_point(pos):
			tab = i
			queue_redraw()
			get_viewport().set_input_as_handled()
			return

	# تبويب يوتيوب
	if tab == 1 and _button().has_point(pos):
		var target_url := linked_url if linked_url != "" else YOUTUBE_URL
		web_state = 1
		emit_signal("youtube_requested", target_url)
		var web_node := _find_webview_node()
		if web_node != null and web_node.has_method("load_url"):
			web_node.call("load_url", target_url)
			web_state = 2
		else:
			OS.shell_open(target_url)
			web_state = 0
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# زر تغيير الجرافيك
	if tab == 2 and _button().has_point(pos):
		if main != null and main.has_method("_set_quality"):
			var current_q := 0
			var q_val = main.get("quality")
			if q_val != null:
				current_q = int(q_val)
			main.call("_set_quality", (current_q + 1) % 3)
			queue_redraw()
			get_viewport().set_input_as_handled()
			return

func _find_webview_node() -> Node:
	var root := get_tree().current_scene
	if root == null:
		return null
	for n_name in ["WebView", "YouTubeWebView", "WryWebView"]:
		var found := root.find_child(n_name, true, false)
		if found != null:
			return found
	return null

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
	if not open and not pip:
		return

	var w := _screen()
	_box(w, Color(0.06, 0.07, 0.1, 0.94), 22 if not pip else 12)

	if pip:
		_say("YouTube PiP", w.get_center(), 20)
		return

	var names := ["MAP", "YouTube", "SET", "X"]
	for i in range(4):
		_box(_icon(i), Color(0.2, 0.45, 0.8) if i == tab else Color(0.16, 0.18, 0.23), 12)
		_say(names[i], _icon(i).get_center(), 14 if i < 3 else 24)

	if tab == 0:
		var area := Rect2(w.position + Vector2(12, 64), Vector2(w.size.x - 24, w.size.y - 78))
		_box(area, Color(0.13, 0.15, 0.18), 6)
		for i in range(6):
			var p := i / 5.0 * (area.size.x - 16.0) + 8.0
			draw_line(area.position + Vector2(p, 8), area.position + Vector2(p, area.size.y - 8), Color(0.55, 0.57, 0.6))
			draw_line(area.position + Vector2(8, p), area.position + Vector2(area.size.x - 8, p), Color(0.55, 0.57, 0.6))
		if car != null:
			var g := car.global_position
			var me := area.get_center() + Vector2(g.x, g.z) * 0.7
			var f := -Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
			draw_colored_polygon(PackedVector2Array([
				me + f * 11.0,
				me - f * 7.0 + f.orthogonal() * 7.0,
				me - f * 7.0 - f.orthogonal() * 7.0
			]), Color(0.95, 0.35, 0.25))
	elif tab == 1:
		var status := "YouTube" if web_state == 0 else ("Loading..." if web_state == 1 else "Playing")
		_say(status, w.position + Vector2(w.size.x * 0.5, 92), 24)
		_box(_button(), Color(0.85, 0.03, 0.03), 18)
		_say("Open YouTube", _button().get_center(), 26)
	else:
		_say("Graphics quality", w.position + Vector2(w.size.x * 0.5, 92), 22)
		_box(_button(), Color(0.16, 0.18, 0.23), 18)
		var qname := "Normal"
		if main != null:
			var hud = main.get("hud")
			if hud != null and hud.get("quality_name") != null:
				qname = str(hud.get("quality_name"))
		_say(qname, _button().get_center(), 28)

