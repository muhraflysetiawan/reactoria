extends Control
class_name MobileControls
## Overlay kontrol layar sentuh multi-touch simultan untuk Arena 3D Reactoria.
## Mendukung Virtual Joystick analog (auto-sprint di zona luar), drag kamera bebas,
## serta busur tombol aksi kontekstual dengan ikon siluet SVG dan tanpa redraw idle per-frame.

const FONT_BOLD := preload("res://assets/fonts/Cinzel-Bold.ttf")

const COL_OBSIDIAN := Color(0.078, 0.078, 0.11, 0.80)
const COL_OBSIDIAN_ACTIVE := Color(0.14, 0.25, 0.23, 0.92)
const COL_BTN_LIGHT := Color(0.92, 0.89, 0.82, 0.88)
const COL_BTN_LIGHT_ACTIVE := Color(0.45, 0.80, 0.72, 0.94)
const COL_ICON_BLACK := Color(0.05, 0.05, 0.07, 1.0)
const COL_BRONZE := Color(0.55, 0.50, 0.40, 0.92)
const COL_TEAL := Color(0.40, 0.72, 0.65, 1.0)
const COL_TEXT := Color(0.95, 0.92, 0.85, 1.0)
const COL_MUTED := Color(0.71, 0.68, 0.64, 0.80)
const COL_WARN := Color(1.0, 0.48, 0.34, 1.0)

const ICON_TEXTURES: Dictionary = {
	"attack_melee": preload("res://assets/ui/mobile/icon_attack_melee.svg"),
	"attack_ranged": preload("res://assets/ui/mobile/icon_attack_ranged.svg"),
	"dodge": preload("res://assets/ui/mobile/icon_dodge.svg"),
	"parry": preload("res://assets/ui/mobile/icon_parry.svg"),
	"aim": preload("res://assets/ui/mobile/icon_aim.svg"),
	"charge": preload("res://assets/ui/mobile/icon_charge.svg"),
	"jump": preload("res://assets/ui/mobile/icon_jump.svg"),
	"lock_on": preload("res://assets/ui/mobile/icon_lock_on.svg"),
}

const JOY_BASE_RADIUS: float = 68.0
const JOY_KNOB_RADIUS: float = 27.0
const JOY_DEADZONE: float = 0.12
const JOY_SPRINT_THRESHOLD: float = 0.82
const DESKTOP_MOUSE_TOUCH_ID: int = -99

var _player: PlayerController = null
var _gameplay_allowed: bool = true

# Joystick state
var _joy_rest_pos: Vector2 = Vector2(132.0, 520.0)
var _joy_origin: Vector2 = Vector2(132.0, 520.0)
var _joy_knob_pos: Vector2 = Vector2(132.0, 520.0)
var _joy_base_radius: float = JOY_BASE_RADIUS
var _joy_knob_radius: float = JOY_KNOB_RADIUS
var _joy_is_custom: bool = false
var _joy_touch_id: int = -1

# Camera drag state
var _look_touch_id: int = -1

# Action buttons geometry & active touch map (btn_id -> touch_index)
var _circle_buttons: Dictionary = {} # id -> {"pos": Vector2, "r": float, "label": String, "visible": bool}
var _swap_rect: Rect2 = Rect2()
var _swap_visible: bool = false
var _swap_label: String = "TUKAR"
var _pressed_touches: Dictionary = {} # touch_index -> btn_id

# Cached visual state for selective queue_redraw()
var _last_hud_signature: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE

	resized.connect(_recompute_layout)
	if not GameData.touch_controls_changed.is_connected(_on_touch_mode_changed):
		GameData.touch_controls_changed.connect(_on_touch_mode_changed)
	if not GameData.hud_layout_changed.is_connected(_on_hud_layout_changed):
		GameData.hud_layout_changed.connect(_on_hud_layout_changed)

	call_deferred("_bind_player")
	_recompute_layout()
	_sync_visibility()


