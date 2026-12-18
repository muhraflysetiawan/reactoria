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
const DEFAULT_PROFILE_TITLES: Array[String] = [
	"Alkemis Pemula",
	"Penempa Unsur",
	"Peracik Reaksi",
	"Penjelajah Arena",
	"Pemburu Golem",
	"Cendekia Kimia",
]
const DEFAULT_PROFILE_EMBLEM_ORDER: Array[String] = ["flask", "H", "O", "Mg", "C", "K", "Cl", "Na", "F"]
const DEFAULT_PLAYER_BASE_STATS: Dictionary = {
	"max_health": 200.0,
	"base_attack_power": 45.0,
	"attack_reach": 2.0,
	"walk_speed": 5.0,
	"sprint_speed": 8.5,
	"jump_velocity": 7.0,
	"dodge_speed": 10.0,
	"dodge_duration": 0.65,
	"dodge_cooldown": 0.5,
	"gun_max_ammo": 10,
}

const SAVE_PATH := "user://campaign_save.cfg"

# Registry dinamis yang diinisialisasi dari default statis dan dapat di-override oleh Remote Config
var PROFILE_TITLES: Array[String] = []
var PROFILE_EMBLEM_ORDER: Array[String] = []
var STARTER_ELEMENTS: Array[String] = []
var WEAPONS: Array[Dictionary] = []
var ELEMENT_MATCHUPS: Dictionary = {}
var STATUS_DISPLAY: Dictionary = {}
var CHAIN_REACTIONS: Array[Dictionary] = []
var CAMPAIGN_STAGES: Array[Dictionary] = []
var ACHIEVEMENTS: Array[Dictionary] = []
var player_base_stats: Dictionary = {}
var golem_configs: Dictionary = {}
var _remote_emblems: Dictionary = {}
var _weapon_index: Dictionary = {}
var _ach_index: Dictionary = {}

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
var creative_best_time: float = 0.0
var creative_best_kills: int = 0
var creative_highest_tier: int = 1
var player_profile: Dictionary = {}
var persistence_enabled: bool = true
var online_sync_enabled: bool = true
var save_path: String = SAVE_PATH
var leaderboard_cache_path: String = "user://leaderboard_cache.json"
var _suppress_remote_sync: bool = false
var _sync_debounce_queued: bool = false
var _session_register_in_flight: bool = false
var _local_ahead_after_pull: bool = false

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


func _init() -> void:
	reset_remote_config()


func _ready() -> void:
	set_process(false)
	apply_master_volume(master_volume)
	var ota := get_node_or_null("/root/OtaUpdater")
	if ota != null:
		var cached_cfg: Variant = ota.get("cached_config")
		if cached_cfg is Dictionary and not (cached_cfg as Dictionary).is_empty():
			apply_remote_config(cached_cfg)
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


static func _parse_color(raw: Variant, fallback: Color = Color.WHITE) -> Color:
	if raw is Color:
		return raw
	var s := str(raw).strip_edges()
	if not s.is_empty() and Color.html_is_valid(s):
		return Color.html(s)
	return fallback


func _rebuild_indexes() -> void:
	_weapon_index.clear()
	for w in WEAPONS:
		_weapon_index[str(w.get("id", ""))] = w
	_ach_index.clear()
	for a in ACHIEVEMENTS:
		_ach_index[str(a.get("id", ""))] = a


func reset_remote_config() -> void:
	PROFILE_TITLES.assign(DEFAULT_PROFILE_TITLES)
	PROFILE_EMBLEM_ORDER.assign(DEFAULT_PROFILE_EMBLEM_ORDER)
	STARTER_ELEMENTS.assign(ChemistryDataRef.STARTER_ELEMENTS)
	WEAPONS.clear()
	for w in ChemistryDataRef.WEAPONS:
		WEAPONS.append(w.duplicate(true))
	ELEMENT_MATCHUPS = ChemistryDataRef.ELEMENT_MATCHUPS.duplicate(true)
	STATUS_DISPLAY = ChemistryDataRef.STATUS_DISPLAY.duplicate(true)
	CHAIN_REACTIONS.clear()
	for rx in ChemistryDataRef.CHAIN_REACTIONS:
		CHAIN_REACTIONS.append(rx.duplicate(true))
	CAMPAIGN_STAGES.clear()
	for st in ChemistryDataRef.CAMPAIGN_STAGES:
		CAMPAIGN_STAGES.append(st.duplicate(true))
	ACHIEVEMENTS.clear()
	for ach in AchievementDataRef.ACHIEVEMENTS:
		ACHIEVEMENTS.append(ach.duplicate(true))
	player_base_stats = DEFAULT_PLAYER_BASE_STATS.duplicate(true)
	golem_configs.clear()
	_remote_emblems.clear()
	ElementDataRef.clear_overrides()
	_rebuild_indexes()


