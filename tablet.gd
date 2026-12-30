extends Control
# METRO CITY — in-car head-unit tablet (launcher + YouTube + GPS map).
#
# Shared API with main.gd: setup / link_rect / get_tablet_rect /
# on_youtube_toggled / toggle / close_all (get_rect is NOT overridden here:
# Control already owns get_rect(), overriding it fails the build).
#
# Backends:
#   android -> real WebView (com.example.metrocity.Web plugin) for YouTube
#              (m.youtube.com) and a Leaflet/OSM map with the device GPS.
#   web     -> YouTube iframe embed + in-game city map.
#   sim     -> demo player + in-game city map (editor / desktop).
# Touch is handled in _input() and never blocks the HUD unless the tablet is open.

signal youtube_state_changed(is_open: bool)

const APP_HOME := 0
const APP_YOUTUBE := 1
const APP_GPS := 2

const YT_TRACKS := [
	{"title": "Highway Radio Mix", "duration": "03:45", "id": "jfKfPfyJRdk"},
	{"title": "Night Drive Synth", "duration": "04:12", "id": "4xDzrJKEn2k"},
	{"title": "Metro City Beats", "duration": "02:58", "id": "5qap5aO4i9A"},
]

const ROAD_STEP := 42.0
const GPS_DEFAULT_LAT := 21.5433
const GPS_DEFAULT_LON := 39.1728

var car: VehicleBody3D
var main_node
var linked_rect := Rect2()

var is_open := false
var yt_open := false
var app := APP_HOME

var is_playing := false
var selected_video := 0
var progress := 0.0

# hit targets (filled in _draw)
var tab_rect := Rect2()
var close_btn_rect := Rect2()
var back_btn_rect := Rect2()
var recenter_btn_rect := Rect2()
var play_btn_rect := Rect2()
var tile_yt_rect := Rect2()
var tile_gps_rect := Rect2()
var sb_yt_rect := Rect2()
var sb_gps_rect := Rect2()
var sb_exit_rect := Rect2()
var track_items: Array[Rect2] = []
var content_rect := Rect2()
var yt_card_rect := Rect2()
var yt_screen_rect := Rect2()

var _backend := "sim"   # sim | web | android
var _sync_timer := 0.0
var _loc_timer := 0.0
var _perm_asked := false
var _gps_has_fix := false
var _gps_lat := GPS_DEFAULT_LAT
var _gps_lon := GPS_DEFAULT_LON
var _gps_heading := 0.0
var _gps_speed := 0.0
var _gps_status := ""
var _web_rect := Rect2()
var _font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = ThemeDB.fallback_font
	set_process(true)
	_backend = _detect_backend()

func setup(vehicle: VehicleBody3D, host = null) -> void:
	car = vehicle
	main_node = host
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	position = Vector2.ZERO
	_font = ThemeDB.fallback_font
	set_process(true)
	_backend = _detect_backend()
	_sync_mouse_filter()
	queue_redraw()

func _detect_backend() -> String:
	if OS.has_feature("web"):
		return "web"
	if OS.has_feature("android") and Engine.has_singleton("Web"):
		return "android"
	return "sim"

func _sync_mouse_filter() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if is_open else Control.MOUSE_FILTER_IGNORE

func link_rect(rect = Rect2()) -> Rect2:
	if rect != null:
		if rect is Control:
			linked_rect = (rect as Control).get_global_rect()
		elif rect is Rect2:
			linked_rect = rect
	queue_redraw()
	return get_tablet_rect()

func get_tablet_rect() -> Rect2:
	if linked_rect.has_area():
		return linked_rect
	return Rect2()

# --- open / close ----------------------------------------------------------

func toggle() -> void:
	if is_open:
		close_all()
	else:
		open_tablet(APP_HOME)

func on_youtube_toggled(state: bool) -> void:
	if state:
		open_tablet(APP_YOUTUBE)
	elif is_open:
		close_all()

func _set_youtube_open(state: bool) -> void:
	if state:
		open_tablet(APP_YOUTUBE)
	else:
		close_all()

