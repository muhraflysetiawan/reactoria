extends Control
## Peta Campaign Reactoria - menampilkan 6 stage di atas worldmap beserta status, hadiah unsur, dan waktu terbaik.

const MENU_SCENE := "res://scenes/main_menu.tscn"
const COMBINE_SCENE := "res://scenes/combine_element.tscn"
const FONT_BOLD := preload("res://assets/fonts/Cinzel-Bold.ttf")

const COL_OBSIDIAN := Color(0.078, 0.078, 0.11, 0.94)
const COL_BRONZE := Color(0.55, 0.50, 0.40, 0.90)
const COL_TEAL := Color(0.40, 0.72, 0.65, 1.0)
const COL_TEXT := Color(0.95, 0.92, 0.85, 1.0)
const COL_MUTED := Color(0.71, 0.68, 0.64, 1.0)
const PIN_SIZE := Vector2(68.0, 56.0)

@onready var map_background: TextureRect = %MapBackground
@onready var pins_layer: Control = %PinsLayer
@onready var briefing_panel: PanelContainer = %BriefingPanel
@onready var back_btn: Button = %BackBtn
@onready var progress_label: Label = %ProgressLabel
@onready var reset_btn: Button = %ResetBtn

@onready var stage_kicker_label: Label = %StageKickerLabel
@onready var stage_status_label: Label = %StageStatusLabel
@onready var stage_title_label: Label = %StageTitleLabel
@onready var stage_location_label: Label = %StageLocationLabel
@onready var stage_enemies_label: Label = %StageEnemiesLabel
@onready var stage_hint_label: Label = %StageHintLabel
@onready var stage_reward_label: Label = %StageRewardLabel
@onready var stage_best_time_label: Label = %StageBestTimeLabel
@onready var enter_frame: ColorRect = %EnterFrame
@onready var enter_button: Button = %EnterButton

var _sfx_hover: AudioStreamPlayer
var _sfx_click: AudioStreamPlayer
var _pin_buttons: Array[Button] = []
var _selected_stage_index: int = 0
var _confirm_reset: bool = false
var _reset_confirm_timer: float = 0.0
var _transitioning: bool = false


func _ready() -> void:
	GameData.ensure_menu_bgm_playing()
	var sfx := GameData.attach_ui_sfx(self)
	_sfx_hover = sfx[0]
	_sfx_click = sfx[1]
	_selected_stage_index = clampi(
		GameData.current_stage_index if GameData.is_campaign_mode() else GameData.highest_unlocked_stage,
		0,
		GameData.CAMPAIGN_STAGES.size() - 1
	)
	GameData.current_stage_index = _selected_stage_index
	GameData.sanitize_loadout_for_unlocks()

	back_btn.pressed.connect(_on_back_pressed)
	back_btn.mouse_entered.connect(func(): _sfx_hover.play())
	reset_btn.pressed.connect(_on_reset_pressed)
	reset_btn.mouse_entered.connect(func(): _sfx_hover.play())
	enter_button.pressed.connect(_on_enter_pressed)
	GameData.connect_shader_button(enter_button, enter_frame, _sfx_hover)

	map_background.resized.connect(_layout_stage_pins)
	enter_frame.resized.connect(func():
		var mat := enter_frame.material as ShaderMaterial
		if mat:
			mat.set_shader_parameter("rect_size", enter_frame.size)
	)
	_build_stage_pins()
	_refresh_ui()
	_prepare_entrance()
	call_deferred("_layout_stage_pins")
	call_deferred("_register_reveal")
	call_deferred("_focus_selected_pin")


func _prepare_entrance() -> void:
	briefing_panel.modulate.a = 0.0
	for btn in _pin_buttons:
		btn.scale = Vector2(0.76, 0.76)
		btn.modulate.a = 0.0


func _register_reveal() -> void:
	GameData.on_next_reveal(self, _play_entrance)


func _play_entrance() -> void:
	if not is_inside_tree():
		return
	const BASE_LEFT := 20.0
	const PANEL_WIDTH := 304.0
	briefing_panel.modulate.a = 0.0
	briefing_panel.offset_left = BASE_LEFT - 24.0
	briefing_panel.offset_right = BASE_LEFT + PANEL_WIDTH - 24.0
	var tw_panel := create_tween().set_parallel(true)
	tw_panel.tween_property(briefing_panel, "modulate:a", 1.0, 0.34).set_ease(Tween.EASE_OUT)
	tw_panel.tween_method(func(dx: float):
		if is_instance_valid(briefing_panel):
			briefing_panel.offset_left = BASE_LEFT + dx
			briefing_panel.offset_right = BASE_LEFT + PANEL_WIDTH + dx
	, -24.0, 0.0, 0.36).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)

	for layer in [map_background, pins_layer]:
		layer.pivot_offset = layer.size * 0.5
		layer.scale = Vector2(1.022, 1.022)
		var tw_scale := create_tween()
		tw_scale.tween_property(layer, "scale", Vector2.ONE, 0.44).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)

	var just_unlocked := GameData.consume_last_unlocked_stage_anim()
	for i in _pin_buttons.size():
		var btn := _pin_buttons[i]
		var tw_pin := create_tween().set_parallel(true)
		tw_pin.tween_property(btn, "modulate:a", 1.0, 0.24).set_delay(i * 0.045).set_ease(Tween.EASE_OUT)
		tw_pin.tween_property(btn, "scale", Vector2.ONE, 0.26).set_delay(i * 0.045).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

	if just_unlocked >= 0 and just_unlocked < _pin_buttons.size():
		var unlocked_btn := _pin_buttons[just_unlocked]
		var tw_unlock := create_tween()
		tw_unlock.tween_interval(0.32)
		tw_unlock.tween_property(unlocked_btn, "scale", Vector2(1.20, 1.20), 0.16).set_ease(Tween.EASE_OUT)
		tw_unlock.tween_property(unlocked_btn, "scale", Vector2.ONE, 0.22).set_ease(Tween.EASE_IN_OUT)


