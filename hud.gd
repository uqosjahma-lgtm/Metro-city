extends Control

signal camera_pressed
signal quality_pressed
signal rev_pressed
var interior := false
var yt_rect := Rect2()
var rev_on := false
signal yt_pressed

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
		"cam": Rect2(s.x - 150, 20, 130, 80), "rev": Rect2(s.x - 450, 20, 130, 80),
		"yt": Rect2(yt_rect.position - Vector2(30, 0), yt_rect.size), "gfx": Rect2(s.x - 300, 20, 130, 80)}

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
			fingers[e.index] = id
			if id == "cam": camera_pressed.emit()
			if id == "rev": rev_pressed.emit()
			if id == "yt": yt_pressed.emit()
			if id == "gfx": quality_pressed.emit()
		else:
			fingers.erase(e.index)
	elif e is InputEventScreenDrag:
		fingers[e.index] = _hit(e.position)

func held(id: String) -> bool:
	var key: int = {"left": KEY_LEFT, "right": KEY_RIGHT, "gas": KEY_UP, "brake": KEY_DOWN, "hand": KEY_SPACE}[id]
	return id in fingers.values() or Input.is_key_pressed(key)

func steer() -> float:
	return float(held("left")) - float(held("right"))

func _process(_d: float) -> void:
	queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var r := _rects()
	draw_set_transform(Vector2(30, 0))
	for id in r:
		if not r[id].has_area() or id == "yt":
			continue
		var down: bool = id in fingers.values()
		var lit: bool = down or (id == "rev" and rev_on)
		var accent := Color(1.0, 0.25, 0.2) if id in ["brake", "hand"] else (Color(0.25, 0.9, 0.5) if id == "gas" else Color(0.35, 0.7, 1.0))
		var box: Rect2 = r[id]
		if down:
			box.position.y += 4
		var s := StyleBoxFlat.new()
		s.bg_color = Color(accent, 0.35) if lit else Color(0.08, 0.1, 0.14, 0.45)
		s.set_corner_radius_all(26)
		s.set_border_width_all(2)
		s.border_color = accent if lit else Color(1, 1, 1, 0.28)
		s.shadow_color = Color(accent, 0.4) if lit else Color(0, 0, 0, 0.3)
		s.shadow_size = 12
		draw_style_box(s, box)
		_icon(id, box.get_center(), font)
	draw_set_transform(Vector2.ZERO)
	draw_string(font, Vector2(30, 100), "Jaecoo J8 model by vinishows-1753d1 (Sketchfab), CC BY 4.0, modified", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, Vector2(30, 60), "%d km/h" % speed, HORIZONTAL_ALIGNMENT_LEFT, -1, 44)

func _icon(id: String, c: Vector2, font: Font) -> void:
	var w := Color(0.94, 0.96, 1.0)
	match id:
		"left", "right":
			var d := -1.0 if id == "left" else 1.0
			draw_polyline(PackedVector2Array([c + Vector2(-16 * d, -34), c + Vector2(20 * d, 0), c + Vector2(-16 * d, 34)]), w, 12, true)
		"gas", "brake":
			var size := Vector2(56, 130) if id == "gas" else Vector2(100, 70)
			draw_rect(Rect2(c - size / 2 - Vector2(0, 12), size), w, false, 4)
			for i in range(1, 5):
				var y := c.y - 12 - size.y / 2 + size.y * i / 5.0
				draw_line(Vector2(c.x - size.x / 2 + 9, y), Vector2(c.x + size.x / 2 - 9, y), w, 5)
			draw_string(font, c + Vector2(-60, size.y / 2 + 14), id.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 120, 20, w)
		"hand":
			draw_arc(c, 26, 0, TAU, 32, w, 4, true)
			draw_arc(c, 40, PI * 0.75, PI * 1.25, 12, w, 4, true)
			draw_arc(c, 40, -PI * 0.25, PI * 0.25, 12, w, 4, true)
			draw_string(font, c + Vector2(-30, 12), "P", HORIZONTAL_ALIGNMENT_CENTER, 60, 34, w)
		"cam":
			draw_rect(Rect2(c + Vector2(-32, -18), Vector2(64, 40)), w, false, 4)
			draw_rect(Rect2(c + Vector2(-12, -27), Vector2(24, 9)), w)
			draw_arc(c + Vector2(0, 2), 12, 0, TAU, 24, w, 4, true)
		"rev":
			draw_arc(c, 27, 0, TAU, 32, w, 4, true)
			draw_string(font, c + Vector2(-30, 13), "R", HORIZONTAL_ALIGNMENT_CENTER, 60, 36, w)
		"gfx":
			draw_string(font, c + Vector2(-60, 10), quality_name, HORIZONTAL_ALIGNMENT_CENTER, 120, 28, w)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		fingers.clear()  # no stuck pedals after a call or app switch