func open_tablet(which: int = APP_HOME) -> void:
	var was_open := is_open
	is_open = true
	app = which
	yt_open = app == APP_YOUTUBE
	if app == APP_YOUTUBE:
		is_playing = true
		progress = 0.0
	elif app == APP_GPS:
		_loc_timer = 0.0
		if _backend != "android":
			_gps_status = "METRO CITY - LOCAL MAP"
	content_rect = Rect2()
	yt_screen_rect = Rect2()
	_sync_timer = 0.0
	_sync_mouse_filter()
	_sync_backend(true)
	if not was_open:
		youtube_state_changed.emit(true)
	queue_redraw()

func close_all() -> void:
	if not is_open:
		return
	is_open = false
	app = APP_HOME
	yt_open = false
	is_playing = false
	content_rect = Rect2()
	_sync_mouse_filter()
	_hide_backend()
	youtube_state_changed.emit(false)
	queue_redraw()

func _go_home() -> void:
	app = APP_HOME
	yt_open = false
	is_playing = false
	content_rect = Rect2()
	_sync_backend(true)
	queue_redraw()

# --- per-frame -------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_open:
		return
	if app == APP_YOUTUBE and _backend != "android" and is_playing:
		progress += delta * 0.015
		if progress >= 1.0:
			progress = 0.0
			selected_video = (selected_video + 1) % YT_TRACKS.size()
			_sync_backend(true)
	if app == APP_GPS and _backend == "android":
		_poll_gps(delta)
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = 0.2
		_sync_backend(false)
	queue_redraw()

# --- backends --------------------------------------------------------------

func _sync_backend(force: bool = false) -> void:
	if _backend == "android":
		if not is_open or (app != APP_YOUTUBE and app != APP_GPS):
			if force or _web_rect.has_area():
				_hide_backend()
			return
		if content_rect.size.x < 8.0 or content_rect.size.y < 8.0:
			return
		if not Engine.has_singleton("Web"):
			return
		if not force and _web_rect == content_rect:
			return
		var web = Engine.get_singleton("Web")
		var dev := _device_rect(content_rect)
		if app == APP_YOUTUBE:
			web.call("showYouTube", dev.position.x, dev.position.y, dev.size.x, dev.size.y)
		else:
			web.call("showMap", dev.position.x, dev.position.y, dev.size.x, dev.size.y)
		_web_rect = content_rect
	elif _backend == "web":
		if is_open and app == APP_YOUTUBE and yt_screen_rect.size.x > 8.0:
			if force or _web_rect != yt_screen_rect:
				_js_embed(yt_screen_rect, YT_TRACKS[selected_video]["id"], is_playing)
				_web_rect = yt_screen_rect
		elif _web_rect.has_area():
			_hide_backend()

func _hide_backend() -> void:
	_web_rect = Rect2()
	if _backend == "android":
		if Engine.has_singleton("Web"):
			Engine.get_singleton("Web").call("hide")
	elif _backend == "web":
		_js_eval("(function(){var f=document.getElementById('mc_yt');if(f){f.style.display='none';f.src='about:blank';}})();")

func _device_rect(r: Rect2) -> Rect2i:
	var vp := get_viewport_rect().size
	var ws := DisplayServer.window_get_size()
	var sx: float = float(ws.x) / maxf(vp.x, 1.0)
	var sy: float = float(ws.y) / maxf(vp.y, 1.0)
	return Rect2i(int(r.position.x * sx), int(r.position.y * sy), int(r.size.x * sx), int(r.size.y * sy))

func _web_px(r: Rect2) -> Rect2:
	var vp := get_viewport_rect().size
	var ws := DisplayServer.window_get_size()
	var sx: float = float(ws.x) / maxf(vp.x, 1.0)
	var sy: float = float(ws.y) / maxf(vp.y, 1.0)
	return Rect2(r.position.x * sx, r.position.y * sy, r.size.x * sx, r.size.y * sy)

func _js_embed(rect: Rect2, vid: String, play: bool) -> void:
	if not OS.has_feature("web"):
		return
	var r := _web_px(rect)
	var js := "(function(){var f=document.getElementById('mc_yt');"
	js += "if(!f){f=document.createElement('iframe');f.id='mc_yt';f.setAttribute('allow','autoplay; encrypted-media; picture-in-picture; fullscreen');f.setAttribute('allowfullscreen','true');"
	js += "f.style.position='fixed';f.style.border='0';f.style.zIndex='2147483000';f.style.background='#000';document.body.appendChild(f);}"
	js += "f.src='https://www.youtube.com/embed/%s?playsinline=1&rel=0&controls=1&autoplay=%d';" % [vid, 1 if play else 0]
	js += "f.style.left='%dpx';f.style.top='%dpx';f.style.width='%dpx';f.style.height='%dpx';f.style.display='block';})();" % [int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y)]
	_js_eval(js)

