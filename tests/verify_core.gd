extends SceneTree
## Minimal headless self-check for Reactoria core chemistry, progression, and asset references.
## Run: Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . --script res://tests/verify_core.gd

func _init() -> void:
	var wd_script := preload("res://scripts/weapon_data.gd")
	var el_script := preload("res://scripts/element_data.gd")
	var gd = wd_script.new()
	gd.persistence_enabled = false

	# 1. Weapon lookup & asset path integrity
	assert(gd.WEAPONS.size() == 8, "Expected 8 weapons")
	for w in gd.WEAPONS:
		assert(FileAccess.file_exists(w["scene_path"]), "Missing weapon scene: %s" % w["scene_path"])
		for sp in w.get("sounds", []):
			assert(FileAccess.file_exists(sp), "Missing weapon sound: %s" % sp)
		for dict_key in ["bow_sounds", "gun_sounds"]:
			if w.has(dict_key):
				for sk in w[dict_key]:
					assert(FileAccess.file_exists(w[dict_key][sk]), "Missing sound %s: %s" % [sk, w[dict_key][sk]])
		for el in w.get("elements", []):
			var info: Dictionary = el_script.get_info(el)
			assert(FileAccess.file_exists(info["icon"]), "Missing element icon: %s" % info["icon"])

	# 2. Matchup & chain reaction evaluation
	var hcl: Dictionary = gd.get_weapon_by_id("hcl_gun")
	var naoh: Dictionary = gd.get_weapon_by_id("naoh_spear")
	var c3h8: Dictionary = gd.get_weapon_by_id("c3h8_hammer")

	var hit_earth: Dictionary = gd.evaluate_hit(hcl, 0, "") # 0 = EARTH
	assert(is_equal_approx(float(hit_earth["multiplier"]), 1.6))
	assert(hit_earth["effectiveness_tag"] == "EFEKTIF!")
	assert(hit_earth["apply_status"] == "acid")

	var rx_neut: Dictionary = gd.evaluate_hit(naoh, 0, "acid")
	assert(rx_neut["reaction_name"] == "NETRALISASI!")
	assert(bool(rx_neut["consumed_status"]) == true)
	assert(bool(rx_neut["reaction_stagger"]) == true)

	var rx_det: Dictionary = gd.evaluate_hit(c3h8, 1, "burn") # 1 = ICE
	assert(rx_det["reaction_name"] == "DETONASI!")
	assert(float(rx_det["reaction_aoe"]) > 0.0)

	# 3. Campaign unlock & loadout sanitization
	gd.current_stage_index = 0
	gd.reset_campaign_progress()
	assert(gd.is_weapon_unlocked(gd.get_weapon_by_id("h2o_sword")) == true)
	assert(gd.is_weapon_unlocked(hcl) == false)
	gd.loadout_weapons.assign(["hcl_gun", ""])
	gd.sanitize_loadout_for_unlocks()
	assert(gd.loadout_weapons[0] == "h2o_sword")

	# 4. Persistence round-trip on temp file
	gd.persistence_enabled = true
	gd.save_path = "user://_verify_core_tmp.cfg"
	gd.master_volume = 0.7
	gd.mouse_sensitivity = 0.0045
	gd.set_loadout("h2o_sword", "mgo_hammer")

	var gd2 = wd_script.new()
	gd2.persistence_enabled = true
	gd2.save_path = "user://_verify_core_tmp.cfg"
	gd2.load_campaign_progress()
	assert(absf(gd2.master_volume - 0.7) < 0.001)
	assert(absf(gd2.mouse_sensitivity - 0.0045) < 0.0001)
	assert(gd2.loadout_weapons == ["h2o_sword", "mgo_hammer"])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_core_tmp.cfg"))

	gd.free()
	gd2.free()
	print("VERIFY_CORE_OK")
	quit(0)
