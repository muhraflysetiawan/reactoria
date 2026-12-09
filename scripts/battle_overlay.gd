extends Control
class_name BattleOverlay
## Pengelola HUD arena (sisa golem & senjata aktif) serta overlay Pause, Victory, dan Game Over.
## Dioptimalkan tanpa alokasi Dictionary per-frame, pembaruan Label hanya saat nilai berubah, dan queue_redraw() selektif.

enum OverlayState {PLAYING, PAUSED, VICTORY, DEFEAT}

const MENU_SCENE := "res://scenes/main_menu.tscn"
const CAMPAIGN_MAP_SCENE := "res://scenes/campaign_map.tscn"
const COMBINE_SCENE := "res://scenes/combine_element.tscn"
const SettingsPanelScript := preload("res://scripts/settings_panel.gd")
const FONT_BOLD := preload("res://assets/fonts/Cinzel-Bold.ttf")

@onready var status_label: Label = %StatusLabel
@onready var pause_button: Button = %PauseButton
@onready var combat_hints_panel: PanelContainer = %CombatHintsPanel
@onready var target_panel: PanelContainer = %TargetPanel
@onready var target_name_label: Label = %TargetNameLabel
@onready var target_status_label: Label = %TargetStatusLabel
@onready var target_hp_bar: ProgressBar = %TargetHpBar
@onready var target_hp_text: Label = %TargetHpText
@onready var weapon_badge_label: Label = %WeaponBadgeLabel
@onready var combat_readiness_label: Label = %CombatReadinessLabel
@onready var modal_root: Control = %ModalRoot
@onready var modal_title: Label = %ModalTitle
@onready var modal_summary: Label = %ModalSummary
@onready var buttons_box: VBoxContainer = %ButtonsBox
@onready var settings_panel: SettingsPanelScript = %SettingsPanel

var _state: OverlayState = OverlayState.PLAYING
var _total_enemies: int = 0
var _remaining_enemies: int = 0
var _elapsed_time: float = 0.0
var _player: PlayerController = null
var _enemies: Array[Node] = []
var _tracked_enemy: Node = null
var _recent_target_timer: float = 0.0
var _vignette_color: Color = Color(0.88, 0.22, 0.22, 0.0)
var _vignette_alpha: float = 0.0
var _parry_flash_timer: float = 0.0
var _had_canvas_draw: bool = false

var _target_fill_sb: StyleBoxFlat = null
var _last_readiness_key: String = ""

var _sfx_hover: AudioStreamPlayer
var _sfx_click: AudioStreamPlayer
var _first_button: Button = null


static func _set_label_if_changed(lbl: Label, txt: String) -> void:
	if lbl.text != txt:
		lbl.text = txt


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	modal_root.visible = false

	var base_fill := target_hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if base_fill:
		_target_fill_sb = base_fill.duplicate() as StyleBoxFlat
		target_hp_bar.add_theme_stylebox_override("fill", _target_fill_sb)

	var sfx := GameData.attach_ui_sfx(self)
	_sfx_hover = sfx[0]
	_sfx_click = sfx[1]

	pause_button.pressed.connect(_on_pause_button_pressed)
	if not GameData.touch_controls_changed.is_connected(_on_touch_controls_changed):
		GameData.touch_controls_changed.connect(_on_touch_controls_changed)

	settings_panel.closed.connect(_on_settings_closed)
	call_deferred("_bind_arena_entities")


func _bind_arena_entities() -> void:
	if not is_inside_tree():
		return

	var enemies := get_tree().get_nodes_in_group("enemies")
	_enemies = enemies
	_total_enemies = enemies.size()
	_remaining_enemies = _total_enemies
	for enemy in enemies:
		if enemy.has_signal("died") and not enemy.died.is_connected(_on_enemy_died):
			enemy.died.connect(_on_enemy_died)
		if enemy.has_signal("hit_taken") and not enemy.hit_taken.is_connected(_on_enemy_hit):
			enemy.hit_taken.connect(_on_enemy_hit)

	_player = get_tree().get_first_node_in_group("player") as PlayerController
	if _player:
		if not _player.died.is_connected(_on_player_died):
			_player.died.connect(_on_player_died)
		if not _player.damaged.is_connected(_on_player_damaged):
			_player.damaged.connect(_on_player_damaged)
		if not _player.parry_succeeded.is_connected(_on_player_parried):
			_player.parry_succeeded.connect(_on_player_parried)
		if not _player.target_lock_changed.is_connected(_on_target_lock_changed):
			_player.target_lock_changed.connect(_on_target_lock_changed)
		if not _player.weapon_equipped_changed.is_connected(_on_weapon_changed):
			_player.weapon_equipped_changed.connect(_on_weapon_changed)

	_refresh_weapon_badge()
	_sync_mobile_hud_layout()
	_refresh_status_hud()


