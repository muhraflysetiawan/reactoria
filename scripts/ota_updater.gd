extends Node
## Autoload singleton (OtaUpdater): mengelola sinkronisasi manifest aset Supabase Storage,
## auto-download & delta update berbasis SHA-256, pembersihan cache usang (prune),
## mount .pck runtime, serta loader runtime untuk .svg/.png/.webp/.mp3/.ogg/.wav/.glb dengan fallback res://.

signal progress_updated(phase: String, current: int, total: int, bytes_done: int, bytes_total: int, detail: String)
signal update_completed(result: Dictionary)

const DEFAULT_CACHE_DIR := "user://ota_cache"
const MANIFEST_FILENAME := "manifest_local.json"
const CONFIG_FILENAME := "config_snapshot.json"

var cache_dir: String = DEFAULT_CACHE_DIR
var local_manifest: Dictionary = {"config_version": 0, "manifest_hash": "", "assets": {}}
var cached_config: Dictionary = {}
var last_app_meta: Dictionary = {}

var _texture_cache: Dictionary = {}
var _audio_cache: Dictionary = {}
var _mounted_pcks: Dictionary = {}


func _ready() -> void:
	set_process(false)
	load_local_state()
	mount_pck_packs()


func _manifest_path() -> String:
	return cache_dir.path_join(MANIFEST_FILENAME)


func _config_path() -> String:
	return cache_dir.path_join(CONFIG_FILENAME)


static func sanitize_storage_path(raw: String) -> String:
	var clean := raw.strip_edges().replace("\\", "/")
	while clean.begins_with("/"):
		clean = clean.substr(1)
	if clean.is_empty() or clean.contains(":") or clean.contains(".."):
		return ""
	var parts := clean.split("/", false)
	var safe_parts: PackedStringArray = []
	for p in parts:
		if p == "." or p == ".." or p.is_empty():
			return ""
		safe_parts.append(p)
	return "/".join(safe_parts)


static func verify_file_sha256(file_path: String, expected_hash: String) -> bool:
	if not FileAccess.file_exists(file_path):
		return false
	var want := expected_hash.strip_edges().to_lower()
	if want.is_empty():
		return true
	var got := FileAccess.get_sha256(file_path).to_lower()
	return not got.is_empty() and got == want


static func compute_manifest_diff(server_assets: Array, current_manifest: Dictionary, root_dir: String) -> Dictionary:
	var local_assets: Dictionary = {}
	var raw_local = current_manifest.get("assets", {})
	if raw_local is Dictionary:
		local_assets = raw_local

	var to_download: Array[Dictionary] = []
	var to_delete: Array[String] = []
	var server_keys: Dictionary = {}
	var total_bytes: int = 0

	for raw_item in server_assets:
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = raw_item
		var key := str(item.get("asset_key", "")).strip_edges()
		var spath := sanitize_storage_path(str(item.get("storage_path", "")))
		if key.is_empty() or spath.is_empty():
			continue
		server_keys[key] = true

		var want_hash := str(item.get("sha256_hash", "")).strip_edges().to_lower()
		var local_file := root_dir.path_join(spath)
		var prev = local_assets.get(key, {})
		var needs_dl := true

		if prev is Dictionary and not prev.is_empty():
			var prev_path := sanitize_storage_path(str(prev.get("storage_path", "")))
			var prev_hash := str(prev.get("sha256_hash", "")).strip_edges().to_lower()
			if prev_path == spath and prev_hash == want_hash and not want_hash.is_empty() and FileAccess.file_exists(local_file):
				needs_dl = false
			elif not prev_path.is_empty() and prev_path != spath:
				to_delete.append(prev_path)

		if needs_dl:
			var normalized := item.duplicate(true)
			normalized["storage_path"] = spath
			normalized["sha256_hash"] = want_hash
			to_download.append(normalized)
			total_bytes += maxi(0, int(item.get("file_size_bytes", 0)))

	for old_key in local_assets:
		var k := str(old_key)
		if server_keys.has(k):
			continue
		var old_entry = local_assets[old_key]
		if old_entry is Dictionary:
			var old_path := sanitize_storage_path(str(old_entry.get("storage_path", "")))
			if not old_path.is_empty() and not to_delete.has(old_path):
				to_delete.append(old_path)

	return {
		"to_download": to_download,
		"to_delete": to_delete,
		"total_bytes": total_bytes,
	}