func apply_remote_config(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return

	if snapshot.get("player_base_stats", null) is Dictionary:
		var pbs: Dictionary = snapshot["player_base_stats"]
		var applied_any := false
		for k: String in DEFAULT_PLAYER_BASE_STATS:
			if pbs.has(k):
				applied_any = true
				if k == "gun_max_ammo":
					player_base_stats[k] = maxi(1, int(pbs[k]))
				else:
					player_base_stats[k] = maxf(0.0, float(pbs[k]))
		if applied_any:
			player_base_stats["_remote_applied"] = true

	if snapshot.get("golems", null) is Array:
		golem_configs.clear()
		for raw_g in snapshot["golems"]:
			if not (raw_g is Dictionary):
				continue
			var gid := str(raw_g.get("id", "")).strip_edges()
			if not gid.is_empty():
				golem_configs[gid] = raw_g.duplicate(true)

	if snapshot.get("elements", null) is Array and not (snapshot["elements"] as Array).is_empty():
		var els: Array = snapshot["elements"]
		ElementDataRef.apply_overrides(els)
		var starters: Array[String] = []
		for raw_el in els:
			if raw_el is Dictionary and bool(raw_el.get("is_starter", false)):
				var sym := str(raw_el.get("symbol", "")).strip_edges()
				if not sym.is_empty() and not starters.has(sym):
					starters.append(sym)
		if not starters.is_empty():
			STARTER_ELEMENTS.assign(starters)

	if snapshot.get("weapons", null) is Array and not (snapshot["weapons"] as Array).is_empty():
		var next_weapons: Array[Dictionary] = []
		for raw_w in snapshot["weapons"]:
			if not (raw_w is Dictionary):
				continue
			var wid := str(raw_w.get("id", "")).strip_edges()
			if wid.is_empty():
				continue
			var base: Dictionary = ChemistryDataRef.get_weapon_by_id(wid).duplicate(true)
			for str_k: String in ["id", "name", "formula", "description", "chem_class", "bone_attachment"]:
				if raw_w.has(str_k) and raw_w[str_k] != null:
					base[str_k] = str(raw_w[str_k])
			if raw_w.has("weapon_type"):
				base["type"] = str(raw_w["weapon_type"])
			elif raw_w.has("type"):
				base["type"] = str(raw_w["type"])
			if raw_w.has("status_effect_id"):
				base["status_effect"] = str(raw_w["status_effect_id"])
			elif raw_w.has("status_effect"):
				base["status_effect"] = str(raw_w["status_effect"])
			if raw_w.has("status_duration"):
				base["status_duration"] = maxf(0.0, float(raw_w["status_duration"]))
			if raw_w.has("status_dps"):
				base["status_dps"] = maxf(0.0, float(raw_w["status_dps"]))
			if raw_w.has("base_damage_mult"):
				base["base_damage_mult"] = maxf(0.1, float(raw_w["base_damage_mult"]))
			if raw_w.has("elements") and raw_w["elements"] is Array:
				base["elements"] = raw_w["elements"].duplicate()
			if raw_w.has("fallback_scene_path") and not str(raw_w["fallback_scene_path"]).is_empty():
				base["scene_path"] = str(raw_w["fallback_scene_path"])
			if raw_w.has("model_asset_key"):
				base["model_asset_key"] = str(raw_w["model_asset_key"])
			if raw_w.has("audio_assets") and raw_w["audio_assets"] is Dictionary:
				base["audio_assets"] = raw_w["audio_assets"].duplicate(true)
			if raw_w.has("color_hex"):
				base["color"] = _parse_color(raw_w["color_hex"], base.get("color", Color.WHITE))
			if raw_w.has("trail_color_hex"):
				base["trail_color"] = _parse_color(raw_w["trail_color_hex"], base.get("trail_color", Color.WHITE))
			if raw_w.has("particle_color_hex"):
				base["particle_color"] = _parse_color(raw_w["particle_color_hex"], base.get("particle_color", Color.WHITE))
			next_weapons.append(base)
		if not next_weapons.is_empty():
			WEAPONS = next_weapons

	if snapshot.get("element_matchups", null) is Dictionary and not (snapshot["element_matchups"] as Dictionary).is_empty():
		var name_to_code := {"EARTH": 0, "ICE": 1, "LAVA": 2, "LIGHTNING": 3, "WIND": 4}
		var next_matchups := {}
		for chem_cls in snapshot["element_matchups"]:
			var row = snapshot["element_matchups"][chem_cls]
			if not (row is Dictionary):
				continue
			var clean_row := {}
			for el_key in row:
				var k_str := str(el_key).to_upper()
				var code := int(name_to_code[k_str]) if name_to_code.has(k_str) else int(el_key)
				clean_row[code] = float(row[el_key])
			next_matchups[str(chem_cls)] = clean_row
		if not next_matchups.is_empty():
			ELEMENT_MATCHUPS = next_matchups

	if snapshot.get("chain_reactions", null) is Array and not (snapshot["chain_reactions"] as Array).is_empty():
		var next_rx: Array[Dictionary] = []
		for raw_rx in snapshot["chain_reactions"]:
			if not (raw_rx is Dictionary):
				continue
			next_rx.append({
				"primer": str(raw_rx.get("primer_status_id", raw_rx.get("primer", ""))),
				"incoming": str(raw_rx.get("incoming_chem_class", raw_rx.get("incoming", ""))),
				"name": str(raw_rx.get("reaction_name", raw_rx.get("name", "REAKSI!"))),
				"bonus": float(raw_rx.get("bonus_damage", raw_rx.get("bonus", 0.0))),
				"mult": float(raw_rx.get("damage_multiplier", raw_rx.get("mult", 1.0))),
				"aoe": float(raw_rx.get("aoe_radius", raw_rx.get("aoe", 0.0))),
				"stagger": bool(raw_rx.get("causes_stagger", raw_rx.get("stagger", false))),
				"keep_status": str(raw_rx.get("keep_status_id", raw_rx.get("keep_status", ""))),
				"color": _parse_color(raw_rx.get("color_hex", raw_rx.get("color", Color.WHITE)), Color.WHITE),
			})
		if not next_rx.is_empty():
			CHAIN_REACTIONS = next_rx

	if snapshot.get("campaign_stages", null) is Array and not (snapshot["campaign_stages"] as Array).is_empty():
		var next_stages: Array[Dictionary] = []
		for raw_st in snapshot["campaign_stages"]:
			if not (raw_st is Dictionary):
				continue
			var st: Dictionary = (raw_st as Dictionary).duplicate(true)
			if st.has("map_u") and st.has("map_v"):
				st["map_uv"] = Vector2(float(st["map_u"]), float(st["map_v"]))
			elif not (st.get("map_uv", null) is Vector2):
				st["map_uv"] = Vector2(0.5, 0.5)
			next_stages.append(st)
		if not next_stages.is_empty():
			next_stages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("stage_number", 0)) < int(b.get("stage_number", 0))
			)
			CAMPAIGN_STAGES = next_stages

	if snapshot.get("achievements", null) is Array and not (snapshot["achievements"] as Array).is_empty():
		var next_achs: Array[Dictionary] = []
		for raw_a in snapshot["achievements"]:
			if not (raw_a is Dictionary):
				continue
			var entry: Dictionary = {
				"id": str(raw_a.get("id", "")),
				"title": str(raw_a.get("title", "")),
				"description": str(raw_a.get("description", "")),
				"category": str(raw_a.get("category", "Campaign")),
				"target": maxi(1, int(raw_a.get("target_value", raw_a.get("target", 1)))),
				"color": _parse_color(raw_a.get("color_hex", raw_a.get("color", Color(0.4, 0.72, 0.65))), Color(0.4, 0.72, 0.65)),
			}
			if bool(raw_a.get("is_secret", raw_a.get("secret", false))):
				entry["secret"] = true
			var ttype := str(raw_a.get("tracking_type", ""))
			var tkey := str(raw_a.get("tracking_key", ""))
			if ttype == "stat" and not tkey.is_empty():
				entry["stat_key"] = tkey
			elif ttype == "set" and not tkey.is_empty():
				entry["set_key"] = tkey
			elif raw_a.has("stat_key"):
				entry["stat_key"] = str(raw_a["stat_key"])
			elif raw_a.has("set_key"):
				entry["set_key"] = str(raw_a["set_key"])
			if not str(entry["id"]).is_empty():
				next_achs.append(entry)
		if not next_achs.is_empty():
			ACHIEVEMENTS = next_achs

	if snapshot.get("profile_titles", null) is Array and not (snapshot["profile_titles"] as Array).is_empty():
		var titles: Array[String] = []
		for raw_t in snapshot["profile_titles"]:
			var lbl := str(raw_t.get("label", "")) if raw_t is Dictionary else str(raw_t)
			lbl = lbl.strip_edges()
			if not lbl.is_empty() and not titles.has(lbl):
				titles.append(lbl)
		if not titles.is_empty():
			PROFILE_TITLES.assign(titles)

	if snapshot.get("profile_emblems", null) is Array and not (snapshot["profile_emblems"] as Array).is_empty():
		var order: Array[String] = []
		_remote_emblems.clear()
		for raw_e in snapshot["profile_emblems"]:
			if not (raw_e is Dictionary):
				continue
			var eid := str(raw_e.get("id", "")).strip_edges()
			if eid.is_empty():
				continue
			order.append(eid)
			_remote_emblems[eid] = {
				"id": eid,
				"label": str(raw_e.get("label", eid)),
				"icon": str(raw_e.get("fallback_res_path", ElementDataRef.DEFAULT_ICON)),
				"icon_asset_key": str(raw_e.get("icon_asset_key", "")),
				"color": _parse_color(raw_e.get("color_hex", Color(0.4, 0.72, 0.65)), Color(0.4, 0.72, 0.65)),
			}
		if not order.is_empty():
			PROFILE_EMBLEM_ORDER.assign(order)

	_rebuild_indexes()