func _process(delta: float) -> void:
	if _confirm_reset:
		_reset_confirm_timer -= delta
		if _reset_confirm_timer <= 0.0:
			_confirm_reset = false
			reset_btn.text = "Reset Progres"


func _build_stage_pins() -> void:
	for child in pins_layer.get_children():
		child.queue_free()
	_pin_buttons.clear()

	for i in GameData.CAMPAIGN_STAGES.size():
		var stage: Dictionary = GameData.CAMPAIGN_STAGES[i]
		var btn := Button.new()
		btn.custom_minimum_size = PIN_SIZE
		btn.size = PIN_SIZE
		btn.focus_mode = Control.FOCUS_ALL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.clip_text = false
		btn.tooltip_text = "Stage %d: %s" % [int(stage["stage_number"]), stage["title"]]
		btn.add_theme_font_override("font", FONT_BOLD)
		btn.add_theme_font_size_override("font_size", 15)
		btn.pressed.connect(_on_pin_pressed.bind(i))
		btn.focus_entered.connect(_on_pin_selected.bind(i, false))
		btn.mouse_entered.connect(func():
			_sfx_hover.play()
			var tw := create_tween()
			tw.tween_property(btn, "scale", Vector2(1.06, 1.06), 0.1)
		)
		btn.mouse_exited.connect(func():
			var tw := create_tween()
			tw.tween_property(btn, "scale", Vector2.ONE, 0.14)
		)
		btn.pivot_offset = PIN_SIZE * 0.5
		pins_layer.add_child(btn)
		_pin_buttons.append(btn)

	for i in _pin_buttons.size():
		var b := _pin_buttons[i]
		var prev_path := _pin_buttons[(i - 1 + _pin_buttons.size()) % _pin_buttons.size()].get_path()
		var next_path := _pin_buttons[(i + 1) % _pin_buttons.size()].get_path()
		b.focus_neighbor_left = prev_path
		b.focus_neighbor_bottom = prev_path
		b.focus_neighbor_right = next_path
		b.focus_neighbor_top = next_path


func _layout_stage_pins() -> void:
	if map_background.texture == null:
		return
	var rect := map_background.get_rect()
	var tex_size := map_background.texture.get_size()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0 or tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return

	# Cocokkan posisi pad (u, v) dengan proyeksi STRETCH_KEEP_ASPECT_COVERED
	var scale_factor := maxf(rect.size.x / tex_size.x, rect.size.y / tex_size.y)
	var drawn_size := tex_size * scale_factor
	var img_offset := (rect.size - drawn_size) * 0.5

	for i in GameData.CAMPAIGN_STAGES.size():
		if i >= _pin_buttons.size():
			break
		var btn := _pin_buttons[i]
		var uv: Vector2 = GameData.CAMPAIGN_STAGES[i]["map_uv"]
		var center_pos := img_offset + Vector2(uv.x * drawn_size.x, uv.y * drawn_size.y)
		btn.position = center_pos - PIN_SIZE * 0.5


