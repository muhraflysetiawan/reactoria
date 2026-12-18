extends Control
class_name CommandListPanel
## Modal Panduan Cepat (Command List): Kontrol PC/Mobile, Kombo 5 Senjata, dan Reaksi Kimia Berantai.

signal closed

const COL_BG := Color(0.08, 0.08, 0.11, 0.96)
const COL_ROW := Color(0.11, 0.11, 0.15, 0.92)
const COL_ROW_ACTIVE := Color(0.14, 0.25, 0.23, 0.96)
const COL_BTN := Color(0.14, 0.14, 0.18, 0.95)
const COL_TEAL_BG := Color(0.16, 0.28, 0.26, 0.98)
const COL_BRONZE := Color(0.55, 0.50, 0.40, 0.90)
const COL_TEAL := Color(0.40, 0.72, 0.65, 1.0)
const COL_TEXT := Color(0.95, 0.92, 0.85, 1.0)
const COL_MUTED := Color(0.71, 0.68, 0.64, 1.0)

const CONTROLS_LIST: Array[Dictionary] = [
	{"action": "Gerak", "pc": "W A S D / Panah", "mobile": "Joystick Kiri", "note": "Bergerak ke segala arah di arena."},
	{"action": "Lari Cepat", "pc": "Shift", "mobile": "Dorong Joystick Penuh", "note": "Meningkatkan kecepatan gerak untuk reposition."},
	{"action": "Lompat", "pc": "Space", "mobile": "Tombol Lompat", "note": "Melompati rintangan atau serangan rendah."},
	{"action": "Serang / Tembak", "pc": "LMB / F", "mobile": "Tombol Serang", "note": "Kombo 4-hit (melee), tarik busur (Bow), atau tembak (Gun)."},
	{"action": "Aksi Sekunder", "pc": "RMB", "mobile": "Tombol Parry / Bidik", "note": "Parry (Melee), Bidik Zoom (Bow), atau Charged Shot (Gun)."},
	{"action": "Isi Peluru", "pc": "R", "mobile": "Tombol ISI", "note": "Reload Acid Mist Musket (HCl) saat peluru berkurang."},
	{"action": "Dodge / Hindar", "pc": "C / Ctrl", "mobile": "Tombol Hindar", "note": "Menghindar cepat dengan jendela kebal serangan."},
	{"action": "Kunci Target", "pc": "MMB / X", "mobile": "Tombol Kunci Target", "note": "Mengunci kamera ke satu Golem agar kombo tepat sasaran."},
	{"action": "Tukar Slot Senjata", "pc": "Q / 1 / 2", "mobile": "Tombol Tukar", "note": "Berpindah antara Slot 1 dan Slot 2 untuk memicu Reaksi Berantai."},
	{"action": "Jeda Permainan", "pc": "Esc", "mobile": "Tombol II", "note": "Membuka menu Jeda, Pengaturan, dan Command List."},
]

const WEAPON_GUIDES: Array[Dictionary] = [
	{
		"type": "sword",
		"title": "Pedang (Sword)",
		"weapons": "Aqua Saber (H2O), Naphtha Blade (C10H8)",
		"moves": [
			"LMB x4: Tusuk Cepat -> Tebasan -> Tebasan Putar AoE 360 -> Tebasan Finisher Kuat.",
			"RMB: Parry serangan Golem tepat waktu untuk mematahkan serangan dan membuka celah.",
		],
	},
	{
		"type": "hammer",
		"title": "Palu (Hammer)",
		"weapons": "Magnesium Warhammer (MgO), Combustion Warhammer (C3H8)",
		"moves": [
			"LMB x4: Ayunan Berat -> Hantaman -> Putaran AoE 360 -> Slam AoE 360 Knockback Besar.",
			"RMB: Parry serangan Golem. Cocok menghancurkan pertahanan Golem Tanah dan Petir.",
		],
	},
	{
		"type": "spear",
		"title": "Tombak (Spear)",
		"weapons": "Caustic Spear (NaOH), Fluorine Spear (ClF3)",
		"moves": [
			"LMB x4: Tusuk Jarak Menengah -> Tusuk Ganda -> Sapuan AoE 360 -> Tusukan Lunge Jauh.",
			"RMB: Parry serangan Golem dari jarak aman.",
		],
	},
	{
		"type": "bow",
		"title": "Busur (Bow)",
		"weapons": "Crystal Bow (KOH)",
		"moves": [
			"Tahan LMB lalu lepas: Menarik dan melepaskan panah kristal basa jarak jauh.",
			"Tahan RMB: Mode Bidik Zoom presisi dengan sensitivitas lebih halus.",
		],
	},
	{
		"type": "gun",
		"title": "Senapan (Gun)",
		"weapons": "Acid Mist Musket (HCl)",
		"moves": [
			"LMB: Tembakan kabut asam (dapat menembak sambil maju atau mundur).",
			"RMB: Charged Shot berdamage besar. Tekan R untuk Reload.",
		],
	},
]

