extends Control
## Combine Element UI — Pemain meracik unsur di atas meja alchemy untuk menempa senjata.

const ARENA_SCENE := "res://scenes/main.tscn"
const CAMPAIGN_MAP_SCENE := "res://scenes/campaign_map.tscn"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const FONT_BOLD := preload("res://assets/fonts/Cinzel-Bold.ttf")
const FONT_MEDIUM := preload("res://assets/fonts/Cinzel-Medium.ttf")

const ELEMENT_TABLE_FIELDS: Array[Dictionary] = [
	{"key": "atomic_number", "label": "Nomor Atom", "suffix": ""},
	{"key": "relative_atomic_mass", "label": "Massa Atom Relatif", "suffix": ""},
	{"key": "proton", "label": "Proton", "suffix": ""},
	{"key": "electron", "label": "Elektron", "suffix": ""},
	{"key": "neutron", "label": "Neutron", "suffix": ""},
	{"key": "electron configuration", "label": "Konfigurasi Elektron", "suffix": ""},
	{"key": "phase", "label": "Fase", "suffix": ""},
	{"key": "melting_point", "label": "Titik Lebur", "suffix": " °C"},
	{"key": "boiling_point", "label": "Titik Didih", "suffix": " °C"},
	{"key": "density", "label": "Massa Jenis", "suffix": " g/cm³"},
]

@onready var bg: TextureRect = %Background
@onready var back_button: Button = %BackButton
@onready var element_grid: GridContainer = %ElementGrid

# Tengah - Meja Racik
@onready var slots_row: HBoxContainer = %SlotsRow
@onready var loadout_row: HBoxContainer = %LoadoutRow
@onready var save_slot_button: Button = %SaveSlotButton
@onready var combine_button: Button = %CombineButton
@onready var reset_button: Button = %ResetButton

# Kanan - Hasil Gabungan
@onready var result_panel: PanelContainer = %ResultPanel
@onready var rune_circle_bg: TextureRect = %RuneCircleBg
@onready var result_icon: TextureRect = %ResultIcon
@onready var result_question: Label = %ResultQuestion
@onready var result_name: Label = %ResultName
@onready var result_formula: Label = %ResultFormula
@onready var candidate_row: HBoxContainer = %CandidateRow
@onready var result_desc: Label = %ResultDesc

# Modal Info Unsur
@onready var info_modal: Control = %InfoModal
@onready var info_backdrop: ColorRect = %InfoBackdrop
@onready var info_icon: TextureRect = %InfoIcon
@onready var info_title: Label = %InfoTitle
@onready var info_close_btn: Button = %InfoCloseBtn
@onready var info_desc: Label = %InfoDesc
@onready var info_table_vbox: VBoxContainer = %InfoTableVBox
@onready var info_empty_table_label: Label = %InfoEmptyTableLabel

var _sfx_hover: AudioStreamPlayer
var _sfx_click: AudioStreamPlayer

# State racik
var selected_elements: Array[String] = []
var matched_weapons: Array[Dictionary] = []
var selected_match_index: int = 0
var matched_weapon: Dictionary = {}

var all_elements: Array[String] = []
var _element_buttons: Dictionary = {}
var _loadout_slots: Array[String] = ["", ""]
var _editing_slot: int = 0
var _saved_current_recipe: bool = false
var _stage_banner_label: Label = null
var _rune_burst_speed: float = 0.0
var _bg_overlay: TextureRect = null
var _bg_tween: Tween = null
var _current_bg_path: String = "res://assets/ui/campaign/combine-element-2.jpeg"

func _ready() -> void:
	GameData.ensure_menu_bgm_playing()
	var sfx := GameData.attach_ui_sfx(self)
	_sfx_hover = sfx[0]
	_sfx_click = sfx[1]
	_init_bg_crossfade()
	_init_info_modal()
	GameData.sanitize_loadout_for_unlocks()
	_build_stage_banner()
	_gather_elements()
	_build_element_buttons()
	for i in 2:
		_loadout_slots[i] = GameData.get_slot_weapon_id(i)
	_editing_slot = 0
	save_slot_button.pressed.connect(_on_save_slot_pressed)
	rune_circle_bg.resized.connect(func(): rune_circle_bg.pivot_offset = rune_circle_bg.size * 0.5)
	_update_display()
	_prepare_entrance()
	call_deferred("_register_reveal")


