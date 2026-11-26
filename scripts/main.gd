extends Node3D
## Pengatur stage arena: menyaring Golem aktif dan menskalakan statistiknya sesuai stage Campaign.


func _ready() -> void:
	_configure_stage_enemies()


func _configure_stage_enemies() -> void:
	if not GameData.is_campaign_mode():
		return
	var stage := GameData.get_current_stage()
	var enemies_root := get_node_or_null("Enemies")
	if enemies_root == null:
		return

	var allowed: Array = stage.get("enemy_nodes", [])
	var hp_scale := float(stage.get("hp_scale", 1.0))
	var dmg_scale := float(stage.get("damage_scale", 1.0))

	for child in enemies_root.get_children():
		if not allowed.has(child.name):
			child.remove_from_group("enemies")
			enemies_root.remove_child(child)
			child.queue_free()
			continue
		if "max_health" in child:
			child.max_health = roundf(float(child.max_health) * hp_scale)
			child.current_health = child.max_health
		if "attack_damage" in child:
			child.attack_damage = roundf(float(child.attack_damage) * dmg_scale)
		if "special_attack_damage" in child:
			child.special_attack_damage = roundf(float(child.special_attack_damage) * dmg_scale)
		if child.has_method("_update_hp_display"):
			child._update_hp_display()