func _process(delta: float) -> void:
	if _state == OverlayState.PLAYING and not get_tree().paused:
		if _remaining_enemies > 0:
			_elapsed_time += delta
		if _recent_target_timer > 0.0:
			_recent_target_timer = maxf(0.0, _recent_target_timer - delta)
		if _parry_flash_timer > 0.0:
			_parry_flash_timer = maxf(0.0, _parry_flash_timer - delta)
		if _vignette_alpha > 0.0:
			_vignette_alpha = maxf(0.0, _vignette_alpha - delta * 1.45)

		_refresh_target_panel()
		_refresh_readiness_strip()

		var needs_draw := _needs_overlay_draw()
		if needs_draw or _had_canvas_draw:
			_had_canvas_draw = needs_draw
			queue_redraw()
	elif _vignette_alpha > 0.0 or _had_canvas_draw:
		_vignette_alpha = 0.0
		_had_canvas_draw = false
		queue_redraw()


func _needs_overlay_draw() -> bool:
	if _vignette_alpha > 0.01:
		return true
	if _player != null and is_instance_valid(_player.locked_target):
		return true
	if _remaining_enemies <= 0:
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var vp := get_viewport_rect().size
	var margin := 34.0
	var inner_rect := Rect2(Vector2(margin, margin), vp - Vector2(margin * 2.0, margin * 2.0))
	for enemy in _enemies:
		if not is_instance_valid(enemy) or not enemy.is_in_group("enemies"):
			continue
		var world_pos: Vector3 = (enemy as Node3D).global_position + Vector3(0, 1.4, 0)
		if cam.is_position_behind(world_pos) or not inner_rect.has_point(cam.unproject_position(world_pos)):
			return true
	return false


func _draw() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return

	if _vignette_alpha > 0.01:
		var col := Color(_vignette_color.r, _vignette_color.g, _vignette_color.b, _vignette_alpha)
		var border := 26.0
		draw_rect(Rect2(0, 0, vp.x, border), col)
		draw_rect(Rect2(0, vp.y - border, vp.x, border), col)
		draw_rect(Rect2(0, border, border, vp.y - border * 2.0), col)
		draw_rect(Rect2(vp.x - border, border, border, vp.y - border * 2.0), col)

	if _state != OverlayState.PLAYING or get_tree().paused:
		return

	var cam := get_viewport().get_camera_3d()
	if not cam:
		return

	var lock_tgt: Node3D = _player.locked_target if _player else null
	if lock_tgt and is_instance_valid(lock_tgt):
		var lock_world := lock_tgt.global_position + Vector3(0, 1.3, 0)
		if not cam.is_position_behind(lock_world):
			var p2 := cam.unproject_position(lock_world)
			if Rect2(Vector2.ZERO, vp).has_point(p2):
				var accent := Color(0.4, 0.72, 0.65, 0.95)
				var r := 14.0
				draw_arc(p2, r, 0.0, TAU, 24, Color(0, 0, 0, 0.7), 4.0, true)
				draw_arc(p2, r, 0.0, TAU, 24, accent, 2.0, true)
				draw_circle(p2, 3.0, accent)

	var margin := 34.0
	var center := vp * 0.5
	var inner_rect := Rect2(Vector2(margin, margin), vp - Vector2(margin * 2.0, margin * 2.0))
	for enemy in _enemies:
		if not is_instance_valid(enemy) or not enemy.is_in_group("enemies"):
			continue
		var world_pos: Vector3 = (enemy as Node3D).global_position + Vector3(0, 1.4, 0)
		var behind := cam.is_position_behind(world_pos)
		var screen_pos := cam.unproject_position(world_pos)
		if not behind and inner_rect.has_point(screen_pos):
			continue
		var dir := screen_pos - center
		if behind:
			dir = -dir
		if dir.length_squared() < 0.001:
			dir = Vector2.UP
		dir = dir.normalized()
		var max_x := center.x - margin
		var max_y := center.y - margin
		var tx := max_x / absf(dir.x) if absf(dir.x) > 0.0001 else 99999.0
		var ty := max_y / absf(dir.y) if absf(dir.y) > 0.0001 else 99999.0
		var edge_pos := center + dir * minf(tx, ty)
		var el_col: Color = enemy.get("element_color") if "element_color" in enemy else Color(0.9, 0.85, 0.7)
		var marker_col := el_col.lightened(0.25)
		var perp := Vector2(-dir.y, dir.x)
		var pts := PackedVector2Array([
			edge_pos + dir * 9.0,
			edge_pos - dir * 5.0 + perp * 6.0,
			edge_pos - dir * 5.0 - perp * 6.0,
		])
		draw_colored_polygon(pts, marker_col)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0, 0, 0, 0.85), 1.8, true)


