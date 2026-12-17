extends Control
class_name HudEditor
## Editor visual Custom HUD untuk mengatur posisi (drag) dan ukuran (skala 60%-160%) seluruh elemen HUD.

signal closed(saved: bool)

const FONT_BOLD := preload("res://assets/fonts/Cinzel-Bold.ttf")
const FONT_MED := preload("res://assets/fonts/Cinzel-Medium.ttf")
const SFX_CLICK := preload("res://assets/audio/ui/select-button2.mp3")
const MobileControlsScript := preload("res://scripts/mobile_controls.gd")

const COL_BG_ARENA := Color(0.04, 0.04, 0.07, 0.72)
const COL_BG_MENU := Color(0.05, 0.05, 0.08, 0.92)
const COL_GRID := Color(0.55, 0.50, 0.40, 0.14)
const COL_AXIS := Color(0.40, 0.72, 0.65, 0.28)
const COL_CARD := Color(0.08, 0.08, 0.11, 0.96)
const COL_PANEL := Color(0.08, 0.09, 0.12, 0.88)
const COL_BTN_LIGHT := Color(0.92, 0.89, 0.82, 0.90)
const COL_ICON_DARK := Color(0.05, 0.05, 0.07, 1.0)
const COL_BRONZE := Color(0.55, 0.50, 0.40, 0.92)
const COL_TEAL := Color(0.40, 0.72, 0.65, 1.0)
const COL_TEXT := Color(0.95, 0.92, 0.85, 1.0)
const COL_MUTED := Color(0.79, 0.75, 0.66, 1.0)

const MOBILE_IDS: Array[String] = [
	"health_bar", "top_status", "target_panel", "ammo_ui", "pause_btn",
	"joystick", "attack", "dodge", "secondary", "jump", "lock_on", "reload", "swap",
]
const DESKTOP_IDS: Array[String] = [
	"health_bar", "top_status", "target_panel", "ammo_ui", "combat_hints",
]

var _draft: Dictionary = {}
var _mode_mobile: bool = true
var _selected_id: String = "health_bar"
var _toolbar_at_bottom: bool = false
var _in_arena: bool = false

var _dragging_mouse: bool = false
var _active_touch_id: int = -1
var _drag_offset: Vector2 = Vector2.ZERO

var _sfx_click: AudioStreamPlayer
var _toolbar: PanelContainer
var _selected_label: Label
var _scale_slider: HSlider
var _reset_item_btn: Button
var _flip_btn: Button
var _mode_btn: Button
var _reset_all_btn: Button
var _cancel_btn: Button
var _save_btn: Button


static func clamp_center(center: Vector2, half_extents: Vector2, vp: Vector2, pad: float = 4.0) -> Vector2:
	return GameData.clamp_hud_center(center, half_extents, vp, pad)


