extends Control

signal camera_pressed
signal quality_pressed
signal rev_pressed
signal car_pressed
var car_name := ""
var readout := []  # [km/h, gear, rpm] for cars without our cluster
var interior := false
var look := Vector2.ZERO  # driver head: yaw, pitch
var rev_on := false

var speed := 0.0
var quality_name := ""
var fingers := {}  # finger index -> button id

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _rects() -> Dictionary:
	var s := get_viewport_rect().size - Vector2(60, 0)  # side margin for notches
	return {
		"left": Rect2(40, s.y - 200, 160, 160), "right": Rect2(230, s.y - 200, 160, 160),
		"gas": Rect2(s.x - 200, s.y - 260, 160, 220), "brake": Rect2(s.x - 390, s.y - 200, 160, 160),
		"hand": Rect2(s.x - 390, s.y - 350, 160, 120),
		"cam": Rect2(s.x - 150, 20, 130, 80), "rev": Rect2(s.x - 450, 20, 130, 80), "view": Rect2(s.x - 600, 20, 130, 80) if look != Vector2.ZERO else Rect2(),
		"car": Rect2(s.x - 750, 20, 130, 80),
		"gfx": Rect2(s.x - 300, 20, 130, 80)}

func _hit(p: Vector2) -> String:
	var r := _rects()
	p.x -= 30
	for id in r:
		if r[id].has_area() and r[id].grow(5).has_point(p):
			return id
	return ""

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			var id := _hit(e.position)
			fingers[e.index] = id if id != "" else "look"
			if id == "cam" or id == "view": look = Vector2.ZERO
			if id == "cam": camera_pressed.emit()
			if id == "rev": rev_pressed.emit()
			if id == "gfx": quality_pressed.emit()
			if id == "car": car_pressed.emit()
		else:
			fingers.erase(e.index)
	elif e is InputEventScreenDrag:
		var old: String = fingers.get(e.index, "")
		if old == "look":
			look.x = clampf(look.x - e.relative.x * 0.004, -1.9, 1.9)
			look.y = clampf(look.y - e.relative.y * 0.003, -0.6, 0.5)
		elif old in ["left", "right"] and _rects()[old].grow(60).has_point(e.position - Vector2(30, 0)):
			pass  # a small thumb slip keeps steering
		else:
			fingers[e.index] = _hit(e.position)

func held(id: String) -> bool:
	var key: int = {"left": KEY_LEFT, "right": KEY_RIGHT, "gas": KEY_UP, "brake": KEY_DOWN, "hand": KEY_SPACE}[id]
	return id in fingers.values() or Input.is_key_pressed(key)

func steer() -> float:
	return float(held("left")) - float(held("right"))

func _process(_d: float) -> void:
	queue_redraw()

func _poly(o: Vector2, pts: Array, color: Color) -> void:
	var out := PackedVector2Array()
	for p in pts:
		out.append(o + p)
	draw_colored_polygon(out, color)

