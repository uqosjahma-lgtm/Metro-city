extends Control

signal camera_pressed
signal quality_pressed
signal rev_pressed
var interior := false
var yt_rect := Rect2()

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
		"yt": Rect2(yt_rect.position - Vector2(30, 0), yt_rect.size) if not OS.has_feature("web") else Rect2(), "gfx": Rect2(s.x - 300, 20, 130, 80)}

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
			if id == "yt": OS.shell_open("https://www.youtube.com")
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
	var labels := {"left": "<", "right": ">", "gas": "GAS", "brake": "BRAKE", "hand": "H-BRAKE", "cam": "CAM", "rev": "REV", "yt": "YouTube", "gfx": quality_name}
	var r := _rects()
	draw_set_transform(Vector2(30, 0))
	for id in r:
		if not r[id].has_area() or id == "yt":
			continue
		draw_rect(r[id], Color(0, 0, 0, 0.65 if id in fingers.values() else 0.35))
		draw_string(font, r[id].position + Vector2(0, r[id].size.y / 2 + 12), labels[id], HORIZONTAL_ALIGNMENT_CENTER, r[id].size.x, 32)
	draw_string(font, Vector2(30, 100), "Jaecoo J8 model by vinishows-1753d1 (Sketchfab), CC BY 4.0, modified", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, Vector2(30, 60), "%d km/h" % speed, HORIZONTAL_ALIGNMENT_LEFT, -1, 44)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		fingers.clear()  # no stuck pedals after a call or app switch