func _bind_player() -> void:
	if not is_inside_tree():
		return
	_player = get_tree().get_first_node_in_group("player") as PlayerController
	if _player:
		if not _player.weapon_equipped_changed.is_connected(_on_weapon_changed):
			_player.weapon_equipped_changed.connect(_on_weapon_changed)
		if not _player.target_lock_changed.is_connected(_on_lock_changed):
			_player.target_lock_changed.connect(_on_lock_changed)
		if not _player.gun_ammo_changed.is_connected(_on_ammo_changed):
			_player.gun_ammo_changed.connect(_on_ammo_changed)
	_recompute_layout()
	queue_redraw()


func set_gameplay_visible(allowed: bool) -> void:
	_gameplay_allowed = allowed
	_sync_visibility()


func _on_touch_mode_changed(_active: bool) -> void:
	_sync_visibility()


func _on_hud_layout_changed() -> void:
	_recompute_layout()
	queue_redraw()


func _sync_visibility() -> void:
	var should_show := _gameplay_allowed and GameData.is_touch_controls_active()
	if visible != should_show:
		visible = should_show
	if not should_show:
		_reset_all_touches()
	else:
		_recompute_layout()
		queue_redraw()


func _on_weapon_changed(_data: Dictionary, _is_gun: bool) -> void:
	_recompute_layout()
	queue_redraw()


func _on_lock_changed(_tgt: Node3D) -> void:
	queue_redraw()


func _on_ammo_changed(_curr: int, _max_v: int) -> void:
	queue_redraw()


func _recompute_layout() -> void:
	var vp := size
	if vp.x <= 10.0 or vp.y <= 10.0:
		var viewport := get_viewport()
		vp = viewport.get_visible_rect().size if viewport else Vector2(1152.0, 648.0)

	var safe := GameData.get_safe_margins(get_viewport())
	var s_left := float(safe["left"])
	var s_right := float(safe["right"])
	var s_bottom := float(safe["bottom"])

	_joy_rest_pos = Vector2(128.0 + s_left, vp.y - 122.0 - s_bottom)
	var joy_custom := GameData.get_hud_item("joystick")
	if joy_custom.is_empty():
		_joy_is_custom = false
		_joy_base_radius = JOY_BASE_RADIUS
		_joy_knob_radius = JOY_KNOB_RADIUS
	else:
		_joy_is_custom = true
		var j_scale := float(joy_custom["scale"])
		_joy_base_radius = JOY_BASE_RADIUS * j_scale
		_joy_knob_radius = JOY_KNOB_RADIUS * j_scale
		_joy_rest_pos = GameData.clamp_hud_center(
			Vector2(float(joy_custom["x"]) * vp.x, float(joy_custom["y"]) * vp.y),
			Vector2(_joy_base_radius, _joy_base_radius), vp, 6.0
		)
	if _joy_touch_id == -1:
		_joy_origin = _joy_rest_pos
		_joy_knob_pos = _joy_rest_pos

	var atk_pos := Vector2(vp.x - 108.0 - s_right, vp.y - 104.0 - s_bottom)
	var arc_r := 112.0

	var is_bow := _player.is_bow_equipped if _player else false
	var is_gun := _player.is_gun_equipped if _player else false
	var atk_lbl := "TEMBAK" if (is_bow or is_gun) else "SERANG"
	var sec_lbl := "BIDIK" if is_bow else ("CHARGE" if is_gun else "PARRY")
	var atk_icon := "attack_ranged" if (is_bow or is_gun) else "attack_melee"
	var sec_icon := "aim" if is_bow else ("charge" if is_gun else "parry")

	var dodge_pos := atk_pos + Vector2(cos(deg_to_rad(183.0)), -sin(deg_to_rad(183.0))) * arc_r
	dodge_pos.y = minf(dodge_pos.y, vp.y - 46.0 - s_bottom)
	var sec_pos := atk_pos + Vector2(cos(deg_to_rad(135.0)), -sin(deg_to_rad(135.0))) * arc_r
	var jump_pos := atk_pos + Vector2(cos(deg_to_rad(85.0)), -sin(deg_to_rad(85.0))) * arc_r
	var lock_pos := atk_pos + Vector2(-158.0, -132.0)
	var reload_pos := atk_pos + Vector2(-84.0, -172.0)

	_circle_buttons = {
		"attack": {"pos": atk_pos, "r": 60.0, "label": atk_lbl, "icon": atk_icon, "visible": true, "scale": 1.0},
		"dodge": {"pos": dodge_pos, "r": 35.0, "label": "HINDAR", "icon": "dodge", "visible": true, "scale": 1.0},
		"secondary": {"pos": sec_pos, "r": 35.0, "label": sec_lbl, "icon": sec_icon, "visible": true, "scale": 1.0},
		"jump": {"pos": jump_pos, "r": 35.0, "label": "LOMPAT", "icon": "jump", "visible": true, "scale": 1.0},
		"lock_on": {"pos": lock_pos, "r": 35.0, "label": "KUNCI", "icon": "lock_on", "visible": true, "scale": 1.0},
		"reload": {"pos": reload_pos, "r": 35.0, "label": "ISI", "icon": "", "visible": is_gun, "scale": 1.0},
	}
	for btn_id: String in _circle_buttons:
		var bc := GameData.get_hud_item(btn_id)
		if bc.is_empty():
			continue
		var b: Dictionary = _circle_buttons[btn_id]
		var sc := float(bc["scale"])
		var r := float(b["r"]) * sc
		b["r"] = r
		b["scale"] = sc
		b["pos"] = GameData.clamp_hud_center(
			Vector2(float(bc["x"]) * vp.x, float(bc["y"]) * vp.y),
			Vector2(r, r), vp, 6.0
		)

	var slot1_id := GameData.get_slot_weapon_id(1)
	_swap_visible = not slot1_id.is_empty()
	if _swap_visible:
		var other_slot := 1 - GameData.active_slot
		var other_w := GameData.get_weapon_by_id(GameData.get_slot_weapon_id(other_slot))
		_swap_label = "TUKAR: %s" % other_w.get("formula", "Slot")
	_swap_rect = Rect2(atk_pos.x - 56.0, atk_pos.y - 222.0, 124.0, 48.0)
	var swap_custom := GameData.get_hud_item("swap")
	if not swap_custom.is_empty():
		var sw_sz := Vector2(124.0, 48.0) * float(swap_custom["scale"])
		var sw_c := GameData.clamp_hud_center(
			Vector2(float(swap_custom["x"]) * vp.x, float(swap_custom["y"]) * vp.y),
			sw_sz * 0.5, vp, 6.0
		)
		_swap_rect = Rect2(sw_c - sw_sz * 0.5, sw_sz)


