extends Control
# glass HUD: top cluster with mini map, top bar, pedals

signal camera_pressed
signal quality_pressed
signal rev_pressed
signal car_pressed
signal time_pressed(t: int)
signal lights_pressed
signal traffic_pressed

const CYAN := Color(0.3, 0.85, 1.0)
const RED := Color(1.0, 0.3, 0.3)
var car: VehicleBody3D
var speed := 0.0
var quality_name := ""
var car_name := ""
var lights_name := "AUTO"
var traffic_name := ""
var time := 2
var fingers := {}  # finger index -> button id
var interior := false
var rev_on := false
var readout := []
var look := Vector2.ZERO

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _rects() -> Dictionary:
	var s := get_viewport_rect().size
	return {
		"left": Rect2(40, s.y - 200, 170, 170), "right": Rect2(232, s.y - 200, 170, 170),
		"gas": Rect2(s.x - 170, s.y - 290, 140, 260), "brake": Rect2(s.x - 380, s.y - 160, 190, 130),
		"hand": Rect2(s.x - 330, s.y - 320, 130, 130), "rev": Rect2(s.x - 170, s.y - 370, 140, 64),
		"reset": Rect2(30, 16, 130, 60), "lights": Rect2(170, 16, 150, 60),
		"car": Rect2(30, 86, 150, 56), "traffic": Rect2(30, 150, 150, 56),
		"t0": Rect2(s.x - 434, 16, 64, 60), "t1": Rect2(s.x - 366, 16, 64, 60), "t2": Rect2(s.x - 298, 16, 64, 60),
		"cam": Rect2(s.x - 224, 16, 90, 60), "gfx": Rect2(s.x - 124, 16, 94, 60)}

func _hit(p: Vector2) -> String:
	var r := _rects()
	for id in r:
		if r[id].grow(3).has_point(p):
			return id
	return ""

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if not e.pressed:
			fingers.erase(e.index)
			return
		var id := _hit(e.position)
		fingers[e.index] = id if id != "" else "look"
		match id:
			"cam":
				look = Vector2.ZERO
				camera_pressed.emit()
			"reset": look = Vector2.ZERO
			"gfx": quality_pressed.emit()
			"rev": rev_pressed.emit()
			"car": car_pressed.emit()
			"lights": lights_pressed.emit()
			"traffic": traffic_pressed.emit()
			"t0", "t1", "t2": time_pressed.emit(int(id.substr(1)))
	elif e is InputEventScreenDrag:
		var old: String = fingers.get(e.index, "")
		if old == "look":
			look.x = clampf(look.x - e.relative.x * 0.004, -1.9, 1.9)
			look.y = clampf(look.y - e.relative.y * 0.003, -0.6, 0.5)
		elif old in ["left", "right"] and _rects()[old].grow(60).has_point(e.position):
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

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		fingers.clear()

func _glass(r: Rect2, glow: Color, on: bool, radius := 18) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(glow.r * 0.3, glow.g * 0.3, glow.b * 0.3, 0.7) if on else Color(0.08, 0.11, 0.16, 0.5)
	b.set_corner_radius_all(radius)
	b.set_border_width_all(2)
	b.border_color = glow if on else Color(glow.r, glow.g, glow.b, 0.5)
	b.shadow_color = Color(glow.r, glow.g, glow.b, 0.45 if on else 0.15)
	b.shadow_size = 14 if on else 7
	draw_style_box(b, r)

func _say(t: String, at: Vector2, size_px: int, color := Color.WHITE) -> void:
	draw_string(ThemeDB.fallback_font, at + Vector2(-100, size_px * 0.35), t, HORIZONTAL_ALIGNMENT_CENTER, 200, size_px, color)