func _draw() -> void:  # frosted-glass buttons with icons
	var font := ThemeDB.fallback_font
	var r := _rects()
	for id in r:
		if not r[id].has_area():
			continue
		var down: bool = id in fingers.values() or (id == "rev" and rev_on)
		var glow := Color(0.3, 0.8, 1.0)
		if id in ["brake", "hand"]:
			glow = Color(1.0, 0.25, 0.2)
		elif id == "rev":
			glow = Color(1.0, 0.7, 0.15)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.05, 0.07, 0.11, 0.55)
		if down:
			box.bg_color = Color(glow.r * 0.3, glow.g * 0.3, glow.b * 0.3, 0.7)
		box.set_corner_radius_all(26)
		box.set_border_width_all(2)
		box.border_color = glow if down else Color(1, 1, 1, 0.3)
		box.shadow_color = Color(glow.r, glow.g, glow.b, 0.45) if down else Color(0, 0, 0, 0.4)
		box.shadow_size = 12 if down else 7
		var shift := Vector2(30, 5 if down else 0)
		draw_set_transform(shift)
		draw_style_box(box, r[id])
		var o: Vector2 = r[id].get_center()
		var ink := glow if down else Color(0.93, 0.95, 1.0)
		var label := ""
		match id:
			"left":
				_poly(o, [Vector2(-32, 0), Vector2(18, -38), Vector2(18, 38)], ink)
			"right":
				_poly(o, [Vector2(32, 0), Vector2(-18, -38), Vector2(-18, 38)], ink)
			"gas":  # tall ribbed pedal
				_poly(o, [Vector2(-26, -70), Vector2(26, -70), Vector2(36, 55), Vector2(-36, 55)], ink)
				for i in 5:
					draw_line(o + Vector2(-20, -50 + i * 22), o + Vector2(20, -50 + i * 22), Color(0, 0, 0, 0.6), 7)
				label = "GAS"
			"brake":
				_poly(o, [Vector2(-52, -42), Vector2(52, -42), Vector2(44, 18), Vector2(-44, 18)], ink)
				for i in 3:
					draw_line(o + Vector2(-36, -27 + i * 16), o + Vector2(36, -27 + i * 16), Color(0, 0, 0, 0.6), 6)
				label = "BRAKE"
			"hand":
				draw_arc(o + Vector2(0, -14), 25, 0, TAU, 32, ink, 4)
				draw_string(font, o + Vector2(-20, -3), "P", HORIZONTAL_ALIGNMENT_CENTER, 40, 32, ink)
				label = "H-BRAKE"
			"cam":
				draw_rect(Rect2(o + Vector2(-24, -22), Vector2(48, 30)), ink, false, 3)
				draw_circle(o + Vector2(0, -7), 8, ink)
				label = "CAM"
			"rev":
				draw_string(font, o + Vector2(-20, 4), "R", HORIZONTAL_ALIGNMENT_CENTER, 40, 36, ink)
				label = "REV"
			"view":
				draw_arc(o + Vector2(0, -10), 16, 0.5, TAU - 0.5, 24, ink, 4)
				label = "RESET"
			"car":
				draw_rect(Rect2(o + Vector2(-28, -14), Vector2(56, 16)), ink)
				draw_circle(o + Vector2(-16, 4), 7, ink)
				draw_circle(o + Vector2(16, 4), 7, ink)
				label = car_name
			"gfx":
				for i in 3:
					draw_rect(Rect2(o + Vector2(-20 + i * 15, -i * 10), Vector2(10, 8 + i * 10)), ink)
				label = quality_name
		if label != "":
			draw_string(font, Vector2(r[id].position.x, r[id].end.y - 9), label, HORIZONTAL_ALIGNMENT_CENTER, r[id].size.x, 20, ink)
	draw_set_transform(Vector2.ZERO)
	if not readout.is_empty():
		var c := Vector2(get_viewport_rect().size.x * 0.5, get_viewport_rect().size.y * 0.36)
		draw_string_outline(font, c + Vector2(-100, 0), str(readout[0]), HORIZONTAL_ALIGNMENT_CENTER, 200, 56, 8, Color(0, 0, 0, 0.8))
		draw_string(font, c + Vector2(-100, 0), str(readout[0]), HORIZONTAL_ALIGNMENT_CENTER, 200, 56)
		var line := "km/h   %s   %d rpm" % [readout[1], readout[2]]
		draw_string_outline(font, c + Vector2(-150, 26), line, HORIZONTAL_ALIGNMENT_CENTER, 300, 20, 6, Color(0, 0, 0, 0.8))
		draw_string(font, c + Vector2(-150, 26), line, HORIZONTAL_ALIGNMENT_CENTER, 300, 20, Color(0.4, 0.85, 1.0))
		draw_rect(Rect2(c + Vector2(140, -40), Vector2(90, 60)), Color(0.8, 0.04, 0.04, 0.85))
		_poly(c + Vector2(185, -10), [Vector2(-10, -13), Vector2(14, 0), Vector2(-10, 13)], Color.WHITE)
	draw_string(font, Vector2(30, 100), "Jaecoo J8 model by vinishows-1753d1 (Sketchfab), CC BY 4.0, modified", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, Vector2(30, 60), "%d km/h" % speed, HORIZONTAL_ALIGNMENT_LEFT, -1, 44)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		fingers.clear()  # no stuck pedals after a call or app switch