const CHEM_CLASS_LABELS: Dictionary = {
	"water": "Air (H2O)",
	"fire": "Api (C10H8)",
	"combustion": "Pembakaran (C3H8)",
	"acid": "Asam (HCl)",
	"base": "Basa (NaOH / KOH)",
	"oxide": "Oksida (MgO)",
	"oxidizer": "Oksidator (ClF3)",
}

var _card: PanelContainer
var _subtitle_label: Label
var _close_btn: Button
var _tab_buttons: Array[Button] = []
var _list_vbox: VBoxContainer
var _sfx_click: AudioStreamPlayer
var _open_tween: Tween = null
var _active_tab: int = 0
var _active_weapon_type: String = ""

var _tab_sb_normal: StyleBoxFlat
var _tab_sb_active: StyleBoxFlat
var _tab_sb_hover: StyleBoxFlat


func _ready() -> void:
	name = "CommandListPanel"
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


func _make_box(bg: Color, border: Color, bw: int = 2, radius: int = 6, pad_x: float = 12.0, pad_y: float = 8.0) -> StyleBoxFlat:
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
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close()
	)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(660.0, 500.0)
	_card.add_theme_stylebox_override("panel", _make_box(COL_BG, COL_BRONZE, 2, 10, 22.0, 18.0))
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_card.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	var title := Label.new()
	title.text = "Command List"
	title.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", COL_TEXT)
	title_col.add_child(title)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	_subtitle_label.add_theme_font_size_override("font_size", 12)
	_subtitle_label.add_theme_color_override("font_color", COL_MUTED)
	title_col.add_child(_subtitle_label)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "Tutup"
	_close_btn.custom_minimum_size = Vector2(96.0, 44.0)
	_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_btn.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_close_btn.add_theme_font_size_override("font_size", 13)
	_close_btn.add_theme_color_override("font_color", COL_TEXT)
	_close_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_close_btn.add_theme_color_override("font_focus_color", Color.WHITE)
	_tab_sb_normal = _make_box(COL_BTN, COL_BRONZE, 2, 6, 14.0, 8.0)
	_tab_sb_hover = _make_box(COL_TEAL_BG, COL_TEAL, 2, 6, 14.0, 8.0)
	_tab_sb_active = _make_box(Color(0.14, 0.25, 0.23, 0.98), COL_TEAL, 2, 6, 14.0, 8.0)
	_close_btn.add_theme_stylebox_override("normal", _tab_sb_normal)
	_close_btn.add_theme_stylebox_override("hover", _tab_sb_hover)
	_close_btn.add_theme_stylebox_override("pressed", _tab_sb_hover)
	_close_btn.add_theme_stylebox_override("focus", _tab_sb_hover)
	_close_btn.pressed.connect(close)
	header.add_child(_close_btn)

	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tabs_row)

	var tab_labels: Array[String] = ["Kontrol", "Kombo Senjata", "Reaksi Kimia"]
	for i in tab_labels.size():
		var tb := Button.new()
		tb.name = "Tab_%d" % i
		tb.text = tab_labels[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0.0, 44.0)
		tb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tb.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		tb.add_theme_font_size_override("font_size", 13)
		tb.add_theme_color_override("font_color", COL_TEXT)
		tb.add_theme_color_override("font_hover_color", Color.WHITE)
		tb.add_theme_color_override("font_focus_color", Color.WHITE)
		tb.add_theme_stylebox_override("normal", _tab_sb_normal)
		tb.add_theme_stylebox_override("hover", _tab_sb_hover)
		tb.add_theme_stylebox_override("pressed", _tab_sb_active)
		tb.add_theme_stylebox_override("focus", _tab_sb_hover)
		tb.pressed.connect(_on_tab_pressed.bind(i))
		tabs_row.add_child(tb)
		_tab_buttons.append(tb)

	vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_vbox)


