extends Control
class_name ProfilePanel
## Modal pembuatan & ubah profil Alkemis (Nama, Emblem Unsur, Gelar).
## Mengikuti gaya visual Obsidian/Bronze/Teal AchievementsPanel dengan idle _process/_input nonaktif saat tertutup.

signal profile_saved(profile: Dictionary)
signal profile_deleted
signal closed

const COL_BG := Color(0.08, 0.08, 0.11, 0.96)
const COL_INPUT_BG := Color(0.055, 0.058, 0.082, 0.96)
const COL_BTN_BG := Color(0.14, 0.14, 0.18, 0.95)
const COL_TEAL_BG := Color(0.16, 0.28, 0.26, 0.98)
const COL_BRONZE := Color(0.55, 0.50, 0.40, 0.90)
const COL_TEAL := Color(0.40, 0.72, 0.65, 1.0)
const COL_TEXT := Color(0.95, 0.92, 0.85, 1.0)
const COL_MUTED := Color(0.71, 0.68, 0.64, 1.0)
const COL_ERROR := Color(0.95, 0.44, 0.40, 1.0)

var _required: bool = false
var _selected_emblem: String = GameData.DEFAULT_EMBLEM_ID
var _card: PanelContainer
var _title_label: Label
var _subtitle_label: Label
var _name_input: LineEdit
var _error_label: Label
var _emblem_value_label: Label
var _emblem_buttons: Dictionary = {}
var _title_option: OptionButton
var _cancel_btn: Button
var _delete_btn: Button
var _save_btn: Button
var _confirm_delete: bool = false
var _sfx_click: AudioStreamPlayer

var _emblem_sb_normal: StyleBoxFlat
var _emblem_sb_hover: StyleBoxFlat
var _emblem_sb_selected: StyleBoxFlat


func _ready() -> void:
	name = "ProfilePanel"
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