static func get_default_specs(vp: Vector2, safe: Dictionary, touch_on: bool) -> Dictionary:
	var s_left := float(safe.get("left", 0.0))
	var s_right := float(safe.get("right", 0.0))
	var s_bottom := float(safe.get("bottom", 0.0))

	var top_w := 436.0 if touch_on else 440.0
	var top_cx := (vp.x * 0.5 - 6.0) if touch_on else (vp.x * 0.5)
	var ammo_right := (-84.0 - s_right) if touch_on else -32.0
	var ammo_w := 256.0 if touch_on else 288.0

	var atk_pos := Vector2(vp.x - 108.0 - s_right, vp.y - 104.0 - s_bottom)
	var arc_r := 112.0
	var dodge_pos := atk_pos + Vector2(cos(deg_to_rad(183.0)), -sin(deg_to_rad(183.0))) * arc_r
	dodge_pos.y = minf(dodge_pos.y, vp.y - 46.0 - s_bottom)

	return {
		"health_bar": {"label": "HP Bar", "shape": "rect", "size": Vector2(303.0, 45.0), "center": Vector2(179.5, 40.5)},
		"top_status": {"label": "Status Stage", "shape": "rect", "size": Vector2(top_w, 38.0), "center": Vector2(top_cx, 39.0)},
		"target_panel": {"label": "HP Target", "shape": "rect", "size": Vector2(380.0, 56.0), "center": Vector2(vp.x * 0.5, 94.0)},
		"ammo_ui": {"label": "Peluru", "shape": "rect", "size": Vector2(ammo_w, 96.0), "center": Vector2(vp.x + ammo_right - ammo_w * 0.5, 70.0)},
		"combat_hints": {"label": "Info Kontrol", "shape": "rect", "size": Vector2(398.0, 64.0), "center": Vector2(231.0, vp.y - 54.0)},
		"pause_btn": {"label": "Jeda", "shape": "rect", "size": Vector2(48.0, 48.0), "center": Vector2(vp.x - 48.0 - s_right, 44.0)},
		"joystick": {"label": "Joystick", "shape": "circle", "r": 68.0, "center": Vector2(128.0 + s_left, vp.y - 122.0 - s_bottom)},
		"attack": {"label": "Serang", "shape": "circle", "r": 60.0, "center": atk_pos, "icon": "attack_melee"},
		"dodge": {"label": "Hindar", "shape": "circle", "r": 35.0, "center": dodge_pos, "icon": "dodge"},
		"secondary": {"label": "Parry / Bidik", "shape": "circle", "r": 35.0, "center": atk_pos + Vector2(cos(deg_to_rad(135.0)), -sin(deg_to_rad(135.0))) * arc_r, "icon": "parry"},
		"jump": {"label": "Lompat", "shape": "circle", "r": 35.0, "center": atk_pos + Vector2(cos(deg_to_rad(85.0)), -sin(deg_to_rad(85.0))) * arc_r, "icon": "jump"},
		"lock_on": {"label": "Kunci Target", "shape": "circle", "r": 35.0, "center": atk_pos + Vector2(-158.0, -132.0), "icon": "lock_on"},
		"reload": {"label": "Isi Peluru", "shape": "circle", "r": 35.0, "center": atk_pos + Vector2(-84.0, -172.0), "icon": "", "short": "ISI"},
		"swap": {"label": "Tukar Senjata", "shape": "rect", "size": Vector2(124.0, 48.0), "center": Vector2(atk_pos.x + 6.0, atk_pos.y - 198.0)},
	}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	set_process_input(false)

	_sfx_click = AudioStreamPlayer.new()
	_sfx_click.stream = SFX_CLICK
	add_child(_sfx_click)

	_build_toolbar()
	resized.connect(_on_resized)


func open(in_arena: bool = false) -> void:
	_in_arena = in_arena
	_draft = GameData.hud_layout.duplicate(true)
	_mode_mobile = GameData.is_touch_controls_active()
	_dragging_mouse = false
	_active_touch_id = -1
	_toolbar_at_bottom = false
	_selected_id = "attack" if _mode_mobile else "health_bar"
	_position_toolbar()
	_refresh_toolbar()
	visible = true
	set_process_input(true)
	queue_redraw()
	_save_btn.call_deferred("grab_focus")


func close_cancel() -> void:
	if not visible:
		return
	_sfx_click.play()
	_close_internal(false)


func close_save() -> void:
	if not visible:
		return
	_sfx_click.play()
	GameData.set_hud_layout(_draft)
	_close_internal(true)


func _close_internal(saved: bool) -> void:
	_dragging_mouse = false
	_active_touch_id = -1
	set_process_input(false)
	visible = false
	closed.emit(saved)


func _on_resized() -> void:
	if visible:
		_position_toolbar()
		queue_redraw()


func _active_ids() -> Array[String]:
	return MOBILE_IDS if _mode_mobile else DESKTOP_IDS


func _viewport_size() -> Vector2:
	if size.x > 10.0 and size.y > 10.0:
		return size
	var vp := get_viewport()
	return vp.get_visible_rect().size if vp else Vector2(1152.0, 648.0)