func load_local_state() -> void:
	local_manifest = {"config_version": 0, "manifest_hash": "", "assets": {}}
	cached_config = {}
	if FileAccess.file_exists(_manifest_path()):
		var f := FileAccess.open(_manifest_path(), FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				local_manifest = parsed
				if not (local_manifest.get("assets", null) is Dictionary):
					local_manifest["assets"] = {}
	if FileAccess.file_exists(_config_path()):
		var cf := FileAccess.open(_config_path(), FileAccess.READ)
		if cf != null:
			var parsed_cfg: Variant = JSON.parse_string(cf.get_as_text())
			cf.close()
			if parsed_cfg is Dictionary:
				cached_config = parsed_cfg


func save_local_state() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cache_dir))
	var mf := FileAccess.open(_manifest_path(), FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(local_manifest))
		mf.close()
	if not cached_config.is_empty():
		var cf := FileAccess.open(_config_path(), FileAccess.WRITE)
		if cf != null:
			cf.store_string(JSON.stringify(cached_config))
			cf.close()


func clear_runtime_caches() -> void:
	_texture_cache.clear()
	_audio_cache.clear()


func get_local_asset_path(asset_key: String) -> String:
	if asset_key.is_empty():
		return ""
	var assets_map: Dictionary = local_manifest.get("assets", {})
	var entry = assets_map.get(asset_key, null)
	if not (entry is Dictionary):
		return ""
	var spath := sanitize_storage_path(str(entry.get("storage_path", "")))
	if spath.is_empty():
		return ""
	var full_path := cache_dir.path_join(spath)
	return full_path if FileAccess.file_exists(full_path) else ""


func register_local_asset(asset_key: String, storage_path: String, asset_kind: String, sha256_hash: String = "", load_order: int = 0) -> bool:
	var spath := sanitize_storage_path(storage_path)
	if asset_key.is_empty() or spath.is_empty():
		return false
	var assets_map: Dictionary = local_manifest.get("assets", {})
	assets_map[asset_key] = {
		"asset_key": asset_key,
		"asset_kind": asset_kind,
		"storage_path": spath,
		"sha256_hash": sha256_hash.to_lower(),
		"load_order": load_order,
	}
	local_manifest["assets"] = assets_map
	clear_runtime_caches()
	return true


func prune_obsolete_paths(rel_paths: Array[String]) -> int:
	var removed := 0
	for rel in rel_paths:
		var safe := sanitize_storage_path(rel)
		if safe.is_empty():
			continue
		var full := cache_dir.path_join(safe)
		if FileAccess.file_exists(full):
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(full)) == OK:
				removed += 1
	return removed