func _make_box(bg: Color, border: Color, bw: int = 2, radius: int = 6, pad_x: float = 14.0, pad_y: float = 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.0, 0.0, 0.0, 0.72)
	backdrop.gui_input.connect(func(ev: InputEvent):
		if not _required and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close()
	)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(500.0, 440.0)
	_card.add_theme_stylebox_override("panel", _make_box(COL_BG, COL_BRONZE, 2, 10, 24.0, 20.0))
	center.add_child(_card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	_card.add_child(root_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", COL_TEXT)
	root_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.add_theme_color_override("font_color", COL_MUTED)
	root_vbox.add_child(_subtitle_label)

	root_vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 12)
	scroll.add_child(form)

	# 1. Nama Alkemis
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 5)
	form.add_child(name_box)

	var name_lbl := Label.new()
	name_lbl.text = "Nama Alkemis"
	name_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", COL_TEXT)
	name_box.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.name = "NameInput"
	_name_input.custom_minimum_size = Vector2(0.0, 46.0)
	_name_input.max_length = GameData.PLAYER_NAME_MAX_LEN
	_name_input.placeholder_text = "Masukkan nama alkemis (2-20 karakter)"
	_name_input.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	_name_input.add_theme_font_size_override("font_size", 15)
	_name_input.add_theme_color_override("font_color", COL_TEXT)
	_name_input.add_theme_color_override("font_placeholder_color", COL_MUTED)
	_name_input.add_theme_color_override("caret_color", COL_TEAL)
	_name_input.add_theme_stylebox_override("normal", _make_box(COL_INPUT_BG, COL_BRONZE, 2, 6, 12.0, 8.0))
	_name_input.add_theme_stylebox_override("focus", _make_box(COL_INPUT_BG, COL_TEAL, 2, 6, 12.0, 8.0))
	_name_input.text_changed.connect(func(_txt: String): _set_error(""))
	_name_input.text_submitted.connect(func(_txt: String): _on_save_pressed())
	name_box.add_child(_name_input)

	_error_label = Label.new()
	_error_label.name = "ErrorLabel"
	_error_label.visible = false
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	_error_label.add_theme_font_size_override("font_size", 12)
	_error_label.add_theme_color_override("font_color", COL_ERROR)
	name_box.add_child(_error_label)

	# 2. Emblem Unsur (pakai aset SVG yang sudah ada)
	var emblem_box := VBoxContainer.new()
	emblem_box.add_theme_constant_override("separation", 6)
	form.add_child(emblem_box)

	var emblem_hdr := HBoxContainer.new()
	emblem_box.add_child(emblem_hdr)

	var emblem_lbl := Label.new()
	emblem_lbl.text = "Emblem Alkemis"
	emblem_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emblem_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	emblem_lbl.add_theme_font_size_override("font_size", 14)
	emblem_lbl.add_theme_color_override("font_color", COL_TEXT)
	emblem_hdr.add_child(emblem_lbl)

	_emblem_value_label = Label.new()
	_emblem_value_label.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_emblem_value_label.add_theme_font_size_override("font_size", 13)
	_emblem_value_label.add_theme_color_override("font_color", COL_TEAL)
	emblem_hdr.add_child(_emblem_value_label)

	_emblem_sb_normal = _make_box(COL_BTN_BG, Color(0.45, 0.41, 0.34, 0.78), 2, 8, 8.0, 8.0)
	_emblem_sb_hover = _make_box(Color(0.14, 0.22, 0.22, 0.95), COL_TEAL, 2, 8, 8.0, 8.0)
	_emblem_sb_selected = _make_box(COL_TEAL_BG, COL_TEAL, 3, 8, 8.0, 8.0)

	var emblem_flow := HFlowContainer.new()
	emblem_flow.add_theme_constant_override("h_separation", 8)
	emblem_flow.add_theme_constant_override("v_separation", 8)
	emblem_box.add_child(emblem_flow)

	for emb_id: String in GameData.PROFILE_EMBLEM_ORDER:
		var info := GameData.get_emblem_info(emb_id)
		var btn := Button.new()
		btn.name = "Emblem_%s" % emb_id
		btn.custom_minimum_size = Vector2(52.0, 52.0)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.tooltip_text = str(info["label"])
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var ota := get_node_or_null("/root/OtaUpdater")
		var tex: Texture2D = ota.load_texture(str(info.get("icon_asset_key", "")), str(info["icon"])) if ota != null else (load(str(info["icon"])) as Texture2D)
		if tex != null:
			btn.icon = tex
		btn.add_theme_stylebox_override("normal", _emblem_sb_normal)
		btn.add_theme_stylebox_override("hover", _emblem_sb_hover)
		btn.add_theme_stylebox_override("pressed", _emblem_sb_selected)
		btn.add_theme_stylebox_override("focus", _emblem_sb_hover)
		btn.pressed.connect(_on_emblem_selected.bind(emb_id))
		emblem_flow.add_child(btn)
		_emblem_buttons[emb_id] = btn

	# 3. Gelar Alkemis (native OptionButton)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 5)
	form.add_child(title_box)

	var title_lbl := Label.new()
	title_lbl.text = "Gelar Alkemis"
	title_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", COL_TEXT)
	title_box.add_child(title_lbl)

	_title_option = OptionButton.new()
	_title_option.name = "TitleOption"
	_title_option.custom_minimum_size = Vector2(0.0, 46.0)
	_title_option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_title_option.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	_title_option.add_theme_font_size_override("font_size", 14)
	_title_option.add_theme_color_override("font_color", COL_TEXT)
	_title_option.add_theme_color_override("font_hover_color", Color.WHITE)
	_title_option.add_theme_color_override("font_focus_color", Color.WHITE)
	var opt_n := _make_box(COL_BTN_BG, COL_BRONZE, 2, 6, 14.0, 8.0)
	var opt_h := _make_box(COL_TEAL_BG, COL_TEAL, 2, 6, 14.0, 8.0)
	_title_option.add_theme_stylebox_override("normal", opt_n)
	_title_option.add_theme_stylebox_override("hover", opt_h)
	_title_option.add_theme_stylebox_override("pressed", opt_h)
	_title_option.add_theme_stylebox_override("focus", opt_h)
	for t_label: String in GameData.PROFILE_TITLES:
		_title_option.add_item(t_label)
	title_box.add_child(_title_option)

	# Footer Actions
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 12)
	root_vbox.add_child(footer)

	var btn_n := _make_box(COL_BTN_BG, Color(0.55, 0.50, 0.40, 0.85), 2, 6, 20.0, 10.0)
	var btn_h := _make_box(COL_TEAL_BG, COL_TEAL, 2, 6, 20.0, 10.0)
	var btn_primary := _make_box(Color(0.14, 0.22, 0.20, 0.95), COL_TEAL, 2, 6, 22.0, 10.0)

	_cancel_btn = Button.new()
	_cancel_btn.name = "CancelButton"
	_cancel_btn.text = "Batal"
	_cancel_btn.custom_minimum_size = Vector2(132.0, 46.0)
	_cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_cancel_btn.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_cancel_btn.add_theme_font_size_override("font_size", 15)
	_cancel_btn.add_theme_color_override("font_color", COL_TEXT)
	_cancel_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_cancel_btn.add_theme_color_override("font_focus_color", Color.WHITE)
	_cancel_btn.add_theme_stylebox_override("normal", btn_n)
	_cancel_btn.add_theme_stylebox_override("hover", btn_h)
	_cancel_btn.add_theme_stylebox_override("pressed", btn_h)
	_cancel_btn.add_theme_stylebox_override("focus", btn_h)
	_cancel_btn.pressed.connect(close)
	footer.add_child(_cancel_btn)

	var btn_danger := _make_box(Color(0.24, 0.11, 0.12, 0.95), Color(0.88, 0.36, 0.34, 0.92), 2, 6, 16.0, 10.0)
	var btn_danger_h := _make_box(Color(0.36, 0.14, 0.15, 0.98), Color(0.95, 0.44, 0.40, 1.0), 2, 6, 16.0, 10.0)
	_delete_btn = Button.new()
	_delete_btn.name = "DeleteProfileButton"
	_delete_btn.text = "Hapus Profil"
	_delete_btn.custom_minimum_size = Vector2(138.0, 46.0)
	_delete_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_delete_btn.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_delete_btn.add_theme_font_size_override("font_size", 14)
	_delete_btn.add_theme_color_override("font_color", COL_TEXT)
	_delete_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_delete_btn.add_theme_color_override("font_focus_color", Color.WHITE)
	_delete_btn.add_theme_stylebox_override("normal", btn_danger)
	_delete_btn.add_theme_stylebox_override("hover", btn_danger_h)
	_delete_btn.add_theme_stylebox_override("pressed", btn_danger_h)
	_delete_btn.add_theme_stylebox_override("focus", btn_danger_h)
	_delete_btn.pressed.connect(_on_delete_pressed)
	footer.add_child(_delete_btn)

	_save_btn = Button.new()
	_save_btn.name = "SaveButton"
	_save_btn.text = "Simpan"
	_save_btn.custom_minimum_size = Vector2(204.0, 46.0)
	_save_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_save_btn.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_save_btn.add_theme_font_size_override("font_size", 15)
	_save_btn.add_theme_color_override("font_color", COL_TEXT)
	_save_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_save_btn.add_theme_color_override("font_focus_color", Color.WHITE)
	_save_btn.add_theme_stylebox_override("normal", btn_primary)
	_save_btn.add_theme_stylebox_override("hover", btn_h)
	_save_btn.add_theme_stylebox_override("pressed", btn_h)
	_save_btn.add_theme_stylebox_override("focus", btn_h)
	_save_btn.pressed.connect(_on_save_pressed)
	footer.add_child(_save_btn)