func _js_eval(code: String) -> void:
	# JavaScriptBridge only exists in a Web export. Referencing it directly makes
	# the Android/APK build fail to parse the script, so resolve it dynamically.
	if not OS.has_feature("web"):
		return
	if not Engine.has_singleton("JavaScriptBridge"):
		return
	Engine.get_singleton("JavaScriptBridge").call("eval", code)

# --- GPS (android only; other backends draw the city map) ------------------

func _poll_gps(delta: float) -> void:
	if not Engine.has_singleton("Web"):
		return
	_loc_timer -= delta
	if _loc_timer > 0.0:
		return
	_loc_timer = 0.5
	var web = Engine.get_singleton("Web")
	if not bool(web.call("hasLocationPermission")):
		_gps_status = "WAITING FOR LOCATION PERMISSION"
		if not _perm_asked:
			_perm_asked = true
			web.call("requestLocationPermission")
		return
	var loc := str(web.call("getLocation"))
	if loc == "":
		_gps_status = "SEARCHING FOR GPS FIX..."
		return
	var p := loc.split(",")
	if p.size() < 2:
		return
	_gps_lat = float(p[0])
	_gps_lon = float(p[1])
	_gps_heading = float(p[2]) if p.size() > 2 else 0.0
	_gps_speed = float(p[3]) if p.size() > 3 else 0.0
	_gps_has_fix = true
	_gps_status = "%s , %s" % [String.num(_gps_lat, 5), String.num(_gps_lon, 5)]
	web.call("mapLoc", _gps_lat, _gps_lon, _gps_heading, _gps_speed)

func _recenter() -> void:
	if _backend != "android" or not Engine.has_singleton("Web"):
		return
	var web = Engine.get_singleton("Web")
	if not bool(web.call("hasLocationPermission")):
		_perm_asked = false
		web.call("requestLocationPermission")
	web.call("mapCenter")

# --- input -----------------------------------------------------------------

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

func _input(event: InputEvent) -> void:
	var pos := _extract_tap_pos(event)
	if pos.x < 0.0:
		return

	if not is_open:
		if linked_rect.has_area() and linked_rect.has_point(pos):
			open_tablet(APP_HOME)
			get_viewport().set_input_as_handled()
			return
		if tab_rect.has_area() and tab_rect.has_point(pos):
			open_tablet(APP_HOME)
			get_viewport().set_input_as_handled()
		return

	if close_btn_rect.has_area() and close_btn_rect.has_point(pos):
		close_all()
		get_viewport().set_input_as_handled()
		return

	if app == APP_HOME:
		if tile_yt_rect.has_area() and tile_yt_rect.has_point(pos):
			open_tablet(APP_YOUTUBE)
		elif sb_yt_rect.has_area() and sb_yt_rect.has_point(pos):
			open_tablet(APP_YOUTUBE)
		elif tile_gps_rect.has_area() and tile_gps_rect.has_point(pos):
			open_tablet(APP_GPS)
		elif sb_gps_rect.has_area() and sb_gps_rect.has_point(pos):
			open_tablet(APP_GPS)
		elif sb_exit_rect.has_area() and sb_exit_rect.has_point(pos):
			close_all()
		get_viewport().set_input_as_handled()
		return

	if back_btn_rect.has_area() and back_btn_rect.has_point(pos):
		_go_home()
		get_viewport().set_input_as_handled()
		return

	if app == APP_GPS and recenter_btn_rect.has_area() and recenter_btn_rect.has_point(pos):
		_recenter()
		get_viewport().set_input_as_handled()
		return

	if app == APP_YOUTUBE and _backend != "android":
		if play_btn_rect.has_area() and play_btn_rect.has_point(pos):
			is_playing = not is_playing
			_sync_backend(true)
			get_viewport().set_input_as_handled()
			return
		for i in range(track_items.size()):
			if track_items[i].has_point(pos):
				selected_video = i
				progress = 0.0
				is_playing = true
				_sync_backend(true)
				get_viewport().set_input_as_handled()
				return

	if content_rect.has_area() and content_rect.has_point(pos):
		get_viewport().set_input_as_handled()

