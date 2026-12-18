extends Node
## Autoload singleton (ApiClient): klien HTTP REST untuk CRUD data player ke Laravel API,
## manajemen Auto-Session (device_id + Bearer token), download file stream ke disk, dan antrean offline.

signal session_changed(player_id: String, authenticated: bool)
signal sync_status_changed(pending_count: int, online: bool)

const DEFAULT_CONFIG_PATH := "res://config/backend.cfg"
const OVERRIDE_CONFIG_PATH := "user://backend_override.cfg"
const DEFAULT_SESSION_PATH := "user://session.cfg"
const DEFAULT_QUEUE_PATH := "user://sync_queue.json"
const MAX_QUEUE_SIZE: int = 50

var online_enabled: bool = true
var api_base_url: String = "http://127.0.0.1:8000/api/v1"
var client_version: String = "1.0.0"
var request_timeout_sec: float = 20.0
var asset_download_timeout_sec: float = 30.0

var session_path: String = DEFAULT_SESSION_PATH
var queue_path: String = DEFAULT_QUEUE_PATH
var persistence_enabled: bool = true

var device_id: String = ""
var player_id: String = ""
var access_token: String = ""
var last_online_ok: bool = false

var _sync_queue: Array[Dictionary] = []
var _flushing_queue: bool = false


func _ready() -> void:
	set_process(false)
	load_backend_config()
	load_session()
	load_sync_queue()


func load_backend_config() -> void:
	for path: String in [DEFAULT_CONFIG_PATH, OVERRIDE_CONFIG_PATH]:
		if not FileAccess.file_exists(path):
			continue
		var cfg := ConfigFile.new()
		if cfg.load(path) != OK:
			continue
		online_enabled = bool(cfg.get_value("backend", "online_enabled", online_enabled))
		var raw_url := str(cfg.get_value("backend", "api_base_url", api_base_url)).strip_edges().trim_suffix("/")
		if not raw_url.is_empty():
			api_base_url = raw_url
		var ver := str(cfg.get_value("backend", "client_version", client_version)).strip_edges()
		if not ver.is_empty():
			client_version = ver
		request_timeout_sec = clampf(float(cfg.get_value("backend", "request_timeout_sec", request_timeout_sec)), 1.0, 60.0)
		asset_download_timeout_sec = clampf(float(cfg.get_value("backend", "asset_download_timeout_sec", asset_download_timeout_sec)), 5.0, 300.0)


func get_platform_key() -> String:
	if OS.has_feature("web"):
		return "web"
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return "mobile"
	return "desktop"


func get_device_profile() -> String:
	return "mobile" if get_platform_key() == "mobile" else "desktop"


static func _generate_hex_id(num_bytes: int = 16) -> String:
	var crypto := Crypto.new()
	var bytes := crypto.generate_random_bytes(num_bytes)
	if bytes.size() == num_bytes:
		return bytes.hex_encode()
	return "%x%08x" % [int(Time.get_unix_time_from_system()), randi()]


func ensure_device_id() -> String:
	if not device_id.is_empty():
		return device_id
	var os_uid := OS.get_unique_id().strip_edges()
	device_id = os_uid.sha256_text() if not os_uid.is_empty() else _generate_hex_id(16)
	save_session()
	return device_id


func has_session() -> bool:
	return not player_id.is_empty() and not access_token.is_empty()


func set_session(new_player_id: String, new_token: String) -> void:
	player_id = new_player_id.strip_edges()
	access_token = new_token.strip_edges()
	save_session()
	session_changed.emit(player_id, has_session())


func clear_session(keep_device_id: bool = true) -> void:
	player_id = ""
	access_token = ""
	if not keep_device_id:
		device_id = ""
	save_session()
	session_changed.emit("", false)


func save_session() -> void:
	if not persistence_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("session", "device_id", device_id)
	cfg.set_value("session", "player_id", player_id)
	cfg.set_value("session", "access_token", access_token)
	cfg.save(session_path)


