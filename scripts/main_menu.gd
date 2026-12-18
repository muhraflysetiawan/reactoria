extends Control
## Main Menu: handles cold-boot intro reveal, button interactions,
## and scene transitions for Campaign, Creative, Setting, and Credits.

# Scene paths: update these when the target scenes are created.
const CAMPAIGN_SCENE := "res://scenes/campaign_map.tscn"
const COMBINE_SCENE := "res://scenes/combine_element.tscn"

const SettingsPanelScript := preload("res://scripts/settings_panel.gd")
const AchievementsPanelScript := preload("res://scripts/achievements_panel.gd")
const ProfilePanelScript := preload("res://scripts/profile_panel.gd")
const LeaderboardPanelScript := preload("res://scripts/leaderboard_panel.gd")
const CommandListPanelScript := preload("res://scripts/command_list_panel.gd")

@export var intro_enabled: bool = true
@export var intro_logo: Texture2D
@export var intro_subtitle: String = "3D Action-Alchemy Arena"

@onready var menu_container: VBoxContainer = $MenuContainer
@onready var version_label: Label = $VersionLabel
@onready var campaign_button: Button = %CampaignButton
@onready var creative_button: Button = %CreativeButton
@onready var setting_button: Button = %SettingButton
@onready var achievements_button: Button = %AchievementsButton
@onready var credit_button: Button = %CreditsButton

@onready var settings_panel: SettingsPanelScript = %SettingsPanel
@onready var credits_modal: Control = %CreditsModal
@onready var credits_backdrop: ColorRect = %CreditsBackdrop
@onready var credits_close_btn: Button = %CreditsCloseBtn

@onready var intro_overlay: Control = %IntroOverlay
@onready var intro_veil: ColorRect = %IntroVeil
@onready var intro_logo_rect: TextureRect = %IntroLogo
@onready var intro_subtitle_label: Label = %IntroSubtitle
@onready var intro_skip_hint: Label = %IntroSkipHint

var _sfx_hover_player: AudioStreamPlayer
var _sfx_click_player: AudioStreamPlayer
var _achievements_panel: AchievementsPanelScript = null
var _profile_panel: ProfilePanelScript = null
var _leaderboard_panel: LeaderboardPanelScript = null
var _leaderboard_btn: Button = null
var _command_list_panel: CommandListPanelScript = null
var _command_list_btn: Button = null
var _profile_badge_btn: Button = null
var _profile_emblem_rect: TextureRect = null
var _profile_name_label: Label = null
var _profile_title_label: Label = null
var _profile_opened_from_badge: bool = false
var _intro_active: bool = false
var _intro_tween: Tween = null
var _menu_base_top: float = 0.0
var _menu_base_bottom: float = 0.0

func _ready() -> void:
	GameData.ensure_menu_bgm_playing()
	var sfx := GameData.attach_ui_sfx(self)
	_sfx_hover_player = sfx[0]
	_sfx_click_player = sfx[1]

	for btn in [campaign_button, creative_button, setting_button, achievements_button]:
		btn.mouse_entered.connect(func(): _sfx_hover_player.play())

	_achievements_panel = AchievementsPanelScript.new()
	add_child(_achievements_panel)
	move_child(_achievements_panel, intro_overlay.get_index())
	_achievements_panel.closed.connect(func(): achievements_button.call_deferred("grab_focus"))

	_build_profile_badge()
	_build_leaderboard_button()
	_build_command_list_button()
	_leaderboard_panel = LeaderboardPanelScript.new()
	add_child(_leaderboard_panel)
	move_child(_leaderboard_panel, intro_overlay.get_index())
	_leaderboard_panel.closed.connect(func(): _leaderboard_btn.call_deferred("grab_focus"))

	_profile_panel = ProfilePanelScript.new()
	add_child(_profile_panel)
	move_child(_profile_panel, intro_overlay.get_index())
	_profile_panel.closed.connect(_on_profile_panel_closed)
	if not GameData.profile_changed.is_connected(_on_profile_changed):
		GameData.profile_changed.connect(_on_profile_changed)
	_refresh_profile_badge()

	settings_panel.closed.connect(func(): setting_button.call_deferred("grab_focus"))
	credits_close_btn.pressed.connect(_close_credits)
	credits_backdrop.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_close_credits()
	)

	_menu_base_top = menu_container.offset_top
	_menu_base_bottom = menu_container.offset_bottom
	set_process_input(false)
	if intro_enabled and not GameData.has_played_intro:
		_start_intro()
	else:
		intro_overlay.visible = false
		if not _open_onboarding_if_needed():
			campaign_button.call_deferred("grab_focus")


