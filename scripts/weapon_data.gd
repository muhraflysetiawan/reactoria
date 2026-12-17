extends Node
## Autoload singleton (GameData): mengelola state progresi Campaign, pengaturan pemain,
## mode kontrol sentuh (Mobile UI), transisi scene asynchronous (threaded), dan jembatan ke ChemistryData serta VfxPool.

signal touch_controls_changed(active: bool)
signal hud_layout_changed
signal impact_frame_requested(tint: Color, intensity: float, duration: float, radial_lines: bool, dramatic: bool)
signal hit_spark_requested(world_pos: Vector3, dir: Vector3, color: Color, spark_scale: float, tier: int)
signal screen_shake_requested(trauma: float, fov_kick: float)
signal achievement_unlocked(achievement: Dictionary)
signal profile_changed(profile: Dictionary)

enum TouchMode {AUTO = 0, ON = 1, OFF = 2}

const ChemistryDataRef := preload("res://scripts/chemistry_data.gd")
const AchievementDataRef := preload("res://scripts/achievement_data.gd")
const ElementDataRef := preload("res://scripts/element_data.gd")
const VfxPoolRef := preload("res://scripts/vfx_pool.gd")
const CombatFeedbackRef := preload("res://scripts/combat_feedback.gd")

const PLAYER_NAME_MIN_LEN: int = 2
const PLAYER_NAME_MAX_LEN: int = 20
const DEFAULT_EMBLEM_ID: String = "flask"
const DEFAULT_PROFILE_TITLE: String = "Alkemis Pemula"
const PROFILE_TITLES: Array[String] = [
	"Alkemis Pemula",
	"Penempa Unsur",
	"Peracik Reaksi",
	"Penjelajah Arena",
	"Pemburu Golem",
	"Cendekia Kimia",
]
const PROFILE_EMBLEM_ORDER: Array[String] = ["flask", "H", "O", "Mg", "C", "K", "Cl", "Na", "F"]

const SAVE_PATH := "user://campaign_save.cfg"
const STARTER_ELEMENTS: Array[String] = ChemistryDataRef.STARTER_ELEMENTS
const WEAPONS: Array[Dictionary] = ChemistryDataRef.WEAPONS
const ELEMENT_MATCHUPS: Dictionary = ChemistryDataRef.ELEMENT_MATCHUPS
const STATUS_DISPLAY: Dictionary = ChemistryDataRef.STATUS_DISPLAY
const CHAIN_REACTIONS: Array[Dictionary] = ChemistryDataRef.CHAIN_REACTIONS
const CAMPAIGN_STAGES: Array[Dictionary] = ChemistryDataRef.CAMPAIGN_STAGES
const ACHIEVEMENTS: Array[Dictionary] = AchievementDataRef.ACHIEVEMENTS

const SFX_HOVER := preload("res://assets/audio/ui/hover-button.mp3")
const SFX_CLICK := preload("res://assets/audio/ui/select-button2.mp3")
const MENU_BGM := preload("res://assets/audio/main-menu/main-menu.mp3")
const TRANSITION_SHADER := preload("res://shaders/scene_transition.gdshader")
const UI_FONT_BOLD := preload("res://assets/fonts/Cinzel-Bold.ttf")
const UI_FONT_MEDIUM := preload("res://assets/fonts/Cinzel-Medium.ttf")

const TRANSITION_STYLES: Dictionary = {
	"fade": {"mode": 0, "edge": Color(0.55, 0.50, 0.40, 0.80)},
	"wipe": {"mode": 1, "edge": Color(0.55, 0.50, 0.40, 0.95)},
	"portal": {"mode": 2, "edge": Color(0.40, 0.72, 0.65, 1.0)},
}

# Loadout 2-slot dan ID senjata aktif dari Combine Screen
var loadout_weapons: Array[String] = ["h2o_sword", ""]
var active_slot: int = 0
var selected_weapon_id: String = "h2o_sword":
	set(val):
		selected_weapon_id = val
		if loadout_weapons.size() < 2:
			loadout_weapons.assign([val, ""])
		loadout_weapons[active_slot] = val

# Pengaturan global permainan
const HUD_SCALE_MIN: float = 0.6
const HUD_SCALE_MAX: float = 1.6

var master_volume: float = 1.0
var mouse_sensitivity: float = 0.003
var touch_controls_mode: int = TouchMode.AUTO
var hud_layout: Dictionary = {}

# State Campaign Progression (-1 = mode bebas/pratinjau arena langsung tanpa filter stage)
var current_stage_index: int = -1
var highest_unlocked_stage: int = 0
var cleared_stages: Dictionary = {}
var stage_best_times: Dictionary = {}
var unlocked_elements: Array[String] = ["H", "O", "Mg", "C"]
var unlocked_achievements: Dictionary = {}
var achievement_stats: Dictionary = {}
var achievement_sets: Dictionary = {}
# ponytail: disimpan lokal di ConfigFile; sinkronkan Dictionary player_profile ke database/API saat backend siap
var player_profile: Dictionary = {}
var persistence_enabled: bool = true
var save_path: String = SAVE_PATH

var has_played_intro: bool = false
var _is_transitioning: bool = false
var _transition_layer: CanvasLayer = null
var _transition_rect: ColorRect = null
var _banner_box: VBoxContainer = null
var _banner_title: Label = null
var _banner_sub: Label = null
var _toast_layer: CanvasLayer = null
var _toast_card: PanelContainer = null
var _toast_accent: ColorRect = null
var _toast_title: Label = null
var _toast_desc: Label = null
var _toast_sfx: AudioStreamPlayer = null
var _toast_queue: Array[Dictionary] = []
var _toast_active: bool = false
var _toast_tween: Tween = null
var _ach_stats_dirty: bool = false
var _menu_bgm: AudioStreamPlayer = null
var _bgm_tween: Tween = null

