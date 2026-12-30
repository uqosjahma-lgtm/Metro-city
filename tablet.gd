extends Control

signal youtube_state_changed(is_open: bool)

var car: VehicleBody3D
var main_node
var linked_rect := Rect2()

var is_open := false
var yt_open := false
var is_playing := false
var is_minimized := false
var selected_video := 0
var progress := 0.18

var tab_rect := Rect2()
var card_rect := Rect2()
var yt_card_rect := Rect2()
var yt_play_btn_rect := Rect2()
var yt_close_btn_rect := Rect2()
var yt_min_btn_rect := Rect2()
var yt_track_items: Array[Rect2] = []

const YT_TRACKS := [
	{"title": "Highway Radio Mix", "duration": "03:45"},
	{"title": "Night Drive Synth", "duration": "04:12"},
	{"title": "Metro City Beats", "duration": "02:58"},
]

func setup(vehicle: VehicleBody3D, host = null) -> void:
	car = vehicle
	main_node = host
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)
	queue_redraw()

func _sync_mouse_filter() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if (is_open or yt_open) else Control.MOUSE_FILTER_PASS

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
	if yt_open and yt_card_rect.has_area():
		return yt_card_rect
	if is_open and card_rect.has_area():
		return card_rect
	return Rect2()

func _process(delta: float) -> void:
	if yt_open and is_playing:
		progress += delta * 0.015
		if progress >= 1.0:
			progress = 0.0
			selected_video = (selected_video + 1) % YT_TRACKS.size()
		queue_redraw()

func _set_youtube_open(open: bool) -> void:
	yt_open = open
	if yt_open:
		is_open = true
		is_minimized = false
		is_playing = true
	else:
		is_playing = false
		is_minimized = false
	_sync_mouse_filter()
	youtube_state_changed.emit(yt_open)
	if main_node != null and main_node.has_method("on_youtube_toggled"):
		main_node.call("on_youtube_toggled", yt_open)
	queue_redraw()

func _extract_tap_pos(event: InputEvent) -> Vector2:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			return st.position
		return Vector2(-1.0, -1.0)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			return mb.position
	return Vector2(-1.0, -1.0)

func _gui_input(event: InputEvent) -> void:
	var pos := _extract_tap_pos(event)
	if pos.x < 0.0:
		return

	if yt_open:
		if yt_close_btn_rect.has_point(pos):
			_set_youtube_open(false)
			accept_event()
			return
		if yt_min_btn_rect.has_point(pos):
			is_minimized = not is_minimized
			queue_redraw()
			accept_event()
			return
		if not is_minimized:
			if yt_play_btn_rect.has_point(pos):
				is_playing = not is_playing
				queue_redraw()
				accept_event()
				return
			for i in range(yt_track_items.size()):
				if yt_track_items[i].has_point(pos):
					selected_video = i
					progress = 0.0
					is_playing = true
					queue_redraw()
					accept_event()
					return
		if yt_card_rect.has_point(pos):
			accept_event()
			return
		_set_youtube_open(false)
		accept_event()
		return

	if is_open:
		var hit_yt := card_rect.has_point(pos) or (linked_rect.has_area() and linked_rect.has_point(pos))
		if hit_yt:
			_set_youtube_open(true)
			accept_event()
			return
		if tab_rect.has_point(pos):
			is_open = false
			_sync_mouse_filter()
			queue_redraw()
			accept_event()
			return
		is_open = false
		_sync_mouse_filter()
		queue_redraw()
		accept_event()
		return

	if linked_rect.has_area() and linked_rect.has_point(pos):
		_set_youtube_open(true)
		accept_event()
		return

	if tab_rect.has_point(pos):
		is_open = true
		_sync_mouse_filter()
		queue_redraw()
		accept_event()