func _exit_tree() -> void:
	if GameData.profile_changed.is_connected(_on_profile_changed):
		GameData.profile_changed.disconnect(_on_profile_changed)


func _build_profile_badge() -> void:
	var safe := GameData.get_safe_margins(get_viewport())
	var s_right := float(safe.get("right", 0.0))
	var s_top := float(safe.get("top", 0.0))

	_profile_badge_btn = Button.new()
	_profile_badge_btn.name = "ProfileBadgeButton"
	_profile_badge_btn.custom_minimum_size = Vector2(216.0, 50.0)
	_profile_badge_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_profile_badge_btn.tooltip_text = "Klik untuk ubah profil alkemis"
	_profile_badge_btn.anchor_left = 1.0
	_profile_badge_btn.anchor_right = 1.0
	_profile_badge_btn.anchor_top = 0.0
	_profile_badge_btn.anchor_bottom = 0.0
	_profile_badge_btn.offset_right = -20.0 - s_right
	_profile_badge_btn.offset_left = -244.0 - s_right
	_profile_badge_btn.offset_top = 14.0 + s_top
	_profile_badge_btn.offset_bottom = 66.0 + s_top

	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.08, 0.08, 0.11, 0.88)
	sb_n.border_color = Color(0.55, 0.50, 0.40, 0.85)
	sb_n.set_border_width_all(2)
	sb_n.set_corner_radius_all(8)
	sb_n.content_margin_left = 10.0
	sb_n.content_margin_right = 12.0
	sb_n.content_margin_top = 6.0
	sb_n.content_margin_bottom = 6.0

	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.14, 0.24, 0.23, 0.96)
	sb_h.border_color = Color(0.40, 0.72, 0.65, 1.0)

	_profile_badge_btn.add_theme_stylebox_override("normal", sb_n)
	_profile_badge_btn.add_theme_stylebox_override("hover", sb_h)
	_profile_badge_btn.add_theme_stylebox_override("pressed", sb_h)
	_profile_badge_btn.add_theme_stylebox_override("focus", sb_h)
	_profile_badge_btn.mouse_entered.connect(func(): _sfx_hover_player.play())
	_profile_badge_btn.pressed.connect(_on_profile_badge_pressed)
	add_child(_profile_badge_btn)
	move_child(_profile_badge_btn, credit_button.get_index() + 1)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 10.0
	hbox.offset_right = -10.0
	hbox.offset_top = 6.0
	hbox.offset_bottom = -6.0
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 10)
	_profile_badge_btn.add_child(hbox)

	_profile_emblem_rect = TextureRect.new()
	_profile_emblem_rect.custom_minimum_size = Vector2(28.0, 28.0)
	_profile_emblem_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_profile_emblem_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_profile_emblem_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_profile_emblem_rect)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_theme_constant_override("separation", 0)
	hbox.add_child(text_col)

	_profile_name_label = Label.new()
	_profile_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_profile_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_profile_name_label.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_profile_name_label.add_theme_font_size_override("font_size", 14)
	_profile_name_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	text_col.add_child(_profile_name_label)

	_profile_title_label = Label.new()
	_profile_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_profile_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_profile_title_label.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	_profile_title_label.add_theme_font_size_override("font_size", 11)
	_profile_title_label.add_theme_color_override("font_color", Color(0.40, 0.72, 0.65, 1.0))
	text_col.add_child(_profile_title_label)