func _sync_card_size() -> void:
	if _card == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return
	_card.custom_minimum_size = Vector2(
		clampf(vp.x - 44.0, 320.0, 700.0),
		clampf(vp.y - 52.0, 320.0, 560.0)
	)


func open(active_weapon_type: String = "", initial_tab: int = 0) -> void:
	_active_weapon_type = active_weapon_type.to_lower()
	_sync_card_size()
	select_tab(clampi(initial_tab, 0, _tab_buttons.size() - 1))
	visible = true
	set_process_input(true)
	modulate.a = 0.0
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_open_tween.tween_property(self, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	_close_btn.call_deferred("grab_focus")


func close() -> void:
	if not visible:
		return
	_sfx_click.play()
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = null
	set_process_input(false)
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _on_tab_pressed(idx: int) -> void:
	_sfx_click.play()
	select_tab(idx)


func select_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, _tab_buttons.size() - 1)
	for i in _tab_buttons.size():
		_tab_buttons[i].add_theme_stylebox_override("normal", _tab_sb_active if i == _active_tab else _tab_sb_normal)
	_render_active_tab()


func _clear_list() -> void:
	for ch in _list_vbox.get_children():
		_list_vbox.remove_child(ch)
		ch.free()


func _render_active_tab() -> void:
	_clear_list()
	if _active_tab == 0:
		_render_controls_tab()
	elif _active_tab == 1:
		_render_weapons_tab()
	else:
		_render_reactions_tab()


func _render_controls_tab() -> void:
	var touch_on := GameData.is_touch_controls_active()
	_subtitle_label.text = (
		"Panduan Kontrol Sentuh (Mobile). Ubah mode kontrol di menu Pengaturan."
		if touch_on
		else "Panduan Keyboard dan Mouse (PC). Ubah sensitivitas di menu Pengaturan."
	)
	for item in CONTROLS_LIST:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_box(COL_ROW, Color(0.35, 0.32, 0.28, 0.55), 1, 6, 12.0, 8.0))
		_list_vbox.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_theme_constant_override("separation", 2)
		row.add_child(left)

		var act_lbl := Label.new()
		act_lbl.text = str(item["action"])
		act_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		act_lbl.add_theme_font_size_override("font_size", 14)
		act_lbl.add_theme_color_override("font_color", COL_TEXT)
		left.add_child(act_lbl)

		var note_lbl := Label.new()
		note_lbl.text = str(item["note"])
		note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
		note_lbl.add_theme_font_size_override("font_size", 12)
		note_lbl.add_theme_color_override("font_color", COL_MUTED)
		left.add_child(note_lbl)

		var key_pill := PanelContainer.new()
		key_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key_pill.add_theme_stylebox_override("panel", _make_box(COL_TEAL_BG, COL_TEAL, 1, 5, 10.0, 5.0))
		row.add_child(key_pill)

		var key_lbl := Label.new()
		key_lbl.text = str(item["mobile"] if touch_on else item["pc"])
		key_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		key_lbl.add_theme_font_size_override("font_size", 12)
		key_lbl.add_theme_color_override("font_color", COL_TEXT)
		key_pill.add_child(key_lbl)


