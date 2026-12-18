extends Control
class_name LeaderboardPanel
## Modal Papan Peringkat Global per Stage (1-6) dengan cache offline dan tombol sinkronisasi skor.

signal closed

const COL_BG := Color(0.08, 0.08, 0.11, 0.96)
const COL_ROW := Color(0.11, 0.11, 0.15, 0.92)
const COL_ROW_ME := Color(0.14, 0.25, 0.23, 0.96)
const COL_BTN := Color(0.14, 0.14, 0.18, 0.95)
const COL_TEAL_BG := Color(0.16, 0.28, 0.26, 0.98)
const COL_BRONZE := Color(0.55, 0.50, 0.40, 0.90)
const COL_TEAL := Color(0.40, 0.72, 0.65, 1.0)
const COL_GOLD := Color(0.95, 0.78, 0.32, 1.0)
const COL_TEXT := Color(0.95, 0.92, 0.85, 1.0)
const COL_MUTED := Color(0.71, 0.68, 0.64, 1.0)

var _card: PanelContainer
var _stage_option: OptionButton
var _sync_btn: Button
var _close_btn: Button
var _status_label: Label
var _my_record_label: Label
var _list_vbox: VBoxContainer
var _sfx_click: AudioStreamPlayer
var _open_tween: Tween = null
var _loading: bool = false
var _request_token: int = 0


func _ready() -> void:
	name = "LeaderboardPanel"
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


func _style_button(btn: Button, primary: bool = false) -> void:
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, 44.0)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	var sb_n := _make_box(Color(0.14, 0.22, 0.20, 0.95) if primary else COL_BTN, COL_TEAL if primary else COL_BRONZE, 2, 6, 14.0, 8.0)
	var sb_h := _make_box(COL_TEAL_BG, COL_TEAL, 2, 6, 14.0, 8.0)
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_stylebox_override("focus", sb_h)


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
	_card.custom_minimum_size = Vector2(640.0, 480.0)
	_card.add_theme_stylebox_override("panel", _make_box(COL_BG, COL_BRONZE, 2, 10, 22.0, 18.0))
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_card.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "Papan Peringkat"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", COL_TEXT)
	header.add_child(title)

	_sync_btn = Button.new()
	_sync_btn.name = "SyncButton"
	_sync_btn.text = "Sinkronkan"
	_sync_btn.custom_minimum_size = Vector2(132.0, 44.0)
	_style_button(_sync_btn, true)
	_sync_btn.pressed.connect(_on_sync_pressed)
	header.add_child(_sync_btn)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "Tutup"
	_close_btn.custom_minimum_size = Vector2(96.0, 44.0)
	_style_button(_close_btn, false)
	_close_btn.pressed.connect(close)
	header.add_child(_close_btn)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 10)
	vbox.add_child(filter_row)

	_stage_option = OptionButton.new()
	_stage_option.name = "StageOption"
	_stage_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_option.custom_minimum_size = Vector2(220.0, 44.0)
	_style_button(_stage_option, false)
	_stage_option.item_selected.connect(_on_stage_selected)
	filter_row.add_child(_stage_option)

	_my_record_label = Label.new()
	_my_record_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_my_record_label.add_theme_font_override("font", GameData.UI_FONT_BOLD)
	_my_record_label.add_theme_font_size_override("font_size", 13)
	_my_record_label.add_theme_color_override("font_color", COL_TEAL)
	filter_row.add_child(_my_record_label)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COL_MUTED)
	vbox.add_child(_status_label)

	vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_vbox)


func _sync_card_size() -> void:
	if _card == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return
	_card.custom_minimum_size = Vector2(
		clampf(vp.x - 44.0, 320.0, 680.0),
		clampf(vp.y - 52.0, 320.0, 540.0)
	)


func _populate_stages() -> void:
	_stage_option.clear()
	for st in GameData.CAMPAIGN_STAGES:
		var lbl := "Stage %d: %s" % [int(st.get("stage_number", 0)), str(st.get("title", ""))]
		_stage_option.add_item(lbl)
	_stage_option.add_item("Creative: Bertahan Terlama")