# Unified Hit Stop & Slow Motion controller (unscaled wall-clock, idle _process off)
var _hitstop_rem: float = 0.0
var _hitstop_scale: float = 1.0
var _slowmo_rem: float = 0.0
var _slowmo_ramp: float = 0.0
var _slowmo_scale: float = 1.0
var _time_last_usec: int = 0


func _ready() -> void:
	set_process(false)
	apply_master_volume(master_volume)
	load_campaign_progress()


func _exit_tree() -> void:
	if _ach_stats_dirty:
		save_campaign_progress()
	reset_time_scale()


func trigger_hit_stop(duration: float = 0.048, scale: float = 0.01) -> void:
	if duration <= 0.0 or not is_inside_tree() or get_tree().paused:
		return
	var clamped_scale := clampf(scale, 0.005, 1.0)
	_hitstop_rem = maxf(_hitstop_rem, duration)
	_hitstop_scale = minf(_hitstop_scale, clamped_scale) if _hitstop_scale < 0.999 else clamped_scale
	Engine.time_scale = _hitstop_scale
	_time_last_usec = Time.get_ticks_usec()
	set_process(true)


func trigger_slow_mo(duration: float = 0.55, scale: float = 0.28, ramp_out: float = 0.25) -> void:
	if duration <= 0.0 or not is_inside_tree() or get_tree().paused:
		return
	var clamped_scale := clampf(scale, 0.05, 1.0)
	_slowmo_rem = maxf(_slowmo_rem, duration)
	_slowmo_ramp = clampf(ramp_out, 0.0, _slowmo_rem)
	_slowmo_scale = minf(_slowmo_scale, clamped_scale) if _slowmo_scale < 0.999 else clamped_scale
	if _hitstop_rem <= 0.0:
		Engine.time_scale = _slowmo_scale
	_time_last_usec = Time.get_ticks_usec()
	set_process(true)


func trigger_impact_frame(tint: Color = Color.WHITE, intensity: float = 0.26, duration: float = 0.055, radial_lines: bool = true, dramatic: bool = false) -> void:
	impact_frame_requested.emit(tint, intensity, duration, radial_lines, dramatic)


func trigger_hit_spark(world_pos: Vector3, color: Color = Color(1.0, 0.85, 0.35), spark_scale: float = 1.0, heavy: bool = false, dir: Vector3 = Vector3.UP) -> void:
	var tier := CombatFeedbackRef.Tier.HEAVY if heavy else CombatFeedbackRef.Tier.NORMAL
	hit_spark_requested.emit(world_pos, dir, color, spark_scale, tier)


func emit_combat_feedback(parent_node: Node, world_pos: Vector3, attack_dir: Vector3, color: Color, tier: int = 0, dramatic_frame: bool = false) -> void:
	var t := clampi(tier, CombatFeedbackRef.Tier.NORMAL, CombatFeedbackRef.Tier.CRITICAL)
	var spec: Dictionary = CombatFeedbackRef.get_spec(t)
	var clean_dir := Vector3.UP if attack_dir.is_zero_approx() else attack_dir.normalized()

	trigger_hit_stop(float(spec["stop_sec"]), float(spec["time_scale"]))
	if parent_node != null and parent_node.is_inside_tree():
		var spd := float(spec["particle_speed"])
		VfxPoolRef.spawn_spark_burst(
			parent_node, world_pos, color, int(spec["particles"]),
			0.34 if t == 0 else 0.44, 0.045 if t == 0 else 0.065,
			spd * 0.45, spd, -4.5, 68.0, 0.96, 3.4 if t == 0 else 4.4, clean_dir
		)
	hit_spark_requested.emit(world_pos, clean_dir, color, float(spec["spark_scale"]), t)
	screen_shake_requested.emit(float(spec["shake"]), float(spec["fov_kick"]))
	if dramatic_frame:
		trigger_impact_frame(color, 0.32, 0.085, true, true)
	elif t == CombatFeedbackRef.Tier.CRITICAL:
		trigger_impact_frame(color, 0.22, 0.060, true, false)
	elif t == CombatFeedbackRef.Tier.HEAVY:
		trigger_impact_frame(color, 0.14, 0.045, false, false)


func reset_time_scale() -> void:
	_hitstop_rem = 0.0
	_hitstop_scale = 1.0
	_slowmo_rem = 0.0
	_slowmo_ramp = 0.0
	_slowmo_scale = 1.0
	Engine.time_scale = 1.0
	set_process(false)


func _process(_delta: float) -> void:
	if not is_inside_tree() or get_tree().paused:
		reset_time_scale()
		return
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _time_last_usec) * 0.000001, 0.0, 0.1)
	_time_last_usec = now_usec

	if _hitstop_rem > 0.0:
		_hitstop_rem -= real_dt
		if _hitstop_rem > 0.0:
			Engine.time_scale = _hitstop_scale
			return
		_hitstop_rem = 0.0
		_hitstop_scale = 1.0

	if _slowmo_rem > 0.0:
		_slowmo_rem -= real_dt
		if _slowmo_rem > 0.0:
			if _slowmo_ramp > 0.001 and _slowmo_rem < _slowmo_ramp:
				var t := 1.0 - (_slowmo_rem / _slowmo_ramp)
				Engine.time_scale = lerpf(_slowmo_scale, 1.0, t * t)
			else:
				Engine.time_scale = _slowmo_scale
			return
		_slowmo_rem = 0.0
		_slowmo_ramp = 0.0
		_slowmo_scale = 1.0

	Engine.time_scale = 1.0
	set_process(false)


func apply_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx == -1:
		return
	AudioServer.set_bus_mute(bus_idx, master_volume <= 0.001)
	if master_volume > 0.001:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(master_volume))


func is_touch_controls_active() -> bool:
	if touch_controls_mode == TouchMode.ON:
		return true
	if touch_controls_mode == TouchMode.OFF:
		return false
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available()