func _resolved_items() -> Dictionary:
	var vp := _viewport_size()
	var safe := GameData.get_safe_margins(get_viewport())
	var defaults := get_default_specs(vp, safe, _mode_mobile)
	var out := {}
	for id: String in _active_ids():
		var spec: Dictionary = defaults[id].duplicate()
		var scale_val := 1.0
		var center: Vector2 = spec["center"]
		if _draft.has(id) and _draft[id] is Dictionary:
			var entry: Dictionary = _draft[id]
			scale_val = clampf(float(entry.get("scale", 1.0)), GameData.HUD_SCALE_MIN, GameData.HUD_SCALE_MAX)
			center = Vector2(clampf(float(entry["x"]), 0.0, 1.0) * vp.x, clampf(float(entry["y"]), 0.0, 1.0) * vp.y)
		if spec["shape"] == "circle":
			var r := float(spec["r"]) * scale_val
			center = clamp_center(center, Vector2(r, r), vp, 6.0)
			spec["r_scaled"] = r
		else:
			var sz: Vector2 = spec["size"] * scale_val
			center = clamp_center(center, sz * 0.5, vp, 6.0)
			spec["size_scaled"] = sz
		spec["center_scaled"] = center
		spec["scale"] = scale_val
		out[id] = spec
	return out


func _hit_test(pos: Vector2) -> String:
	var items := _resolved_items()
	var ids := _active_ids()
	# Check selected item first, then top-most rendered order in reverse.
	if items.has(_selected_id) and _point_in_item(pos, items[_selected_id]):
		return _selected_id
	for i in range(ids.size() - 1, -1, -1):
		var id := ids[i]
		if _point_in_item(pos, items[id]):
			return id
	return ""


func _point_in_item(pos: Vector2, spec: Dictionary) -> bool:
	var c: Vector2 = spec["center_scaled"]
	if spec["shape"] == "circle":
		var r := float(spec["r_scaled"]) + 6.0
		return pos.distance_squared_to(c) <= r * r
	var sz: Vector2 = spec["size_scaled"]
	return Rect2(c - sz * 0.5, sz).grow(6.0).has_point(pos)


func _set_item_position(id: String, target_center: Vector2) -> void:
	var vp := _viewport_size()
	var items := _resolved_items()
	if not items.has(id):
		return
	var spec: Dictionary = items[id]
	var half: Vector2 = Vector2.ONE * float(spec["r_scaled"]) if spec["shape"] == "circle" else (spec["size_scaled"] * 0.5)
	var clamped := clamp_center(target_center, half, vp, 6.0)
	var sc := float(spec["scale"])
	_draft[id] = {
		"x": clamped.x / maxf(1.0, vp.x),
		"y": clamped.y / maxf(1.0, vp.y),
		"scale": sc,
	}
	queue_redraw()


func _set_item_scale(id: String, new_scale: float) -> void:
	var items := _resolved_items()
	if not items.has(id):
		return
	var vp := _viewport_size()
	var spec: Dictionary = items[id]
	var sc := clampf(new_scale, GameData.HUD_SCALE_MIN, GameData.HUD_SCALE_MAX)
	var c: Vector2 = spec["center_scaled"]
	var half: Vector2 = Vector2.ONE * (float(spec["r"]) * sc) if spec["shape"] == "circle" else (spec["size"] * sc * 0.5)
	var clamped := clamp_center(c, half, vp, 6.0)
	_draft[id] = {
		"x": clamped.x / maxf(1.0, vp.x),
		"y": clamped.y / maxf(1.0, vp.y),
		"scale": sc,
	}
	_refresh_toolbar()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _active_touch_id == -1:
			var hit := _hit_test(st.position)
			if not hit.is_empty():
				_active_touch_id = st.index
				_begin_drag(hit, st.position)
				accept_event()
		elif not st.pressed and st.index == _active_touch_id:
			_active_touch_id = -1
			accept_event()
		return

	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _active_touch_id:
			_set_item_position(_selected_id, sd.position + _drag_offset)
			accept_event()
		return

	if _active_touch_id != -1:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var hit := _hit_test(mb.position)
			if not hit.is_empty():
				_dragging_mouse = true
				_begin_drag(hit, mb.position)
				accept_event()
		elif _dragging_mouse:
			_dragging_mouse = false
			accept_event()
	elif event is InputEventMouseMotion and _dragging_mouse:
		var mm := event as InputEventMouseMotion
		_set_item_position(_selected_id, mm.position + _drag_offset)
		accept_event()


