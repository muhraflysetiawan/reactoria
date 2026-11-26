extends Control
class_name BattleOverlay
## Pengelola HUD arena (sisa golem & senjata aktif) serta overlay Pause, Victory, dan Game Over.

enum OverlayState {PLAYING, PAUSED, VICTORY, DEFEAT}

const MENU_SCENE := "res://scenes/main_menu.tscn"
const COMBINE_SCENE := "res://scenes/combine_element.tscn"
const SettingsPanelScript := preload("res://scripts/settings_panel.gd")
const BUTTON_SHADER := preload("res://shaders/menu_button_frame.gdshader")
const FONT_BOLD := preload("res://assets/fonts/Cinzel-Bold.ttf")
const SFX_HOVER := preload("res://assets/audio/ui/hover-button.mp3")
const SFX_CLICK := preload("res://assets/audio/ui/select-button2.mp3")

@onready var status_label: Label = %StatusLabel
@onready var modal_root: Control = %ModalRoot
@onready var modal_title: Label = %ModalTitle
@onready var modal_summary: Label = %ModalSummary
@onready var buttons_box: VBoxContainer = %ButtonsBox
@onready var settings_panel: SettingsPanelScript = %SettingsPanel

var _state: OverlayState = OverlayState.PLAYING
var _total_enemies: int = 0
var _remaining_enemies: int = 0
var _elapsed_time: float = 0.0
var _player: Node = null

var _sfx_hover: AudioStreamPlayer
var _sfx_click: AudioStreamPlayer
var _hover_tweens: Dictionary = {}
var _first_button: Button = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	modal_root.visible = false

	_sfx_hover = AudioStreamPlayer.new()
	_sfx_hover.stream = SFX_HOVER
	add_child(_sfx_hover)

	_sfx_click = AudioStreamPlayer.new()
	_sfx_click.stream = SFX_CLICK
	add_child(_sfx_click)

	settings_panel.closed.connect(_on_settings_closed)
	call_deferred("_bind_arena_entities")


func _bind_arena_entities() -> void:
	if not is_inside_tree():
		return

	var enemies := get_tree().get_nodes_in_group("enemies")
	_total_enemies = enemies.size()
	_remaining_enemies = _total_enemies
	for enemy in enemies:
		if enemy.has_signal("died") and not enemy.died.is_connected(_on_enemy_died):
			enemy.died.connect(_on_enemy_died)

	_player = get_tree().get_first_node_in_group("player")
	if _player:
		if _player.has_signal("died") and not _player.died.is_connected(_on_player_died):
			_player.died.connect(_on_player_died)
		if _player.has_signal("weapon_equipped_changed") and not _player.weapon_equipped_changed.is_connected(_on_weapon_changed):
			_player.weapon_equipped_changed.connect(_on_weapon_changed)

	_refresh_status_hud()


func _process(delta: float) -> void:
	if _state == OverlayState.PLAYING and not get_tree().paused:
		_elapsed_time += delta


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


func _on_weapon_changed(_data: Dictionary, _is_gun: bool) -> void:
	_refresh_status_hud()


func _on_enemy_died(_golem: Node) -> void:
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


func _refresh_status_hud() -> void:
	var w := GameData.get_weapon_data()
	var w_name: String = w.get("name", "Senjata")
	var w_formula: String = w.get("formula", "")
	status_label.text = "%s (%s)   |   Golem: %d / %d   |   [ESC] Jeda" % [
		w_name, w_formula, _remaining_enemies, _total_enemies
	]


func _open_pause() -> void:
	_show_modal(
		OverlayState.PAUSED,
		"Permainan Dijeda",
		Color(0.95, 0.92, 0.85, 1.0),
		"Golem tersisa: %d dari %d  |  Waktu: %s" % [_remaining_enemies, _total_enemies, _format_time(_elapsed_time)],
		[
			{"label": "Lanjutkan", "highlight": true, "callback": _resume_game},
			{"label": "Pengaturan", "highlight": false, "callback": _open_settings},
			{"label": "Ulangi Arena", "highlight": false, "callback": _retry_arena},
			{"label": "Ganti Senjata", "highlight": false, "callback": func(): _go_to_scene(COMBINE_SCENE)},
			{"label": "Menu Utama", "highlight": false, "callback": func(): _go_to_scene(MENU_SCENE)},
		]
	)