func sync_with_server(api_node: Node = null) -> Dictionary:
	var api := api_node if api_node != null else get_node_or_null("/root/ApiClient")
	if api == null or not bool(api.get("online_enabled")):
		mount_pck_packs()
		var off_res := {
			"ok": true,
			"offline": true,
			"updated_count": 0,
			"failed_count": 0,
			"pruned_count": 0,
			"config_version": int(local_manifest.get("config_version", 0)),
			"config": cached_config,
			"app": last_app_meta,
			"error": "",
		}
		update_completed.emit(off_res)
		return off_res

	progress_updated.emit("checking", 0, 0, 0, 0, "Memeriksa pembaruan aset dan konfigurasi...")
	var platform_key: String = api.get_platform_key()
	var client_ver: String = str(api.get("client_version"))
	var endpoint := "/bootstrap?platform=%s&client_version=%s" % [platform_key.uri_encode(), client_ver.uri_encode()]
	var resp: Dictionary = await api.get_json(endpoint)

	if not bool(resp.get("ok", false)) or not (resp.get("data", null) is Dictionary):
		mount_pck_packs()
		var fallback_res := {
			"ok": false,
			"offline": true,
			"updated_count": 0,
			"failed_count": 0,
			"pruned_count": 0,
			"config_version": int(local_manifest.get("config_version", 0)),
			"config": cached_config,
			"app": last_app_meta,
			"error": str(resp.get("error", "bootstrap_failed")),
		}
		update_completed.emit(fallback_res)
		return fallback_res

	var payload: Dictionary = resp["data"]
	var app_meta: Dictionary = payload.get("app", {}) if payload.get("app", null) is Dictionary else {}
	last_app_meta = app_meta
	if bool(app_meta.get("maintenance_mode", false)):
		var maint_res := {
			"ok": false,
			"offline": false,
			"maintenance": true,
			"updated_count": 0,
			"failed_count": 0,
			"pruned_count": 0,
			"config_version": int(payload.get("config_version", 0)),
			"config": cached_config,
			"app": app_meta,
			"error": str(app_meta.get("maintenance_message", "Server sedang dalam pemeliharaan.")),
		}
		update_completed.emit(maint_res)
		return maint_res

	var storage_base := str(payload.get("storage_base_url", "")).strip_edges()
	if not storage_base.is_empty() and not storage_base.ends_with("/"):
		storage_base += "/"

	var server_assets: Array = payload.get("assets", []) if payload.get("assets", null) is Array else []
	var diff := compute_manifest_diff(server_assets, local_manifest, cache_dir)
	var to_download: Array = diff["to_download"]
	var to_delete: Array[String] = []
	for p in diff["to_delete"]:
		to_delete.append(str(p))

	var total_files := to_download.size()
	var total_bytes: int = int(diff["total_bytes"])
	var bytes_done := 0
	var updated_count := 0
	var failed_count := 0

	var next_assets: Dictionary = (local_manifest.get("assets", {}) as Dictionary).duplicate(true)
	var server_key_set := {}
	for raw_item in server_assets:
		if raw_item is Dictionary:
			var k := str(raw_item.get("asset_key", "")).strip_edges()
			if not k.is_empty():
				server_key_set[k] = true

	for i in total_files:
		var item: Dictionary = to_download[i]
		var akey := str(item["asset_key"])
		var spath := str(item["storage_path"])
		var want_hash := str(item.get("sha256_hash", ""))
		var fsize := maxi(0, int(item.get("file_size_bytes", 0)))
		var dl_url := str(item.get("url", "")).strip_edges()
		if dl_url.is_empty():
			if storage_base.is_empty():
				failed_count += 1
				continue
			dl_url = storage_base + spath

		progress_updated.emit(
			"downloading", i + 1, total_files, bytes_done, total_bytes,
			"Mengunduh aset (%d/%d): %s" % [i + 1, total_files, akey]
		)

		var final_path := cache_dir.path_join(spath)
		var tmp_path := final_path + ".tmp"
		var dl_res: Dictionary = await api.download_to_file(dl_url, tmp_path)
		if not bool(dl_res.get("ok", false)):
			failed_count += 1
			continue

		if not verify_file_sha256(tmp_path, want_hash):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
			failed_count += 1
			continue

		var abs_final := ProjectSettings.globalize_path(final_path)
		var abs_tmp := ProjectSettings.globalize_path(tmp_path)
		if FileAccess.file_exists(final_path):
			DirAccess.remove_absolute(abs_final)
		if DirAccess.rename_absolute(abs_tmp, abs_final) != OK:
			DirAccess.remove_absolute(abs_tmp)
			failed_count += 1
			continue

		next_assets[akey] = {
			"asset_key": akey,
			"asset_kind": str(item.get("asset_kind", "")),
			"category": str(item.get("category", "")),
			"storage_path": spath,
			"sha256_hash": want_hash,
			"file_size_bytes": fsize,
			"load_order": int(item.get("load_order", 0)),
			"version": int(item.get("version", 1)),
		}
		bytes_done += fsize
		updated_count += 1

	for old_key in next_assets.keys():
		if not server_key_set.has(old_key):
			next_assets.erase(old_key)

	var pruned_count := prune_obsolete_paths(to_delete)

	local_manifest["assets"] = next_assets
	if failed_count == 0:
		local_manifest["config_version"] = int(payload.get("config_version", local_manifest.get("config_version", 0)))
		local_manifest["manifest_hash"] = str(payload.get("manifest_hash", ""))
	if payload.get("config", null) is Dictionary and not (payload["config"] as Dictionary).is_empty():
		cached_config = (payload["config"] as Dictionary).duplicate(true)

	save_local_state()
	if updated_count > 0 or pruned_count > 0:
		clear_runtime_caches()
	mount_pck_packs()

	progress_updated.emit("done", total_files, total_files, bytes_done, total_bytes, "Pembaruan selesai.")
	var final_res := {
		"ok": failed_count == 0,
		"offline": false,
		"maintenance": false,
		"updated_count": updated_count,
		"failed_count": failed_count,
		"pruned_count": pruned_count,
		"config_version": int(local_manifest.get("config_version", 0)),
		"config": cached_config,
		"app": app_meta,
		"error": "" if failed_count == 0 else ("failed_assets_%d" % failed_count),
	}
	update_completed.emit(final_res)
	return final_res