func _build_leaderboard_button() -> void:
	var safe := GameData.get_safe_margins(get_viewport())
	var s_right := float(safe.get("right", 0.0))
	var s_top := float(safe.get("top", 0.0))

	_leaderboard_btn = Button.new()
	_leaderboard_btn.name = "LeaderboardButton"
	_leaderboard_btn.text = "Peringkat"
	_leaderboard_btn.custom_minimum_size = Vector2(124.0, 50.0)
	_leaderboard_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_leaderboard_btn.tooltip_text = "Lihat papan peringkat global per stage"
	_leaderboard_btn.anchor_left = 1.0
	_leaderboard_btn.anchor_right = 1.0
	_leaderboard_btn.anchor_top = 0.0
	_leaderboard_btn.anchor_bottom = 0.0
	_leaderboard_btn.offset_right = -254.0 - s_right
	_leaderboard_btn.offset_left = -380.0 - s_right
	_leaderboard_btn.offset_top = 14.0 + s_top
	_leaderboard_btn.offset_bottom = 66.0 + s_top
	_leaderboard_btn.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_leaderboard_btn.add_theme_font_size_override("font_size", 14)
	_leaderboard_btn.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	_leaderboard_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_leaderboard_btn.add_theme_color_override("font_focus_color", Color.WHITE)

	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.08, 0.08, 0.11, 0.88)
	sb_n.border_color = Color(0.55, 0.50, 0.40, 0.85)
	sb_n.set_border_width_all(2)
	sb_n.set_corner_radius_all(8)
	sb_n.content_margin_left = 12.0
	sb_n.content_margin_right = 12.0
	sb_n.content_margin_top = 6.0
	sb_n.content_margin_bottom = 6.0

	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.14, 0.24, 0.23, 0.96)
	sb_h.border_color = Color(0.40, 0.72, 0.65, 1.0)

	_leaderboard_btn.add_theme_stylebox_override("normal", sb_n)
	_leaderboard_btn.add_theme_stylebox_override("hover", sb_h)
	_leaderboard_btn.add_theme_stylebox_override("pressed", sb_h)
	_leaderboard_btn.add_theme_stylebox_override("focus", sb_h)
	_leaderboard_btn.mouse_entered.connect(func(): _sfx_hover_player.play())
	_leaderboard_btn.pressed.connect(func():
		_sfx_click_player.play()
		_leaderboard_panel.open(maxi(0, GameData.highest_unlocked_stage))
	)
	add_child(_leaderboard_btn)
	move_child(_leaderboard_btn, _profile_badge_btn.get_index() + 1)


func _build_command_list_button() -> void:
	var safe := GameData.get_safe_margins(get_viewport())
	var s_left := float(safe.get("left", 0.0))
	var s_top := float(safe.get("top", 0.0))

	_command_list_btn = Button.new()
	_command_list_btn.name = "CommandListButton"
	_command_list_btn.text = "Panduan"
	_command_list_btn.custom_minimum_size = Vector2(118.0, 44.0)
	_command_list_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_command_list_btn.tooltip_text = "Buka Command List (Kontrol, Kombo Senjata, Reaksi Kimia)"
	_command_list_btn.anchor_left = 0.0
	_command_list_btn.anchor_right = 0.0
	_command_list_btn.anchor_top = 0.0
	_command_list_btn.anchor_bottom = 0.0
	_command_list_btn.offset_left = 160.0 + s_left
	_command_list_btn.offset_right = 278.0 + s_left
	_command_list_btn.offset_top = 16.0 + s_top
	_command_list_btn.offset_bottom = 60.0 + s_top
	_command_list_btn.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_command_list_btn.add_theme_font_size_override("font_size", 14)
	_command_list_btn.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	_command_list_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_command_list_btn.add_theme_color_override("font_focus_color", Color.WHITE)

	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.08, 0.08, 0.11, 0.88)
	sb_n.border_color = Color(0.55, 0.50, 0.40, 0.85)
	sb_n.set_border_width_all(2)
	sb_n.set_corner_radius_all(8)
	sb_n.content_margin_left = 12.0
	sb_n.content_margin_right = 12.0
	sb_n.content_margin_top = 6.0
	sb_n.content_margin_bottom = 6.0

	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.14, 0.24, 0.23, 0.96)
	sb_h.border_color = Color(0.40, 0.72, 0.65, 1.0)

	_command_list_btn.add_theme_stylebox_override("normal", sb_n)
	_command_list_btn.add_theme_stylebox_override("hover", sb_h)
	_command_list_btn.add_theme_stylebox_override("pressed", sb_h)
	_command_list_btn.add_theme_stylebox_override("focus", sb_h)
	_command_list_btn.mouse_entered.connect(func(): _sfx_hover_player.play())
	_command_list_btn.pressed.connect(_on_command_list_pressed)
	add_child(_command_list_btn)
	move_child(_command_list_btn, credit_button.get_index() + 1)