func _open_victory() -> void:
	_show_modal(
		OverlayState.VICTORY,
		"Arena Takluk",
		Color(0.4, 0.72, 0.65, 1.0),
		"Seluruh %d Golem dikalahkan dalam %s." % [_total_enemies, _format_time(_elapsed_time)],
		[
			{"label": "Main Lagi", "highlight": true, "callback": _retry_arena},
			{"label": "Racik Senjata Lain", "highlight": false, "callback": func(): _go_to_scene(COMBINE_SCENE)},
			{"label": "Menu Utama", "highlight": false, "callback": func(): _go_to_scene(MENU_SCENE)},
		]
	)


func _open_defeat() -> void:
	var defeated := maxi(0, _total_enemies - _remaining_enemies)
	_show_modal(
		OverlayState.DEFEAT,
		"Tumbang di Arena",
		Color(0.88, 0.34, 0.34, 1.0),
		"Golem dikalahkan: %d dari %d  |  Bertahan: %s" % [defeated, _total_enemies, _format_time(_elapsed_time)],
		[
			{"label": "Coba Lagi", "highlight": true, "callback": _retry_arena},
			{"label": "Ganti Senjata", "highlight": false, "callback": func(): _go_to_scene(COMBINE_SCENE)},
			{"label": "Menu Utama", "highlight": false, "callback": func(): _go_to_scene(MENU_SCENE)},
		]
	)


func _show_modal(target_state: OverlayState, title_text: String, title_color: Color, summary_text: String, actions: Array[Dictionary]) -> void:
	_state = target_state
	get_tree().paused = true
	if _player and _player.has_method("release_mouse"):
		_player.release_mouse()
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	modal_title.text = title_text
	modal_title.add_theme_color_override("font_color", title_color)
	modal_summary.text = summary_text

	_hover_tweens.clear()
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
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(280, 50)
	slot.mouse_filter = Control.MOUSE_FILTER_PASS

	var frame := ColorRect.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = BUTTON_SHADER
	mat.set_shader_parameter("rect_size", Vector2(280.0, 50.0))
	mat.set_shader_parameter("bg_color", Color(0.10, 0.10, 0.12, 0.88))
	mat.set_shader_parameter("border_color", Color(0.55, 0.50, 0.40, 0.85))
	mat.set_shader_parameter("accent_color", Color(0.40, 0.72, 0.65, 1.0))
	mat.set_shader_parameter("hover", 0.0)
	mat.set_shader_parameter("highlighted", 1.0 if highlighted else 0.0)
	frame.material = mat
	slot.add_child(frame)

	var btn := Button.new()
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	var empty := StyleBoxEmpty.new()
	for state_name in ["normal", "pressed", "hover", "focus"]:
		btn.add_theme_stylebox_override(state_name, empty)

	btn.mouse_entered.connect(func():
		_sfx_hover.play()
		_animate_button_frame(frame, 1.0)
	)
	btn.mouse_exited.connect(func():
		if not btn.has_focus():
			_animate_button_frame(frame, 0.0)
	)
	btn.focus_entered.connect(func():
		_animate_button_frame(frame, 1.0)
	)
	btn.focus_exited.connect(func():
		if not btn.is_hovered():
			_animate_button_frame(frame, 0.0)
	)
	btn.pressed.connect(func():
		_sfx_click.play()
		callback.call()
	)

	slot.add_child(btn)
	buttons_box.add_child(slot)
	return btn


func _animate_button_frame(frame: ColorRect, target: float) -> void:
	if not is_instance_valid(frame):
		return
	if _hover_tweens.has(frame) and _hover_tweens[frame] is Tween and _hover_tweens[frame].is_running():
		_hover_tweens[frame].kill()
	var mat := frame.material as ShaderMaterial
	if mat == null:
		return
	var raw_hover = mat.get_shader_parameter("hover")
	var current := float(raw_hover) if raw_hover != null else 0.0
	var dur := 0.14 if target > 0.5 else 0.2
	var t := create_tween()
	t.tween_method(func(v: float): mat.set_shader_parameter("hover", v), current, target, dur)
	_hover_tweens[frame] = t


func _resume_game() -> void:
	_state = OverlayState.PLAYING
	modal_root.visible = false
	get_tree().paused = false
	if _player and _player.has_method("capture_mouse"):
		_player.capture_mouse()
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _open_settings() -> void:
	settings_panel.open()


func _on_settings_closed() -> void:
	if modal_root.visible and _first_button and is_instance_valid(_first_button):
		_first_button.call_deferred("grab_focus")


func _retry_arena() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _go_to_scene(scene_path: String) -> void:
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file(scene_path)


func _format_time(secs: float) -> String:
	var total := int(maxf(0.0, secs))
	return "%02d:%02d" % [total / 60, total % 60]
