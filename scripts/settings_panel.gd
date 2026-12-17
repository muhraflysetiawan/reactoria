extends Control
class_name SettingsPanel
## Panel pengaturan bersama untuk Main Menu dan Pause Menu (Volume Master, Sensitivitas Kamera, & Kontrol Sentuh).

signal closed
signal hud_editor_toggled(active: bool)

const SFX_CLICK := preload("res://assets/audio/ui/select-button2.mp3")
const HudEditorScript := preload("res://scripts/hud_editor.gd")

const TOUCH_SHORT_LABELS: Array[String] = ["Otomatis", "Aktif", "Nonaktif"]
const TOUCH_BUTTON_LABELS: Array[String] = [
	"Otomatis (Deteksi Layar Sentuh)",
	"Aktif (Tampilkan UI Mobile)",
	"Nonaktif (Keyboard & Mouse)",
]

@onready var volume_slider: HSlider = %VolumeSlider
@onready var volume_value: Label = %VolumeValue
@onready var sens_slider: HSlider = %SensSlider
@onready var sens_value: Label = %SensValue
@onready var touch_value: Label = %TouchValue
@onready var touch_mode_button: Button = %TouchModeButton
@onready var hud_layout_button: Button = %HudLayoutButton
@onready var close_button: Button = %CloseButton
@onready var backdrop: ColorRect = %Backdrop
@onready var center_wrap: Control = $Center

var _sfx_click: AudioStreamPlayer
var _hud_editor: HudEditorScript = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_process_input(false)

	_sfx_click = AudioStreamPlayer.new()
	_sfx_click.stream = SFX_CLICK
	add_child(_sfx_click)

	volume_slider.value_changed.connect(_on_volume_changed)
	sens_slider.value_changed.connect(_on_sens_changed)
	touch_mode_button.pressed.connect(_on_touch_mode_pressed)
	hud_layout_button.pressed.connect(_on_hud_layout_pressed)
	close_button.pressed.connect(close)
	backdrop.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close()
	)

	volume_slider.focus_previous = close_button.get_path()
	volume_slider.focus_next = sens_slider.get_path()
	sens_slider.focus_previous = volume_slider.get_path()
	sens_slider.focus_next = touch_mode_button.get_path()
	touch_mode_button.focus_previous = sens_slider.get_path()
	touch_mode_button.focus_next = hud_layout_button.get_path()
	hud_layout_button.focus_previous = touch_mode_button.get_path()
	hud_layout_button.focus_next = close_button.get_path()
	close_button.focus_previous = hud_layout_button.get_path()
	close_button.focus_next = volume_slider.get_path()
	_sync_from_data()


func open() -> void:
	_sync_from_data()
	visible = true
	set_process_input(true)
	modulate.a = 0.0
	var t := create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	volume_slider.call_deferred("grab_focus")


func close() -> void:
	if not visible:
		return
	if _hud_editor != null and _hud_editor.visible:
		_hud_editor.close_cancel()
	_sfx_click.play()
	GameData.save_campaign_progress()
	set_process_input(false)
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


func _sync_from_data() -> void:
	volume_slider.set_value_no_signal(GameData.master_volume)
	volume_value.text = "%d%%" % roundi(GameData.master_volume * 100.0)
	sens_slider.set_value_no_signal(GameData.mouse_sensitivity)
	sens_value.text = "%.1f" % (GameData.mouse_sensitivity * 1000.0)
	_refresh_touch_mode_labels()


func _refresh_touch_mode_labels() -> void:
	var idx := clampi(GameData.touch_controls_mode, 0, 2)
	touch_value.text = TOUCH_SHORT_LABELS[idx]
	touch_mode_button.text = TOUCH_BUTTON_LABELS[idx]


func _on_volume_changed(val: float) -> void:
	GameData.apply_master_volume(val)
	volume_value.text = "%d%%" % roundi(val * 100.0)


func _on_sens_changed(val: float) -> void:
	GameData.mouse_sensitivity = val
	sens_value.text = "%.1f" % (val * 1000.0)


func _on_touch_mode_pressed() -> void:
	_sfx_click.play()
	var next_mode := (GameData.touch_controls_mode + 1) % 3
	GameData.set_touch_controls_mode(next_mode)
	_refresh_touch_mode_labels()


func _on_hud_layout_pressed() -> void:
	_sfx_click.play()
	if _hud_editor == null:
		_hud_editor = HudEditorScript.new()
		_hud_editor.closed.connect(_on_hud_editor_closed)
		add_child(_hud_editor)
	backdrop.visible = false
	center_wrap.visible = false
	set_process_input(false)
	hud_editor_toggled.emit(true)
	var in_arena := get_tree().get_first_node_in_group("player") != null
	_hud_editor.open(in_arena)


func _on_hud_editor_closed(_saved: bool) -> void:
	backdrop.visible = true
	center_wrap.visible = true
	set_process_input(true)
	hud_editor_toggled.emit(false)
	hud_layout_button.call_deferred("grab_focus")
