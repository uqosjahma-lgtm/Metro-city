extends Control

var car: VehicleBody3D
var main_node
var linked_rect := Rect2()
var is_open := false
var card_rect := Rect2()
var tab_rect := Rect2()

func setup(vehicle: VehicleBody3D, host = null) -> void:
	car = vehicle
	main_node = host
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	queue_redraw()

func link_rect(rect = Rect2()) -> Rect2:
	if rect == null:
		return get_tablet_rect()
	if rect is Control:
		linked_rect = (rect as Control).get_global_rect()
	elif rect is Rect2:
		linked_rect = rect
	queue_redraw()
	return get_tablet_rect()

func get_tablet_rect() -> Rect2:
	if linked_rect.has_area():
		return linked_rect
	if is_open and card_rect.has_area():
		return card_rect
	return Rect2()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		var pos: Vector2 = mb.position
		if is_open:
			if card_rect.has_point(pos):
				if OS.has_feature("web"):
					OS.shell_open("https://www.youtube.com")
				accept_event()
				return
			is_open = false
			linked_rect = Rect2()
			queue_redraw()
			accept_event()
		elif tab_rect.has_point(pos):
			is_open = true
			queue_redraw()
			accept_event()

func _draw() -> void:
	var vp: Vector2 = size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return

	var tab_w := 112.0
	var tab_h := 40.0
	tab_rect = Rect2(vp.x - tab_w - 16.0, 16.0, tab_w, tab_h)

	# زر فتح/إغلاق التابلت
	draw_rect(tab_rect, Color(0.10, 0.12, 0.16, 0.90), true)
	draw_rect(tab_rect, Color(0.45, 0.65, 0.95, 0.85), false, 2.0)

	if not is_open:
		card_rect = Rect2()
		linked_rect = Rect2()
		return

	var card_w := minf(360.0, vp.x - 40.0)
	var card_h := minf(210.0, vp.y - 110.0)
	var card_x := (vp.x - card_w) * 0.5
	var card_y := (vp.y - card_h) * 0.5
	card_rect = Rect2(card_x, card_y, card_w, card_h)

	# خلفية خفيفة للتابلت
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.0, 0.0, 0.45), true)

	# بطاقة يوتيوب داخل التابلت
	draw_rect(card_rect, Color(0.14, 0.15, 0.19, 0.98), true)
	draw_rect(card_rect, Color(0.90, 0.20, 0.22, 0.95), false, 2.5)

	var badge_rect := Rect2(card_x + 18.0, card_y + 18.0, 68.0, 44.0)
	draw_rect(badge_rect, Color(0.85, 0.12, 0.14, 1.0), true)

	var play_pts := PackedVector2Array([
		Vector2(badge_rect.position.x + 26.0, badge_rect.position.y + 12.0),
		Vector2(badge_rect.position.x + 26.0, badge_rect.position.y + 32.0),
		Vector2(badge_rect.position.x + 48.0, badge_rect.position.y + 22.0),
	])
	draw_colored_polygon(play_pts, Color.WHITE)

	linked_rect = card_rect