func _init_bg_crossfade() -> void:
	if bg == null or bg.get_parent() == null:
		return
	_bg_overlay = TextureRect.new()
	_bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_overlay.expand_mode = bg.expand_mode
	_bg_overlay.stretch_mode = bg.stretch_mode
	_bg_overlay.modulate.a = 0.0
	bg.get_parent().add_child(_bg_overlay)
	bg.get_parent().move_child(_bg_overlay, bg.get_index() + 1)


func _set_background_smooth(tex_path: String) -> void:
	if tex_path == _current_bg_path:
		return
	_current_bg_path = tex_path
	var next_tex := load(tex_path)
	if _bg_overlay == null or not is_instance_valid(_bg_overlay):
		bg.texture = next_tex
		return
	if _bg_tween and _bg_tween.is_running():
		_bg_tween.kill()
	_bg_overlay.texture = bg.texture
	_bg_overlay.modulate.a = 1.0
	bg.texture = next_tex
	_bg_tween = create_tween()
	_bg_tween.tween_property(_bg_overlay, "modulate:a", 0.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)


func _prepare_entrance() -> void:
	for node_name in ["LeftPanel", "CenterArea", "RightPanel"]:
		var ctrl := get_node_or_null(node_name) as Control
		if ctrl:
			ctrl.modulate.a = 0.0


func _register_reveal() -> void:
	GameData.on_next_reveal(self, _play_entrance)


func _play_entrance() -> void:
	if not is_inside_tree():
		return
	var delay_idx := 0
	for node_name in ["LeftPanel", "CenterArea", "RightPanel"]:
		var ctrl := get_node_or_null(node_name) as Control
		if ctrl == null:
			continue
		ctrl.pivot_offset = ctrl.size * 0.5
		ctrl.scale = Vector2(0.98, 0.98)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(ctrl, "modulate:a", 1.0, 0.30).set_delay(delay_idx * 0.06).set_ease(Tween.EASE_OUT)
		tw.tween_property(ctrl, "scale", Vector2.ONE, 0.32).set_delay(delay_idx * 0.06).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
		delay_idx += 1


func _build_stage_banner() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 380.0
	panel.offset_top = 22.0
	panel.offset_right = -32.0
	panel.offset_bottom = 74.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.078, 0.078, 0.11, 0.90)
	sb.border_color = Color(0.55, 0.50, 0.40, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)

	_stage_banner_label = Label.new()
	_stage_banner_label.add_theme_font_override("font", FONT_MEDIUM)
	_stage_banner_label.add_theme_font_size_override("font_size", 14)
	_stage_banner_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	_stage_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stage_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(_stage_banner_label)
	add_child(panel)
	_refresh_stage_banner()


func _refresh_stage_banner() -> void:
	if _stage_banner_label == null:
		return
	var unlocked_recipes := GameData.WEAPONS.filter(func(w): return GameData.is_weapon_unlocked(w)).size()
	var total_recipes := GameData.WEAPONS.size()
	if GameData.is_campaign_mode():
		var st := GameData.get_current_stage()
		_stage_banner_label.text = "Stage %d: %s  |  Lawan: %s  |  Resep Terbuka: %d/%d" % [
			int(st["stage_number"]), st["title"], st["enemy_summary"], unlocked_recipes, total_recipes
		]
	else:
		_stage_banner_label.text = "Mode Arena Bebas  |  Resep Terbuka: %d/%d" % [unlocked_recipes, total_recipes]

func _gather_elements() -> void:
	var seen := {}
	for w in GameData.WEAPONS:
		for el: String in w.get("elements", []):
			if not seen.has(el):
				seen[el] = true
				all_elements.append(el)