# --- drawing helpers -------------------------------------------------------

func _sb(r: Rect2, bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 12, bw: int = 2) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border.a > 0.0 and bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	draw_style_box(s, r)

func _txt(pos: Vector2, s: String, px: int, col: Color) -> void:
	var f: Font = _font if _font != null else ThemeDB.fallback_font
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, col)

func _clock() -> String:
	return Time.get_time_string_from_system().substr(0, 5)

func _date_line() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.get("year", 2026)), int(d.get("month", 1)), int(d.get("day", 1))]

func _yt_logo(c: Vector2, s: float) -> void:
	var r := Rect2(c.x - s * 0.5, c.y - s * 0.36, s, s * 0.72)
	_sb(r, Color(0.90, 0.10, 0.12, 1.0), Color(0, 0, 0, 0), int(maxf(s * 0.18, 3.0)), 0)
	var t := s * 0.20
	draw_colored_polygon(PackedVector2Array([
		Vector2(c.x - t * 0.7, c.y - t),
		Vector2(c.x - t * 0.7, c.y + t),
		Vector2(c.x + t * 1.1, c.y),
	]), Color(1, 1, 1))

func _gps_logo(c: Vector2, s: float) -> void:
	var r := s * 0.5
	draw_circle(c, r, Color(0.12, 0.34, 0.80, 1.0))
	draw_arc(c, r, 0.0, TAU, 40, Color(0.55, 0.80, 1.0, 0.9), 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(c.x, c.y - r * 0.72),
		Vector2(c.x - r * 0.52, c.y + r * 0.5),
		Vector2(c.x + r * 0.52, c.y + r * 0.5),
	]), Color(1, 1, 1))

func _game_logo(c: Vector2, s: float) -> void:
	var r := Rect2(c.x - s * 0.5, c.y - s * 0.34, s, s * 0.68)
	_sb(r, Color(0.22, 0.25, 0.32, 1.0), Color(0.45, 0.55, 0.72, 0.8), int(maxf(s * 0.18, 3.0)), 2)
	draw_circle(Vector2(c.x - s * 0.2, c.y), s * 0.10, Color(0.85, 0.9, 1.0))
	draw_circle(Vector2(c.x + s * 0.18, c.y - s * 0.1), s * 0.07, Color(0.85, 0.9, 1.0))

# --- drawing ---------------------------------------------------------------

func _draw() -> void:
	var vp: Vector2 = size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	if _font == null:
		_font = ThemeDB.fallback_font
	track_items.clear()
	close_btn_rect = Rect2()
	back_btn_rect = Rect2()
	recenter_btn_rect = Rect2()
	play_btn_rect = Rect2()
	tile_yt_rect = Rect2()
	tile_gps_rect = Rect2()
	sb_yt_rect = Rect2()
	sb_gps_rect = Rect2()
	sb_exit_rect = Rect2()

	if not is_open:
		tab_rect = Rect2((vp.x - 136.0) * 0.5, 14.0, 136.0, 42.0)
		_sb(tab_rect, Color(0.07, 0.09, 0.13, 0.92), Color(0.90, 0.22, 0.22, 0.95), 12, 2)
		draw_circle(Vector2(tab_rect.position.x + 24.0, tab_rect.position.y + 21.0), 6.0, Color(0.92, 0.18, 0.20))
		_txt(Vector2(tab_rect.position.x + 38.0, tab_rect.position.y + 27.0), "TABLET", 17, Color(0.95, 0.97, 1.0))
		content_rect = Rect2()
		yt_card_rect = Rect2()
		yt_screen_rect = Rect2()
		return

	tab_rect = Rect2()
	match app:
		APP_YOUTUBE:
			_draw_youtube(vp)
		APP_GPS:
			_draw_gps(vp)
		_:
			_draw_home(vp)