func load_session() -> void:
	if not persistence_enabled or not FileAccess.file_exists(session_path):
		ensure_device_id()
		return
	var cfg := ConfigFile.new()
	if cfg.load(session_path) != OK:
		ensure_device_id()
		return
	device_id = str(cfg.get_value("session", "device_id", "")).strip_edges()
	player_id = str(cfg.get_value("session", "player_id", "")).strip_edges()
	access_token = str(cfg.get_value("session", "access_token", "")).strip_edges()
	if device_id.is_empty():
		ensure_device_id()


func build_url(path: String) -> String:
	if path.begins_with("http://") or path.begins_with("https://"):
		return path
	var clean_path := path if path.begins_with("/") else ("/" + path)
	return api_base_url + clean_path


func _build_headers(has_body: bool) -> PackedStringArray:
	var headers := PackedStringArray(["Accept: application/json"])
	if has_body:
		headers.append("Content-Type: application/json")
	if not access_token.is_empty():
		headers.append("Authorization: Bearer %s" % access_token)
	return headers


func _method_enum(method_name: String) -> HTTPClient.Method:
	match method_name.to_upper():
		"POST":
			return HTTPClient.METHOD_POST
		"PUT":
			return HTTPClient.METHOD_PUT
		"PATCH":
			return HTTPClient.METHOD_PATCH
		"DELETE":
			return HTTPClient.METHOD_DELETE
		_:
			return HTTPClient.METHOD_GET


func request_json(method_name: String, path: String, body: Variant = null, timeout_override: float = -1.0) -> Dictionary:
	if not online_enabled:
		return {"ok": false, "status": 0, "data": null, "error": "offline_disabled"}
	if not is_inside_tree():
		return {"ok": false, "status": 0, "data": null, "error": "not_in_tree"}

	var http := HTTPRequest.new()
	http.timeout = timeout_override if timeout_override > 0.0 else request_timeout_sec
	add_child(http)

	var has_body := body != null
	var payload := JSON.stringify(body) if has_body else ""
	var url := build_url(path)
	var err := http.request(url, _build_headers(has_body), _method_enum(method_name), payload)
	if err != OK:
		http.queue_free()
		last_online_ok = false
		sync_status_changed.emit(_sync_queue.size(), false)
		return {"ok": false, "status": 0, "data": null, "error": "request_error_%d" % err}

	var raw_res: Array = await http.request_completed
	http.queue_free()

	var result_code: int = int(raw_res[0])
	var status_code: int = int(raw_res[1])
	var resp_body: PackedByteArray = raw_res[3]

	if result_code != HTTPRequest.RESULT_SUCCESS:
		last_online_ok = false
		sync_status_changed.emit(_sync_queue.size(), false)
		var net_err := "network_result_%d" % result_code
		if DisplayServer.get_name() != "headless":
			push_warning("[ApiClient] %s %s failed: %s (timeout=%.1fs)" % [method_name.to_upper(), path, net_err, http.timeout])
		return {"ok": false, "status": status_code, "data": null, "error": net_err}

	var text := resp_body.get_string_from_utf8()
	var parsed: Variant = null
	if not text.strip_edges().is_empty():
		var json := JSON.new()
		if json.parse(text) == OK:
			parsed = json.data

	var ok := status_code >= 200 and status_code < 300
	last_online_ok = true
	sync_status_changed.emit(_sync_queue.size(), true)
	var err_msg := ""
	if not ok:
		if parsed is Dictionary and parsed.has("message"):
			err_msg = str(parsed["message"])
		else:
			err_msg = "http_%d" % status_code
		if DisplayServer.get_name() != "headless":
			push_warning("[ApiClient] %s %s HTTP %d: %s" % [method_name.to_upper(), path, status_code, err_msg])
	return {"ok": ok, "status": status_code, "data": parsed, "error": err_msg}


func get_json(path: String, timeout_override: float = -1.0) -> Dictionary:
	return await request_json("GET", path, null, timeout_override)


func post_json(path: String, body: Dictionary, timeout_override: float = -1.0) -> Dictionary:
	return await request_json("POST", path, body, timeout_override)


func patch_json(path: String, body: Dictionary, timeout_override: float = -1.0) -> Dictionary:
	return await request_json("PATCH", path, body, timeout_override)