func _unhandled_input(event: InputEvent) -> void:
	if settings_panel.visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if _state == OverlayState.PLAYING:
			_open_pause()
			get_viewport().set_input_as_handled()
		elif _state == OverlayState.PAUSED:
			_resume_game()
			get_viewport().set_input_as_handled()


func _refresh_weapon_badge(w_override: Dictionary = {}) -> void:
	var w := w_override if not w_override.is_empty() else GameData.get_weapon_data()
	_set_label_if_changed(weapon_badge_label, "%s  %s" % [w.get("formula", ""), w.get("name", "Senjata")])


func _on_weapon_changed(data: Dictionary, _is_gun: bool) -> void:
	_refresh_weapon_badge(data)
	_last_readiness_key = ""
	_refresh_status_hud()


func _on_enemy_hit(golem: Node) -> void:
	var lock_tgt: Node3D = _player.locked_target if _player else null
	if lock_tgt == null:
		_tracked_enemy = golem
		_recent_target_timer = 6.0
		_refresh_target_panel()


func _on_target_lock_changed(target: Node3D) -> void:
	if target != null:
		_tracked_enemy = target
		_recent_target_timer = 6.0
	else:
		_recent_target_timer = 0.0
		_tracked_enemy = null
	_last_readiness_key = ""
	_refresh_target_panel()
	_refresh_readiness_strip()
	queue_redraw()


func _on_player_damaged(_amount: float) -> void:
	_vignette_color = Color(0.88, 0.22, 0.22, 1.0)
	_vignette_alpha = 0.34
	_had_canvas_draw = true
	queue_redraw()


func _on_player_parried() -> void:
	_vignette_color = Color(0.4, 0.85, 0.78, 1.0)
	_vignette_alpha = 0.32
	_parry_flash_timer = 1.1
	_last_readiness_key = ""
	_refresh_readiness_strip()
	_had_canvas_draw = true
	queue_redraw()


func _on_enemy_died(golem: Node) -> void:
	if _tracked_enemy == golem:
		_tracked_enemy = null
		_refresh_target_panel()
	_remaining_enemies = maxi(0, _remaining_enemies - 1)
	_refresh_status_hud()
	if _remaining_enemies == 0 and _total_enemies > 0 and _state == OverlayState.PLAYING:
		get_tree().create_timer(1.2, false).timeout.connect(func():
			if is_inside_tree() and _state == OverlayState.PLAYING:
				_open_victory()
		)


func _on_player_died() -> void:
	if _state == OverlayState.PLAYING or _state == OverlayState.PAUSED:
		_open_defeat()


func _on_pause_button_pressed() -> void:
	if _state == OverlayState.PLAYING:
		_sfx_click.play()
		_open_pause()


func _on_touch_controls_changed(_active: bool) -> void:
	_sync_mobile_hud_layout()
	_refresh_status_hud()