func _draw_home(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.06, 0.085, 0.985), true)

	var top_h := 40.0
	draw_rect(Rect2(0, 0, vp.x, top_h), Color(0.09, 0.10, 0.14, 1.0), true)
	draw_line(Vector2(0, top_h), Vector2(vp.x, top_h), Color(1, 1, 1, 0.07), 1.0)
	_txt(Vector2(18, 27), _clock(), 18, Color(0.94, 0.97, 1.0))
	_txt(Vector2(84, 27), _date_line(), 14, Color(0.52, 0.60, 0.72))
	_txt(Vector2(vp.x - 232, 27), "HEAD UNIT - METRO CITY", 13, Color(0.45, 0.55, 0.70))
	close_btn_rect = Rect2(vp.x - 52, 6, 42, 28)
	_sb(close_btn_rect, Color(0.40, 0.12, 0.13, 0.95), Color(0.90, 0.22, 0.22, 0.9), 8, 1)
	_txt(close_btn_rect.position + Vector2(14, 20), "X", 15, Color(1, 1, 1))

	# sidebar
	var sb_w := clampf(vp.x * 0.17, 170.0, 228.0)
	draw_rect(Rect2(0, top_h, sb_w, vp.y - top_h), Color(0.07, 0.085, 0.115, 1.0), true)
	draw_line(Vector2(sb_w, top_h), Vector2(sb_w, vp.y), Color(1, 1, 1, 0.07), 1.0)
	_txt(Vector2(18, top_h + 54), _clock(), 38, Color(0.96, 0.98, 1.0))
	_txt(Vector2(18, top_h + 80), _date_line(), 14, Color(0.52, 0.60, 0.72))
	_txt(Vector2(18, top_h + 104), "JEDDAH - METRO CITY", 13, Color(0.52, 0.60, 0.72))

	var icon_y := top_h + 130.0
	var btn_h := 66.0
	sb_yt_rect = Rect2(12, icon_y, sb_w - 24, btn_h)
	_sb(sb_yt_rect, Color(0.13, 0.15, 0.20, 0.95), Color(0.90, 0.20, 0.22, 0.55), 12, 1)
	_yt_logo(Vector2(sb_yt_rect.position.x + 32, sb_yt_rect.position.y + 33), 32.0)
	_txt(Vector2(sb_yt_rect.position.x + 58, sb_yt_rect.position.y + 38), "YouTube", 15, Color(0.96, 0.98, 1.0))

	sb_gps_rect = Rect2(12, icon_y + btn_h + 10.0, sb_w - 24, btn_h)
	_sb(sb_gps_rect, Color(0.13, 0.15, 0.20, 0.95), Color(0.25, 0.55, 1.0, 0.55), 12, 1)
	_gps_logo(Vector2(sb_gps_rect.position.x + 32, sb_gps_rect.position.y + 33), 32.0)
	_txt(Vector2(sb_gps_rect.position.x + 58, sb_gps_rect.position.y + 38), "GPS MAP", 15, Color(0.96, 0.98, 1.0))

	sb_exit_rect = Rect2(12, icon_y + (btn_h + 10.0) * 2.0, sb_w - 24, btn_h)
	_sb(sb_exit_rect, Color(0.13, 0.15, 0.20, 0.95), Color(0.40, 0.50, 0.65, 0.40), 12, 1)
	_game_logo(Vector2(sb_exit_rect.position.x + 32, sb_exit_rect.position.y + 33), 32.0)
	_txt(Vector2(sb_exit_rect.position.x + 58, sb_exit_rect.position.y + 38), "GAME", 15, Color(0.96, 0.98, 1.0))

	# main tiles
	var area := Rect2(sb_w + 24.0, top_h + 26.0, vp.x - sb_w - 48.0, vp.y - top_h - 52.0)
	var gap := 22.0
	var tw := (area.size.x - gap) * 0.5
	var th := minf(area.size.y, 340.0)
	var ty := area.position.y + (area.size.y - th) * 0.5
	tile_yt_rect = Rect2(area.position.x, ty, tw, th)
	_sb(tile_yt_rect, Color(0.10, 0.11, 0.15, 0.98), Color(0.90, 0.20, 0.22, 0.9), 18, 2)
	_yt_logo(Vector2(tile_yt_rect.get_center().x, tile_yt_rect.position.y + th * 0.36), 96.0)
	_txt(Vector2(tile_yt_rect.position.x + 22, tile_yt_rect.position.y + th * 0.70), "YouTube", 26, Color(0.98, 0.99, 1.0))
	_txt(Vector2(tile_yt_rect.position.x + 22, tile_yt_rect.position.y + th * 0.70 + 28.0), "Real YouTube app inside the car screen", 14, Color(0.60, 0.68, 0.80))

	tile_gps_rect = Rect2(area.position.x + tw + gap, ty, tw, th)
	_sb(tile_gps_rect, Color(0.10, 0.11, 0.15, 0.98), Color(0.25, 0.55, 1.0, 0.9), 18, 2)
	_gps_logo(Vector2(tile_gps_rect.get_center().x, tile_gps_rect.position.y + th * 0.36), 96.0)
	_txt(Vector2(tile_gps_rect.position.x + 22, tile_gps_rect.position.y + th * 0.70), "GPS", 26, Color(0.98, 0.99, 1.0))
	_txt(Vector2(tile_gps_rect.position.x + 22, tile_gps_rect.position.y + th * 0.70 + 28.0), "Live map + device location", 14, Color(0.60, 0.68, 0.80))

	content_rect = Rect2(sb_w, top_h, vp.x - sb_w, vp.y - top_h)