func set_touch_controls_mode(mode: int) -> void:
	var clamped := clampi(mode, TouchMode.AUTO, TouchMode.OFF)
	var prev_active := is_touch_controls_active()
	touch_controls_mode = clamped
	var now_active := is_touch_controls_active()
	if prev_active != now_active or mode == clamped:
		touch_controls_changed.emit(now_active)


func get_hud_item(id: String) -> Dictionary:
	var raw = hud_layout.get(id, {})
	if raw is Dictionary and raw.has("x") and raw.has("y"):
		return {
			"x": clampf(float(raw["x"]), 0.0, 1.0),
			"y": clampf(float(raw["y"]), 0.0, 1.0),
			"scale": clampf(float(raw.get("scale", 1.0)), HUD_SCALE_MIN, HUD_SCALE_MAX),
		}
	return {}


func _sanitize_hud_layout(raw: Variant) -> Dictionary:
	var clean := {}
	if not (raw is Dictionary):
		return clean
	for key in raw:
		var id := str(key)
		var entry = raw[key]
		if id.is_empty() or not (entry is Dictionary) or not (entry.has("x") and entry.has("y")):
			continue
		clean[id] = {
			"x": clampf(float(entry["x"]), 0.0, 1.0),
			"y": clampf(float(entry["y"]), 0.0, 1.0),
			"scale": clampf(float(entry.get("scale", 1.0)), HUD_SCALE_MIN, HUD_SCALE_MAX),
		}
	return clean


func set_hud_layout(new_layout: Dictionary) -> void:
	hud_layout = _sanitize_hud_layout(new_layout)
	hud_layout_changed.emit()
	save_campaign_progress()


func reset_hud_layout() -> void:
	hud_layout.clear()
	hud_layout_changed.emit()
	save_campaign_progress()


static func clamp_hud_center(center: Vector2, half_extents: Vector2, vp: Vector2, pad: float = 4.0) -> Vector2:
	var min_x := half_extents.x + pad
	var max_x := vp.x - half_extents.x - pad
	var min_y := half_extents.y + pad
	var max_y := vp.y - half_extents.y - pad
	var cx := vp.x * 0.5 if min_x > max_x else clampf(center.x, min_x, max_x)
	var cy := vp.y * 0.5 if min_y > max_y else clampf(center.y, min_y, max_y)
	return Vector2(cx, cy)