func _on_command_list_pressed() -> void:
	_sfx_click_player.play()
	if _command_list_panel == null:
		_command_list_panel = CommandListPanelScript.new()
		add_child(_command_list_panel)
		move_child(_command_list_panel, intro_overlay.get_index())
		_command_list_panel.closed.connect(func(): _command_list_btn.call_deferred("grab_focus"))
	_command_list_panel.open()


func _refresh_profile_badge() -> void:
	if _profile_badge_btn == null:
		return
	var info := GameData.get_emblem_info(GameData.get_player_emblem_id())
	var ota := get_node_or_null("/root/OtaUpdater")
	var tex: Texture2D = ota.load_texture(str(info.get("icon_asset_key", "")), str(info["icon"])) if ota != null else (load(str(info["icon"])) as Texture2D)
	if tex != null:
		_profile_emblem_rect.texture = tex
	if GameData.has_player_profile():
		_profile_name_label.text = GameData.get_player_name()
		_profile_title_label.text = GameData.get_player_title()
	else:
		_profile_name_label.text = "Buat Profil"
		_profile_title_label.text = "Alkemis Baru"


func _on_profile_changed(_profile: Dictionary) -> void:
	_refresh_profile_badge()


func _open_onboarding_if_needed() -> bool:
	if GameData.has_player_profile() or _profile_panel == null:
		return false
	_profile_opened_from_badge = false
	_profile_panel.open(true)
	return true


func _on_profile_badge_pressed() -> void:
	_sfx_click_player.play()
	_profile_opened_from_badge = true
	_profile_panel.open(not GameData.has_player_profile())


func _on_profile_panel_closed() -> void:
	_refresh_profile_badge()
	if not GameData.has_player_profile():
		_open_onboarding_if_needed()
		return
	if _profile_opened_from_badge and _profile_badge_btn != null:
		_profile_badge_btn.call_deferred("grab_focus")
	else:
		campaign_button.call_deferred("grab_focus")

# ---------- Cold-Boot Intro ----------

func _start_intro() -> void:
	GameData.has_played_intro = true
	_intro_active = true
	set_process_input(true)

	if intro_logo != null:
		intro_logo_rect.texture = intro_logo
	var sub := intro_subtitle.strip_edges()
	intro_subtitle_label.text = sub
	intro_subtitle_label.visible = not sub.is_empty()

	intro_skip_hint.text = "Ketuk layar untuk lewati" if GameData.is_touch_controls_active() else "Klik atau tekan tombol apa saja untuk lewati"
	var bottom_margin := float(GameData.get_safe_margins(get_viewport()).get("bottom", 0.0))
	intro_skip_hint.offset_bottom = -16.0 - bottom_margin
	intro_skip_hint.offset_top = -44.0 - bottom_margin

	menu_container.modulate.a = 0.0
	menu_container.offset_top = _menu_base_top + 12.0
	menu_container.offset_bottom = _menu_base_bottom + 12.0
	credit_button.modulate.a = 0.0
	if _profile_badge_btn != null:
		_profile_badge_btn.modulate.a = 0.0
	version_label.modulate.a = 0.0

	intro_logo_rect.modulate.a = 0.0
	intro_logo_rect.scale = Vector2(0.94, 0.94)
	intro_subtitle_label.modulate.a = 0.0
	intro_skip_hint.modulate.a = 0.0

	_set_intro_veil_progress(1.0)
	intro_overlay.visible = true
	intro_overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	_intro_tween = create_tween()
	_intro_tween.set_parallel(true)

	_intro_tween.tween_property(intro_logo_rect, "modulate:a", 1.0, 0.70).set_delay(0.20).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_intro_tween.tween_property(intro_logo_rect, "scale", Vector2.ONE, 0.75).set_delay(0.20).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if intro_subtitle_label.visible:
		_intro_tween.tween_property(intro_subtitle_label, "modulate:a", 1.0, 0.50).set_delay(0.55).set_ease(Tween.EASE_OUT)
	_intro_tween.tween_property(intro_skip_hint, "modulate:a", 1.0, 0.40).set_delay(0.45).set_ease(Tween.EASE_OUT)

	_intro_tween.tween_property(intro_logo_rect, "modulate:a", 0.0, 0.35).set_delay(1.55).set_ease(Tween.EASE_IN)
	if intro_subtitle_label.visible:
		_intro_tween.tween_property(intro_subtitle_label, "modulate:a", 0.0, 0.30).set_delay(1.55).set_ease(Tween.EASE_IN)
	_intro_tween.tween_property(intro_skip_hint, "modulate:a", 0.0, 0.25).set_delay(1.55).set_ease(Tween.EASE_IN)
	_intro_tween.tween_method(_set_intro_veil_progress, 1.0, 0.0, 0.72).set_delay(1.62).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)

	_intro_tween.tween_property(menu_container, "modulate:a", 1.0, 0.48).set_delay(1.98).set_ease(Tween.EASE_OUT)
	_intro_tween.tween_property(menu_container, "offset_top", _menu_base_top, 0.52).set_delay(1.98).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_intro_tween.tween_property(menu_container, "offset_bottom", _menu_base_bottom, 0.52).set_delay(1.98).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_intro_tween.tween_property(credit_button, "modulate:a", 1.0, 0.40).set_delay(2.08).set_ease(Tween.EASE_OUT)
	if _profile_badge_btn != null:
		_intro_tween.tween_property(_profile_badge_btn, "modulate:a", 1.0, 0.40).set_delay(2.08).set_ease(Tween.EASE_OUT)
	_intro_tween.tween_property(version_label, "modulate:a", 1.0, 0.40).set_delay(2.08).set_ease(Tween.EASE_OUT)

	_intro_tween.chain().tween_callback(_finish_intro)