func _sync_mobile_hud_layout() -> void:
	var touch_on := GameData.is_touch_controls_active()
	var playing := (_state == OverlayState.PLAYING)
	var safe := GameData.get_safe_margins(get_viewport())
	var s_right := float(safe["right"])

	pause_button.visible = touch_on and playing
	pause_button.offset_right = -24.0 - s_right
	pause_button.offset_left = -72.0 - s_right
	combat_hints_panel.visible = not touch_on

	var top_chip := get_node_or_null("TopStatusChip") as Control
	if top_chip:
		top_chip.offset_left = -224.0 if touch_on else -220.0
		top_chip.offset_right = 212.0 if touch_on else 220.0

	var parent_hud := get_parent()
	if parent_hud:
		var ammo_node := parent_hud.get_node_or_null("AmmoUI") as Control
		if ammo_node:
			var right_pad := (-84.0 - s_right) if touch_on else -32.0
			var ammo_w := 256.0 if touch_on else 288.0
			ammo_node.offset_right = right_pad
			ammo_node.offset_left = right_pad - ammo_w
		var mobile_ctrl := parent_hud.get_node_or_null("MobileControls")
		if mobile_ctrl and mobile_ctrl.has_method("set_gameplay_visible"):
			mobile_ctrl.set_gameplay_visible(playing)


func _refresh_status_hud() -> void:
	var touch_on := GameData.is_touch_controls_active()
	var w0 := GameData.get_weapon_by_id(GameData.get_slot_weapon_id(0))
	var w1 := GameData.get_weapon_by_id(GameData.get_slot_weapon_id(1))
	var weapon_str := ""
	if w1.is_empty():
		var w := w0 if not w0.is_empty() else GameData.get_weapon_data()
		weapon_str = "%s (%s)" % [w.get("name", "Senjata"), w.get("formula", "")] if touch_on else "[1] %s (%s)" % [w.get("name", "Senjata"), w.get("formula", "")]
	else:
		var m0 := "*" if GameData.active_slot == 0 else ""
		var m1 := "*" if GameData.active_slot == 1 else ""
		if touch_on:
			weapon_str = "1%s: %s  |  2%s: %s" % [m0, w0.get("formula", "?"), m1, w1.get("formula", "?")]
		else:
			weapon_str = "[1%s] %s  [2%s] %s  |  [Q] Tukar" % [
				m0, w0.get("formula", "?"), m1, w1.get("formula", "?")
			]
	var prefix := ""
	if GameData.is_campaign_mode():
		var st := GameData.get_current_stage()
		prefix = "Stage %d: %s  |  " % [int(st["stage_number"]), st["title"]]
	var pause_suffix := "" if touch_on else "  |  [ESC] Jeda"
	_set_label_if_changed(status_label, "%s%s  |  Golem: %d/%d%s" % [
		prefix, weapon_str, _remaining_enemies, _total_enemies, pause_suffix
	])
	if not touch_on:
		_refresh_readiness_strip()


func _refresh_target_panel() -> void:
	var lock_tgt: Node3D = _player.locked_target if _player else null
	var target: Node = lock_tgt if is_instance_valid(lock_tgt) else _tracked_enemy
	if target == null or not is_instance_valid(target) or not target.is_in_group("enemies") or (lock_tgt == null and _recent_target_timer <= 0.0):
		if target_panel.visible:
			target_panel.visible = false
		return

	if not target_panel.visible:
		target_panel.visible = true

	var title_str: String = target.get("golem_title") if "golem_title" in target else target.name
	_set_label_if_changed(target_name_label, title_str)

	var curr_hp: float = float(target.get("current_health")) if "current_health" in target else 0.0
	var max_hp: float = float(target.get("max_health")) if "max_health" in target else 1.0
	var clamped_max := maxf(1.0, max_hp)
	if not is_equal_approx(target_hp_bar.max_value, clamped_max):
		target_hp_bar.max_value = clamped_max
	var clamped_hp := clampf(curr_hp, 0.0, max_hp)
	if not is_equal_approx(target_hp_bar.value, clamped_hp):
		target_hp_bar.value = clamped_hp
	_set_label_if_changed(target_hp_text, "%d / %d HP" % [ceili(curr_hp), roundi(max_hp)])

	if _target_fill_sb and "element_color" in target:
		var ec: Color = target.get("element_color")
		var desired_col := ec.lightened(0.18)
		if _target_fill_sb.bg_color != desired_col:
			_target_fill_sb.bg_color = desired_col

	var st: String = target.get("active_status") if "active_status" in target else ""
	var st_t: float = float(target.get("status_timer")) if "status_timer" in target else 0.0
	if st != "" and st_t > 0.0:
		var meta: Dictionary = GameData.STATUS_DISPLAY.get(st, {})
		_set_label_if_changed(target_status_label, "[%s %ds]" % [meta.get("label", st.to_upper()), ceili(st_t)])
		target_status_label.modulate = meta.get("color", Color(0.4, 0.72, 0.65))
		if not target_status_label.visible:
			target_status_label.visible = true
	elif target_status_label.visible:
		target_status_label.visible = false