func get_safe_margins(vp: Viewport = null) -> Dictionary:
	var zero := {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
	if not (OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")):
		return zero
	var screen_size := Vector2(DisplayServer.screen_get_size())
	if screen_size.x <= 1.0 or screen_size.y <= 1.0:
		return zero
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if safe.size.x <= 1.0 or safe.size.y <= 1.0:
		return zero
	var target_vp := vp if vp != null else get_viewport()
	var vp_size := target_vp.get_visible_rect().size if target_vp != null else screen_size
	var sx := vp_size.x / screen_size.x
	var sy := vp_size.y / screen_size.y
	return {
		"left": clampf(safe.position.x * sx, 0.0, 80.0),
		"top": clampf(safe.position.y * sy, 0.0, 60.0),
		"right": clampf((screen_size.x - safe.end.x) * sx, 0.0, 80.0),
		"bottom": clampf((screen_size.y - safe.end.y) * sy, 0.0, 48.0),
	}


func get_weapon_by_id(weapon_id: String) -> Dictionary:
	return ChemistryDataRef.get_weapon_by_id(weapon_id)


func get_weapon_data(weapon_id: String = "") -> Dictionary:
	var target_id := weapon_id
	if target_id.is_empty():
		if active_slot >= 0 and active_slot < loadout_weapons.size() and not loadout_weapons[active_slot].is_empty():
			target_id = loadout_weapons[active_slot]
		else:
			target_id = selected_weapon_id
	var found := get_weapon_by_id(target_id)
	return found if not found.is_empty() else WEAPONS[0]


func set_loadout(slot0_id: String, slot1_id: String = "") -> void:
	loadout_weapons.assign([slot0_id, slot1_id])
	active_slot = 0
	selected_weapon_id = slot0_id
	save_campaign_progress()


func get_slot_weapon_id(slot_idx: int) -> String:
	if slot_idx >= 0 and slot_idx < loadout_weapons.size():
		return loadout_weapons[slot_idx]
	return ""


func switch_slot(slot_idx: int) -> bool:
	if slot_idx < 0 or slot_idx >= loadout_weapons.size() or slot_idx == active_slot:
		return false
	if loadout_weapons[slot_idx].is_empty():
		return false
	active_slot = slot_idx
	selected_weapon_id = loadout_weapons[active_slot]
	return true


## Mengganti senjata pada slot aktif ke senjata berikutnya di daftar WEAPONS untuk pengujian cepat.
func cycle_next_weapon() -> Dictionary:
	if WEAPONS.is_empty():
		return {}
	var current_id := str(get_weapon_data().get("id", ""))
	var idx := -1
	for i in WEAPONS.size():
		if str(WEAPONS[i].get("id", "")) == current_id:
			idx = i
			break
	var next_weapon: Dictionary = WEAPONS[(idx + 1) % WEAPONS.size()]
	selected_weapon_id = str(next_weapon["id"])
	return next_weapon


func evaluate_hit(weapon_data: Dictionary, golem_element: int, current_status: String) -> Dictionary:
	return ChemistryDataRef.evaluate_hit(weapon_data, golem_element, current_status)


func is_campaign_mode() -> bool:
	return current_stage_index >= 0 and current_stage_index < CAMPAIGN_STAGES.size()


func get_current_stage() -> Dictionary:
	if is_campaign_mode():
		return CAMPAIGN_STAGES[current_stage_index]
	return {}


func is_stage_unlocked(idx: int) -> bool:
	return idx >= 0 and idx < CAMPAIGN_STAGES.size() and idx <= highest_unlocked_stage


func is_stage_cleared(idx: int) -> bool:
	if idx < 0 or idx >= CAMPAIGN_STAGES.size():
		return false
	return bool(cleared_stages.get(CAMPAIGN_STAGES[idx]["id"], false))


func is_element_unlocked(symbol: String) -> bool:
	if not is_campaign_mode():
		return true
	return unlocked_elements.has(symbol)


func is_weapon_unlocked(weapon_data: Dictionary) -> bool:
	if weapon_data.is_empty():
		return false
	if not is_campaign_mode():
		return true
	for el: String in weapon_data.get("elements", []):
		if not unlocked_elements.has(el):
			return false
	return true


func sanitize_loadout_for_unlocks() -> void:
	if not is_campaign_mode():
		return
	if loadout_weapons.size() < 2:
		loadout_weapons.assign(["h2o_sword", ""])
	for i in 2:
		var wid := loadout_weapons[i]
		if not wid.is_empty() and not is_weapon_unlocked(get_weapon_by_id(wid)):
			loadout_weapons[i] = ""
	if loadout_weapons[0].is_empty() and not loadout_weapons[1].is_empty():
		loadout_weapons[0] = loadout_weapons[1]
		loadout_weapons[1] = ""
	if loadout_weapons[0].is_empty():
		loadout_weapons[0] = "h2o_sword"
	if active_slot == 1 and loadout_weapons[1].is_empty():
		active_slot = 0
	selected_weapon_id = loadout_weapons[active_slot]


func complete_current_stage(clear_time_sec: float) -> Dictionary:
	if not is_campaign_mode():
		return {"campaign_mode": false}

	var stage := CAMPAIGN_STAGES[current_stage_index]
	var stage_id: String = stage["id"]
	cleared_stages[stage_id] = true

	var clean_time := maxf(0.1, clear_time_sec)
	var prev_best := float(stage_best_times.get(stage_id, -1.0))
	var is_new_best := prev_best < 0.0 or clean_time < prev_best
	if is_new_best:
		stage_best_times[stage_id] = clean_time

	var next_idx := current_stage_index + 1
	var newly_unlocked_stage := -1
	if next_idx < CAMPAIGN_STAGES.size() and next_idx > highest_unlocked_stage:
		highest_unlocked_stage = next_idx
		newly_unlocked_stage = next_idx

	var newly_unlocked_elements: Array[String] = []
	for el: String in stage.get("unlock_elements", []):
		if not unlocked_elements.has(el):
			unlocked_elements.append(el)
			newly_unlocked_elements.append(el)

	save_campaign_progress()
	var stage_num := int(stage.get("stage_number", 0))
	if stage_num == 1:
		unlock_achievement("first_spark")
	elif stage_num == 6:
		unlock_achievement("castle_conqueror")
	if unlocked_elements.size() >= 8:
		unlock_achievement("element_collector")
	return {
		"campaign_mode": true,
		"stage": stage,
		"is_new_best": is_new_best,
		"best_time": float(stage_best_times[stage_id]),
		"newly_unlocked_stage_index": newly_unlocked_stage,
		"newly_unlocked_elements": newly_unlocked_elements,
		"has_next_stage": next_idx < CAMPAIGN_STAGES.size(),
	}


func _reset_progress_memory() -> void:
	highest_unlocked_stage = 0
	cleared_stages.clear()
	stage_best_times.clear()
	unlocked_elements.assign(STARTER_ELEMENTS)


func _reset_achievements_memory() -> void:
	unlocked_achievements.clear()
	achievement_stats.clear()
	achievement_sets.clear()
	_ach_stats_dirty = false


func _reset_profile_memory() -> void:
	player_profile.clear()


static func _generate_profile_id() -> String:
	var crypto := Crypto.new()
	var bytes := crypto.generate_random_bytes(8)
	if bytes.size() == 8:
		return bytes.hex_encode()
	return "%x%06x" % [int(Time.get_unix_time_from_system()), randi() & 0xFFFFFF]


static func sanitize_player_name(raw: String) -> String:
	var out := ""
	var prev_space := false
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code < 32 or code == 127:
			if not prev_space and not out.is_empty():
				out += " "
				prev_space = true
			continue
		var ch := raw[i]
		if ch == " ":
			if not prev_space and not out.is_empty():
				out += " "
				prev_space = true
		else:
			out += ch
			prev_space = false
	return out.strip_edges()


static func validate_player_name(raw: String) -> String:
	var clean := sanitize_player_name(raw)
	if clean.is_empty():
		return "Nama alkemis tidak boleh kosong."
	if clean.length() < PLAYER_NAME_MIN_LEN:
		return "Nama minimal %d karakter." % PLAYER_NAME_MIN_LEN
	if clean.length() > PLAYER_NAME_MAX_LEN:
		return "Nama maksimal %d karakter." % PLAYER_NAME_MAX_LEN
	return ""


static func get_emblem_info(emblem_id: String) -> Dictionary:
	if emblem_id == DEFAULT_EMBLEM_ID or not PROFILE_EMBLEM_ORDER.has(emblem_id):
		return {
			"id": DEFAULT_EMBLEM_ID,
			"label": "Labu Alkimia",
			"icon": "res://assets/ui/campaign/elements/alchemy_flask.svg",
			"color": Color(0.40, 0.72, 0.65),
		}
	var info: Dictionary = ElementDataRef.get_info(emblem_id)
	return {
		"id": emblem_id,
		"label": str(info.get("name", emblem_id)),
		"icon": str(info.get("icon", ElementDataRef.DEFAULT_ICON)),
		"color": info.get("color", Color(0.40, 0.72, 0.65)),
	}


func has_player_profile() -> bool:
	return not str(player_profile.get("name", "")).is_empty()


func get_player_name() -> String:
	return str(player_profile.get("name", ""))


func get_player_title() -> String:
	var title := str(player_profile.get("title", DEFAULT_PROFILE_TITLE))
	return title if PROFILE_TITLES.has(title) else DEFAULT_PROFILE_TITLE


func get_player_emblem_id() -> String:
	var emb := str(player_profile.get("emblem", DEFAULT_EMBLEM_ID))
	return emb if PROFILE_EMBLEM_ORDER.has(emb) else DEFAULT_EMBLEM_ID


func set_player_profile(display_name: String, emblem_id: String = DEFAULT_EMBLEM_ID, title: String = DEFAULT_PROFILE_TITLE) -> bool:
	if not validate_player_name(display_name).is_empty():
		return false
	var clean_name := sanitize_player_name(display_name)
	var clean_emblem := emblem_id if PROFILE_EMBLEM_ORDER.has(emblem_id) else DEFAULT_EMBLEM_ID
	var clean_title := title if PROFILE_TITLES.has(title) else DEFAULT_PROFILE_TITLE
	var now := int(Time.get_unix_time_from_system())
	var existing_id := str(player_profile.get("id", ""))
	var existing_created := int(player_profile.get("created_at", 0))
	player_profile = {
		"id": existing_id if not existing_id.is_empty() else _generate_profile_id(),
		"name": clean_name,
		"emblem": clean_emblem,
		"title": clean_title,
		"created_at": existing_created if existing_created > 0 else now,
		"updated_at": now,
	}
	save_campaign_progress()
	profile_changed.emit(player_profile.duplicate())
	return true


func reset_player_profile() -> void:
	_reset_profile_memory()
	save_campaign_progress()
	profile_changed.emit({})


func reset_achievements() -> void:
	_reset_achievements_memory()
	save_campaign_progress()


func is_achievement_unlocked(ach_id: String) -> bool:
	return bool(unlocked_achievements.has(ach_id))


func get_unlocked_achievement_count() -> int:
	return unlocked_achievements.size()


func get_achievement_progress(ach_id: String) -> Dictionary:
	var ach := AchievementDataRef.get_by_id(ach_id)
	if ach.is_empty():
		return {"current": 0, "target": 1, "unlocked": false}
	var target := maxi(1, int(ach.get("target", 1)))
	var unlocked := is_achievement_unlocked(ach_id)
	if unlocked:
		return {"current": target, "target": target, "unlocked": true}
	var current := 0
	if ach_id == "element_collector":
		current = unlocked_elements.size()
	elif ach.has("stat_key"):
		current = int(achievement_stats.get(str(ach["stat_key"]), 0))
	elif ach.has("set_key"):
		var arr = achievement_sets.get(str(ach["set_key"]), [])
		current = arr.size() if arr is Array else 0
	return {"current": clampi(current, 0, target), "target": target, "unlocked": false}


func unlock_achievement(ach_id: String) -> bool:
	if unlocked_achievements.has(ach_id):
		return false
	var ach := AchievementDataRef.get_by_id(ach_id)
	if ach.is_empty():
		return false
	unlocked_achievements[ach_id] = int(Time.get_unix_time_from_system())
	_ach_stats_dirty = false
	save_campaign_progress()
	achievement_unlocked.emit(ach)
	_queue_achievement_toast(ach)
	return true


func increment_achievement_stat(stat_key: String, amount: int = 1) -> void:
	if stat_key.is_empty() or amount <= 0:
		return
	var next_val := int(achievement_stats.get(stat_key, 0)) + amount
	achievement_stats[stat_key] = next_val
	_ach_stats_dirty = true
	for ach in ACHIEVEMENTS:
		if str(ach.get("stat_key", "")) == stat_key and next_val >= int(ach.get("target", 1)):
			unlock_achievement(str(ach["id"]))


func record_achievement_set(set_key: String, item: String) -> void:
	if set_key.is_empty() or item.is_empty():
		return
	var arr: Array = achievement_sets.get(set_key, [])
	if arr.has(item):
		return
	arr.append(item)
	achievement_sets[set_key] = arr
	var unlocked_any := false
	for ach in ACHIEVEMENTS:
		if str(ach.get("set_key", "")) == set_key and arr.size() >= int(ach.get("target", 1)):
			if unlock_achievement(str(ach["id"])):
				unlocked_any = true
	if not unlocked_any:
		save_campaign_progress()


func reset_campaign_progress() -> void:
	_reset_progress_memory()
	if current_stage_index >= 0:
		current_stage_index = 0
	sanitize_loadout_for_unlocks()
	save_campaign_progress()


func save_campaign_progress() -> void:
	if not persistence_enabled:
		return
	_ach_stats_dirty = false
	var cfg := ConfigFile.new()
	cfg.set_value("campaign", "highest_unlocked_stage", highest_unlocked_stage)
	cfg.set_value("campaign", "cleared_stages", cleared_stages.duplicate())
	cfg.set_value("campaign", "stage_best_times", stage_best_times.duplicate())
	cfg.set_value("campaign", "unlocked_elements", unlocked_elements.duplicate())
	cfg.set_value("settings", "master_volume", master_volume)
	cfg.set_value("settings", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("settings", "touch_controls_mode", touch_controls_mode)
	cfg.set_value("settings", "loadout_weapons", loadout_weapons.duplicate())
	cfg.set_value("settings", "hud_layout", hud_layout.duplicate(true))
	cfg.set_value("achievements", "unlocked", unlocked_achievements.duplicate())
	cfg.set_value("achievements", "stats", achievement_stats.duplicate())
	cfg.set_value("achievements", "sets", achievement_sets.duplicate(true))
	if has_player_profile():
		cfg.set_value("profile", "id", str(player_profile.get("id", "")))
		cfg.set_value("profile", "name", str(player_profile.get("name", "")))
		cfg.set_value("profile", "emblem", get_player_emblem_id())
		cfg.set_value("profile", "title", get_player_title())
		cfg.set_value("profile", "created_at", int(player_profile.get("created_at", 0)))
		cfg.set_value("profile", "updated_at", int(player_profile.get("updated_at", 0)))
	cfg.save(save_path)


func load_campaign_progress() -> void:
	_reset_progress_memory()
	_reset_achievements_memory()
	_reset_profile_memory()
	if not persistence_enabled or not FileAccess.file_exists(save_path):
		return
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return
	highest_unlocked_stage = clampi(int(cfg.get_value("campaign", "highest_unlocked_stage", 0)), 0, CAMPAIGN_STAGES.size() - 1)
	var loaded_cleared = cfg.get_value("campaign", "cleared_stages", {})
	if loaded_cleared is Dictionary:
		cleared_stages = loaded_cleared.duplicate()
	var loaded_times = cfg.get_value("campaign", "stage_best_times", {})
	if loaded_times is Dictionary:
		stage_best_times = loaded_times.duplicate()
	var loaded_els = cfg.get_value("campaign", "unlocked_elements", STARTER_ELEMENTS)
	if loaded_els is Array:
		for el in loaded_els:
			var sym := str(el)
			if not sym.is_empty() and not unlocked_elements.has(sym):
				unlocked_elements.append(sym)
	apply_master_volume(float(cfg.get_value("settings", "master_volume", master_volume)))
	mouse_sensitivity = clampf(float(cfg.get_value("settings", "mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.02)
	touch_controls_mode = clampi(int(cfg.get_value("settings", "touch_controls_mode", touch_controls_mode)), TouchMode.AUTO, TouchMode.OFF)
	var loaded_loadout = cfg.get_value("settings", "loadout_weapons", loadout_weapons)
	if loaded_loadout is Array and loaded_loadout.size() >= 2:
		loadout_weapons.assign([str(loaded_loadout[0]), str(loaded_loadout[1])])
	hud_layout = _sanitize_hud_layout(cfg.get_value("settings", "hud_layout", {}))
	var loaded_ach = cfg.get_value("achievements", "unlocked", {})
	if loaded_ach is Dictionary:
		for aid in loaded_ach:
			var key := str(aid)
			if not AchievementDataRef.get_by_id(key).is_empty():
				unlocked_achievements[key] = int(loaded_ach[aid])
	var loaded_stats = cfg.get_value("achievements", "stats", {})
	if loaded_stats is Dictionary:
		for sk in loaded_stats:
			var key := str(sk)
			if not key.is_empty():
				achievement_stats[key] = maxi(0, int(loaded_stats[sk]))
	var loaded_sets = cfg.get_value("achievements", "sets", {})
	if loaded_sets is Dictionary:
		for set_k in loaded_sets:
			var raw_arr = loaded_sets[set_k]
			if raw_arr is Array:
				var clean_arr: Array = []
				for v in raw_arr:
					var s := str(v)
					if not s.is_empty() and not clean_arr.has(s):
						clean_arr.append(s)
				achievement_sets[str(set_k)] = clean_arr
	var loaded_name := sanitize_player_name(str(cfg.get_value("profile", "name", "")))
	if validate_player_name(loaded_name).is_empty():
		var loaded_id := str(cfg.get_value("profile", "id", "")).strip_edges()
		var loaded_emblem := str(cfg.get_value("profile", "emblem", DEFAULT_EMBLEM_ID))
		if not PROFILE_EMBLEM_ORDER.has(loaded_emblem):
			loaded_emblem = DEFAULT_EMBLEM_ID
		var loaded_title := str(cfg.get_value("profile", "title", DEFAULT_PROFILE_TITLE))
		if not PROFILE_TITLES.has(loaded_title):
			loaded_title = DEFAULT_PROFILE_TITLE
		var created_ts := maxi(0, int(cfg.get_value("profile", "created_at", 0)))
		var updated_ts := maxi(created_ts, int(cfg.get_value("profile", "updated_at", created_ts)))
		player_profile = {
			"id": loaded_id if not loaded_id.is_empty() else _generate_profile_id(),
			"name": loaded_name,
			"emblem": loaded_emblem,
			"title": loaded_title,
			"created_at": created_ts,
			"updated_at": updated_ts,
		}
	sanitize_loadout_for_unlocks()


# ---------- Helper UI & Transisi Asynchronous ----------

func attach_ui_sfx(host: Node) -> Array[AudioStreamPlayer]:
	var hover := AudioStreamPlayer.new()
	hover.stream = SFX_HOVER
	host.add_child(hover)
	var click := AudioStreamPlayer.new()
	click.stream = SFX_CLICK
	host.add_child(click)
	return [hover, click]


func ensure_menu_bgm_playing() -> void:
	if _menu_bgm == null or not is_instance_valid(_menu_bgm):
		_menu_bgm = AudioStreamPlayer.new()
		_menu_bgm.name = "MenuBGMPlayer"
		_menu_bgm.bus = "Master"
		_menu_bgm.process_mode = Node.PROCESS_MODE_ALWAYS
		var stream_copy := MENU_BGM.duplicate()
		if stream_copy is AudioStreamMP3:
			stream_copy.loop = true
		_menu_bgm.stream = stream_copy
		add_child(_menu_bgm)

	if _bgm_tween and _bgm_tween.is_running():
		_bgm_tween.kill()

	if not _menu_bgm.playing:
		_menu_bgm.volume_db = -18.0
		_menu_bgm.play()
		_bgm_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_bgm_tween.tween_property(_menu_bgm, "volume_db", 0.0, 0.45).set_ease(Tween.EASE_OUT)
	elif _menu_bgm.volume_db < -1.0:
		_bgm_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_bgm_tween.tween_property(_menu_bgm, "volume_db", 0.0, 0.30).set_ease(Tween.EASE_OUT)


func fade_out_menu_bgm(duration: float = 0.35) -> void:
	if _menu_bgm == null or not is_instance_valid(_menu_bgm) or not _menu_bgm.playing:
		return
	if _bgm_tween and _bgm_tween.is_running():
		_bgm_tween.kill()
	_bgm_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_bgm_tween.tween_property(_menu_bgm, "volume_db", -30.0, maxf(0.1, duration)).set_ease(Tween.EASE_IN)
	_bgm_tween.tween_callback(func():
		if is_instance_valid(_menu_bgm):
			_menu_bgm.stop()
	)


func _ensure_toast_overlay() -> void:
	if _toast_layer != null and is_instance_valid(_toast_layer):
		return
	_toast_layer = CanvasLayer.new()
	_toast_layer.name = "AchievementToastLayer"
	_toast_layer.layer = 127
	_toast_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_toast_layer.visible = false
	add_child(_toast_layer)

	_toast_sfx = AudioStreamPlayer.new()
	_toast_sfx.stream = SFX_CLICK
	_toast_sfx.pitch_scale = 1.25
	_toast_sfx.bus = "Master"
	_toast_layer.add_child(_toast_sfx)

	_toast_card = PanelContainer.new()
	_toast_card.anchor_left = 1.0
	_toast_card.anchor_right = 1.0
	_toast_card.anchor_top = 0.0
	_toast_card.anchor_bottom = 0.0
	_toast_card.offset_left = -340.0
	_toast_card.offset_right = -20.0
	_toast_card.offset_top = 18.0
	_toast_card.offset_bottom = 94.0
	_toast_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.078, 0.078, 0.11, 0.95)
	sb.border_color = Color(0.40, 0.72, 0.65, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	_toast_card.add_theme_stylebox_override("panel", sb)
	_toast_layer.add_child(_toast_card)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 10)
	_toast_card.add_child(hbox)

	_toast_accent = ColorRect.new()
	_toast_accent.custom_minimum_size = Vector2(5.0, 0.0)
	_toast_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_toast_accent)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	hbox.add_child(vbox)

	var kicker := Label.new()
	kicker.text = "PENCAPAIAN TERBUKA"
	kicker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kicker.add_theme_font_override("font", UI_FONT_BOLD)
	kicker.add_theme_font_size_override("font_size", 11)
	kicker.add_theme_color_override("font_color", Color(0.40, 0.72, 0.65, 1.0))
	vbox.add_child(kicker)

	_toast_title = Label.new()
	_toast_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_title.add_theme_font_override("font", UI_FONT_BOLD)
	_toast_title.add_theme_font_size_override("font_size", 15)
	_toast_title.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	_toast_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vbox.add_child(_toast_title)

	_toast_desc = Label.new()
	_toast_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_desc.add_theme_font_override("font", UI_FONT_MEDIUM)
	_toast_desc.add_theme_font_size_override("font_size", 12)
	_toast_desc.add_theme_color_override("font_color", Color(0.76, 0.73, 0.67, 1.0))
	_toast_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_toast_desc)


func _queue_achievement_toast(ach: Dictionary) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_toast_queue.append(ach)
	if not _toast_active:
		_show_next_toast()


func _show_next_toast() -> void:
	if _toast_queue.is_empty() or not is_inside_tree():
		_toast_active = false
		if is_instance_valid(_toast_layer):
			_toast_layer.visible = false
		return
	_toast_active = true
	_ensure_toast_overlay()
	var ach: Dictionary = _toast_queue.pop_front()
	var col: Color = ach.get("color", Color(0.40, 0.72, 0.65))
	var safe := get_safe_margins(get_viewport())
	var s_right := float(safe["right"])
	var s_top := float(safe["top"])
	# Pada layar mobile di arena, geser ke bawah sedikit agar tidak menutupi tombol pause/ammo kanan atas
	var base_top := (76.0 if is_touch_controls_active() else 18.0) + s_top
	_toast_card.offset_right = -20.0 - s_right
	_toast_card.offset_left = -340.0 - s_right
	_toast_card.offset_top = base_top - 16.0
	_toast_card.offset_bottom = base_top + 66.0
	_toast_card.modulate.a = 0.0
	_toast_accent.color = col
	_toast_title.text = str(ach.get("title", "Pencapaian"))
	_toast_desc.text = str(ach.get("description", ""))
	_toast_layer.visible = true
	if is_instance_valid(_toast_sfx):
		_toast_sfx.play()

	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = _toast_layer.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast_card, "modulate:a", 1.0, 0.24).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(_toast_card, "offset_top", base_top, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_toast_tween.tween_property(_toast_card, "offset_bottom", base_top + 82.0, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_toast_tween.chain().tween_interval(2.8)
	_toast_tween.tween_property(_toast_card, "modulate:a", 0.0, 0.30).set_ease(Tween.EASE_IN)
	_toast_tween.tween_callback(_show_next_toast)


func _ensure_transition_overlay() -> void:
	if _transition_layer != null and is_instance_valid(_transition_layer):
		return
	_transition_layer = CanvasLayer.new()
	_transition_layer.name = "SceneTransitionLayer"
	_transition_layer.layer = 128
	_transition_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_transition_layer.visible = false
	add_child(_transition_layer)

	_transition_rect = ColorRect.new()
	_transition_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = TRANSITION_SHADER
	mat.set_shader_parameter("bg_color", Color(0.078, 0.078, 0.11, 1.0))
	mat.set_shader_parameter("progress", 0.0)
	_transition_rect.material = mat
	_transition_layer.add_child(_transition_rect)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_layer.add_child(center)

	_banner_box = VBoxContainer.new()
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.modulate.a = 0.0
	_banner_box.add_theme_constant_override("separation", 6)
	center.add_child(_banner_box)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_override("font", UI_FONT_BOLD)
	_banner_title.add_theme_font_size_override("font_size", 28)
	_banner_title.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	_banner_box.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_override("font", UI_FONT_MEDIUM)
	_banner_sub.add_theme_font_size_override("font_size", 15)
	_banner_sub.add_theme_color_override("font_color", Color(0.40, 0.72, 0.65, 1.0))
	_banner_box.add_child(_banner_sub)


func fade_to_scene(screen: CanvasItem, scene_path: String, duration: float = 0.44, style: String = "fade", banner_title: String = "", banner_subtitle: String = "") -> void:
	if _is_transitioning:
		return
	if screen and is_instance_valid(screen):
		screen.set_process_input(false)
	if scene_path == "res://scenes/main.tscn":
		fade_out_menu_bgm(duration * 0.90)
	_run_transition_sequence(Callable(), scene_path, style, duration, banner_title, banner_subtitle)


func reload_scene_with_transition(duration: float = 0.38, style: String = "fade", banner_title: String = "", banner_subtitle: String = "") -> void:
	if _is_transitioning:
		return
	_run_transition_sequence(func(): get_tree().reload_current_scene(), "", style, duration, banner_title, banner_subtitle)


func _run_transition_sequence(swap_cb: Callable, threaded_scene_path: String, style: String, duration: float, banner_title: String, banner_subtitle: String) -> void:
	reset_time_scale()
	_is_transitioning = true
	_ensure_transition_overlay()

	var use_threaded := false
	if not threaded_scene_path.is_empty():
		use_threaded = (ResourceLoader.load_threaded_request(threaded_scene_path) == OK)

	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp else Vector2(1280.0, 720.0)
	var cfg: Dictionary = TRANSITION_STYLES.get(style, TRANSITION_STYLES["fade"])
	var mat := _transition_rect.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("mode", int(cfg["mode"]))
		mat.set_shader_parameter("edge_color", cfg["edge"])
		mat.set_shader_parameter("aspect", vp_size.x / maxf(1.0, vp_size.y))
		mat.set_shader_parameter("progress", 0.0)

	var has_banner := not banner_title.is_empty()
	_banner_title.text = banner_title
	_banner_sub.text = banner_subtitle
	_banner_sub.visible = not banner_subtitle.is_empty()
	_banner_box.modulate.a = 0.0
	_banner_box.visible = has_banner

	_transition_layer.visible = true
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	var close_dur := clampf(duration * 0.80, 0.24, 0.46)
	var tw_close := _transition_layer.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	if mat:
		tw_close.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, close_dur).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	if has_banner:
		tw_close.tween_property(_banner_box, "modulate:a", 1.0, close_dur * 0.65).set_delay(close_dur * 0.30).set_ease(Tween.EASE_OUT)
	await tw_close.finished

	if not is_inside_tree():
		_finish_transition_cleanup()
		return

	if has_banner:
		await get_tree().create_timer(0.24, true).timeout
	else:
		await get_tree().process_frame

	if not is_inside_tree():
		_finish_transition_cleanup()
		return

	var loaded_packed: PackedScene = null
	if use_threaded:
		while true:
			var status := ResourceLoader.load_threaded_get_status(threaded_scene_path)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				loaded_packed = ResourceLoader.load_threaded_get(threaded_scene_path) as PackedScene
				break
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				break
			await get_tree().process_frame
			if not is_inside_tree():
				_finish_transition_cleanup()
				return

	get_tree().paused = false
	if loaded_packed != null:
		get_tree().change_scene_to_packed(loaded_packed)
	elif not threaded_scene_path.is_empty():
		get_tree().change_scene_to_file(threaded_scene_path)
	elif swap_cb.is_valid():
		swap_cb.call()
	await get_tree().process_frame

	if not is_inside_tree():
		_finish_transition_cleanup()
		return

	var open_dur := clampf(duration * 0.96, 0.30, 0.54)
	var tw_open := _transition_layer.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	if has_banner:
		tw_open.tween_property(_banner_box, "modulate:a", 0.0, open_dur * 0.45).set_ease(Tween.EASE_IN)
	if mat:
		tw_open.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 1.0, 0.0, open_dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tw_open.tween_callback(func():
		if is_instance_valid(_transition_rect):
			_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	).set_delay(open_dur * 0.45)
	await tw_open.finished
	_finish_transition_cleanup()


func _finish_transition_cleanup() -> void:
	if is_instance_valid(_transition_rect):
		_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_banner_box):
		_banner_box.modulate.a = 0.0
	if is_instance_valid(_transition_layer):
		_transition_layer.visible = false
	_is_transitioning = false


func format_time(secs: float) -> String:
	var total := int(maxf(0.0, secs))
	return "%02d:%02d" % [total / 60, total % 60]


func spawn_spark_burst(parent_node: Node, pos: Vector3, col: Color, amount: int = 14, lifetime: float = 0.35, radius: float = 0.04, speed_min: float = 2.0, speed_max: float = 5.0, gravity_y: float = -4.0, spread: float = 180.0, explosiveness: float = 0.95, emission_energy: float = 3.0, _free_delay: float = 0.4) -> CPUParticles3D:
	return VfxPoolRef.spawn_spark_burst(parent_node, pos, col, amount, lifetime, radius, speed_min, speed_max, gravity_y, spread, explosiveness, emission_energy)


func play_sfx_3d(parent_node: Node, stream: AudioStream, pos: Vector3, pitch: float = 1.0, vol_db: float = 0.0, max_dist: float = 0.0) -> AudioStreamPlayer3D:
	return VfxPoolRef.play_sfx_3d(parent_node, stream, pos, pitch, vol_db, max_dist)


func spawn_floating_text(parent_node: Node, pos: Vector3, msg: String, col: Color, scale_mult: float = 1.0) -> Label3D:
	return VfxPoolRef.spawn_floating_text(parent_node, pos, msg, col, scale_mult)