func _draw_youtube(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.06, 0.085, 0.99), true)

	var top_h := 48.0
	draw_rect(Rect2(0, 0, vp.x, top_h), Color(0.09, 0.10, 0.14, 1.0), true)
	back_btn_rect = Rect2(10, 7, 54, top_h - 14.0)
	_sb(back_btn_rect, Color(0.16, 0.18, 0.24, 1.0), Color(1, 1, 1, 0.10), 10, 1)
	var bc := back_btn_rect.get_center()
	draw_polyline(PackedVector2Array([bc + Vector2(5, -9), bc + Vector2(-5, 0), bc + Vector2(5, 9)]), Color(0.92, 0.95, 1.0), 3.0)
	_yt_logo(Vector2(96, 24), 30.0)
	_txt(Vector2(120, 31), "YouTube", 19, Color(0.97, 0.99, 1.0))
	_txt(Vector2(212, 31), "WEB PLAYER" if _backend != "sim" else "DEMO PLAYER", 12, Color(0.45, 0.55, 0.70))

	close_btn_rect = Rect2(vp.x - 52, 8, 42, top_h - 16.0)
	_sb(close_btn_rect, Color(0.40, 0.12, 0.13, 0.95), Color(0.90, 0.22, 0.22, 0.9), 8, 1)
	_txt(close_btn_rect.position + Vector2(14, 21), "X", 15, Color(1, 1, 1))

	content_rect = Rect2(8, top_h + 6.0, vp.x - 16.0, vp.y - top_h - 14.0)

	if _backend == "android":
		yt_screen_rect = content_rect
		yt_card_rect = content_rect
		_sb(content_rect, Color(0.03, 0.03, 0.045, 1.0), Color(0.90, 0.20, 0.22, 0.6), 10, 1)
		_txt(Vector2(content_rect.position.x + 18, content_rect.position.y + 34), "Loading YouTube...", 18, Color(0.72, 0.78, 0.88))
		return

	var row_h := 34.0
	var list_h := float(YT_TRACKS.size()) * (row_h + 6.0) + 6.0
	var screen_h := maxf(140.0, content_rect.size.y - list_h)
	yt_screen_rect = Rect2(content_rect.position.x, content_rect.position.y, content_rect.size.x, screen_h)
	yt_card_rect = content_rect

	_sb(yt_screen_rect, Color(0.02, 0.02, 0.03, 1.0), Color(0.90, 0.20, 0.22, 0.8), 10, 2)
	_txt(Vector2(yt_screen_rect.position.x + 16, yt_screen_rect.position.y + 26), YT_TRACKS[selected_video]["title"], 16, Color(0.95, 0.97, 1.0))

	if _backend == "web":
		_txt(Vector2(yt_screen_rect.position.x + 16, yt_screen_rect.end.y - 14), "web iframe player", 12, Color(0.45, 0.55, 0.70))
	else:
		play_btn_rect = Rect2(yt_screen_rect.get_center().x - 34.0, yt_screen_rect.get_center().y - 22.0, 68.0, 44.0)
		_sb(play_btn_rect, Color(0.88, 0.12, 0.14, 0.95), Color(0, 0, 0, 0), 10, 0)
		if is_playing:
			draw_rect(Rect2(play_btn_rect.position.x + 19.0, play_btn_rect.position.y + 11.0, 8.0, 22.0), Color.WHITE, true)
			draw_rect(Rect2(play_btn_rect.position.x + 41.0, play_btn_rect.position.y + 11.0, 8.0, 22.0), Color.WHITE, true)
		else:
			draw_colored_polygon(PackedVector2Array([
				Vector2(play_btn_rect.position.x + 25.0, play_btn_rect.position.y + 11.0),
				Vector2(play_btn_rect.position.x + 25.0, play_btn_rect.position.y + 33.0),
				Vector2(play_btn_rect.position.x + 49.0, play_btn_rect.position.y + 22.0),
			]), Color.WHITE)
		var bar := Rect2(yt_screen_rect.position.x + 14.0, yt_screen_rect.end.y - 14.0, yt_screen_rect.size.x - 28.0, 6.0)
		draw_rect(bar, Color(0.25, 0.25, 0.30, 1.0), true)
		draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x * clampf(progress, 0.0, 1.0), 6.0), Color(0.95, 0.18, 0.20, 1.0), true)

	var list_y := yt_screen_rect.end.y + 8.0
	for i in range(YT_TRACKS.size()):
		var r2 := Rect2(content_rect.position.x, list_y + float(i) * (row_h + 6.0), content_rect.size.x, row_h)
		if r2.end.y > content_rect.end.y - 2.0:
			break
		track_items.append(r2)
		var sel := i == selected_video
		_sb(r2, Color(0.22, 0.10, 0.12, 0.95) if sel else Color(0.12, 0.13, 0.18, 0.95), Color(0.90, 0.20, 0.22, 0.85) if sel else Color(0.28, 0.30, 0.36, 0.6), 8, 1)
		_txt(Vector2(r2.position.x + 12, r2.position.y + 23), "%s   [%s]" % [YT_TRACKS[i]["title"], YT_TRACKS[i]["duration"]], 14, Color(0.94, 0.97, 1.0))