func _build_element_buttons() -> void:
	for child in element_grid.get_children():
		child.queue_free()
	_element_buttons.clear()

	var unlock_stages := {}
	for st in GameData.CAMPAIGN_STAGES:
		for sym: String in st.get("unlock_elements", []):
			unlock_stages[sym] = int(st.get("stage_number", 0))

	for el in all_elements:
		var info: Dictionary = ElementData.get_info(el)
		var is_unlocked := GameData.is_element_unlocked(el)
		var unlock_stage := int(unlock_stages.get(el, 0))
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(88, 88)
		btn.disabled = not is_unlocked
		if is_unlocked:
			btn.tooltip_text = info["name"]
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		else:
			btn.tooltip_text = "%s (Terkunci - Selesaikan Stage %d)" % [info["name"], unlock_stage]
			btn.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN
		btn.focus_mode = Control.FOCUS_NONE

		var icon_rect := TextureRect.new()
		icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon_rect.texture = load(info["icon"])
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not is_unlocked:
			icon_rect.modulate = Color(0.35, 0.35, 0.40, 0.65)
		btn.add_child(icon_rect)

		if not is_unlocked:
			var lock_badge := Label.new()
			lock_badge.text = "Stage %d" % unlock_stage
			lock_badge.position = Vector2(4, 62)
			lock_badge.size = Vector2(80, 22)
			lock_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lock_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lock_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lock_badge.add_theme_font_override("font", FONT_BOLD)
			lock_badge.add_theme_font_size_override("font_size", 11)
			lock_badge.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
			var lock_bg := StyleBoxFlat.new()
			lock_bg.bg_color = Color(0.078, 0.078, 0.11, 0.92)
			lock_bg.border_color = Color(0.55, 0.50, 0.40, 0.8)
			lock_bg.set_border_width_all(1)
			lock_bg.set_corner_radius_all(4)
			lock_badge.add_theme_stylebox_override("normal", lock_bg)
			btn.add_child(lock_badge)

		var info_btn := Button.new()
		info_btn.text = "i"
		info_btn.size = Vector2(24, 16)
		info_btn.position = Vector2(btn.custom_minimum_size.x - 28, 4)
		info_btn.focus_mode = Control.FOCUS_NONE
		info_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		info_btn.add_theme_font_override("font", FONT_BOLD)
		info_btn.add_theme_font_size_override("font_size", 12)

		info_btn.pressed.connect(_show_element_info.bind(el))
		btn.add_child(info_btn)

		var empty_style := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", empty_style)
		btn.add_theme_stylebox_override("pressed", empty_style)
		btn.add_theme_stylebox_override("focus", empty_style)
		btn.add_theme_stylebox_override("disabled", empty_style)

		var hover_style := StyleBoxFlat.new()
		hover_style.bg_color = Color(0, 0, 0, 0)
		hover_style.border_color = Color(0.85, 0.9, 1.0, 0.6)
		hover_style.set_border_width_all(2)
		hover_style.set_corner_radius_all(6)
		btn.add_theme_stylebox_override("hover", hover_style)

		btn.pressed.connect(_on_element_pressed.bind(el))
		btn.mouse_entered.connect(func():
			if not btn.disabled:
				_sfx_hover.play()
		)

		element_grid.add_child(btn)
		_element_buttons[el] = btn

func _on_element_pressed(el: String) -> void:
	if not GameData.is_element_unlocked(el):
		return
	_sfx_click.play()
	_saved_current_recipe = false
	if selected_elements.has(el):
		selected_elements.erase(el)
	else:
		selected_elements.append(el)
	_check_recipe()
	_update_display()

func _remove_element(el: String) -> void:
	_sfx_click.play()
	_saved_current_recipe = false
	selected_elements.erase(el)
	_check_recipe()
	_update_display()

func _check_recipe() -> void:
	matched_weapons.clear()
	selected_match_index = 0
	matched_weapon = {}
	if selected_elements.is_empty():
		return
	for w in GameData.WEAPONS:
		if not GameData.is_weapon_unlocked(w):
			continue
		var req: Array = w.get("elements", [])
		if _elements_match(req, selected_elements):
			matched_weapons.append(w)
	if not matched_weapons.is_empty():
		matched_weapon = matched_weapons[0]

func _elements_match(req: Array, selected: Array[String]) -> bool:
	if req.size() != selected.size():
		return false
	for el in req:
		if not selected.has(el):
			return false
	return true

func _select_candidate(idx: int) -> void:
	if idx >= 0 and idx < matched_weapons.size():
		_sfx_click.play()
		_saved_current_recipe = false
		selected_match_index = idx
		matched_weapon = matched_weapons[idx]
		_update_display()