func _begin_drag(id: String, pointer_pos: Vector2) -> void:
	_selected_id = id
	var items := _resolved_items()
	var c: Vector2 = items[id]["center_scaled"]
	_drag_offset = c - pointer_pos
	_refresh_toolbar()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed:
		return
	if ke.is_action_pressed("pause") or ke.is_action_pressed("ui_cancel"):
		close_cancel()
		get_viewport().set_input_as_handled()
		return

	# Allow keyboard positioning for selected HUD element when slider is not focused.
	var focused := get_viewport().gui_get_focus_owner()
	if focused == _scale_slider:
		return
	var step := 24.0 if ke.shift_pressed else 8.0
	var delta := Vector2.ZERO
	if ke.keycode == KEY_LEFT:
		delta.x = -step
	elif ke.keycode == KEY_RIGHT:
		delta.x = step
	elif ke.keycode == KEY_UP:
		delta.y = -step
	elif ke.keycode == KEY_DOWN:
		delta.y = step
	if delta != Vector2.ZERO:
		var items := _resolved_items()
		if items.has(_selected_id):
			_set_item_position(_selected_id, items[_selected_id]["center_scaled"] + delta)
			get_viewport().set_input_as_handled()


func _draw() -> void:
	if not visible:
		return
	var vp := _viewport_size()
	draw_rect(Rect2(Vector2.ZERO, vp), COL_BG_ARENA if _in_arena else COL_BG_MENU, true)

	# Alignment guide lines for dragging precision.
	var step := 64.0
	var gx := step
	while gx < vp.x:
		draw_line(Vector2(gx, 0.0), Vector2(gx, vp.y), COL_GRID, 1.0)
		gx += step
	var gy := step
	while gy < vp.y:
		draw_line(Vector2(0.0, gy), Vector2(vp.x, gy), COL_GRID, 1.0)
		gy += step
	draw_line(Vector2(vp.x * 0.5, 0.0), Vector2(vp.x * 0.5, vp.y), COL_AXIS, 1.2)
	draw_line(Vector2(0.0, vp.y * 0.5), Vector2(vp.x, vp.y * 0.5), COL_AXIS, 1.2)

	var items := _resolved_items()
	for id: String in _active_ids():
		if id != _selected_id:
			_draw_item(id, items[id], false)
	if items.has(_selected_id):
		_draw_item(_selected_id, items[_selected_id], true)