func get_player_base_stats() -> Dictionary:
	return player_base_stats


func get_golem_config(golem_id: String) -> Dictionary:
	return golem_configs.get(golem_id, {})


func get_weapon_by_id(weapon_id: String) -> Dictionary:
	if weapon_id.is_empty():
		return {}
	if _weapon_index.is_empty():
		_rebuild_indexes()
	return _weapon_index.get(weapon_id, {})


func get_achievement_by_id(ach_id: String) -> Dictionary:
	if ach_id.is_empty():
		return {}
	if _ach_index.is_empty():
		_rebuild_indexes()
	return _ach_index.get(ach_id, {})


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
	var chem_class: String = str(weapon_data.get("chem_class", ""))
	var matchups: Dictionary = ELEMENT_MATCHUPS.get(chem_class, {})
	var mult: float = float(matchups.get(golem_element, 1.0)) * float(weapon_data.get("base_damage_mult", 1.0))

	var eff_tag := ""
	if mult >= 1.25:
		eff_tag = "EFEKTIF!"
	elif mult <= 0.85:
		eff_tag = "TAHAN"

	var result := {
		"multiplier": mult,
		"effectiveness_tag": eff_tag,
		"reaction_name": "",
		"reaction_bonus": 0.0,
		"reaction_aoe": 0.0,
		"reaction_stagger": false,
		"reaction_color": weapon_data.get("color", Color.WHITE),
		"apply_status": weapon_data.get("status_effect", ""),
		"status_duration": float(weapon_data.get("status_duration", 0.0)),
		"status_dps": float(weapon_data.get("status_dps", 0.0)),
		"consumed_status": false,
	}

	if not current_status.is_empty() and not chem_class.is_empty():
		for rx in CHAIN_REACTIONS:
			if rx["primer"] == current_status and rx["incoming"] == chem_class:
				result["reaction_name"] = rx["name"]
				result["reaction_bonus"] = float(rx["bonus"])
				result["multiplier"] = mult * float(rx["mult"])
				result["reaction_aoe"] = float(rx["aoe"])
				result["reaction_stagger"] = bool(rx["stagger"])
				result["reaction_color"] = rx["color"]
				result["consumed_status"] = true
				result["apply_status"] = rx["keep_status"]
				if rx["keep_status"] == "":
					result["status_duration"] = 0.0
					result["status_dps"] = 0.0
				break

	return result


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


