extends Node3D
## Pengatur stage arena: hanya memuat dan menginstansiasi Golem yang dibutuhkan stage aktif
## sehingga Golem yang tidak bertarung tidak memakan waktu loading maupun RAM/VRAM.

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


func _ready() -> void:
	_configure_stage_enemies()


func _configure_stage_enemies() -> void:
	var enemies_root := get_node_or_null("Enemies")
	if enemies_root == null:
		return

	var is_camp := GameData.is_campaign_mode()
	var stage := GameData.get_current_stage() if is_camp else {}
	var allowed: Array = stage.get("enemy_nodes", DEFAULT_SPAWN_ORDER) if is_camp else DEFAULT_SPAWN_ORDER
	var hp_scale := float(stage.get("hp_scale", 1.0)) if is_camp else 1.0
	var dmg_scale := float(stage.get("damage_scale", 1.0)) if is_camp else 1.0

	for golem_key in allowed:
		var key := str(golem_key)
		if not GOLEM_SPAWNS.has(key):
			continue
		var spec: Dictionary = GOLEM_SPAWNS[key]
		var packed := load(spec["path"]) as PackedScene
		if packed == null:
			continue
		var golem := packed.instantiate() as Node3D
		golem.name = key
		golem.position = spec["pos"]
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