func _draw() -> void:
	var r := _rects()
	for id in r:
		var on: bool = id in fingers.values() or (id == "rev" and rev_on) or id == "t%d" % time
		var glow := CYAN
		if id in ["brake", "hand"]:
			glow = RED
		elif id in ["rev", "t1"]:
			glow = Color(1.0, 0.65, 0.2)
		var box: Rect2 = r[id]
		if on and not id.begins_with("t"):
			box.position.y += 4
		var o := box.get_center()
		_glass(box, glow, on, 65 if id == "hand" else (40 if id in ["left", "right"] else 18))
		match id:
			"left", "right":
				var d := -1.0 if id == "left" else 1.0
				draw_polyline(PackedVector2Array([o + Vector2(-18 * d, -40), o + Vector2(22 * d, 0), o + Vector2(-18 * d, 40)]), Color.WHITE, 14.0, true)
			"gas":
				for i in 8:
					var lit := on and i > 1
					draw_rect(Rect2(o + Vector2(-42, -105 + i * 28), Vector2(84, 12)), CYAN if lit or i > 4 else Color(1, 1, 1, 0.2))
				_say("GAS", o + Vector2(0, -12), 26)
			"brake":
				for i in 2:
					draw_rect(Rect2(o + Vector2(-70, -46 + i * 80), Vector2(140, 12)), Color(1, 1, 1, 0.25))
				_say("BRAKE", o, 28)
			"hand":
				draw_arc(o, 34, 0, TAU, 32, Color.WHITE, 4)
				_say("P", o, 40)
			"rev": _say("R / REV", o, 24)
			"reset": _say("RESET", o, 22)
			"lights": _say("LIGHTS " + lights_name, o, 18)
			"car": _say(car_name, o, 18)
			"traffic": _say("TRAFFIC " + traffic_name, o, 16)
			"cam": _say("CAM", o, 22)
			"gfx": _say(quality_name, o, 20)
			"t0":
				draw_circle(o, 11, Color(1.0, 0.8, 0.2))
				for i in 8:
					var v := Vector2.from_angle(i * TAU / 8)
					draw_line(o + v * 15, o + v * 22, Color(1.0, 0.8, 0.2), 3)
			"t1":
				draw_arc(o + Vector2(0, 6), 14, PI, TAU, 16, Color(1.0, 0.55, 0.2), 8)
				draw_line(o + Vector2(-22, 12), o + Vector2(22, 12), Color(1.0, 0.55, 0.2), 3)
			"t2":
				draw_circle(o, 15, Color(0.7, 0.75, 1.0))
				draw_circle(o + Vector2(8, -6), 13, Color(0.1, 0.12, 0.2))
	_cluster()
	if not readout.is_empty():  # YouTube button for cars without our screen
		var v := get_viewport_rect().size
		var yt := Rect2(v.x * 0.5 + 140, v.y * 0.36 - 40, 90, 60)
		_glass(yt, RED, true)
		_say("YouTube", yt.get_center(), 18)
	_say("3D models: Sketchfab creators (CC BY / BY-NC) · Jaecoo: vinishows-1753d1", Vector2(get_viewport_rect().size.x / 2, get_viewport_rect().size.y - 10), 7)

func _cluster() -> void:
	if car == null:
		return
	var k = car.cockpit
	var c := Vector2(get_viewport_rect().size.x / 2, 74)
	_glass(Rect2(c + Vector2(-190, -66), Vector2(380, 132)), CYAN, false, 60)
	draw_arc(c, 60, PI * 0.75, PI * 2.25, 40, Color(1, 1, 1, 0.2), 7)
	draw_arc(c, 60, PI * 0.75, PI * (0.75 + 1.5 * clampf(k.rpm / 7000.0, 0, 1)), 40, RED if k.rpm > 5500 else CYAN, 7)
	_say("%d" % roundi(speed), c + Vector2(0, -8), 40)
	_say("km/h", c + Vector2(0, 20), 14, CYAN)
	_say(k.gear, c + Vector2(0, 46), 22)
	_say("%.1f" % (k.rpm / 1000.0), c + Vector2(-125, -12), 30)
	_say("x1000 rpm", c + Vector2(-125, 18), 13, CYAN)
	_say(car_name, c + Vector2(-120, 42), 13)
	var m := c + Vector2(125, 0)
	draw_circle(m, 52, Color(0.05, 0.08, 0.12, 0.8))
	var at := car.global_position
	for i in 6:  # roads every 60 m
		var road := -150.0 + i * 60.0
		var dx := (at.x - road) * 0.5
		var dz := (at.z - road) * 0.5
		if absf(dx) < 46:
			draw_line(m + Vector2(dx, -26), m + Vector2(dx, 26), Color(1, 1, 1, 0.4), 3)
		if absf(dz) < 46:
			draw_line(m + Vector2(-26, dz), m + Vector2(26, dz), Color(1, 1, 1, 0.4), 3)
	var f := -Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
	draw_colored_polygon(PackedVector2Array([m + f * 10, m - f * 7 + f.orthogonal() * 6, m - f * 7 - f.orthogonal() * 6]), CYAN)