func mount_pck_packs() -> int:
	var assets_map: Dictionary = local_manifest.get("assets", {})
	var packs: Array[Dictionary] = []
	for key in assets_map:
		var entry = assets_map[key]
		if entry is Dictionary and str(entry.get("asset_kind", "")) == "godot_pck":
			packs.append(entry)
	packs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("load_order", 0)) < int(b.get("load_order", 0))
	)
	var mounted := 0
	for p in packs:
		var spath := sanitize_storage_path(str(p.get("storage_path", "")))
		var full := cache_dir.path_join(spath)
		var sig := "%s:%s" % [full, str(p.get("sha256_hash", ""))]
		if _mounted_pcks.has(sig) or not FileAccess.file_exists(full):
			continue
		if ProjectSettings.load_resource_pack(full, true):
			_mounted_pcks[sig] = true
			mounted += 1
	return mounted


# ---------- Runtime Asset Loaders (user://ota_cache dengan fallback res://) ----------

func load_texture(asset_key: String, fallback_res_path: String = "") -> Texture2D:
	var cache_id := asset_key if not asset_key.is_empty() else fallback_res_path
	if not cache_id.is_empty() and _texture_cache.has(cache_id):
		return _texture_cache[cache_id]

	var local_path := get_local_asset_path(asset_key)
	var tex: Texture2D = null
	if not local_path.is_empty():
		tex = _load_texture_from_file(local_path)
	if tex == null and not fallback_res_path.is_empty():
		if fallback_res_path.begins_with("res://"):
			tex = load(fallback_res_path) as Texture2D
		elif FileAccess.file_exists(fallback_res_path):
			tex = _load_texture_from_file(fallback_res_path)

	if tex != null and not cache_id.is_empty():
		_texture_cache[cache_id] = tex
	return tex


static func _load_texture_from_file(file_path: String) -> Texture2D:
	var ext := file_path.get_extension().to_lower()
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if ext == "svg":
		var f := FileAccess.open(file_path, FileAccess.READ)
		if f == null:
			return null
		var svg_str := f.get_as_text()
		f.close()
		err = img.load_svg_from_string(svg_str, 2.0)
	else:
		err = img.load(file_path)
	if err != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


func load_audio(asset_key: String, fallback_res_path: String = "") -> AudioStream:
	var cache_id := asset_key if not asset_key.is_empty() else fallback_res_path
	if not cache_id.is_empty() and _audio_cache.has(cache_id):
		return _audio_cache[cache_id]

	var local_path := get_local_asset_path(asset_key)
	var stream: AudioStream = null
	if not local_path.is_empty():
		stream = _load_audio_from_file(local_path)
	if stream == null and not fallback_res_path.is_empty():
		if fallback_res_path.begins_with("res://"):
			stream = load(fallback_res_path) as AudioStream
		elif FileAccess.file_exists(fallback_res_path):
			stream = _load_audio_from_file(fallback_res_path)

	if stream != null and not cache_id.is_empty():
		_audio_cache[cache_id] = stream
	return stream


static func _load_audio_from_file(file_path: String) -> AudioStream:
	var ext := file_path.get_extension().to_lower()
	if ext == "mp3":
		return AudioStreamMP3.load_from_file(file_path)
	if ext == "ogg":
		return AudioStreamOggVorbis.load_from_file(file_path)
	if ext == "wav":
		return AudioStreamWAV.load_from_file(file_path)
	return null


func instantiate_glb(asset_key: String) -> Node3D:
	var local_path := get_local_asset_path(asset_key)
	if local_path.is_empty():
		return null
	return load_glb_from_file(local_path)


static func load_glb_from_file(file_path: String) -> Node3D:
	if not FileAccess.file_exists(file_path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(file_path, state)
	if err != OK:
		return null
	return doc.generate_scene(state) as Node3D