func _update_display() -> void:
	_render_slots()
	_render_loadout_slots()
	_update_element_button_highlights()

	# Bersihkan tombol kandidat lama
	for child in candidate_row.get_children():
		child.queue_free()

	if not matched_weapon.is_empty():
		result_question.visible = false
		result_icon.visible = true
		var elem_info: Dictionary = ElementData.get_info(selected_elements[0])
		result_icon.texture = load(elem_info["icon"])
		result_name.text = matched_weapon["name"]
		result_name.add_theme_color_override("font_color", matched_weapon["color"])
		result_formula.text = "(%s)" % matched_weapon["formula"]
		result_formula.visible = true
		result_formula.add_theme_color_override("font_color", matched_weapon["color"])
		result_desc.text = matched_weapon["description"]
		result_desc.add_theme_color_override("font_color", Color(0.9, 0.9, 0.88))
		rune_circle_bg.modulate = matched_weapon["color"]
		save_slot_button.disabled = false
		combine_button.disabled = false
		_set_background_smooth("res://assets/ui/campaign/combine-element.jpeg")

		if matched_weapons.size() > 1:
			candidate_row.visible = true
			for i in matched_weapons.size():
				var cand: Dictionary = matched_weapons[i]
				var btn := Button.new()
				btn.text = cand["formula"]
				btn.tooltip_text = cand["name"]
				btn.focus_mode = Control.FOCUS_NONE
				btn.custom_minimum_size = Vector2(72, 32)
				var btn_style := StyleBoxFlat.new()
				btn_style.set_corner_radius_all(6)
				btn_style.set_content_margin_all(4)
				if i == selected_match_index:
					btn_style.bg_color = cand["color"] * Color(0.4, 0.4, 0.4, 0.8)
					btn_style.border_color = cand["color"]
					btn_style.set_border_width_all(2)
					btn.add_theme_color_override("font_color", Color.WHITE)
				else:
					btn_style.bg_color = Color(0.12, 0.12, 0.15, 0.8)
					btn_style.border_color = Color(0.3, 0.3, 0.35, 0.5)
					btn_style.set_border_width_all(1)
					btn.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))
				btn.add_theme_stylebox_override("normal", btn_style)
				btn.add_theme_stylebox_override("hover", btn_style)
				btn.pressed.connect(_select_candidate.bind(i))
				candidate_row.add_child(btn)
		else:
			candidate_row.visible = false
	else:
		candidate_row.visible = false
		result_question.visible = true
		result_icon.visible = false
		result_formula.visible = false
		result_name.text = "???"
		result_name.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))
		rune_circle_bg.modulate = Color(0.5, 0.55, 0.6, 0.45)
		save_slot_button.disabled = true
		combine_button.disabled = _loadout_slots[0].is_empty() and _loadout_slots[1].is_empty()

		if selected_elements.is_empty():
			result_desc.text = "Gabungkan beberapa unsur untuk menemukan senyawa baru!"
			_set_background_smooth("res://assets/ui/campaign/combine-element-2.jpeg")
		else:
			result_desc.text = "Kombinasi tidak valid! Coba padukan unsur lain."
			_set_background_smooth("res://assets/ui/campaign/combine-element-2.jpeg")
		result_desc.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))