func _process(_delta: float) -> void:
	if not visible or not _player:
		return
	var dodge_t := 0 if _player.dodge_cooldown_timer <= 0.05 else ceili(_player.dodge_cooldown_timer * 10.0)
	var atk_t := 0 if _player.attack_cooldown_timer <= 0.05 else ceili(_player.attack_cooldown_timer * 10.0)
	var has_lock := int(is_instance_valid(_player.locked_target))
	var aim_on := int(_player.mobile_aim_toggled)
	var low_ammo := int(_player.is_gun_equipped and (_player.gun_ammo <= 2 or _player.is_reloading))
	var sig := "%d|%d|%d|%d|%d|%d" % [dodge_t, atk_t, has_lock, aim_on, low_ammo, GameData.active_slot]
	if sig != _last_hud_signature:
		_last_hud_signature = sig
		if _swap_visible:
			var other_slot := 1 - GameData.active_slot
			var other_w := GameData.get_weapon_by_id(GameData.get_slot_weapon_id(other_slot))
			_swap_label = "TUKAR: %s" % other_w.get("formula", "Slot")
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _handle_pointer_down(st.index, st.position):
				get_viewport().set_input_as_handled()
		else:
			if _handle_pointer_up(st.index):
				get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _handle_pointer_drag(sd.index, sd.position, sd.relative):
			get_viewport().set_input_as_handled()
		return

	# Fallback mouse desktop untuk pengujian di Editor saat Kontrol Sentuh disetel Aktif
	if not DisplayServer.is_touchscreen_available() and GameData.touch_controls_mode == GameData.TouchMode.ON:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				if _handle_pointer_down(DESKTOP_MOUSE_TOUCH_ID, mb.position):
					get_viewport().set_input_as_handled()
			else:
				if _handle_pointer_up(DESKTOP_MOUSE_TOUCH_ID):
					get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			var mm := event as InputEventMouseMotion
			if _handle_pointer_drag(DESKTOP_MOUSE_TOUCH_ID, mm.position, mm.relative):
				get_viewport().set_input_as_handled()