func _draw_item(id: String, spec: Dictionary, selected: bool) -> void:
	var c: Vector2 = spec["center_scaled"]
	var sc := float(spec["scale"])
	var border_col := COL_TEAL if selected else COL_BRONZE
	var border_w := 3.0 if selected else 1.8

	if spec["shape"] == "circle":
		var r := float(spec["r_scaled"])
		if id == "joystick":
			draw_circle(c, r, COL_PANEL)
			draw_arc(c, r, 0.0, TAU, 40, border_col, border_w, true)
			draw_arc(c, r * MobileControlsScript.JOY_SPRINT_THRESHOLD, 0.0, TAU, 28, Color(0.55, 0.50, 0.40, 0.35), 1.2, true)
			draw_circle(c, MobileControlsScript.JOY_KNOB_RADIUS * sc, Color(0.20, 0.21, 0.26, 0.94))
			draw_arc(c, MobileControlsScript.JOY_KNOB_RADIUS * sc, 0.0, TAU, 24, COL_TEXT if selected else COL_BRONZE, 1.8, true)
		else:
			var icon_id := str(spec.get("icon", ""))
			var icon_tex: Texture2D = MobileControlsScript.ICON_TEXTURES.get(icon_id, null)
			var bg := COL_BTN_LIGHT if icon_tex != null else COL_PANEL
			draw_circle(c, r, bg)
			draw_arc(c, r, 0.0, TAU, 36, border_col, border_w, true)
			if icon_tex != null:
				var icon_rect := Rect2(c - Vector2.ONE * (r * 0.59), Vector2.ONE * (r * 1.18))
				draw_texture_rect(icon_tex, icon_rect, false, COL_ICON_DARK)
			else:
				var lbl := str(spec.get("short", spec["label"]))
				_draw_centered_text(c + Vector2(0.0, 4.0), lbl, maxi(10, roundi(12.0 * sc)), COL_TEXT)
		if selected:
			_draw_selection_handles(Rect2(c - Vector2(r, r), Vector2(r * 2.0, r * 2.0)))
	else:
		var sz: Vector2 = spec["size_scaled"]
		var rect := Rect2(c - sz * 0.5, sz)
		draw_rect(rect, COL_PANEL, true)
		draw_rect(rect, border_col, false, border_w)
		var f_size := maxi(10, roundi(13.0 * sc))
		var caption := "II" if id == "pause_btn" else str(spec["label"])
		_draw_centered_text(c + Vector2(0.0, 4.0), caption, f_size, COL_TEXT)
		if selected:
			_draw_selection_handles(rect)


func _draw_selection_handles(rect: Rect2) -> void:
	var r := rect.grow(4.0)
	draw_rect(r, Color(COL_TEAL.r, COL_TEAL.g, COL_TEAL.b, 0.85), false, 1.5)
	var hs := Vector2(7.0, 7.0)
	for corner: Vector2 in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		draw_rect(Rect2(corner - hs * 0.5, hs), COL_TEAL, true)