func _selected_stage_id() -> String:
	var idx := _stage_option.selected
	if idx >= 0 and idx < GameData.CAMPAIGN_STAGES.size():
		return str(GameData.CAMPAIGN_STAGES[idx].get("id", "stage_1"))
	if idx == GameData.CAMPAIGN_STAGES.size():
		return "creative"
	return "stage_1"


func open(initial_stage_index: int = 0) -> void:
	_sync_card_size()
	_populate_stages()
	var clamped_idx := clampi(initial_stage_index, 0, maxi(0, _stage_option.item_count - 1))
	if _stage_option.item_count > 0:
		_stage_option.select(clamped_idx)
	visible = true
	set_process_input(true)
	modulate.a = 0.0
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = create_tween()
	_open_tween.tween_property(self, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	_close_btn.call_deferred("grab_focus")
	_load_stage_leaderboard(false)


func close() -> void:
	if not visible:
		return
	_sfx_click.play()
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = null
	_request_token += 1
	_loading = false
	set_process_input(false)
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _on_stage_selected(_idx: int) -> void:
	_sfx_click.play()
	_load_stage_leaderboard(false)


func _on_sync_pressed() -> void:
	if _loading:
		return
	_sfx_click.play()
	_load_stage_leaderboard(true)


func _clear_rows() -> void:
	for ch in _list_vbox.get_children():
		_list_vbox.remove_child(ch)
		ch.free()


func _add_message_row(text_msg: String) -> void:
	var lbl := Label.new()
	lbl.text = text_msg
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size = Vector2(0.0, 48.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", COL_MUTED)
	_list_vbox.add_child(lbl)


func _load_stage_leaderboard(push_local_first: bool) -> void:
	_request_token += 1
	var my_token := _request_token
	var stage_id := _selected_stage_id()
	var api := get_node_or_null("/root/ApiClient")
	if api == null or not bool(api.get("online_enabled")):
		_loading = false
		_sync_btn.disabled = false
		var note := "Gagal mengirim skor (mode offline). " if push_local_first else ""
		_render_result(GameData.get_offline_leaderboard(stage_id), note)
		return

	_loading = true
	_sync_btn.disabled = true
	_clear_rows()
	_status_label.text = "Mengirim rekor lokal dan memuat papan peringkat..." if push_local_first else "Memuat papan peringkat..."
	_refresh_my_record_label(GameData._get_local_leaderboard_best(stage_id), {}, stage_id == "creative")
	_add_message_row("Memuat data...")

	var sync_note := ""
	if push_local_first:
		var sres: Dictionary = await GameData.ensure_session_and_sync()
		if my_token != _request_token or not is_inside_tree():
			return
		if bool(sres.get("ok", false)):
			sync_note = "Skor lokal tersinkronisasi. "
		elif str(sres.get("error", "")) == "no_profile":
			sync_note = "Buat profil terlebih dahulu untuk mengirim skor. "
		else:
			sync_note = "Gagal mengirim skor (mode offline). "

	var res: Dictionary = await GameData.fetch_leaderboard(stage_id, 50)
	if my_token != _request_token or not is_inside_tree():
		return

	_loading = false
	_sync_btn.disabled = false
	_render_result(res, sync_note)


func _refresh_my_record_label(local_best: float, my_entry: Dictionary, is_creative: bool = false) -> void:
	var rank_val := int(my_entry.get("rank", 0))
	var time_val := float(my_entry.get("best_survival_sec", my_entry.get("best_time_sec", local_best)))
	if time_val > 0.0 and rank_val > 0:
		_my_record_label.text = "Peringkatmu: #%d (%s)" % [rank_val, GameData.format_time(time_val)]
	elif local_best > 0.0:
		_my_record_label.text = ("Rekor Bertahan: %s" if is_creative else "Rekor Lokal: %s") % GameData.format_time(local_best)
	else:
		_my_record_label.text = "Belum ada rekor"


func _render_result(res: Dictionary, prefix_note: String) -> void:
	_clear_rows()
	var stage_id := str(res.get("stage_id", "stage_1"))
	var is_creative := stage_id == "creative"
	var entries: Array = res.get("entries", []) if res.get("entries", null) is Array else []
	var my_entry: Dictionary = res.get("my_entry", {}) if res.get("my_entry", null) is Dictionary else {}
	var local_best := float(res.get("local_best_time", -1.0))
	var is_offline := bool(res.get("offline", false))
	var cached_at := int(res.get("cached_at", 0))

	_refresh_my_record_label(local_best, my_entry, is_creative)

	if is_offline:
		if not entries.is_empty() and cached_at > 0:
			var dt := Time.get_datetime_string_from_unix_time(cached_at, true)
			_status_label.text = "%sMode Offline: menampilkan cache terakhir (%s UTC)." % [prefix_note, dt]
		else:
			_status_label.text = "%sMode Offline: hubungkan ke internet untuk memuat papan peringkat global." % prefix_note
	else:
		_status_label.text = "%sPeringkat global terbaru (%d alkemis)." % [prefix_note, entries.size()]

	if entries.is_empty():
		_add_message_row(
			"Belum ada cache papan peringkat. Hubungkan ke internet lalu tekan Sinkronkan."
			if is_offline
			else "Belum ada rekor yang tercatat di stage ini."
		)
		return

	var api := get_node_or_null("/root/ApiClient")
	var my_pid := str(api.get("player_id")) if api != null else str(GameData.player_profile.get("id", ""))
	var ota := get_node_or_null("/root/OtaUpdater")

	for i in entries.size():
		var item = entries[i]
		if not (item is Dictionary):
			continue
		var rank_num := int(item.get("rank", i + 1))
		var pid := str(item.get("player_id", ""))
		var is_me := not my_pid.is_empty() and pid == my_pid

		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override(
			"panel",
			_make_box(COL_ROW_ME if is_me else COL_ROW, COL_TEAL if is_me else Color(0.35, 0.32, 0.28, 0.55), 2 if is_me else 1, 6, 12.0, 8.0)
		)
		_list_vbox.add_child(row_card)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		row_card.add_child(hbox)

		var rank_lbl := Label.new()
		rank_lbl.text = "#%d" % rank_num
		rank_lbl.custom_minimum_size = Vector2(44.0, 0.0)
		rank_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		rank_lbl.add_theme_font_size_override("font_size", 15)
		rank_lbl.add_theme_color_override("font_color", COL_GOLD if rank_num <= 3 else (COL_TEAL if is_me else COL_TEXT))
		hbox.add_child(rank_lbl)

		var emb_info := GameData.get_emblem_info(str(item.get("emblem_id", GameData.DEFAULT_EMBLEM_ID)))
		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(26.0, 26.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var tex: Texture2D = ota.load_texture(str(emb_info.get("icon_asset_key", "")), str(emb_info["icon"])) if ota != null else (load(str(emb_info["icon"])) as Texture2D)
		if tex != null:
			icon_rect.texture = tex
		hbox.add_child(icon_rect)

		var name_col := VBoxContainer.new()
		name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_col.add_theme_constant_override("separation", 0)
		hbox.add_child(name_col)

		var name_lbl := Label.new()
		var dname := str(item.get("display_name", "Alkemis"))
		name_lbl.text = "%s (Kamu)" % dname if is_me else dname
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.add_theme_color_override("font_color", COL_TEXT)
		name_col.add_child(name_lbl)

		var title_lbl := Label.new()
		var sub_title := str(item.get("title", GameData.DEFAULT_PROFILE_TITLE))
		if is_creative and item.has("best_kills"):
			sub_title = "%s  |  %d Kill  |  Lv.%d" % [sub_title, int(item.get("best_kills", 0)), maxi(1, int(item.get("highest_tier", 1)))]
		title_lbl.text = sub_title
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_lbl.add_theme_font_override("font", GameData.UI_FONT_MEDIUM)
		title_lbl.add_theme_font_size_override("font_size", 11)
		title_lbl.add_theme_color_override("font_color", COL_MUTED)
		name_col.add_child(title_lbl)

		var time_lbl := Label.new()
		var row_sec := float(item.get("best_survival_sec", item.get("best_time_sec", 0.0)))
		time_lbl.text = GameData.format_time(row_sec)
		time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		time_lbl.add_theme_font_override("font", GameData.UI_FONT_BOLD)
		time_lbl.add_theme_font_size_override("font_size", 15)
		time_lbl.add_theme_color_override("font_color", COL_TEAL if is_me else COL_TEXT)
		hbox.add_child(time_lbl)