func _refresh_readiness_strip() -> void:
	if not _player:
		return

	var dodge_cd := _player.dodge_cooldown_timer
	var dodge_tenths := 0 if dodge_cd <= 0.05 else ceili(dodge_cd * 10.0)
	var is_bow := _player.is_bow_equipped
	var is_gun := _player.is_gun_equipped
	var aiming := _player.is_aiming
	var parry_flash := _parry_flash_timer > 0.0
	var atk_cd := _player.attack_cooldown_timer
	var atk_tenths := 0 if (is_bow or is_gun or parry_flash or atk_cd <= 0.05) else ceili(atk_cd * 10.0)
	var has_lock := is_instance_valid(_player.locked_target)

	var state_key := "%d|%d|%d|%d|%d|%d|%d" % [
		dodge_tenths, int(is_bow), int(is_gun), int(aiming), int(parry_flash), atk_tenths, int(has_lock)
	]
	if state_key == _last_readiness_key:
		return
	_last_readiness_key = state_key

	var dodge_txt := "Siap" if dodge_tenths == 0 else "%.1fs" % (float(dodge_tenths) * 0.1)
	var sec_txt := ""
	if is_bow:
		sec_txt = "[RMB] Zoom: Aktif" if aiming else "[RMB] Zoom: Siap"
	elif is_gun:
		sec_txt = "[RMB] Charge  |  [R] Reload"
	elif parry_flash:
		sec_txt = "[RMB] PARRY BERHASIL!"
	elif atk_tenths > 0:
		sec_txt = "[RMB] Parry: %.1fs" % (float(atk_tenths) * 0.1)
	else:
		sec_txt = "[RMB] Parry: Siap"

	var lock_txt := "Terkunci" if has_lock else "Bebas"
	combat_readiness_label.text = "[C/Ctrl] Dodge: %s  |  %s  |  [MMB/X] %s" % [dodge_txt, sec_txt, lock_txt]


func _open_pause() -> void:
	var summary := "Golem tersisa: %d dari %d  |  Waktu: %s" % [_remaining_enemies, _total_enemies, GameData.format_time(_elapsed_time)]
	if GameData.is_campaign_mode():
		var st := GameData.get_current_stage()
		summary = "Stage %d: %s  |  %s" % [int(st["stage_number"]), st["title"], summary]
	var hub_action := {"label": "Peta Campaign", "highlight": false, "callback": func(): _go_to_scene(CAMPAIGN_MAP_SCENE)} if GameData.is_campaign_mode() else {"label": "Menu Utama", "highlight": false, "callback": func(): _go_to_scene(MENU_SCENE)}
	var actions: Array[Dictionary] = [
		{"label": "Lanjutkan", "highlight": true, "callback": _resume_game},
		{"label": "Pengaturan", "highlight": false, "callback": _open_settings},
		{"label": "Ulangi Arena", "highlight": false, "callback": _retry_arena},
		{"label": "Ganti Senjata", "highlight": false, "callback": func(): _go_to_scene(COMBINE_SCENE)},
		hub_action,
	]
	_show_modal(OverlayState.PAUSED, "Permainan Dijeda", Color(0.95, 0.92, 0.85, 1.0), summary, actions)