func _render_slots() -> void:
	for child in slots_row.get_children():
		child.queue_free()

	if selected_elements.is_empty():
		var empty_label := Label.new()
		empty_label.text = "Pilih unsur dari daftar di sebelah kiri..."
		empty_label.add_theme_color_override("font_color", Color(0.6, 0.55, 0.5, 0.8))
		empty_label.add_theme_font_size_override("font_size", 15)
		empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slots_row.add_child(empty_label)
		return

	for i in selected_elements.size():
		var el: String = selected_elements[i]
		var info: Dictionary = ElementData.get_info(el)

		if i > 0:
			var plus := Label.new()
			plus.text = "+"
			plus.custom_minimum_size = Vector2(30, 96)
			plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			plus.add_theme_font_size_override("font_size", 28)
			plus.add_theme_color_override("font_color", Color(0.85, 0.8, 0.7))
			slots_row.add_child(plus)

		var slot_box := VBoxContainer.new()
		slot_box.alignment = BoxContainer.ALIGNMENT_CENTER

		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(72, 72)
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.tooltip_text = "Klik untuk menghapus %s" % info["name"]

		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.07, 0.1, 0.92)
		style.set_border_width_all(2)
		style.border_color = info["color"]
		panel.add_theme_stylebox_override("panel", style)

		var center := CenterContainer.new()
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon_rect := TextureRect.new()
		icon_rect.texture = load(info["icon"])
		icon_rect.custom_minimum_size = Vector2(48, 48)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(icon_rect)
		panel.add_child(center)

		var name_lbl := Label.new()
		name_lbl.text = el
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", info["color"])

		panel.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_remove_element(el)
		)

		slot_box.add_child(panel)
		slot_box.add_child(name_lbl)
		slots_row.add_child(slot_box)

func _update_element_button_highlights() -> void:
	for el: String in _element_buttons:
		var btn: Button = _element_buttons[el]
		if not GameData.is_element_unlocked(el):
			btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
			btn.modulate = Color(0.8, 0.8, 0.82, 0.85)
			continue
		var is_selected: bool = selected_elements.has(el)
		if is_selected:
			var info: Dictionary = ElementData.get_info(el)
			var sel_style := StyleBoxFlat.new()
			sel_style.bg_color = Color(0, 0, 0, 0)
			sel_style.border_color = info["color"]
			sel_style.set_border_width_all(3)
			sel_style.set_corner_radius_all(6)
			btn.add_theme_stylebox_override("normal", sel_style)
			btn.modulate = Color(1.2, 1.2, 1.2)
		else:
			btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
			btn.modulate = Color(0.9, 0.9, 0.9)

func _on_save_slot_pressed() -> void:
	if matched_weapon.is_empty():
		return
	_sfx_click.play()
	_rune_burst_speed = 3.0
	_loadout_slots[_editing_slot] = matched_weapon["id"]
	_saved_current_recipe = true
	if _editing_slot == 0 and _loadout_slots[1].is_empty():
		_editing_slot = 1
	_update_display()

func _select_loadout_slot(slot_idx: int) -> void:
	_sfx_click.play()
	_editing_slot = slot_idx
	_render_loadout_slots()

func _render_loadout_slots() -> void:
	for child in loadout_row.get_children():
		child.queue_free()

	for i in 2:
		var wid := _loadout_slots[i]
		var w := GameData.get_weapon_by_id(wid)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180, 38)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var is_active := (i == _editing_slot)
		if w.is_empty():
			btn.text = "Slot %d: Kosong" % (i + 1)
		else:
			btn.text = "Slot %d: %s" % [i + 1, w["formula"]]
			btn.tooltip_text = "%s (%s) - Klik kanan untuk kosongkan" % [w["name"], w["formula"]]

		var col: Color = w.get("color", Color(0.55, 0.5, 0.4))
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.12, 0.14, 0.18, 0.92) if is_active else Color(0.08, 0.08, 0.11, 0.85)
		style.border_color = col if is_active else Color(col.r, col.g, col.b, 0.45)
		style.set_border_width_all(2 if is_active else 1)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(6)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_color_override("font_color", Color.WHITE if is_active else Color(0.8, 0.78, 0.72))
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(_select_loadout_slot.bind(i))
		btn.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				_loadout_slots[i] = ""
				_update_display()
		)
		loadout_row.add_child(btn)

func _on_combine_pressed() -> void:
	if not matched_weapon.is_empty() and not _saved_current_recipe:
		_loadout_slots[_editing_slot] = matched_weapon["id"]
	if _loadout_slots[0].is_empty() and not _loadout_slots[1].is_empty():
		_loadout_slots[0] = _loadout_slots[1]
		_loadout_slots[1] = ""
	if _loadout_slots[0].is_empty():
		return
	_sfx_click.play()
	_rune_burst_speed = 5.5
	GameData.set_loadout(_loadout_slots[0], _loadout_slots[1])
	var banner_title := "ARENA REACTORIA"
	var banner_sub := ""
	if GameData.is_campaign_mode():
		var st := GameData.get_current_stage()
		banner_title = "STAGE %d - %s" % [int(st["stage_number"]), st["title"].to_upper()]
		banner_sub = st["enemy_summary"]
	else:
		var w := GameData.get_weapon_by_id(_loadout_slots[0])
		banner_sub = "%s (%s)" % [w.get("name", "Senjata"), w.get("formula", "")]
	GameData.fade_to_scene(self, ARENA_SCENE, 0.48, "portal", banner_title, banner_sub)

