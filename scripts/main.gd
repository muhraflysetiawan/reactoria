extends Node3D
## Pengatur stage arena: memuat Golem yang dibutuhkan stage aktif,
## serta mengelola respawn 10 detik dengan scaling HP & Damage pada mode Creative (Endless Survival).

signal golem_respawned(golem: Node3D, golem_key: String, tier: int)

const GOLEM_SPAWNS: Dictionary = {
	"GolemEarth": {"path": "res://scenes/golem_earth.tscn", "pos": Vector3(18.0, 0.4, 12.0)},
	"GolemLava": {"path": "res://scenes/golem_lava.tscn", "pos": Vector3(-18.0, 0.4, 10.0)},
	"GolemIce": {"path": "res://scenes/golem_ice.tscn", "pos": Vector3(0.0, 0.5, 25.0)},
	"GolemLightning": {"path": "res://scenes/golem_lightning.tscn", "pos": Vector3(-15.0, 0.5, -15.0)},
	"GolemWind": {"path": "res://scenes/golem_wind.tscn", "pos": Vector3(14.0, 0.4, -12.0)},
}

const DEFAULT_SPAWN_ORDER: Array[String] = [
	"GolemEarth", "GolemLava", "GolemIce", "GolemLightning", "GolemWind"
]

const CREATIVE_RESPAWN_DELAY_SEC: float = 10.0
const CREATIVE_HP_GROWTH: float = 1.35
const CREATIVE_HP_MAX_MULT: float = 10.0
const CREATIVE_DMG_STEP: float = 0.10
const CREATIVE_DMG_MAX_MULT: float = 2.5

var _respawn_counts: Dictionary = {}
var _survival_ended: bool = false


static func get_creative_scales(respawn_count: int) -> Dictionary:
	var n := maxi(0, respawn_count)
	var hp_mult := minf(CREATIVE_HP_MAX_MULT, pow(CREATIVE_HP_GROWTH, float(n)))
	var dmg_mult := minf(CREATIVE_DMG_MAX_MULT, 1.0 + float(n) * CREATIVE_DMG_STEP)
	return {
		"tier": n + 1,
		"hp_scale": hp_mult,
		"damage_scale": dmg_mult,
	}


func _ready() -> void:
	_configure_stage_enemies()
	if not GameData.is_campaign_mode():
		var player_node := get_tree().get_first_node_in_group("player")
		if player_node != null and player_node.has_signal("died"):
			player_node.died.connect(func(): _survival_ended = true)


func _configure_stage_enemies() -> void:
	var enemies_root := get_node_or_null("Enemies")
	if enemies_root == null:
		return

	var is_camp := GameData.is_campaign_mode()
	var stage := GameData.get_current_stage() if is_camp else {}
	var allowed: Array = stage.get("enemy_nodes", DEFAULT_SPAWN_ORDER) if is_camp else DEFAULT_SPAWN_ORDER
	var hp_scale := float(stage.get("hp_scale", 1.0)) if is_camp else 1.0
	var dmg_scale := float(stage.get("damage_scale", 1.0)) if is_camp else 1.0

	_respawn_counts.clear()
	for golem_key in allowed:
		var key := str(golem_key)
		_respawn_counts[key] = 0
		_spawn_golem(enemies_root, key, hp_scale, dmg_scale, 1, not is_camp)


func _spawn_golem(enemies_root: Node, key: String, hp_scale: float, dmg_scale: float, tier: int, bind_respawn: bool) -> Node3D:
	if not GOLEM_SPAWNS.has(key):
		return null
	var spec: Dictionary = GOLEM_SPAWNS[key]
	var remote_cfg: Dictionary = GameData.get_golem_config(key)
	var scene_path := str(remote_cfg.get("fallback_scene_path", spec["path"]))
	if scene_path.is_empty():
		scene_path = str(spec["path"])
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null

	var golem := packed.instantiate() as Node3D
	golem.name = key if tier <= 1 else ("%s_Lv%d" % [key, tier])
	if remote_cfg.has("spawn_x") and remote_cfg.has("spawn_y") and remote_cfg.has("spawn_z"):
		golem.position = Vector3(float(remote_cfg["spawn_x"]), float(remote_cfg["spawn_y"]), float(remote_cfg["spawn_z"]))
	else:
		golem.position = spec["pos"]
	_apply_remote_golem_config(golem, remote_cfg)
	if tier > 1 and "golem_title" in golem:
		golem.golem_title = "%s Lv.%d" % [str(golem.golem_title), tier]
	if "max_health" in golem:
		golem.max_health = roundf(float(golem.max_health) * hp_scale)
		golem.current_health = golem.max_health
	if "attack_damage" in golem:
		golem.attack_damage = roundf(float(golem.attack_damage) * dmg_scale)
	if "special_attack_damage" in golem:
		golem.special_attack_damage = roundf(float(golem.special_attack_damage) * dmg_scale)

	enemies_root.add_child(golem)
	if golem.has_method("_update_hp_display"):
		golem._update_hp_display()
	if bind_respawn and golem.has_signal("died"):
		golem.died.connect(_on_creative_golem_died.bind(key))
	return golem


func _on_creative_golem_died(_dead_golem: Node, key: String) -> void:
	if _survival_ended or GameData.is_campaign_mode() or not is_inside_tree():
		return
	var next_count := int(_respawn_counts.get(key, 0)) + 1
	_respawn_counts[key] = next_count
	get_tree().create_timer(CREATIVE_RESPAWN_DELAY_SEC, false).timeout.connect(
		_respawn_creative_golem.bind(key, next_count)
	)


func _respawn_creative_golem(key: String, respawn_count: int) -> void:
	if _survival_ended or GameData.is_campaign_mode() or not is_inside_tree():
		return
	var enemies_root := get_node_or_null("Enemies")
	if enemies_root == null:
		return
	var sc := get_creative_scales(respawn_count)
	var tier := int(sc["tier"])
	var golem := _spawn_golem(enemies_root, key, float(sc["hp_scale"]), float(sc["damage_scale"]), tier, true)
	if golem == null:
		return
	var col: Color = golem.get("element_color") if "element_color" in golem else Color(0.4, 0.72, 0.65)
	var fx_pos := golem.global_position + Vector3(0.0, 1.8, 0.0)
	GameData.spawn_spark_burst(self, fx_pos, col, 16, 0.45, 0.06, 2.0, 5.2, -3.5)
	GameData.spawn_floating_text(self, fx_pos + Vector3(0.0, 0.9, 0.0), "%s Bangkit!" % str(golem.get("golem_title")), col.lightened(0.2), 1.05)
	golem_respawned.emit(golem, key, tier)


func _apply_remote_golem_config(golem: Node3D, cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	if cfg.has("title") and "golem_title" in golem:
		golem.golem_title = str(cfg["title"])
	if cfg.has("element_color_hex") and "element_color" in golem:
		var hex := str(cfg["element_color_hex"]).strip_edges()
		if Color.html_is_valid(hex):
			golem.element_color = Color.html(hex)
	for prop: String in [
		"max_health", "attack_damage", "attack_cooldown", "attack_range",
		"detection_range", "patrol_range", "special_attack_damage",
		"special_attack_cooldown", "special_attack_range",
		"walk_speed", "chase_speed", "rotation_speed",
	]:
		if cfg.has(prop) and prop in golem:
			golem.set(prop, float(cfg[prop]))