func _open_victory() -> void:
	var res := GameData.complete_current_stage(_elapsed_time)
	var summary := "Seluruh %d Golem dikalahkan dalam %s." % [_total_enemies, GameData.format_time(_elapsed_time)]
	var actions: Array[Dictionary] = []

	if bool(res.get("campaign_mode", false)):
		var st: Dictionary = res["stage"]
		var parts: Array[String] = []
		var record_note := " (Rekor Baru!)" if bool(res.get("is_new_best", false)) else ""
		parts.append("Stage %d (%s) ditaklukkan dalam %s%s." % [
			int(st["stage_number"]), st["title"], GameData.format_time(_elapsed_time), record_note
		])
		var new_els: Array = res.get("newly_unlocked_elements", [])
		if not new_els.is_empty():
			parts.append("Unsur Baru Terbuka: %s." % ", ".join(new_els))
		var next_idx := int(res.get("newly_unlocked_stage_index", -1))
		if next_idx >= 0 and next_idx < GameData.CAMPAIGN_STAGES.size():
			var next_st: Dictionary = GameData.CAMPAIGN_STAGES[next_idx]
			parts.append("Stage Baru Terbuka: Stage %d - %s." % [int(next_st["stage_number"]), next_st["title"]])
		elif not bool(res.get("has_next_stage", false)):
			parts.append("Seluruh stage Campaign Reactoria telah ditaklukkan!")
		summary = "\n".join(parts)

		if bool(res.get("has_next_stage", false)):
			var next_num := GameData.current_stage_index + 2
			actions = [
				{"label": "Lanjut Stage %d" % next_num, "highlight": true, "callback": _advance_to_next_stage},
				{"label": "Main Lagi", "highlight": false, "callback": _retry_arena},
				{"label": "Peta Campaign", "highlight": false, "callback": func(): _go_to_scene(CAMPAIGN_MAP_SCENE)},
				{"label": "Menu Utama", "highlight": false, "callback": func(): _go_to_scene(MENU_SCENE)},
			]
		else:
			actions = [
				{"label": "Peta Campaign", "highlight": true, "callback": func(): _go_to_scene(CAMPAIGN_MAP_SCENE)},
				{"label": "Main Lagi", "highlight": false, "callback": _retry_arena},
				{"label": "Racik Senjata Lain", "highlight": false, "callback": func(): _go_to_scene(COMBINE_SCENE)},
				{"label": "Menu Utama", "highlight": false, "callback": func(): _go_to_scene(MENU_SCENE)},
			]
	else:
		actions = [
			{"label": "Main Lagi", "highlight": true, "callback": _retry_arena},
			{"label": "Racik Senjata Lain", "highlight": false, "callback": func(): _go_to_scene(COMBINE_SCENE)},
			{"label": "Menu Utama", "highlight": false, "callback": func(): _go_to_scene(MENU_SCENE)},
		]

	_show_modal(OverlayState.VICTORY, "Arena Takluk", Color(0.4, 0.72, 0.65, 1.0), summary, actions)


func _open_defeat() -> void:
	var defeated := maxi(0, _total_enemies - _remaining_enemies)
	var summary := "Golem dikalahkan: %d dari %d  |  Bertahan: %s" % [defeated, _total_enemies, GameData.format_time(_elapsed_time)]
	if GameData.is_campaign_mode():
		var st := GameData.get_current_stage()
		summary = "Stage %d: %s\n%s" % [int(st["stage_number"]), st["title"], summary]
	_show_modal(
		OverlayState.DEFEAT,
		"Tumbang di Arena",
		Color(0.88, 0.34, 0.34, 1.0),
		summary,
		[
			{"label": "Coba Lagi", "highlight": true, "callback": _retry_arena},
			{"label": "Ganti Senjata", "highlight": false, "callback": func(): _go_to_scene(COMBINE_SCENE)},
			{"label": "Peta Campaign", "highlight": false, "callback": func(): _go_to_scene(CAMPAIGN_MAP_SCENE)},
			{"label": "Menu Utama", "highlight": false, "callback": func(): _go_to_scene(MENU_SCENE)},
		]
	)


