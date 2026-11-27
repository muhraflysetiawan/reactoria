extends Control
## Main Menu — handles button interactions, shader-driven hover animations,
## and scene transitions for Campaign, Creative, Setting, and Credits.

# Scene paths — update these when the target scenes are created.
const CAMPAIGN_SCENE := "res://scenes/campaign_map.tscn"

const SettingsPanelScript := preload("res://scripts/settings_panel.gd")

@onready var campaign_slot: Control = %CampaignSlot
@onready var creative_slot: Control = %CreativeSlot
@onready var setting_slot: Control = %SettingSlot

@onready var campaign_frame: ColorRect = %CampaignFrame
@onready var setting_frame: ColorRect = %SettingFrame

@onready var campaign_button: Button = %CampaignButton
@onready var setting_button: Button = %SettingButton
@onready var credit_button: Button = %CreditsButton

@onready var settings_panel: SettingsPanelScript = %SettingsPanel
@onready var credits_modal: Control = %CreditsModal
@onready var credits_backdrop: ColorRect = %CreditsBackdrop
@onready var credits_close_btn: Button = %CreditsCloseBtn

var _sfx_hover_player: AudioStreamPlayer
var _sfx_click_player: AudioStreamPlayer


func _ready() -> void:
	var sfx := GameData.attach_ui_sfx(self)
	_sfx_hover_player = sfx[0]
	_sfx_click_player = sfx[1]

	# Connect hover & keyboard focus signals for shader animation & sfx
	GameData.connect_shader_button(campaign_button, campaign_frame, _sfx_hover_player)
	GameData.connect_shader_button(setting_button, setting_frame, _sfx_hover_player)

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


# ---------- Button Callbacks ----------

func _on_campaign_pressed() -> void:
	_sfx_click_player.play()
	GameData.fade_to_scene(self, CAMPAIGN_SCENE)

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
