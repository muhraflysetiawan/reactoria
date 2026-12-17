extends Control
## Main Menu: handles cold-boot intro reveal, button interactions,
## and scene transitions for Campaign, Creative, Setting, and Credits.

# Scene paths: update these when the target scenes are created.
const CAMPAIGN_SCENE := "res://scenes/campaign_map.tscn"
const COMBINE_SCENE := "res://scenes/combine_element.tscn"

const SettingsPanelScript := preload("res://scripts/settings_panel.gd")
const AchievementsPanelScript := preload("res://scripts/achievements_panel.gd")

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
	version_label.modulate.a = 1.0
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