func _advance_to_next_stage() -> void:
	var next_idx := GameData.current_stage_index + 1
	if next_idx >= 0 and next_idx < GameData.CAMPAIGN_STAGES.size():
		GameData.current_stage_index = next_idx
		GameData.sanitize_loadout_for_unlocks()
		_go_to_scene(COMBINE_SCENE, "portal")
	else:
		_go_to_scene(CAMPAIGN_MAP_SCENE, "wipe")


func _show_modal(target_state: OverlayState, title_text: String, title_color: Color, summary_text: String, actions: Array[Dictionary]) -> void:
	_state = target_state
	_sync_mobile_hud_layout()
	get_tree().paused = true
	if _player:
		_player.release_mouse()
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	modal_title.text = title_text
	modal_title.add_theme_color_override("font_color", title_color)
	modal_summary.text = summary_text

	for child in buttons_box.get_children():
		child.queue_free()

	_first_button = null
	var built_buttons: Array[Button] = []
	for action in actions:
		var btn := _build_shader_button(action["label"], bool(action.get("highlight", false)), action["callback"])
		built_buttons.append(btn)
		if _first_button == null:
			_first_button = btn

	for i in built_buttons.size():
		var b := built_buttons[i]
		var prev_path := built_buttons[(i - 1 + built_buttons.size()) % built_buttons.size()].get_path()
		var next_path := built_buttons[(i + 1) % built_buttons.size()].get_path()
		b.focus_neighbor_top = prev_path
		b.focus_neighbor_bottom = next_path
		b.focus_previous = prev_path
		b.focus_next = next_path

	modal_root.visible = true
	modal_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(modal_root, "modulate:a", 1.0, 0.18).set_ease(Tween.EASE_OUT)

	if _first_button:
		_first_button.call_deferred("grab_focus")


func _build_shader_button(label_text: String, highlighted: bool, callback: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(280, 50)
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)

	var normal_sb := StyleBoxFlat.new()
	normal_sb.set_corner_radius_all(6)
	normal_sb.set_border_width_all(2)
	normal_sb.bg_color = Color(0.14, 0.22, 0.20, 0.92) if highlighted else Color(0.10, 0.10, 0.12, 0.88)
	normal_sb.border_color = Color(0.40, 0.72, 0.65, 1.0) if highlighted else Color(0.55, 0.50, 0.40, 0.85)

	var hover_sb := normal_sb.duplicate() as StyleBoxFlat
	hover_sb.bg_color = Color(0.16, 0.28, 0.26, 0.96)
	hover_sb.border_color = Color(0.40, 0.72, 0.65, 1.0)

	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", hover_sb)
	btn.add_theme_stylebox_override("focus", hover_sb)
	btn.mouse_entered.connect(func(): _sfx_hover.play())
	btn.pressed.connect(func():
		_sfx_click.play()
		callback.call()
	)

	buttons_box.add_child(btn)
	return btn


func _resume_game() -> void:
	_state = OverlayState.PLAYING
	modal_root.visible = false
	get_tree().paused = false
	_sync_mobile_hud_layout()
	if _player:
		_player.capture_mouse()
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _open_settings() -> void:
	settings_panel.open()


func _on_settings_closed() -> void:
	if modal_root.visible and _first_button and is_instance_valid(_first_button):
		_first_button.call_deferred("grab_focus")


func _retry_arena() -> void:
	var title := ""
	var sub := ""
	if GameData.is_campaign_mode():
		var st := GameData.get_current_stage()
		title = "STAGE %d - %s" % [int(st["stage_number"]), st["title"].to_upper()]
		sub = st["enemy_summary"]
	GameData.reload_scene_with_transition(0.38, "fade", title, sub)


func _go_to_scene(scene_path: String, style: String = "") -> void:
	var chosen_style := style
	if chosen_style.is_empty():
		chosen_style = "wipe" if scene_path in [COMBINE_SCENE, CAMPAIGN_MAP_SCENE] else "fade"
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	GameData.fade_to_scene(self, scene_path, 0.42, chosen_style)