func _on_back_pressed() -> void:
	_sfx_click.play()
	var target := CAMPAIGN_MAP_SCENE if GameData.is_campaign_mode() else MENU_SCENE
	var style := "wipe" if GameData.is_campaign_mode() else "fade"
	GameData.fade_to_scene(self, target, 0.40, style)

func _on_reset_pressed() -> void:
	_sfx_click.play()
	_saved_current_recipe = false
	selected_elements.clear()
	matched_weapons.clear()
	selected_match_index = 0
	matched_weapon = {}
	_update_display()

func _unhandled_input(event: InputEvent) -> void:
	if info_modal.visible and event.is_action_pressed("ui_cancel"):
		_hide_element_info()
		get_viewport().set_input_as_handled()

func _init_info_modal() -> void:
	info_close_btn.pressed.connect(_hide_element_info)
	info_backdrop.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_hide_element_info()
	)

func _show_element_info(el: String) -> void:
	_sfx_click.play()
	var info: Dictionary = ElementData.get_info(el)

	info_title.text = info.get("name", el)
	var elem_color: Color = info.get("color", Color(0.95, 0.92, 0.85))
	info_title.add_theme_color_override("font_color", elem_color)
	info_icon.texture = load(info.get("icon", ElementData.DEFAULT_ICON))

	var desc_text: String = info.get("desc", "").strip_edges()
	if desc_text.is_empty():
		info_desc.text = "Belum ada penjelasan detail untuk unsur ini."
		info_desc.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	else:
		info_desc.text = desc_text
		info_desc.add_theme_color_override("font_color", Color(0.88, 0.88, 0.85))

	for child in info_table_vbox.get_children():
		child.queue_free()

	var has_table_data := false
	var row_idx := 0
	for field in ELEMENT_TABLE_FIELDS:
		var key: String = field["key"]
		if info.has(key):
			has_table_data = true
			var val = info[key]
			var val_str := str(val)
			if field["suffix"] != "" and not val_str.ends_with(field["suffix"].strip_edges()):
				val_str += field["suffix"]
			if key == "phase" and val is String:
				val_str = val.capitalize()

			var row_panel := PanelContainer.new()
			var row_style := StyleBoxFlat.new()
			if row_idx % 2 == 0:
				row_style.bg_color = Color(0.12, 0.13, 0.16, 0.7)
			else:
				row_style.bg_color = Color(0.08, 0.09, 0.11, 0.7)
			row_style.content_margin_left = 12
			row_style.content_margin_right = 12
			row_style.content_margin_top = 6
			row_style.content_margin_bottom = 6
			row_style.set_corner_radius_all(4)
			row_panel.add_theme_stylebox_override("panel", row_style)

			var row_hbox := HBoxContainer.new()
			var label_prop := Label.new()
			label_prop.text = field["label"]
			label_prop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label_prop.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
			label_prop.add_theme_font_size_override("font_size", 12)

			var label_val := Label.new()
			label_val.text = val_str
			label_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			label_val.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
			label_val.add_theme_font_size_override("font_size", 12)

			row_hbox.add_child(label_prop)
			row_hbox.add_child(label_val)
			row_panel.add_child(row_hbox)
			info_table_vbox.add_child(row_panel)
			row_idx += 1

	info_empty_table_label.visible = not has_table_data
	info_table_vbox.visible = has_table_data

	info_modal.visible = true
	info_modal.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(info_modal, "modulate:a", 1.0, 0.2).set_ease(Tween.EASE_OUT)

func _hide_element_info() -> void:
	_sfx_click.play()
	var t := create_tween()
	t.tween_property(info_modal, "modulate:a", 0.0, 0.15).set_ease(Tween.EASE_IN)
	t.tween_callback(func(): info_modal.visible = false)