func _refresh_ui() -> void:
	var cleared_count := GameData.cleared_stages.size()
	var total_stages := GameData.CAMPAIGN_STAGES.size()
	progress_label.text = "Stage Takluk: %d/%d  |  Unsur: %d/8" % [
		cleared_count, total_stages, GameData.unlocked_elements.size()
	]

	for i in _pin_buttons.size():
		_style_pin_button(i)

	var stage: Dictionary = GameData.CAMPAIGN_STAGES[_selected_stage_index]
	var unlocked := GameData.is_stage_unlocked(_selected_stage_index)
	var cleared := GameData.is_stage_cleared(_selected_stage_index)
	var best_t := float(GameData.stage_best_times.get(stage["id"], -1.0))

	stage_kicker_label.text = "STAGE %d / %d" % [int(stage["stage_number"]), total_stages]
	stage_title_label.text = stage["title"]
	stage_location_label.text = "Lokasi: %s" % stage["location"]

	var hp_pct := roundi(float(stage["hp_scale"]) * 100.0)
	var dmg_pct := roundi(float(stage["damage_scale"]) * 100.0)
	stage_enemies_label.text = "Lawan: %s  (%d%% HP, %d%% DMG)" % [stage["enemy_summary"], hp_pct, dmg_pct]
	stage_hint_label.text = stage["chemistry_hint"]
	stage_reward_label.text = "Hadiah: %s" % stage["reward_label"]
	stage_best_time_label.text = "Waktu Terbaik: %s" % (GameData.format_time(best_t) if best_t > 0.0 else "--:--")

	if cleared:
		stage_status_label.text = "TAKLUK"
		stage_status_label.add_theme_color_override("font_color", COL_TEAL)
	elif unlocked:
		stage_status_label.text = "TERBUKA"
		stage_status_label.add_theme_color_override("font_color", COL_TEXT)
	else:
		stage_status_label.text = "TERKUNCI"
		stage_status_label.add_theme_color_override("font_color", COL_MUTED)

	enter_button.disabled = not unlocked
	enter_frame.modulate.a = 1.0 if unlocked else 0.5
	var mat := enter_frame.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("highlighted", 1.0 if unlocked else 0.0)
	if unlocked:
		enter_button.text = "Racik Senjata"
		enter_button.add_theme_color_override("font_color", COL_TEXT)
	else:
		enter_button.text = "Terkunci (Stage %d)" % (_selected_stage_index)
		enter_button.add_theme_color_override("font_color", COL_MUTED)


func _style_pin_button(idx: int) -> void:
	var btn := _pin_buttons[idx]
	var unlocked := GameData.is_stage_unlocked(idx)
	var cleared := GameData.is_stage_cleared(idx)
	var is_selected := (idx == _selected_stage_index)

	var tag := "Kunci"
	if cleared:
		tag = "Takluk"
	elif unlocked:
		tag = "Aktif" if idx == GameData.highest_unlocked_stage else "Buka"
	btn.text = "%d\n%s" % [idx + 1, tag]

	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(4)
	sb.bg_color = Color(0.10, 0.18, 0.17, 0.96) if is_selected else COL_OBSIDIAN
	sb.border_color = COL_TEAL if (is_selected or cleared) else (COL_BRONZE if unlocked else Color(0.32, 0.30, 0.28, 0.85))
	sb.set_border_width_all(3 if is_selected else 2)

	var hover_sb := sb.duplicate() as StyleBoxFlat
	hover_sb.border_color = COL_TEAL if unlocked else COL_BRONZE
	hover_sb.bg_color = Color(0.13, 0.20, 0.19, 0.98) if unlocked else Color(0.12, 0.12, 0.16, 0.96)

	var focus_sb := sb.duplicate() as StyleBoxFlat
	focus_sb.border_color = Color.WHITE if unlocked else COL_BRONZE
	focus_sb.set_border_width_all(3)

	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", hover_sb)
	btn.add_theme_stylebox_override("focus", focus_sb)

	var text_col := Color.WHITE if is_selected else (COL_TEAL if cleared else (COL_TEXT if unlocked else COL_MUTED))
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)


func _on_pin_pressed(idx: int) -> void:
	if _selected_stage_index == idx and GameData.is_stage_unlocked(idx):
		_on_enter_pressed()
		return
	_on_pin_selected(idx, true)


func _on_pin_selected(idx: int, play_click: bool) -> void:
	if idx < 0 or idx >= GameData.CAMPAIGN_STAGES.size():
		return
	if play_click:
		_sfx_click.play()
	_selected_stage_index = idx
	if GameData.is_stage_unlocked(idx):
		GameData.current_stage_index = idx
	_refresh_ui()


func _focus_selected_pin() -> void:
	if _selected_stage_index >= 0 and _selected_stage_index < _pin_buttons.size():
		_pin_buttons[_selected_stage_index].grab_focus()


func _on_enter_pressed() -> void:
	if _transitioning or not GameData.is_stage_unlocked(_selected_stage_index):
		return
	_transitioning = true
	_sfx_click.play()
	GameData.current_stage_index = _selected_stage_index
	GameData.sanitize_loadout_for_unlocks()
	GameData.fade_to_scene(self, COMBINE_SCENE, 0.44, "wipe")


func _on_back_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	_sfx_click.play()
	GameData.fade_to_scene(self, MENU_SCENE, 0.40, "fade")


func _on_reset_pressed() -> void:
	_sfx_click.play()
	if not _confirm_reset:
		_confirm_reset = true
		_reset_confirm_timer = 3.5
		reset_btn.text = "Yakin Reset?"
		return
	_confirm_reset = false
	reset_btn.text = "Reset Progres"
	GameData.reset_campaign_progress()
	_selected_stage_index = 0
	GameData.current_stage_index = 0
	_refresh_ui()
	_focus_selected_pin()


func _unhandled_input(event: InputEvent) -> void:
	if _transitioning:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if _confirm_reset:
			_confirm_reset = false
			reset_btn.text = "Reset Progres"
			get_viewport().set_input_as_handled()
			return
		_on_back_pressed()
		get_viewport().set_input_as_handled()
