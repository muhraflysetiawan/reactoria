extends Control
class_name AchievementsPanel
## Modal daftar Achievement Reactoria — mengikuti gaya visual Obsidian/Bronze/Teal SettingsPanel.
## Idle _process dan _input selalu nonaktif saat tertutup.

signal closed

const COL_BG := Color(0.08, 0.08, 0.11, 0.96)
const COL_ROW_OPEN := Color(0.11, 0.17, 0.17, 0.94)
const COL_ROW_LOCKED := Color(0.10, 0.10, 0.13, 0.88)
const COL_BRONZE := Color(0.55, 0.50, 0.40, 0.90)
const COL_TEAL := Color(0.40, 0.72, 0.65, 1.0)
const COL_TEXT := Color(0.95, 0.92, 0.85, 1.0)
const COL_MUTED := Color(0.71, 0.68, 0.64, 1.0)

var _card: PanelContainer
var _summary_label: Label
var _list_vbox: VBoxContainer
var _close_btn: Button
var _sfx_click: AudioStreamPlayer


func _ready() -> void:
	name = "AchievementsPanel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)
	set_process_input(false)

	_sfx_click = AudioStreamPlayer.new()
	_sfx_click.stream = GameData.SFX_CLICK
	add_child(_sfx_click)

	_build_ui()
	resized.connect(_sync_card_size)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.0, 0.0, 0.0, 0.68)
	backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close()
	)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(560.0, 480.0)
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = COL_BG
	card_sb.border_color = COL_BRONZE
	card_sb.set_border_width_all(2)
	card_sb.set_corner_radius_all(10)
	card_sb.content_margin_left = 24.0
	card_sb.content_margin_right = 24.0
	card_sb.content_margin_top = 20.0
	card_sb.content_margin_bottom = 20.0
	_card.add_theme_stylebox_override("panel", card_sb)
	center.add_child(_card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	_card.add_child(root_vbox)

	var header := HBoxContainer.new()
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "Pencapaian"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COL_TEXT)
	header.add_child(title)

	_summary_label = Label.new()
	_summary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_summary_label.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_summary_label.add_theme_font_size_override("font_size", 14)
	_summary_label.add_theme_color_override("font_color", COL_TEAL)
	header.add_child(_summary_label)

	root_vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_vbox)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "Tutup"
	_close_btn.custom_minimum_size = Vector2(160.0, 44.0)
	_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_btn.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_close_btn.add_theme_font_size_override("font_size", 16)
	_close_btn.add_theme_color_override("font_color", COL_TEXT)
	_close_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_close_btn.add_theme_color_override("font_focus_color", Color.WHITE)

	var btn_n := StyleBoxFlat.new()
	btn_n.bg_color = Color(0.14, 0.14, 0.18, 0.95)
	btn_n.border_color = Color(0.55, 0.50, 0.40, 0.85)
	btn_n.set_border_width_all(2)
	btn_n.set_corner_radius_all(6)
	btn_n.content_margin_left = 20.0
	btn_n.content_margin_right = 20.0
	btn_n.content_margin_top = 10.0
	btn_n.content_margin_bottom = 10.0

	var btn_h := btn_n.duplicate() as StyleBoxFlat
	btn_h.bg_color = Color(0.16, 0.28, 0.26, 0.98)
	btn_h.border_color = COL_TEAL

	_close_btn.add_theme_stylebox_override("normal", btn_n)
	_close_btn.add_theme_stylebox_override("hover", btn_h)
	_close_btn.add_theme_stylebox_override("pressed", btn_h)
	_close_btn.add_theme_stylebox_override("focus", btn_h)
	_close_btn.pressed.connect(close)
	root_vbox.add_child(_close_btn)


func _sync_card_size() -> void:
	if _card == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return
	_card.custom_minimum_size = Vector2(
		clampf(vp.x - 48.0, 320.0, 620.0),
		clampf(vp.y - 64.0, 300.0, 540.0)
	)


func open() -> void:
	_sync_card_size()
	_populate_list()
	visible = true
	set_process_input(true)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	_close_btn.call_deferred("grab_focus")


func close() -> void:
	if not visible:
		return
	_sfx_click.play()
	set_process_input(false)
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


func _populate_list() -> void:
	for ch in _list_vbox.get_children():
		ch.queue_free()

	var total := GameData.ACHIEVEMENTS.size()
	var unlocked_total := GameData.get_unlocked_achievement_count()
	_summary_label.text = "Tercapai: %d / %d" % [unlocked_total, total]

	for ach in GameData.ACHIEVEMENTS:
		_list_vbox.add_child(_make_row(ach))


func _make_row(ach: Dictionary) -> PanelContainer:
	var ach_id := str(ach["id"])
	var prog := GameData.get_achievement_progress(ach_id)
	var unlocked := bool(prog["unlocked"])
	var current := int(prog["current"])
	var target := int(prog["target"])
	var is_secret := bool(ach.get("secret", false)) and not unlocked
	var accent: Color = ach.get("color", COL_TEAL)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_ROW_OPEN if unlocked else COL_ROW_LOCKED
	sb.border_color = accent if unlocked else Color(0.35, 0.33, 0.30, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	panel.add_child(hbox)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(4.0, 0.0)
	bar.color = accent if unlocked else Color(0.38, 0.36, 0.33, 0.70)
	hbox.add_child(bar)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	hbox.add_child(text_col)

	var title_lbl := Label.new()
	title_lbl.text = "???  [%s]" % ach.get("category", "Rahasia") if is_secret else "%s  [%s]" % [ach["title"], ach.get("category", "")]
	title_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", COL_TEXT if unlocked else Color(0.82, 0.80, 0.75, 0.90))
	text_col.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = "Pencapaian rahasia — temukan melalui permainan." if is_secret else str(ach.get("description", ""))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	desc_lbl.add_theme_font_size_override("font_size", 12)
	desc_lbl.add_theme_color_override("font_color", Color(0.84, 0.82, 0.78, 1.0) if unlocked else COL_MUTED)
	text_col.add_child(desc_lbl)

	var badge := Label.new()
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.custom_minimum_size = Vector2(82.0, 0.0)
	badge.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	badge.add_theme_font_size_override("font_size", 12)
	if unlocked:
		badge.text = "TERBUKA"
		badge.add_theme_color_override("font_color", COL_TEAL)
	elif target > 1:
		badge.text = "%d / %d" % [current, target]
		badge.add_theme_color_override("font_color", COL_TEXT)
	else:
		badge.text = "TERKUNCI"
		badge.add_theme_color_override("font_color", COL_MUTED)
	hbox.add_child(badge)

	return panel