func _draw_gps(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.06, 0.085, 0.99), true)

	var top_h := 48.0
	draw_rect(Rect2(0, 0, vp.x, top_h), Color(0.09, 0.10, 0.14, 1.0), true)
	back_btn_rect = Rect2(10, 7, 54, top_h - 14.0)
	_sb(back_btn_rect, Color(0.16, 0.18, 0.24, 1.0), Color(1, 1, 1, 0.10), 10, 1)
	var bc := back_btn_rect.get_center()
	draw_polyline(PackedVector2Array([bc + Vector2(5, -9), bc + Vector2(-5, 0), bc + Vector2(5, 9)]), Color(0.92, 0.95, 1.0), 3.0)
	_gps_logo(Vector2(96, 24), 30.0)
	_txt(Vector2(120, 31), "GPS", 19, Color(0.97, 0.99, 1.0))
	_txt(Vector2(168, 31), _gps_status, 13, Color(0.55, 0.70, 0.92))

	recenter_btn_rect = Rect2(vp.x - 106, 7, 44, top_h - 14.0)
	_sb(recenter_btn_rect, Color(0.14, 0.20, 0.32, 1.0), Color(0.30, 0.60, 1.0, 0.7), 8, 1)
	var rc := recenter_btn_rect.get_center()
	draw_arc(rc, 8.0, 0.0, TAU, 24, Color(0.85, 0.92, 1.0), 2.0)
	draw_line(rc + Vector2(0, -12), rc + Vector2(0, -6), Color(0.85, 0.92, 1.0), 2.0)
	draw_line(rc + Vector2(0, 6), rc + Vector2(0, 12), Color(0.85, 0.92, 1.0), 2.0)
	draw_line(rc + Vector2(-12, 0), rc + Vector2(-6, 0), Color(0.85, 0.92, 1.0), 2.0)
	draw_line(rc + Vector2(6, 0), rc + Vector2(12, 0), Color(0.85, 0.92, 1.0), 2.0)
	draw_circle(rc, 2.5, Color(0.85, 0.92, 1.0))

	close_btn_rect = Rect2(vp.x - 52, 8, 42, top_h - 16.0)
	_sb(close_btn_rect, Color(0.40, 0.12, 0.13, 0.95), Color(0.90, 0.22, 0.22, 0.9), 8, 1)
	_txt(close_btn_rect.position + Vector2(14, 21), "X", 15, Color(1, 1, 1))

	content_rect = Rect2(8, top_h + 6.0, vp.x - 16.0, vp.y - top_h - 14.0)
	yt_screen_rect = content_rect

	if _backend == "android":
		_sb(content_rect, Color(0.03, 0.035, 0.05, 1.0), Color(0.25, 0.55, 1.0, 0.65), 10, 1)
		_txt(Vector2(content_rect.position.x + 18, content_rect.position.y + 34), "Loading map...", 18, Color(0.72, 0.82, 0.92))
		return

	_draw_city_map(content_rect)

