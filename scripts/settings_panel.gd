extends Control
class_name SettingsPanel
## Panel pengaturan bersama untuk Main Menu dan Pause Menu (Volume Master & Sensitivitas Mouse).

signal closed

const SFX_CLICK := preload("res://assets/audio/ui/select-button2.mp3")

@onready var volume_slider: HSlider = %VolumeSlider
@onready var volume_value: Label = %VolumeValue
@onready var sens_slider: HSlider = %SensSlider
@onready var sens_value: Label = %SensValue
@onready var close_button: Button = %CloseButton
@onready var backdrop: ColorRect = %Backdrop

var _sfx_click: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_sfx_click = AudioStreamPlayer.new()
	_sfx_click.stream = SFX_CLICK
	add_child(_sfx_click)

	volume_slider.value_changed.connect(_on_volume_changed)
	sens_slider.value_changed.connect(_on_sens_changed)
	close_button.pressed.connect(close)
	backdrop.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close()
	)
	volume_slider.focus_previous = close_button.get_path()
	volume_slider.focus_next = sens_slider.get_path()
	sens_slider.focus_previous = volume_slider.get_path()
	sens_slider.focus_next = close_button.get_path()
	close_button.focus_previous = sens_slider.get_path()
	close_button.focus_next = volume_slider.get_path()
	_sync_from_data()


func open() -> void:
	volume_slider.focus_previous = close_button.get_path()
	volume_slider.focus_next = sens_slider.get_path()
	sens_slider.focus_previous = volume_slider.get_path()
	sens_slider.focus_next = close_button.get_path()
	close_button.focus_previous = sens_slider.get_path()
	close_button.focus_next = volume_slider.get_path()
	_sync_from_data()
	visible = true
	modulate.a = 0.0
	var t := create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	volume_slider.call_deferred("grab_focus")


func close() -> void:
	if not visible:
		return
	_sfx_click.play()
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


func _sync_from_data() -> void:
	volume_slider.set_value_no_signal(GameData.master_volume)
	volume_value.text = "%d%%" % roundi(GameData.master_volume * 100.0)
	sens_slider.set_value_no_signal(GameData.mouse_sensitivity)
	sens_value.text = "%.1f" % (GameData.mouse_sensitivity * 1000.0)


func _on_volume_changed(val: float) -> void:
	GameData.apply_master_volume(val)
	volume_value.text = "%d%%" % roundi(val * 100.0)


func _on_sens_changed(val: float) -> void:
	GameData.mouse_sensitivity = val
	sens_value.text = "%.1f" % (val * 1000.0)