func _draw() -> void:
	var vp: Vector2 = size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return

	yt_track_items.clear()
	var font: Font = get_theme_default_font()

	var tab_w := 124.0
	var tab_h := 42.0
	tab_rect = Rect2(vp.x - tab_w - 16.0, 62.0, tab_w, tab_h)
	draw_rect(tab_rect, Color(0.10, 0.12, 0.16, 0.94), true)
	draw_rect(tab_rect, Color(0.92, 0.22, 0.24, 0.95), false, 2.0)
	if font != null:
		draw_string(font, Vector2(tab_rect.position.x + 14.0, tab_rect.position.y + 27.0), "YT TABLET", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)

	if not is_open and not yt_open:
		card_rect = Rect2()
		yt_card_rect = Rect2()
		return

	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.0, 0.0, 0.45), true)

	var card_w := minf(380.0, vp.x - 40.0)
	var card_h := minf(210.0, vp.y - 110.0)
	var card_x := (vp.x - card_w) * 0.5
	var card_y := (vp.y - card_h) * 0.5
	card_rect = Rect2(card_x, card_y, card_w, card_h)

	if not yt_open:
		draw_rect(card_rect, Color(0.14, 0.15, 0.19, 0.98), true)
		draw_rect(card_rect, Color(0.90, 0.20, 0.22, 0.95), false, 2.5)
		var badge_rect := Rect2(card_x + 18.0, card_y + 18.0, 84.0, 46.0)
		draw_rect(badge_rect, Color(0.88, 0.12, 0.14, 1.0), true)
		if font != null:
			draw_string(font, Vector2(badge_rect.position.x + 14.0, badge_rect.position.y + 29.0), "YT IN-APP", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
			draw_string(font, Vector2(card_x + 18.0, card_y + 102.0), "Tap to open YouTube Player", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		return

	if is_minimized:
		var mini_w := minf(300.0, vp.x - 32.0)
		var mini_h := 56.0
		yt_card_rect = Rect2(16.0, vp.y - mini_h - 16.0, mini_w, mini_h)
		draw_rect(yt_card_rect, Color(0.11, 0.12, 0.16, 0.97), true)
		draw_rect(yt_card_rect, Color(0.90, 0.20, 0.22, 0.95), false, 2.0)
		yt_min_btn_rect = Rect2(yt_card_rect.end.x - 76.0, yt_card_rect.position.y + 10.0, 32.0, 36.0)
		yt_close_btn_rect = Rect2(yt_card_rect.end.x - 40.0, yt_card_rect.position.y + 10.0, 32.0, 36.0)
		draw_rect(yt_min_btn_rect, Color(0.25, 0.28, 0.36, 1.0), true)
		draw_rect(yt_close_btn_rect, Color(0.85, 0.16, 0.18, 1.0), true)
		if font != null:
			draw_string(font, Vector2(yt_card_rect.position.x + 12.0, yt_card_rect.position.y + 34.0), YT_TRACKS[selected_video]["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
			draw_string(font, Vector2(yt_min_btn_rect.position.x + 10.0, yt_min_btn_rect.position.y + 24.0), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
			draw_string(font, Vector2(yt_close_btn_rect.position.x + 10.0, yt_close_btn_rect.position.y + 24.0), "X", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		return

	var yt_w := minf(560.0, vp.x - 32.0)
	var yt_h := minf(330.0, vp.y - 80.0)
	var yt_x := (vp.x - yt_w) * 0.5
	var yt_y := (vp.y - yt_h) * 0.5
	yt_card_rect = Rect2(yt_x, yt_y, yt_w, yt_h)

	draw_rect(yt_card_rect, Color(0.09, 0.10, 0.13, 0.99), true)
	draw_rect(yt_card_rect, Color(0.90, 0.20, 0.22, 0.95), false, 2.5)

	var top_bar := Rect2(yt_x, yt_y, yt_w, 44.0)
	draw_rect(top_bar, Color(0.16, 0.17, 0.22, 1.0), true)
	draw_rect(Rect2(yt_x + 14.0, yt_y + 10.0, 48.0, 24.0), Color(0.88, 0.12, 0.14, 1.0), true)
	yt_min_btn_rect = Rect2(yt_x + yt_w - 86.0, yt_y + 7.0, 34.0, 30.0)
	yt_close_btn_rect = Rect2(yt_x + yt_w - 46.0, yt_y + 7.0, 34.0, 30.0)
	draw_rect(yt_min_btn_rect, Color(0.28, 0.31, 0.39, 1.0), true)
	draw_rect(yt_close_btn_rect, Color(0.85, 0.16, 0.18, 1.0), true)

	var screen_rect := Rect2(yt_x + 16.0, yt_y + 58.0, yt_w - 32.0, 136.0)
	draw_rect(screen_rect, Color(0.04, 0.04, 0.06, 1.0), true)

	yt_play_btn_rect = Rect2(screen_rect.get_center().x - 34.0, screen_rect.get_center().y - 22.0, 68.0, 44.0)
	draw_rect(yt_play_btn_rect, Color(0.88, 0.12, 0.14, 0.95), true)
	if is_playing:
		draw_rect(Rect2(yt_play_btn_rect.position.x + 19.0, yt_play_btn_rect.position.y + 11.0, 8.0, 22.0), Color.WHITE, true)
		draw_rect(Rect2(yt_play_btn_rect.position.x + 41.0, yt_play_btn_rect.position.y + 11.0, 8.0, 22.0), Color.WHITE, true)
	else:
		var p_pts := PackedVector2Array([
			Vector2(yt_play_btn_rect.position.x + 25.0, yt_play_btn_rect.position.y + 11.0),
			Vector2(yt_play_btn_rect.position.x + 25.0, yt_play_btn_rect.position.y + 33.0),
			Vector2(yt_play_btn_rect.position.x + 49.0, yt_play_btn_rect.position.y + 22.0),
		])
		draw_colored_polygon(p_pts, Color.WHITE)

	var bar_bg := Rect2(screen_rect.position.x, screen_rect.end.y - 8.0, screen_rect.size.x, 8.0)
	draw_rect(bar_bg, Color(0.25, 0.25, 0.28, 1.0), true)
	draw_rect(Rect2(bar_bg.position.x, bar_bg.position.y, bar_bg.size.x * clampf(progress, 0.0, 1.0), 8.0), Color(0.95, 0.18, 0.20, 1.0), true)

	var list_y := screen_rect.end.y + 14.0
	var item_h := 32.0
	for i in range(YT_TRACKS.size()):
		var item_rect := Rect2(yt_x + 16.0, list_y + i * (item_h + 6.0), yt_w - 32.0, item_h)
		yt_track_items.append(item_rect)
		var is_sel := (i == selected_video)
		draw_rect(item_rect, Color(0.24, 0.12, 0.14, 0.95) if is_sel else Color(0.15, 0.16, 0.21, 0.95), true)
		draw_rect(item_rect, Color(0.90, 0.20, 0.22, 0.90) if is_sel else Color(0.28, 0.30, 0.36, 0.65), false, 1.5)
		if font != null:
			var label := "%s  [%s]" % [YT_TRACKS[i]["title"], YT_TRACKS[i]["duration"]]
			draw_string(font, Vector2(item_rect.position.x + 12.0, item_rect.position.y + 21.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)

	if font != null:
		draw_string(font, Vector2(yt_x + 72.0, yt_y + 28.0), "YouTube In-App", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		draw_string(font, Vector2(yt_min_btn_rect.position.x + 11.0, yt_min_btn_rect.position.y + 21.0), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		draw_string(font, Vector2(yt_close_btn_rect.position.x + 11.0, yt_close_btn_rect.position.y + 21.0), "X", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		draw_string(font, Vector2(screen_rect.position.x + 14.0, screen_rect.position.y + 28.0), YT_TRACKS[selected_video]["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