func _is_reserved_top_right_hud(pos: Vector2) -> bool:
	var parent_hud := get_parent()
	if parent_hud:
		var battle_ov := parent_hud.get_node_or_null("BattleOverlay")
		if battle_ov and "pause_button" in battle_ov and battle_ov.pause_button != null and battle_ov.pause_button.visible:
			return (battle_ov.pause_button as Control).get_global_rect().grow(4.0).has_point(pos)
	var vp_w := size.x if size.x > 10.0 else 1152.0
	return pos.y <= 80.0 and pos.x >= vp_w - 92.0


func _hit_test_action_button(pos: Vector2) -> String:
	if _swap_visible and _swap_rect.grow(4.0).has_point(pos):
		return "swap"
	for btn_id: String in _circle_buttons:
		var b: Dictionary = _circle_buttons[btn_id]
		if not bool(b["visible"]):
			continue
		var hit_r := float(b["r"]) + 5.0
		if pos.distance_squared_to(b["pos"]) <= hit_r * hit_r:
			return btn_id
	return ""


func _handle_pointer_down(touch_id: int, pos: Vector2) -> bool:
	if _is_reserved_top_right_hud(pos):
		return false

	var hit_btn := _hit_test_action_button(pos)
	if not hit_btn.is_empty():
		_pressed_touches[touch_id] = hit_btn
		_trigger_action_button(hit_btn)
		queue_redraw()
		return true

	var vp := size if size.x > 10.0 else Vector2(1152.0, 648.0)
	var in_joy_zone := (pos.distance_to(_joy_rest_pos) <= _joy_base_radius * 1.65) if _joy_is_custom else (pos.x <= vp.x * 0.42 and pos.y >= vp.y * 0.28)
	if _joy_touch_id == -1 and in_joy_zone:
		_joy_touch_id = touch_id
		if _joy_is_custom:
			_joy_origin = GameData.clamp_hud_center(pos, Vector2(_joy_base_radius, _joy_base_radius), vp, 6.0)
		else:
			var margin := _joy_base_radius + 14.0
			_joy_origin = Vector2(
				clampf(pos.x, margin, vp.x * 0.42),
				clampf(pos.y, vp.y * 0.30, vp.y - margin)
			)
		_joy_knob_pos = pos
		_update_joystick_vector(pos)
		queue_redraw()
		return true

	if _look_touch_id == -1:
		_look_touch_id = touch_id
		return true

	return false


func _handle_pointer_drag(touch_id: int, pos: Vector2, relative: Vector2) -> bool:
	if touch_id == _joy_touch_id:
		_update_joystick_vector(pos)
		queue_redraw()
		return true

	if touch_id == _look_touch_id:
		if _player:
			_player.apply_look_delta(relative)
		return true

	return _pressed_touches.has(touch_id)


func _handle_pointer_up(touch_id: int) -> bool:
	var handled := false
	if touch_id == _joy_touch_id:
		_joy_touch_id = -1
		_joy_origin = _joy_rest_pos
		_joy_knob_pos = _joy_rest_pos
		if _player:
			_player.mobile_move_vector = Vector2.ZERO
			_player.mobile_sprint_active = false
		queue_redraw()
		handled = true

	if touch_id == _look_touch_id:
		_look_touch_id = -1
		handled = true

	if _pressed_touches.has(touch_id):
		_pressed_touches.erase(touch_id)
		queue_redraw()
		handled = true

	return handled


func _reset_all_touches() -> void:
	_joy_touch_id = -1
	_look_touch_id = -1
	_pressed_touches.clear()
	_joy_origin = _joy_rest_pos
	_joy_knob_pos = _joy_rest_pos
	if _player:
		_player.mobile_move_vector = Vector2.ZERO
		_player.mobile_sprint_active = false
	queue_redraw()