func _render_weapons_tab() -> void:
	_subtitle_label.text = (
		"Senjata aktif disorot hijau. Tekan Q atau 1/2 untuk menukar slot senjata."
		if not _active_weapon_type.is_empty()
		else "Ringkasan kombo dan aksi khusus untuk seluruh 5 kelas senjata."
	)
	for g in WEAPON_GUIDES:
		var is_active := not _active_weapon_type.is_empty() and str(g["type"]) == _active_weapon_type
		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			_make_box(COL_ROW_ACTIVE if is_active else COL_ROW, COL_TEAL if is_active else Color(0.35, 0.32, 0.28, 0.55), 2 if is_active else 1, 6, 14.0, 10.0)
		)
		_list_vbox.add_child(card)

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		card.add_child(col)

		var hdr := HBoxContainer.new()
		col.add_child(hdr)

		var title_lbl := Label.new()
		title_lbl.text = ("%s (Sedang Dipakai)" % str(g["title"])) if is_active else str(g["title"])
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		title_lbl.add_theme_font_size_override("font_size", 15)
		title_lbl.add_theme_color_override("font_color", COL_TEAL if is_active else COL_TEXT)
		hdr.add_child(title_lbl)

		var w_lbl := Label.new()
		w_lbl.text = str(g["weapons"])
		w_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		w_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
		w_lbl.add_theme_font_size_override("font_size", 12)
		w_lbl.add_theme_color_override("font_color", COL_BRONZE.lightened(0.25))
		col.add_child(w_lbl)

		for mv: String in g["moves"]:
			var mv_lbl := Label.new()
			mv_lbl.text = "- " + mv
			mv_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			mv_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
			mv_lbl.add_theme_font_size_override("font_size", 12)
			mv_lbl.add_theme_color_override("font_color", COL_TEXT)
			col.add_child(mv_lbl)


func _render_reactions_tab() -> void:
	_subtitle_label.text = "Terapkan status primer dengan Slot 1, lalu tukar ke Slot 2 untuk memicu Reaksi Berantai."
	var grouped: Dictionary = {}
	var order: Array[String] = []
	for rx in GameData.CHAIN_REACTIONS:
		var rname := str(rx.get("name", "REAKSI!"))
		if not grouped.has(rname):
			grouped[rname] = {"rx": rx, "combos": []}
			order.append(rname)
		var primer_id := str(rx.get("primer", ""))
		var st_meta: Dictionary = GameData.STATUS_DISPLAY.get(primer_id, {})
		var primer_lbl := str(st_meta.get("label", primer_id.to_upper()))
		var inc_id := str(rx.get("incoming", ""))
		var inc_lbl := str(CHEM_CLASS_LABELS.get(inc_id, inc_id.capitalize()))
		var combo_str := "%s + %s" % [primer_lbl, inc_lbl]
		var combos: Array = grouped[rname]["combos"]
		if not combos.has(combo_str):
			combos.append(combo_str)

	for rname in order:
		var rx: Dictionary = grouped[rname]["rx"]
		var combos: Array = grouped[rname]["combos"]
		var accent: Color = rx.get("color", COL_TEAL)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_box(COL_ROW, Color(accent.r, accent.g, accent.b, 0.72), 1, 6, 14.0, 10.0))
		_list_vbox.add_child(card)

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		card.add_child(col)

		var hdr := HBoxContainer.new()
		col.add_child(hdr)

		var name_lbl := Label.new()
		name_lbl.text = rname
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		name_lbl.add_theme_font_size_override("font_size", 15)
		name_lbl.add_theme_color_override("font_color", accent)
		hdr.add_child(name_lbl)

		var effects: Array[String] = ["+%d DMG" % roundi(float(rx.get("bonus", 0.0)))]
		var mult := float(rx.get("mult", 1.0))
		if mult > 1.01:
			effects.append("x%.2f" % mult)
		var aoe := float(rx.get("aoe", 0.0))
		if aoe > 0.0:
			effects.append("AoE %.1fm" % aoe)
		if bool(rx.get("stagger", false)):
			effects.append("Stagger")
		var eff_lbl := Label.new()
		eff_lbl.text = "  |  ".join(effects)
		eff_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		eff_lbl.add_theme_font_size_override("font_size", 12)
		eff_lbl.add_theme_color_override("font_color", COL_TEXT)
		hdr.add_child(eff_lbl)

		var combo_lbl := Label.new()
		combo_lbl.text = "Pemicu: " + "  atau  ".join(combos)
		combo_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		combo_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
		combo_lbl.add_theme_font_size_override("font_size", 12)
		combo_lbl.add_theme_color_override("font_color", COL_MUTED)
		col.add_child(combo_lbl)