func put_json(path: String, body: Dictionary, timeout_override: float = -1.0) -> Dictionary:
	return await request_json("PUT", path, body, timeout_override)


func delete_json(path: String, timeout_override: float = -1.0) -> Dictionary:
	return await request_json("DELETE", path, null, timeout_override)


func download_to_file(url: String, dest_path: String, timeout_override: float = -1.0) -> Dictionary:
	if not online_enabled:
		return {"ok": false, "status": 0, "error": "offline_disabled"}
	if not is_inside_tree():
		return {"ok": false, "status": 0, "error": "not_in_tree"}

	var dir_path := dest_path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))

	var http := HTTPRequest.new()
	http.timeout = timeout_override if timeout_override > 0.0 else asset_download_timeout_sec
	http.download_file = dest_path
	add_child(http)

	var err := http.request(url, PackedStringArray(), HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		return {"ok": false, "status": 0, "error": "download_init_%d" % err}

	var raw_res: Array = await http.request_completed
	http.queue_free()

	var result_code: int = int(raw_res[0])
	var status_code: int = int(raw_res[1])
	var ok := result_code == HTTPRequest.RESULT_SUCCESS and status_code >= 200 and status_code < 300
	if not ok and FileAccess.file_exists(dest_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dest_path))
	return {
		"ok": ok,
		"status": status_code,
		"error": "" if ok else ("network_%d_http_%d" % [result_code, status_code]),
	}


# ---------- Offline Sync Queue ----------
# ponytail: antrean JSON sederhana di user://; cukup untuk sync single-player tanpa SQLite lokal.

func get_pending_sync_count() -> int:
	return _sync_queue.size()


func enqueue_sync(method_name: String, path: String, body: Variant = null, dedupe_key: String = "") -> void:
	var clean_method := method_name.to_upper()
	if not dedupe_key.is_empty():
		for i in range(_sync_queue.size() - 1, -1, -1):
			if str(_sync_queue[i].get("dedupe_key", "")) == dedupe_key:
				_sync_queue.remove_at(i)
	_sync_queue.append({
		"method": clean_method,
		"path": path,
		"body": body.duplicate(true) if (body is Dictionary or body is Array) else body,
		"dedupe_key": dedupe_key,
		"queued_at": int(Time.get_unix_time_from_system()),
	})
	while _sync_queue.size() > MAX_QUEUE_SIZE:
		_sync_queue.pop_front()
	save_sync_queue()
	sync_status_changed.emit(_sync_queue.size(), last_online_ok)


func clear_sync_queue() -> void:
	_sync_queue.clear()
	save_sync_queue()
	sync_status_changed.emit(0, last_online_ok)


func save_sync_queue() -> void:
	if not persistence_enabled:
		return
	var f := FileAccess.open(queue_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_sync_queue))
	f.close()


func load_sync_queue() -> void:
	_sync_queue.clear()
	if not persistence_enabled or not FileAccess.file_exists(queue_path):
		return
	var f := FileAccess.open(queue_path, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Array:
		for item in parsed:
			if item is Dictionary and item.has("method") and item.has("path"):
				_sync_queue.append(item)


func flush_sync_queue() -> int:
	if _flushing_queue or _sync_queue.is_empty() or not online_enabled or not is_inside_tree():
		return 0
	_flushing_queue = true
	var sent := 0
	while not _sync_queue.is_empty():
		var entry: Dictionary = _sync_queue[0]
		var res := await request_json(str(entry["method"]), str(entry["path"]), entry.get("body", null))
		if bool(res["ok"]):
			_sync_queue.pop_front()
			sent += 1
			save_sync_queue()
		elif int(res["status"]) >= 400 and int(res["status"]) < 500 and int(res["status"]) != 429:
			# Client error permanen (mis. 404/422): buang agar tidak memblokir antrean berikutnya
			_sync_queue.pop_front()
			save_sync_queue()
		else:
			# Network/server error sementara: hentikan flush dan coba lagi nanti
			break
	_flushing_queue = false
	sync_status_changed.emit(_sync_queue.size(), last_online_ok)
	return sent

