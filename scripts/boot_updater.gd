extends Control
## Layar boot ringan untuk auto-download & auto-update aset dari Supabase Storage,
## penerapan remote config, serta sinkronisasi awal sesi pemain sebelum masuk Main Menu.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

const COL_BG := Color(0.055, 0.058, 0.082, 1.0)
const COL_CARD := Color(0.08, 0.08, 0.11, 0.96)
const COL_BRONZE := Color(0.55, 0.50, 0.40, 0.90)
const COL_TEAL := Color(0.40, 0.72, 0.65, 1.0)
const COL_TEXT := Color(0.95, 0.92, 0.85, 1.0)
const COL_MUTED := Color(0.71, 0.68, 0.64, 1.0)

@onready var status_label: Label = %StatusLabel
@onready var detail_label: Label = %DetailLabel
@onready var progress_bar: ProgressBar = %ProgressBar
@onready var actions_box: HBoxContainer = %ActionsBox
@onready var retry_btn: Button = %RetryButton
@onready var offline_btn: Button = %OfflineButton

var _entered_menu: bool = false


func _ready() -> void:
	set_process(false)
	actions_box.visible = false
	retry_btn.pressed.connect(_on_retry_pressed)
	offline_btn.pressed.connect(_proceed_to_main_menu)

	var ota := get_node_or_null("/root/OtaUpdater")
	if ota != null and not ota.progress_updated.is_connected(_on_ota_progress):
		ota.progress_updated.connect(_on_ota_progress)

	call_deferred("_run_boot_sequence")


func _exit_tree() -> void:
	var ota := get_node_or_null("/root/OtaUpdater")
	if ota != null and ota.progress_updated.is_connected(_on_ota_progress):
		ota.progress_updated.disconnect(_on_ota_progress)


func _on_retry_pressed() -> void:
	actions_box.visible = false
	_run_boot_sequence()


func _on_ota_progress(phase: String, current: int, total: int, bytes_done: int, bytes_total: int, detail: String) -> void:
	detail_label.text = detail
	if phase == "downloading" and total > 0:
		status_label.text = "Mengunduh Pembaruan Aset..."
		progress_bar.max_value = 100.0
		if bytes_total > 0:
			var pct := clampf((float(bytes_done) / float(bytes_total)) * 100.0, 0.0, 100.0)
			progress_bar.value = pct
		else:
			progress_bar.value = clampf((float(current) / float(total)) * 100.0, 0.0, 100.0)
	elif phase == "checking":
		status_label.text = "Memeriksa Pembaruan..."
		progress_bar.value = 15.0
	elif phase == "done":
		progress_bar.value = 100.0


func _run_boot_sequence() -> void:
	if _entered_menu:
		return
	status_label.text = "Memeriksa Pembaruan..."
	detail_label.text = "Menghubungkan ke server Reactoria..."
	progress_bar.value = 10.0

	var ota := get_node_or_null("/root/OtaUpdater")
	var api := get_node_or_null("/root/ApiClient")

	if ota != null:
		var res: Dictionary = await ota.sync_with_server(api)
		if bool(res.get("maintenance", false)):
			status_label.text = "Server Dalam Pemeliharaan"
			detail_label.text = str(res.get("error", "Coba beberapa saat lagi atau lanjutkan dalam mode offline."))
			progress_bar.value = 0.0
			actions_box.visible = true
			offline_btn.call_deferred("grab_focus")
			return

		var cfg_data: Variant = res.get("config", {})
		if cfg_data is Dictionary and not (cfg_data as Dictionary).is_empty():
			GameData.apply_remote_config(cfg_data)

		if bool(res.get("offline", false)):
			var err_txt := str(res.get("error", "")).strip_edges()
			status_label.text = "Mode Offline"
			detail_label.text = "Memuat data dan aset dari cache lokal..." if err_txt.is_empty() else ("Server tidak merespons (%s), memuat cache lokal..." % err_txt)
			if not err_txt.is_empty() and DisplayServer.get_name() != "headless":
				push_warning("[BootUpdater] Bootstrap offline fallback: %s" % err_txt)
			progress_bar.value = 85.0
		else:
			var updated := int(res.get("updated_count", 0))
			if updated > 0:
				detail_label.text = "%d aset baru berhasil diperbarui." % updated
			else:
				detail_label.text = "Seluruh aset sudah mutakhir."
			progress_bar.value = 85.0

	if api != null and bool(api.get("online_enabled")):
		if api.has_session():
			status_label.text = "Menyinkronkan Profil..."
			detail_label.text = "Mengambil progres terbaru dari database..."
			await api.flush_sync_queue()
			await GameData.sync_player_from_server()
		elif GameData.has_player_profile():
			status_label.text = "Mengunggah Profil & Rekor..."
			detail_label.text = "Mendaftarkan profil lokal dan menyinkronkan skor..."
			await GameData.ensure_session_and_sync(api)

	progress_bar.value = 100.0
	await get_tree().create_timer(0.18).timeout
	_proceed_to_main_menu()


func _proceed_to_main_menu() -> void:
	if _entered_menu or not is_inside_tree():
		return
	_entered_menu = true
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)