func _sync_card_size() -> void:
	if _card == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return
	_card.custom_minimum_size = Vector2(
		clampf(vp.x - 40.0, 320.0, 520.0),
		clampf(vp.y - 52.0, 320.0, 490.0)
	)


func open(required: bool = false) -> void:
	_required = required
	_sync_card_size()
	_set_error("")

	_title_label.text = "Buat Profil Alkemis" if _required else "Ubah Profil Alkemis"
	_subtitle_label.text = (
		"Tentukan nama, emblem unsur, dan gelar sebelum memasuki arena."
		if _required
		else "Perbarui identitas alkemis yang tampil di menu dan arena."
	)
	_save_btn.text = "Mulai Petualangan" if _required else "Simpan"
	_cancel_btn.visible = not _required
	_confirm_delete = false
	_delete_btn.text = "Hapus Profil"
	_delete_btn.visible = not _required and GameData.has_player_profile()

	_name_input.text = GameData.get_player_name()
	_select_emblem(GameData.get_player_emblem_id())
	var title_idx := GameData.PROFILE_TITLES.find(GameData.get_player_title())
	_title_option.select(title_idx if title_idx >= 0 else 0)

	visible = true
	set_process_input(true)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	_name_input.call_deferred("grab_focus")


func close() -> void:
	if not visible or _required:
		return
	_sfx_click.play()
	_hide_modal()
	closed.emit()


func _hide_modal() -> void:
	set_process_input(false)
	visible = false


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if not _required:
			close()
		get_viewport().set_input_as_handled()


func _on_emblem_selected(emblem_id: String) -> void:
	_sfx_click.play()
	_select_emblem(emblem_id)


func _select_emblem(emblem_id: String) -> void:
	_selected_emblem = emblem_id if _emblem_buttons.has(emblem_id) else GameData.DEFAULT_EMBLEM_ID
	var info := GameData.get_emblem_info(_selected_emblem)
	_emblem_value_label.text = str(info["label"])
	for eid: String in _emblem_buttons:
		var btn: Button = _emblem_buttons[eid]
		btn.add_theme_stylebox_override("normal", _emblem_sb_selected if eid == _selected_emblem else _emblem_sb_normal)


func _set_error(msg: String) -> void:
	_error_label.text = msg
	_error_label.visible = not msg.is_empty()


func _on_delete_pressed() -> void:
	_sfx_click.play()
	if not _confirm_delete:
		_confirm_delete = true
		_delete_btn.text = "Yakin Hapus?"
		return
	_confirm_delete = false
	_delete_btn.text = "Hapus Profil"
	_required = false
	_hide_modal()
	await GameData.delete_player_profile()
	profile_deleted.emit()
	closed.emit()


func _on_save_pressed() -> void:
	var err := GameData.validate_player_name(_name_input.text)
	if not err.is_empty():
		_set_error(err)
		_name_input.grab_focus()
		return
	var selected_title := GameData.DEFAULT_PROFILE_TITLE
	var sel_idx := _title_option.selected
	if sel_idx >= 0 and sel_idx < GameData.PROFILE_TITLES.size():
		selected_title = GameData.PROFILE_TITLES[sel_idx]
	if not GameData.set_player_profile(_name_input.text, _selected_emblem, selected_title):
		_set_error("Gagal menyimpan profil. Periksa kembali nama alkemis.")
		return
	_sfx_click.play()
	_required = false
	_hide_modal()
	profile_saved.emit(GameData.player_profile.duplicate())
	closed.emit()