func _set_intro_veil_progress(val: float) -> void:
	var mat := intro_veil.material as ShaderMaterial
	if mat == null:
		return
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp else Vector2(1280.0, 720.0)
	mat.set_shader_parameter("aspect", vp_size.x / maxf(1.0, vp_size.y))
	mat.set_shader_parameter("progress", val)

func _finish_intro() -> void:
	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.kill()
	_intro_tween = null
	_intro_active = false
	set_process_input(false)

	intro_overlay.visible = false
	intro_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_container.modulate.a = 1.0
	menu_container.offset_top = _menu_base_top
	menu_container.offset_bottom = _menu_base_bottom
	credit_button.modulate.a = 1.0
	if _profile_badge_btn != null:
		_profile_badge_btn.modulate.a = 1.0
	version_label.modulate.a = 1.0
	if not _open_onboarding_if_needed():
		campaign_button.call_deferred("grab_focus")

func _is_skip_event(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.pressed
	if event is InputEventScreenTouch:
		return event.pressed
	if event is InputEventJoypadButton:
		return event.pressed
	if event is InputEventKey:
		if not event.pressed or event.echo:
			return false
		return event.keycode not in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK]
	return false

func _input(event: InputEvent) -> void:
	if _intro_active and _is_skip_event(event):
		_finish_intro()
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()

# ---------- Button Callbacks ----------

func _on_campaign_pressed() -> void:
	_sfx_click_player.play()
	GameData.fade_to_scene(self, CAMPAIGN_SCENE, 0.42, "fade")

func _on_creative_pressed() -> void:
	_sfx_click_player.play()
	GameData.current_stage_index = -1
	GameData.fade_to_scene(self, COMBINE_SCENE, 0.42, "wipe")

func _on_setting_pressed() -> void:
	_sfx_click_player.play()
	settings_panel.open()

func _on_achievements_pressed() -> void:
	_sfx_click_player.play()
	_achievements_panel.open()

func _on_credit_pressed() -> void:
	_sfx_click_player.play()
	credits_modal.visible = true
	credits_modal.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(credits_modal, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	credits_close_btn.call_deferred("grab_focus")

func _close_credits() -> void:
	if not credits_modal.visible:
		return
	_sfx_click_player.play()
	credits_modal.visible = false
	credit_button.call_deferred("grab_focus")

func _unhandled_input(event: InputEvent) -> void:
	if credits_modal.visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		_close_credits()
		get_viewport().set_input_as_handled()