func _update_joystick_vector(pos: Vector2) -> void:
	var delta := pos - _joy_origin
	var dist := delta.length()
	var clamped_dist := minf(dist, _joy_base_radius)
	var dir := (delta / dist) if dist > 0.001 else Vector2.ZERO
	_joy_knob_pos = _joy_origin + dir * clamped_dist

	var norm := clamped_dist / maxf(1.0, _joy_base_radius)
	if not _player:
		return
	if norm < JOY_DEADZONE:
		_player.mobile_move_vector = Vector2.ZERO
		_player.mobile_sprint_active = false
	else:
		var remapped := (norm - JOY_DEADZONE) / (1.0 - JOY_DEADZONE)
		_player.mobile_move_vector = dir * clampf(remapped, 0.0, 1.0)
		_player.mobile_sprint_active = (norm >= JOY_SPRINT_THRESHOLD)


func _trigger_action_button(btn_id: String) -> void:
	if not _player or _player.is_dead:
		return
	match btn_id:
		"attack":
			_player.perform_sword_attack()
		"secondary":
			_player.trigger_mobile_secondary()
		"dodge":
			_player.perform_dodge()
		"jump":
			_player.request_mobile_jump()
		"lock_on":
			_player._toggle_lock_on()
		"reload":
			_player.perform_gun_reload()
		"swap":
			_player._try_swap_weapon(-1)


func _is_button_pressed(btn_id: String) -> bool:
	for tid in _pressed_touches:
		if _pressed_touches[tid] == btn_id:
			return true
	return false


func _draw() -> void:
	if not visible:
		return
	_draw_joystick()
	_draw_action_buttons()


func _draw_joystick() -> void:
	var sprinting := _player != null and _player.mobile_sprint_active
	var active := (_joy_touch_id != -1)
	var ring_col := COL_TEAL if sprinting else (COL_TEXT if active else COL_BRONZE)

	draw_circle(_joy_origin, _joy_base_radius, COL_OBSIDIAN)
	draw_arc(_joy_origin, _joy_base_radius, 0.0, TAU, 40, ring_col, 2.5 if sprinting else 2.0, true)
	draw_arc(_joy_origin, _joy_base_radius * JOY_SPRINT_THRESHOLD, 0.0, TAU, 32, Color(0.55, 0.50, 0.40, 0.26), 1.2, true)

	if active and _joy_knob_pos.distance_squared_to(_joy_origin) > 4.0:
		draw_line(_joy_origin, _joy_knob_pos, Color(ring_col.r, ring_col.g, ring_col.b, 0.55), 2.5, true)

	var knob_fill := COL_TEAL if sprinting else (COL_OBSIDIAN_ACTIVE if active else Color(0.18, 0.18, 0.23, 0.92))
	draw_circle(_joy_knob_pos, _joy_knob_radius, knob_fill)
	draw_arc(_joy_knob_pos, _joy_knob_radius, 0.0, TAU, 28, COL_TEXT if active else COL_BRONZE, 2.0, true)

	if sprinting:
		_draw_centered_text(_joy_origin + Vector2(0, -_joy_base_radius - _joy_knob_radius - 10.0), "LARI", 11, COL_TEAL)