func _draw_centered_text(center_pos: Vector2, txt: String, font_size: int, col: Color) -> void:
	if FONT_BOLD == null or txt.is_empty():
		return
	var s := FONT_BOLD.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var pos := Vector2(center_pos.x - s.x * 0.5, center_pos.y + font_size * 0.12)
	draw_string_outline(FONT_BOLD, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0, 0, 0, 0.85))
	draw_string(FONT_BOLD, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


func _make_stylebox(bg: Color, border: Color, pad_x: float = 12.0, pad_y: float = 8.0, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _make_button(label_text: String, min_w: float, primary: bool, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(min_w, 44.0)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", FONT_BOLD if primary else FONT_MED)
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	var normal_bg := Color(0.14, 0.24, 0.22, 0.96) if primary else Color(0.14, 0.14, 0.18, 0.95)
	var normal_bd := COL_TEAL if primary else COL_BRONZE
	var normal_sb := _make_stylebox(normal_bg, normal_bd, 12.0, 8.0, 6)
	var hover_sb := _make_stylebox(Color(0.18, 0.32, 0.29, 0.98), COL_TEAL, 12.0, 8.0, 6)
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", hover_sb)
	btn.add_theme_stylebox_override("focus", hover_sb)
	btn.pressed.connect(cb)
	return btn


func _build_toolbar() -> void:
	_toolbar = PanelContainer.new()
	_toolbar.name = "HudEditorToolbar"
	_toolbar.mouse_filter = Control.MOUSE_FILTER_STOP
	_toolbar.add_theme_stylebox_override("panel", _make_stylebox(COL_CARD, COL_BRONZE, 14.0, 10.0, 8))
	add_child(_toolbar)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_toolbar.add_child(vbox)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	vbox.add_child(row1)

	_selected_label = Label.new()
	_selected_label.custom_minimum_size = Vector2(168.0, 0.0)
	_selected_label.add_theme_font_override("font", FONT_BOLD)
	_selected_label.add_theme_font_size_override("font_size", 13)
	_selected_label.add_theme_color_override("font_color", COL_TEAL)
	row1.add_child(_selected_label)

	_scale_slider = HSlider.new()
	_scale_slider.custom_minimum_size = Vector2(170.0, 44.0)
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.min_value = GameData.HUD_SCALE_MIN
	_scale_slider.max_value = GameData.HUD_SCALE_MAX
	_scale_slider.step = 0.05
	_scale_slider.value = 1.0
	_scale_slider.value_changed.connect(_on_scale_slider_changed)
	row1.add_child(_scale_slider)

	_reset_item_btn = _make_button("Reset Item", 96.0, false, _on_reset_item_pressed)
	row1.add_child(_reset_item_btn)

	_flip_btn = _make_button("Bawah", 72.0, false, _on_flip_toolbar_pressed)
	_flip_btn.tooltip_text = "Pindah panel ke atas/bawah"
	row1.add_child(_flip_btn)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(row2)

	_mode_btn = _make_button("Mode: Mobile", 128.0, false, _on_toggle_mode_pressed)
	_reset_all_btn = _make_button("Reset Semua", 112.0, false, _on_reset_all_pressed)
	_cancel_btn = _make_button("Batal", 88.0, false, close_cancel)
	_save_btn = _make_button("Simpan", 100.0, true, close_save)

	for b: Button in [_mode_btn, _reset_all_btn, _cancel_btn, _save_btn]:
		row2.add_child(b)

	var order: Array[Control] = [_scale_slider, _reset_item_btn, _flip_btn, _mode_btn, _reset_all_btn, _cancel_btn, _save_btn]
	for i in order.size():
		order[i].focus_previous = order[(i - 1 + order.size()) % order.size()].get_path()
		order[i].focus_next = order[(i + 1) % order.size()].get_path()


func _position_toolbar() -> void:
	if _toolbar == null:
		return
	var vp := _viewport_size()
	var safe := GameData.get_safe_margins(get_viewport())
	var tb_w := minf(560.0, vp.x - 24.0)
	_toolbar.set_anchors_preset(Control.PRESET_TOP_LEFT, false)
	_toolbar.size = Vector2(tb_w, 0.0)
	var min_h := maxf(108.0, _toolbar.get_combined_minimum_size().y)
	_toolbar.size = Vector2(tb_w, min_h)
	var x := (vp.x - tb_w) * 0.5
	var y := (vp.y - min_h - 16.0 - float(safe.get("bottom", 0.0))) if _toolbar_at_bottom else clampf(vp.y * 0.44 - min_h * 0.5, 136.0, vp.y - min_h - 16.0)
	_toolbar.position = Vector2(x, y)
	_flip_btn.text = "Tengah" if _toolbar_at_bottom else "Bawah"


func _refresh_toolbar() -> void:
	var items := _resolved_items()
	if not items.has(_selected_id):
		_selected_id = _active_ids()[0]
	var spec: Dictionary = items[_selected_id]
	var sc := float(spec["scale"])
	_selected_label.text = "%s: %d%%" % [str(spec["label"]), roundi(sc * 100.0)]
	_scale_slider.set_value_no_signal(sc)
	_mode_btn.text = "Mode: Mobile" if _mode_mobile else "Mode: Desktop"


func _on_scale_slider_changed(val: float) -> void:
	_set_item_scale(_selected_id, val)


func _on_reset_item_pressed() -> void:
	_sfx_click.play()
	_draft.erase(_selected_id)
	_refresh_toolbar()
	queue_redraw()


func _on_reset_all_pressed() -> void:
	_sfx_click.play()
	_draft.clear()
	_refresh_toolbar()
	queue_redraw()


func _on_toggle_mode_pressed() -> void:
	_sfx_click.play()
	_mode_mobile = not _mode_mobile
	if not _active_ids().has(_selected_id):
		_selected_id = _active_ids()[0]
	_refresh_toolbar()
	queue_redraw()


func _on_flip_toolbar_pressed() -> void:
	_sfx_click.play()
	_toolbar_at_bottom = not _toolbar_at_bottom
	_position_toolbar()
