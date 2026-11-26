extends Control
## Main Menu — handles button interactions, shader-driven hover animations,
## and scene transitions for Campaign, Creative, Setting, and Credits.

# Scene paths — update these when the target scenes are created.
const CAMPAIGN_SCENE := "res://scenes/combine_element.tscn"
const CREATIVE_SCENE := "" # TODO: create creative mode scene

const SettingsPanelScript := preload("res://scripts/settings_panel.gd")

@onready var campaign_slot: Control = %CampaignSlot
@onready var creative_slot: Control = %CreativeSlot
@onready var setting_slot: Control = %SettingSlot

@onready var campaign_frame: ColorRect = %CampaignFrame
@onready var creative_frame: ColorRect = %CreativeFrame
@onready var setting_frame: ColorRect = %SettingFrame

@onready var campaign_button: Button = %CampaignButton
@onready var creative_button: Button = %CreativeButton
@onready var setting_button: Button = %SettingButton
@onready var credit_button: Button = %CreditsButton

@onready var settings_panel: SettingsPanelScript = %SettingsPanel
@onready var credits_modal: Control = %CreditsModal
@onready var credits_backdrop: ColorRect = %CreditsBackdrop
@onready var credits_close_btn: Button = %CreditsCloseBtn

# Sound effects
const SFX_HOVER := preload("res://assets/audio/ui/hover-button.mp3")
const SFX_CLICK := preload("res://assets/audio/ui/select-button2.mp3")

var _sfx_hover_player: AudioStreamPlayer
var _sfx_click_player: AudioStreamPlayer


func _ready() -> void:
	_init_sfx()

	# Connect hover & keyboard focus signals for shader animation & sfx
	_connect_hover(campaign_button, campaign_frame)
	_connect_hover(setting_button, setting_frame)

	settings_panel.closed.connect(func(): setting_button.call_deferred("grab_focus"))
	credits_close_btn.pressed.connect(_close_credits)
	credits_backdrop.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_close_credits()
	)
	campaign_button.call_deferred("grab_focus")

	# Fade-in animation on menu load
	modulate.a = 0.0
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 1.0, 0.6).set_ease(Tween.EASE_OUT)

	# Animasi kemunculan tombol yang diatur secara bertahap
	var slots: Array[Control] = [campaign_slot, creative_slot, setting_slot]
	for i in slots.size():
		var slot := slots[i]
		slot.modulate.a = 0.0
		slot.position.x -= 40.0
		var t := create_tween().set_parallel(true)
		t.tween_property(slot, "modulate:a", 1.0, 0.4) \
			.set_delay(0.3 + i * 0.12).set_ease(Tween.EASE_OUT)
		t.tween_property(slot, "position:x", slot.position.x + 40.0, 0.4) \
			.set_delay(0.3 + i * 0.12).set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_BACK)


# Tracks active hover tweens per frame to avoid conflicts
var _hover_tweens: Dictionary = {}


func _init_sfx() -> void:
	_sfx_hover_player = AudioStreamPlayer.new()
	_sfx_hover_player.stream = SFX_HOVER
	add_child(_sfx_hover_player)

	_sfx_click_player = AudioStreamPlayer.new()
	_sfx_click_player.stream = SFX_CLICK
	add_child(_sfx_click_player)


# ---------- Hover Animation (Shader-driven) & SFX ----------

func _connect_hover(btn: Button, frame: ColorRect) -> void:
	btn.mouse_entered.connect(func():
		_sfx_hover_player.play()
		_animate_hover(frame, 1.0)
	)
	btn.mouse_exited.connect(func():
		if not btn.has_focus():
			_animate_hover(frame, 0.0)
	)
	btn.focus_entered.connect(func(): _animate_hover(frame, 1.0))
	btn.focus_exited.connect(func():
		if not btn.is_hovered():
			_animate_hover(frame, 0.0)
	)


func _animate_hover(frame: ColorRect, target: float) -> void:
	# Kill any running tween for this frame
	if _hover_tweens.has(frame) and _hover_tweens[frame].is_running():
		_hover_tweens[frame].kill()
	var mat := frame.material as ShaderMaterial
	if mat == null:
		return
	var raw_hover = mat.get_shader_parameter("hover")
	var current := float(raw_hover) if raw_hover != null else 0.0
	var duration := 0.15 if target > 0.5 else 0.25
	var ease_type := Tween.EASE_OUT if target > 0.5 else Tween.EASE_IN
	var t := create_tween()
	t.tween_method(
		func(v: float): mat.set_shader_parameter("hover", v),
		current, target, duration
	).set_ease(ease_type)
	_hover_tweens[frame] = t


# ---------- Button Callbacks ----------

func _on_campaign_pressed() -> void:
	_sfx_click_player.play()
	_transition_to_scene(CAMPAIGN_SCENE)

func _on_creative_pressed() -> void:
	if CREATIVE_SCENE.is_empty():
		return
	_sfx_click_player.play()
	_transition_to_scene(CREATIVE_SCENE)

func _on_setting_pressed() -> void:
	_sfx_click_player.play()
	settings_panel.open()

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

# ---------- Scene Transition ----------

func _transition_to_scene(scene_path: String) -> void:
	# Prevent double-clicks
	set_process_input(false)
	# Fade out then switch scene
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.35).set_ease(Tween.EASE_IN)
	t.tween_callback(func(): get_tree().change_scene_to_file(scene_path))