func _draw_city_map(r: Rect2) -> void:
	_sb(r, Color(0.05, 0.07, 0.09, 1.0), Color(0.25, 0.55, 1.0, 0.65), 10, 2)
	if car == null:
		return
	var p: Vector3 = car.global_position
	var c := r.get_center()
	var scale := 1.15

	for gx in range(-8, 8):
		for gz in range(-8, 8):
			var bx := float(gx) * ROAD_STEP + ROAD_STEP * 0.5
			var bz := float(gz) * ROAD_STEP + ROAD_STEP * 0.5
			var sx := c.x + (bx - p.x) * scale
			var sy := c.y + (bz - p.z) * scale
			var bs := ROAD_STEP * 0.30 * scale
			if sx - bs < r.position.x + 4.0 or sx + bs > r.end.x - 4.0:
				continue
			if sy - bs < r.position.y + 4.0 or sy + bs > r.end.y - 4.0:
				continue
			draw_rect(Rect2(sx - bs, sy - bs, bs * 2.0, bs * 2.0), Color(0.10, 0.13, 0.17, 1.0), true)

	for i in range(-8, 9):
		var wx := float(i) * ROAD_STEP
		var sx2 := c.x + (wx - p.x) * scale
		if sx2 > r.position.x and sx2 < r.end.x:
			draw_line(Vector2(sx2, r.position.y + 2.0), Vector2(sx2, r.end.y - 2.0), Color(0.34, 0.39, 0.46, 1.0), 3.0)
		var wz := float(i) * ROAD_STEP
		var sy2 := c.y + (wz - p.z) * scale
		if sy2 > r.position.y and sy2 < r.end.y:
			draw_line(Vector2(r.position.x + 2.0, sy2), Vector2(r.end.x - 2.0, sy2), Color(0.34, 0.39, 0.46, 1.0), 3.0)

	var f: Vector3 = -car.global_transform.basis.z
	var ang := atan2(f.x, -f.z)
	var arrow := PackedVector2Array([
		c + Vector2(0.0, -24.0).rotated(ang),
		c + Vector2(-14.0, 15.0).rotated(ang),
		c + Vector2(0.0, 7.0).rotated(ang),
		c + Vector2(14.0, 15.0).rotated(ang),
	])
	draw_colored_polygon(arrow, Color(0.22, 0.55, 1.0, 1.0))
	draw_circle(c, 5.0, Color(1, 1, 1))

	_txt(Vector2(r.position.x + 14, r.position.y + 28), "N", 18, Color(0.80, 0.88, 1.0))

	var kmh := car.linear_velocity.length() * 3.6
	var chip := Rect2(r.position.x + 12.0, r.end.y - 44.0, 136.0, 32.0)
	_sb(chip, Color(0.05, 0.08, 0.12, 0.9), Color(0.25, 0.55, 1.0, 0.5), 8, 1)
	_txt(chip.position + Vector2(12, 22), "%d km/h" % roundi(kmh), 17, Color(0.92, 0.96, 1.0))

	var coord := Rect2(r.end.x - 240.0, r.end.y - 44.0, 228.0, 32.0)
	_sb(coord, Color(0.05, 0.08, 0.12, 0.9), Color(0.25, 0.55, 1.0, 0.5), 8, 1)
	_txt(coord.position + Vector2(12, 22), "X %d   Z %d" % [roundi(p.x), roundi(p.z)], 15, Color(0.80, 0.88, 1.0))