func _draw_action_buttons() -> void:
	var w_data := GameData.get_weapon_data()
	var weapon_accent: Color = w_data.get("color", COL_TEAL)

	if _swap_visible:
		var sw_pressed := _is_button_pressed("swap")
		var sw_bg := COL_OBSIDIAN_ACTIVE if sw_pressed else COL_OBSIDIAN
		var sw_border := COL_TEAL if sw_pressed else COL_BRONZE
		draw_rect(_swap_rect, sw_bg, true)
		draw_rect(_swap_rect, sw_border, false, 2.0)
		var sw_font := maxi(10, roundi(12.0 * (_swap_rect.size.y / 48.0)))
		_draw_centered_text(_swap_rect.get_center() + Vector2(0, 4.0), _swap_label, sw_font, COL_TEXT)

	for btn_id: String in _circle_buttons:
		var b: Dictionary = _circle_buttons[btn_id]
		if not bool(b["visible"]):
			continue
		var pos: Vector2 = b["pos"]
		var r: float = float(b["r"])
		var lbl: String = b["label"]
		var icon_id: String = str(b.get("icon", ""))
		var icon_tex: Texture2D = ICON_TEXTURES.get(icon_id, null)
		var pressed := _is_button_pressed(btn_id)

		var toggled_on := false
		var cd_ratio := 0.0
		var cd_sec := 0.0
		var warn_state := false

		if _player:
			if btn_id == "lock_on":
				toggled_on = is_instance_valid(_player.locked_target)
			elif btn_id == "secondary":
				if _player.is_bow_equipped:
					toggled_on = _player.mobile_aim_toggled
				elif _player.attack_cooldown_timer > 0.05:
					cd_sec = _player.attack_cooldown_timer
					var max_cd := 0.75 if _player.is_gun_equipped else _player.PARRY_COOLDOWN
					cd_ratio = clampf(cd_sec / max_cd, 0.0, 1.0)
			elif btn_id == "dodge" and _player.dodge_cooldown_timer > 0.05:
				cd_sec = _player.dodge_cooldown_timer
				cd_ratio = clampf(cd_sec / maxf(0.1, _player.dodge_cooldown), 0.0, 1.0)
			elif btn_id == "reload":
				warn_state = (_player.gun_ammo <= 2 and not _player.is_reloading)

		var is_active := pressed or toggled_on
		var bg_col := (COL_BTN_LIGHT_ACTIVE if is_active else COL_BTN_LIGHT) if icon_tex != null else (COL_OBSIDIAN_ACTIVE if is_active else COL_OBSIDIAN)
		var border_col := COL_TEAL if is_active else (COL_WARN if warn_state else COL_BRONZE)
		if btn_id == "attack" and not pressed:
			border_col = weapon_accent.lightened(0.12)

		draw_circle(pos, r, bg_col)
		draw_arc(pos, r, 0.0, TAU, 36, border_col, 2.8 if btn_id == "attack" else 2.2, true)
		if btn_id == "attack":
			draw_arc(pos, r - 5.0, 0.0, TAU, 32, Color(weapon_accent.r, weapon_accent.g, weapon_accent.b, 0.45), 1.4, true)

		var icon_rect := Rect2(pos - Vector2.ONE * (r * 0.59), Vector2.ONE * (r * 1.18))
		if cd_ratio > 0.01:
			if icon_tex != null:
				draw_texture_rect(icon_tex, icon_rect, false, Color(COL_ICON_BLACK.r, COL_ICON_BLACK.g, COL_ICON_BLACK.b, 0.22))
			draw_circle(pos, r - 2.0, Color(0.03, 0.03, 0.05, 0.72))
			draw_arc(pos, r - 2.5, -PI * 0.5, -PI * 0.5 + TAU * cd_ratio, 28, COL_TEAL, 3.2, true)
			_draw_centered_text(pos + Vector2(0, 4.0), "%.1f" % cd_sec, 13, COL_TEXT)
		elif icon_tex != null:
			draw_texture_rect(icon_tex, icon_rect, false, COL_ICON_BLACK)
		else:
			var b_scale := float(b.get("scale", 1.0))
			var f_size := maxi(10, roundi((14.0 if btn_id == "attack" else 11.0) * b_scale))
			var t_col := COL_TEAL if toggled_on else (COL_WARN if warn_state else COL_TEXT)
			_draw_centered_text(pos + Vector2(0, 4.0), lbl, f_size, t_col)


func _draw_centered_text(center_pos: Vector2, txt: String, font_size: int, col: Color) -> void:
	if FONT_BOLD == null or txt.is_empty():
		return
	var str_size := FONT_BOLD.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var draw_pos := Vector2(center_pos.x - str_size.x * 0.5, center_pos.y + font_size * 0.12)
	draw_string_outline(FONT_BOLD, draw_pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0, 0, 0, 0.85))
	draw_string(FONT_BOLD, draw_pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