func _reset_creative_memory() -> void:
	creative_best_time = 0.0
	creative_best_kills = 0
	creative_highest_tier = 1


func record_creative_survival(duration_sec: float, kills: int, highest_tier: int = 1) -> Dictionary:
	var clean_time := maxf(0.1, duration_sec)
	var clean_kills := maxi(0, kills)
	var clean_tier := maxi(1, highest_tier)
	var is_new_best := clean_time > creative_best_time
	if is_new_best:
		creative_best_time = clean_time
	if clean_kills > creative_best_kills:
		creative_best_kills = clean_kills
	if clean_tier > creative_highest_tier:
		creative_highest_tier = clean_tier
	save_campaign_progress()
	return {
		"is_new_best_time": is_new_best,
		"best_time": creative_best_time,
		"best_kills": creative_best_kills,
		"highest_tier": creative_highest_tier,
	}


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


func get_emblem_info(emblem_id: String) -> Dictionary:
	if _remote_emblems.has(emblem_id):
		return _remote_emblems[emblem_id]
	if emblem_id == DEFAULT_EMBLEM_ID or not PROFILE_EMBLEM_ORDER.has(emblem_id):
		return {
			"id": DEFAULT_EMBLEM_ID,
			"label": "Labu Alkimia",
			"icon": "res://assets/ui/campaign/elements/alchemy_flask.svg",
			"icon_asset_key": "emblem/flask/icon",
			"color": Color(0.40, 0.72, 0.65),
		}
	var info: Dictionary = ElementDataRef.get_info(emblem_id)
	return {
		"id": emblem_id,
		"label": str(info.get("name", emblem_id)),
		"icon": str(info.get("icon", ElementDataRef.DEFAULT_ICON)),
		"icon_asset_key": str(info.get("icon_asset_key", "element/%s/icon" % emblem_id)),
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
	var was_new := not has_player_profile()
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
	if _can_sync_remote():
		sync_profile_to_server(was_new)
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
	var ach := get_achievement_by_id(ach_id)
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
	var ach := get_achievement_by_id(ach_id)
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
	_suppress_remote_sync = true
	save_campaign_progress()
	_suppress_remote_sync = false
	if _can_sync_remote():
		reset_remote_progress()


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
	cfg.set_value("creative", "best_survival_sec", creative_best_time)
	cfg.set_value("creative", "best_kills", creative_best_kills)
	cfg.set_value("creative", "highest_tier", creative_highest_tier)
	if has_player_profile():
		cfg.set_value("profile", "id", str(player_profile.get("id", "")))
		cfg.set_value("profile", "name", str(player_profile.get("name", "")))
		cfg.set_value("profile", "emblem", get_player_emblem_id())
		cfg.set_value("profile", "title", get_player_title())
		cfg.set_value("profile", "created_at", int(player_profile.get("created_at", 0)))
		cfg.set_value("profile", "updated_at", int(player_profile.get("updated_at", 0)))
	cfg.save(save_path)
	if not _suppress_remote_sync and _can_sync_remote():
		_schedule_progress_sync()


# ---------- Sinkronisasi CRUD Player ke Backend API (GET, POST, PATCH/PUT, DELETE) ----------

func _get_api_client(api_node: Node = null) -> Node:
	if api_node != null:
		return api_node
	if is_inside_tree():
		return get_node_or_null("/root/ApiClient")
	return null


func _can_sync_remote(api_node: Node = null) -> bool:
	if not online_sync_enabled or not persistence_enabled:
		return false
	var api := _get_api_client(api_node)
	return api != null and bool(api.get("online_enabled")) and api.is_inside_tree()


func _schedule_progress_sync() -> void:
	if _sync_debounce_queued or not has_player_profile():
		return
	var api := _get_api_client()
	if api == null or not bool(api.get("online_enabled")):
		return
	_sync_debounce_queued = true
	call_deferred("_flush_debounced_progress_sync")


func _flush_debounced_progress_sync() -> void:
	_sync_debounce_queued = false
	if _can_sync_remote() and has_player_profile():
		sync_progress_to_server()


func build_progress_payload(device_profile: String = "desktop") -> Dictionary:
	return {
		"campaign": {
			"highest_unlocked_stage": highest_unlocked_stage,
			"cleared_stages": cleared_stages.duplicate(),
			"stage_best_times": stage_best_times.duplicate(),
			"unlocked_elements": unlocked_elements.duplicate(),
		},
		"creative": {
			"best_survival_sec": creative_best_time,
			"best_kills": creative_best_kills,
			"highest_tier": creative_highest_tier,
		},
		"loadout": {
			"slot_0_weapon_id": get_slot_weapon_id(0),
			"slot_1_weapon_id": get_slot_weapon_id(1) if not get_slot_weapon_id(1).is_empty() else null,
			"active_slot": active_slot,
		},
		"achievements": {
			"unlocked": unlocked_achievements.duplicate(),
			"stats": achievement_stats.duplicate(),
			"sets": achievement_sets.duplicate(true),
		},
		"settings": {
			"device_profile": device_profile,
			"master_volume": master_volume,
			"mouse_sensitivity": mouse_sensitivity,
			"touch_controls_mode": touch_controls_mode,
			"hud_layout": hud_layout.duplicate(true),
		},
	}


func apply_server_player_state(payload: Dictionary) -> void:
	if payload.is_empty():
		return
	_suppress_remote_sync = true
	var local_ahead := false

	var p_data: Variant = payload.get("player", null)
	if p_data is Dictionary:
		var pname := sanitize_player_name(str(p_data.get("display_name", p_data.get("name", ""))))
		if validate_player_name(pname).is_empty():
			var emb := str(p_data.get("emblem_id", p_data.get("emblem", DEFAULT_EMBLEM_ID)))
			if not PROFILE_EMBLEM_ORDER.has(emb):
				emb = DEFAULT_EMBLEM_ID
			var ttl := str(p_data.get("title", DEFAULT_PROFILE_TITLE))
			if not PROFILE_TITLES.has(ttl):
				ttl = DEFAULT_PROFILE_TITLE
			var now := int(Time.get_unix_time_from_system())
			player_profile = {
				"id": str(p_data.get("id", player_profile.get("id", ""))),
				"name": pname,
				"emblem": emb,
				"title": ttl,
				"created_at": int(p_data.get("created_at", now)),
				"updated_at": int(p_data.get("updated_at", now)),
			}

	var camp: Variant = payload.get("campaign", null)
	if camp is Dictionary:
		var srv_highest := clampi(int(camp.get("highest_unlocked_stage", 0)), 0, maxi(0, CAMPAIGN_STAGES.size() - 1))
		if highest_unlocked_stage > srv_highest:
			local_ahead = true
		highest_unlocked_stage = maxi(highest_unlocked_stage, srv_highest)

		if camp.get("cleared_stages", null) is Dictionary:
			var srv_cleared: Dictionary = camp["cleared_stages"]
			for sid in cleared_stages:
				if bool(cleared_stages[sid]) and not bool(srv_cleared.get(sid, false)):
					local_ahead = true
			for sid in srv_cleared:
				if bool(srv_cleared[sid]):
					cleared_stages[str(sid)] = true

		if camp.get("stage_best_times", null) is Dictionary:
			var srv_times: Dictionary = camp["stage_best_times"]
			for sid in stage_best_times:
				var loc_t := float(stage_best_times[sid])
				if loc_t > 0.0 and (not srv_times.has(sid) or loc_t + 0.05 < float(srv_times[sid])):
					local_ahead = true
			for sid in srv_times:
				var st_key := str(sid)
				var srv_t := float(srv_times[sid])
				if srv_t <= 0.0:
					continue
				if not stage_best_times.has(st_key) or srv_t < float(stage_best_times[st_key]):
					stage_best_times[st_key] = srv_t

		if camp.get("unlocked_elements", null) is Array:
			var srv_el_set := {}
			var next_els: Array[String] = []
			for el in STARTER_ELEMENTS:
				if not next_els.has(el):
					next_els.append(el)
			for el in camp["unlocked_elements"]:
				var sym := str(el).strip_edges()
				if not sym.is_empty():
					srv_el_set[sym] = true
					if not next_els.has(sym):
						next_els.append(sym)
			for el in unlocked_elements:
				var sym := str(el).strip_edges()
				if not sym.is_empty():
					if not srv_el_set.has(sym):
						local_ahead = true
					if not next_els.has(sym):
						next_els.append(sym)
			unlocked_elements.assign(next_els)

	var crv: Variant = payload.get("creative", null)
	if crv is Dictionary:
		var srv_crv_time := maxf(0.0, float(crv.get("best_survival_sec", 0.0)))
		var srv_crv_kills := maxi(0, int(crv.get("best_kills", 0)))
		var srv_crv_tier := maxi(1, int(crv.get("highest_tier", 1)))
		if creative_best_time > srv_crv_time + 0.05 or creative_best_kills > srv_crv_kills or creative_highest_tier > srv_crv_tier:
			local_ahead = true
		creative_best_time = maxf(creative_best_time, srv_crv_time)
		creative_best_kills = maxi(creative_best_kills, srv_crv_kills)
		creative_highest_tier = maxi(creative_highest_tier, srv_crv_tier)

	var ld: Variant = payload.get("loadout", null)
	if ld is Dictionary:
		var s0 := str(ld.get("slot_0_weapon_id", get_slot_weapon_id(0)))
		var s1 := str(ld.get("slot_1_weapon_id", ""))
		if not s0.is_empty():
			loadout_weapons.assign([s0, s1])
			active_slot = clampi(int(ld.get("active_slot", 0)), 0, 1)
			if active_slot == 1 and loadout_weapons[1].is_empty():
				active_slot = 0
			selected_weapon_id = loadout_weapons[active_slot]

	var ach: Variant = payload.get("achievements", null)
	if ach is Dictionary:
		if ach.get("unlocked", null) is Dictionary:
			var srv_ach: Dictionary = ach["unlocked"]
			for aid in unlocked_achievements:
				if not srv_ach.has(aid):
					local_ahead = true
			for aid in srv_ach:
				var key := str(aid)
				if get_achievement_by_id(key).is_empty():
					continue
				var srv_ts := int(srv_ach[aid])
				if not unlocked_achievements.has(key):
					unlocked_achievements[key] = srv_ts
				elif srv_ts > 0 and (int(unlocked_achievements[key]) <= 0 or srv_ts < int(unlocked_achievements[key])):
					unlocked_achievements[key] = srv_ts

		if ach.get("stats", null) is Dictionary:
			var srv_stats: Dictionary = ach["stats"]
			for sk in achievement_stats:
				if int(achievement_stats[sk]) > int(srv_stats.get(sk, 0)):
					local_ahead = true
			for sk in srv_stats:
				var key := str(sk)
				achievement_stats[key] = maxi(int(achievement_stats.get(key, 0)), maxi(0, int(srv_stats[sk])))

		if ach.get("sets", null) is Dictionary:
			var srv_sets: Dictionary = ach["sets"]
			for set_k in achievement_sets:
				var loc_arr = achievement_sets[set_k]
				var srv_arr = srv_sets.get(set_k, [])
				if loc_arr is Array:
					for v in loc_arr:
						if not (srv_arr is Array) or not srv_arr.has(v):
							local_ahead = true
			for set_k in srv_sets:
				var arr = srv_sets[set_k]
				if arr is Array:
					var merged: Array = []
					var existing_arr = achievement_sets.get(str(set_k), [])
					if existing_arr is Array:
						for ev in existing_arr:
							var es := str(ev)
							if not es.is_empty() and not merged.has(es):
								merged.append(es)
					for v in arr:
						var s := str(v)
						if not s.is_empty() and not merged.has(s):
							merged.append(s)
					achievement_sets[str(set_k)] = merged

	var stg: Variant = payload.get("settings", null)
	if stg is Dictionary:
		if stg.has("master_volume"):
			apply_master_volume(float(stg["master_volume"]))
		if stg.has("mouse_sensitivity"):
			mouse_sensitivity = clampf(float(stg["mouse_sensitivity"]), 0.0005, 0.02)
		if stg.has("touch_controls_mode"):
			touch_controls_mode = clampi(int(stg["touch_controls_mode"]), TouchMode.AUTO, TouchMode.OFF)
		if stg.has("hud_layout"):
			var srv_hud := _sanitize_hud_layout(stg["hud_layout"])
			if not srv_hud.is_empty():
				hud_layout = srv_hud

	_local_ahead_after_pull = local_ahead
	sanitize_loadout_for_unlocks()
	save_campaign_progress()
	_suppress_remote_sync = false
	profile_changed.emit(player_profile.duplicate())


func sync_player_from_server(api_node: Node = null) -> Dictionary:
	var api := _get_api_client(api_node)
	if api == null or not api.has_session():
		return {"ok": false, "error": "no_session"}
	var res: Dictionary = await api.get_json("/players/%s" % str(api.get("player_id")).uri_encode())
	if bool(res.get("ok", false)) and res.get("data", null) is Dictionary:
		apply_server_player_state(res["data"])
		if _local_ahead_after_pull:
			_local_ahead_after_pull = false
			await sync_progress_to_server(api)
	return res


func sync_profile_to_server(is_create: bool = false, api_node: Node = null) -> Dictionary:
	var api := _get_api_client(api_node)
	if api == null or not has_player_profile():
		return {"ok": false, "error": "no_profile_or_api"}

	if is_create or not api.has_session():
		if _session_register_in_flight:
			return {"ok": false, "status": 0, "error": "register_in_flight"}
		_session_register_in_flight = true
		var create_body := {
			"device_id": api.ensure_device_id(),
			"display_name": get_player_name(),
			"emblem_id": get_player_emblem_id(),
			"title": get_player_title(),
		}
		var res: Dictionary = await api.post_json("/players", create_body)
		_session_register_in_flight = false
		if bool(res.get("ok", false)) and res.get("data", null) is Dictionary:
			var data: Dictionary = res["data"]
			var tok := str(data.get("access_token", ""))
			var p_obj: Variant = data.get("player", {})
			var pid := str(p_obj.get("id", "")) if p_obj is Dictionary else str(data.get("id", ""))
			if not pid.is_empty() and not tok.is_empty():
				api.set_session(pid, tok)
				player_profile["id"] = pid
				_suppress_remote_sync = true
				save_campaign_progress()
				_suppress_remote_sync = false
				await sync_progress_to_server(api)
		return res

	var pid_str := str(api.get("player_id"))
	var patch_path := "/players/%s" % pid_str.uri_encode()
	var patch_body := {
		"display_name": get_player_name(),
		"emblem_id": get_player_emblem_id(),
		"title": get_player_title(),
	}
	var patch_res: Dictionary = await api.patch_json(patch_path, patch_body)
	if not bool(patch_res.get("ok", false)) and int(patch_res.get("status", 0)) == 0:
		api.enqueue_sync("PATCH", patch_path, patch_body, "profile_patch")
	return patch_res


func sync_progress_to_server(api_node: Node = null) -> Dictionary:
	var api := _get_api_client(api_node)
	if api == null:
		return {"ok": false, "error": "no_api"}
	if not api.has_session():
		if has_player_profile() and bool(api.get("online_enabled")):
			return await ensure_session_and_sync(api)
		return {"ok": false, "error": "no_session"}
	var pid_str := str(api.get("player_id"))
	var path := "/players/%s/progress" % pid_str.uri_encode()
	var body := build_progress_payload(api.get_device_profile())
	var res: Dictionary = await api.put_json(path, body)
	if not bool(res.get("ok", false)) and int(res.get("status", 0)) == 0:
		api.enqueue_sync("PUT", path, body, "progress_put")
	return res


func report_battle_run(run_data: Dictionary, api_node: Node = null) -> Dictionary:
	var api := _get_api_client(api_node)
	if api == null:
		return {"ok": false, "error": "no_api"}
	if not api.has_session():
		if has_player_profile() and bool(api.get("online_enabled")):
			await ensure_session_and_sync(api)
		if not api.has_session():
			return {"ok": false, "error": "no_session"}
	var pid_str := str(api.get("player_id"))
	var path := "/players/%s/battle-runs" % pid_str.uri_encode()
	var body := {
		"mode": str(run_data.get("mode", "campaign" if is_campaign_mode() else "creative")),
		"stage_id": run_data.get("stage_id", null),
		"result": str(run_data.get("result", "victory")),
		"duration_sec": maxf(0.0, float(run_data.get("duration_sec", 0.0))),
		"damage_taken_count": maxi(0, int(run_data.get("damage_taken_count", 0))),
		"enemies_defeated": maxi(0, int(run_data.get("enemies_defeated", 0))),
		"total_enemies": maxi(0, int(run_data.get("total_enemies", 0))),
		"slot_0_weapon_id": get_slot_weapon_id(0),
		"slot_1_weapon_id": get_slot_weapon_id(1) if not get_slot_weapon_id(1).is_empty() else null,
	}
	var res: Dictionary = await api.post_json(path, body)
	if not bool(res.get("ok", false)) and int(res.get("status", 0)) == 0:
		api.enqueue_sync("POST", path, body)
	return res


func reset_remote_progress(api_node: Node = null) -> Dictionary:
	var api := _get_api_client(api_node)
	if api == null or not api.has_session():
		return {"ok": false, "error": "no_session"}
	var pid_str := str(api.get("player_id"))
	var path := "/players/%s/progress" % pid_str.uri_encode()
	var res: Dictionary = await api.delete_json(path)
	if not bool(res.get("ok", false)) and int(res.get("status", 0)) == 0:
		api.enqueue_sync("DELETE", path, null, "progress_reset")
	return res


func delete_player_profile(api_node: Node = null) -> Dictionary:
	var api := _get_api_client(api_node)
	var res := {"ok": true, "status": 200, "data": null, "error": ""}
	if api != null and api.has_session() and bool(api.get("online_enabled")) and api.is_inside_tree():
		var pid_str := str(api.get("player_id"))
		res = await api.delete_json("/players/%s" % pid_str.uri_encode())
		api.clear_sync_queue()
		api.clear_session(true)
	elif api != null:
		api.clear_sync_queue()
		api.clear_session(true)

	_suppress_remote_sync = true
	_reset_progress_memory()
	_reset_achievements_memory()
	_reset_profile_memory()
	_reset_creative_memory()
	loadout_weapons.assign(["h2o_sword", ""])
	active_slot = 0
	selected_weapon_id = "h2o_sword"
	save_campaign_progress()
	_suppress_remote_sync = false
	profile_changed.emit({})
	return res


func ensure_session_and_sync(api_node: Node = null) -> Dictionary:
	var api := _get_api_client(api_node)
	if api == null or not bool(api.get("online_enabled")):
		return {"ok": false, "offline": true, "error": "offline"}
	if not has_player_profile():
		return {"ok": false, "offline": false, "error": "no_profile"}

	if not api.has_session():
		var reg_res: Dictionary = await sync_profile_to_server(true, api)
		if not bool(reg_res.get("ok", false)) or not api.has_session():
			return {"ok": false, "offline": int(reg_res.get("status", 0)) == 0, "error": str(reg_res.get("error", "register_failed"))}
		return {"ok": true, "offline": false, "registered": true}

	await api.flush_sync_queue()
	var sync_res: Dictionary = await sync_progress_to_server(api)
	return {
		"ok": bool(sync_res.get("ok", false)),
		"offline": int(sync_res.get("status", 0)) == 0,
		"registered": false,
		"error": str(sync_res.get("error", "")),
	}


func _load_leaderboard_cache_all() -> Dictionary:
	if not persistence_enabled or not FileAccess.file_exists(leaderboard_cache_path):
		return {}
	var f := FileAccess.open(leaderboard_cache_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}


func _save_leaderboard_cache_stage(stage_id: String, entries: Array, my_entry: Dictionary, updated_at: int) -> void:
	if not persistence_enabled or stage_id.is_empty():
		return
	var all_cache := _load_leaderboard_cache_all()
	all_cache[stage_id] = {
		"stage_id": stage_id,
		"updated_at": updated_at,
		"entries": entries.duplicate(true),
		"my_entry": my_entry.duplicate(true),
	}
	var f := FileAccess.open(leaderboard_cache_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(all_cache))
	f.close()


func get_cached_leaderboard(stage_id: String) -> Dictionary:
	var all_cache := _load_leaderboard_cache_all()
	var raw = all_cache.get(stage_id, {})
	if raw is Dictionary:
		return raw
	return {}


func _get_local_leaderboard_best(stage_id: String) -> float:
	if stage_id == "creative":
		return creative_best_time if creative_best_time > 0.0 else -1.0
	return float(stage_best_times.get(stage_id, -1.0))


func get_offline_leaderboard(stage_id: String) -> Dictionary:
	var local_best := _get_local_leaderboard_best(stage_id)
	var cached := get_cached_leaderboard(stage_id)
	var cached_entries: Array = cached.get("entries", []) if cached.get("entries", null) is Array else []
	var cached_me: Dictionary = cached.get("my_entry", {}) if cached.get("my_entry", null) is Dictionary else {}
	return {
		"ok": false,
		"offline": true,
		"stage_id": stage_id,
		"entries": cached_entries,
		"my_entry": cached_me,
		"local_best_time": local_best,
		"cached_at": int(cached.get("updated_at", 0)),
		"error": "offline",
	}


func fetch_leaderboard(stage_id: String, limit: int = 50, api_node: Node = null) -> Dictionary:
	var local_best := _get_local_leaderboard_best(stage_id)
	var api := _get_api_client(api_node)
	if api != null and bool(api.get("online_enabled")) and api.is_inside_tree():
		var path := "/leaderboards/%s?limit=%d" % [stage_id.uri_encode(), clampi(limit, 1, 100)]
		var res: Dictionary = await api.get_json(path)
		if bool(res.get("ok", false)) and res.get("data", null) is Dictionary:
			var data: Dictionary = res["data"]
			var entries: Array = data.get("entries", []) if data.get("entries", null) is Array else []
			var my_entry: Dictionary = data.get("my_entry", {}) if data.get("my_entry", null) is Dictionary else {}
			var updated_ts := int(data.get("updated_at", int(Time.get_unix_time_from_system())))
			_save_leaderboard_cache_stage(stage_id, entries, my_entry, updated_ts)
			return {
				"ok": true,
				"offline": false,
				"stage_id": stage_id,
				"entries": entries,
				"my_entry": my_entry,
				"local_best_time": local_best,
				"cached_at": updated_ts,
				"error": "",
			}

	return get_offline_leaderboard(stage_id)


func load_campaign_progress() -> void:
	_reset_progress_memory()
	_reset_achievements_memory()
	_reset_profile_memory()
	_reset_creative_memory()
	if not persistence_enabled or not FileAccess.file_exists(save_path):
		return
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return
	creative_best_time = maxf(0.0, float(cfg.get_value("creative", "best_survival_sec", 0.0)))
	creative_best_kills = maxi(0, int(cfg.get_value("creative", "best_kills", 0)))
	creative_highest_tier = maxi(1, int(cfg.get_value("creative", "highest_tier", 1)))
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
			if not get_achievement_by_id(key).is_empty():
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
