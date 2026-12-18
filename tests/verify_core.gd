extends SceneTree
## Headless self-check for Reactoria core chemistry, progression, asset integrity,
## and all A-F performance & architecture optimizations.
## Run: Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . --script res://tests/verify_core.gd

var _initialized := false


func _process(_delta: float) -> bool:
	if _initialized:
		return true
	_initialized = true
	_run_all_checks()
	return true


func _count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count_nodes(ch)
	return c


func _count_mesh_surfaces(n: Node) -> int:
	var s := 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		s += (n as MeshInstance3D).mesh.get_surface_count()
	for ch in n.get_children():
		s += _count_mesh_surfaces(ch)
	return s


func _collect_material_cull_counts(n: Node, counts: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat: Material = mi.get_surface_override_material(s)
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					if bm.cull_mode == BaseMaterial3D.CULL_BACK:
						counts["back"] = int(counts.get("back", 0)) + 1
					elif bm.cull_mode == BaseMaterial3D.CULL_DISABLED:
						counts["disabled"] = int(counts.get("disabled", 0)) + 1
						var names: Array = counts.get("disabled_names", [])
						if not names.has(bm.resource_name):
							names.append(bm.resource_name)
						counts["disabled_names"] = names
	for ch in n.get_children():
		_collect_material_cull_counts(ch, counts)


func _run_all_checks() -> void:
	var api_autoload := root.get_node_or_null("ApiClient")
	if api_autoload != null:
		api_autoload.online_enabled = false
		api_autoload.persistence_enabled = false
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

	var hit_earth: Dictionary = gd.evaluate_hit(hcl, 0, "")
	assert(is_equal_approx(float(hit_earth["multiplier"]), 1.6))
	assert(hit_earth["effectiveness_tag"] == "EFEKTIF!")
	assert(hit_earth["apply_status"] == "acid")

	var rx_neut: Dictionary = gd.evaluate_hit(naoh, 0, "acid")
	assert(rx_neut["reaction_name"] == "NETRALISASI!")
	assert(bool(rx_neut["consumed_status"]) == true)
	assert(bool(rx_neut["reaction_stagger"]) == true)

	var rx_det: Dictionary = gd.evaluate_hit(c3h8, 1, "burn")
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

	# 5. Arena chunked static batching, backface culling, & pre-baked Jolt collisions (F-04)
	var arena_scene := load("res://scenes/arena.tscn") as PackedScene
	var arena := arena_scene.instantiate()
	root.add_child(arena)
	var arena_nodes := _count_nodes(arena)
	var arena_surfaces := _count_mesh_surfaces(arena)
	var arena_model := arena.get_node("ArenaModel")
	var chunk_count := 0
	var bounded_chunks := 0
	var max_chunk_xz := 0.0
	for ch in arena_model.get_children():
		if ch is MeshInstance3D and ch.name.begins_with("ArenaChunk_"):
			chunk_count += 1
			var aabb := (ch as MeshInstance3D).get_aabb()
			var xz := maxf(aabb.size.x, aabb.size.z)
			max_chunk_xz = maxf(max_chunk_xz, xz)
			if xz < 85.0:
				bounded_chunks += 1
	var arena_cull := {}
	_collect_material_cull_counts(arena, arena_cull)
	assert(arena.generated_collision_count == 3, "Expected 3 prebaked StaticBody3D colliders, got %d" % arena.generated_collision_count)
	assert(chunk_count >= 8 and chunk_count <= 20, "Expected 8..20 spatial arena chunks for frustum culling, got %d" % chunk_count)
	assert(bounded_chunks >= chunk_count - 2, "Expected almost all chunks tightly bounded (<85m), got %d/%d (max=%.1fm)" % [bounded_chunks, chunk_count, max_chunk_xz])
	assert(arena_nodes <= 30, "Expected chunked arena <= 30 nodes (was 905), got %d" % arena_nodes)
	assert(arena_surfaces <= 110, "Expected chunked arena <= 110 surfaces across all chunks (was 492), got %d" % arena_surfaces)
	assert(int(arena_cull.get("back", 0)) > 0, "Expected solid arena surfaces to use CULL_BACK")
	for ds_name in arena_cull.get("disabled_names", []):
		var lower := str(ds_name).to_lower()
		assert(
			"grass_tuft" in lower or "canvas" in lower or "banner" in lower or "water" in lower,
			"Unexpected CULL_DISABLED arena material: %s" % ds_name
		)
	# Verify repaired outward winding & normal alignment on chunked arena meshes
	var aligned_faces := 0
	var misaligned_faces := 0
	var upward_ground_ok := 0
	var upward_ground_bad := 0
	var plaster_total_vol := 0.0
	var stone_total_vol := 0.0
	for ch in arena_model.get_children():
		if not (ch is MeshInstance3D and ch.name.begins_with("ArenaChunk_")):
			continue
		var am := (ch as MeshInstance3D).mesh as ArrayMesh
		for s in am.get_surface_count():
			var mat := am.surface_get_material(s)
			var mname := mat.resource_name if mat != null else ""
			var mdt := MeshDataTool.new()
			if mdt.create_from_surface(am, s) != OK:
				continue
			for f in mdt.get_face_count():
				var i0 := mdt.get_face_vertex(f, 0)
				var i1 := mdt.get_face_vertex(f, 1)
				var i2 := mdt.get_face_vertex(f, 2)
				var a := mdt.get_vertex(i0)
				var b := mdt.get_vertex(i1)
				var c := mdt.get_vertex(i2)
				var fn := (c - a).cross(b - a)
				if fn.length_squared() < 1e-10:
					continue
				var vn := (mdt.get_vertex_normal(i0) + mdt.get_vertex_normal(i1) + mdt.get_vertex_normal(i2))
				if fn.dot(vn) >= 0.0:
					aligned_faces += 1
				else:
					misaligned_faces += 1
				if mname == "M_Dirt" or mname == "M_Grass" or mname == "M_Grass_Light":
					if fn.y > 0.0:
						upward_ground_ok += 1
					else:
						upward_ground_bad += 1
				if mname == "M_Plaster":
					plaster_total_vol += a.dot(c.cross(b)) / 6.0
				elif mname == "M_Stone":
					stone_total_vol += a.dot(c.cross(b)) / 6.0
	assert(misaligned_faces == 0, "Expected 0 winding/normal mismatches in arena, got %d" % misaligned_faces)
	assert(upward_ground_bad == 0 and upward_ground_ok > 0, "Expected all terrain/path faces pointing +Y, got bad=%d" % upward_ground_bad)
	assert(plaster_total_vol > 0.0 and stone_total_vol > 0.0, "Expected positive outward volume for Plaster (%.1f) and Stone (%.1f)" % [plaster_total_vol, stone_total_vol])
	print("ARENA_CHUNK_CULL_OK: chunks=%d max_xz=%.1fm nodes=%d surfaces=%d colliders=%d cull_back=%d cull_disabled=%d (%s) aligned=%d ground_up=%d plaster_vol=%.1f stone_vol=%.1f" % [
		chunk_count, max_chunk_xz, arena_nodes, arena_surfaces, arena.generated_collision_count,
		int(arena_cull.get("back", 0)), int(arena_cull.get("disabled", 0)), str(arena_cull.get("disabled_names", [])),
		aligned_faces, upward_ground_ok, plaster_total_vol, stone_total_vol
	])
	root.remove_child(arena)
	arena.free()

	# 5b. Verify CULL_BACK on solid 3D character, golems, and weapons
	for model_path in [
		"res://scenes/player.tscn",
		"res://scenes/golem_earth.tscn",
		"res://scenes/golem_ice.tscn",
		"res://scenes/golem_lava.tscn",
		"res://scenes/golem_lightning.tscn",
		"res://scenes/golem_wind.tscn",
	]:
		var m_inst := (load(model_path) as PackedScene).instantiate()
		var mc := {}
		_collect_material_cull_counts(m_inst, mc)
		assert(int(mc.get("back", 0)) > 0 and int(mc.get("disabled", 0)) == 0,
			"Expected all solid materials in %s to use CULL_BACK, got %s" % [model_path, str(mc)])
		m_inst.free()

	# 6. Dynamic Stage 1 single-golem spawn, weapon 2-slot caching, idle process off, and VfxPool bounds
	var game_data_autoload := root.get_node("GameData")
	game_data_autoload.persistence_enabled = false
	game_data_autoload.current_stage_index = -1 # Creative mode unlocks all weapons for slot swap test
	game_data_autoload.set_loadout("hcl_gun", "naoh_spear")
	game_data_autoload.current_stage_index = 0 # Stage 1 (GolemEarth only), keep loadout directly for test
	game_data_autoload.loadout_weapons.assign(["hcl_gun", "naoh_spear"])
	game_data_autoload.active_slot = 0
	game_data_autoload.selected_weapon_id = "hcl_gun"

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main_inst := main_scene.instantiate()
	root.add_child(main_inst)

	var enemies_node := main_inst.get_node("Enemies")
	assert(enemies_node.get_child_count() == 1, "Stage 1 should spawn exactly 1 golem, got %d" % enemies_node.get_child_count())
	var earth_golem := enemies_node.get_child(0)
	assert(earth_golem.name == "GolemEarth", "Expected GolemEarth on Stage 1")
	assert(earth_golem.anim_player != null and earth_golem.anim_player.has_animation("Idle"), "GolemEarth animations intact")

	var player := main_inst.get_node("Player")
	assert(player._cached_weapons.size() == 2, "Expected both loadout slot weapons pre-cached")
	var gun_inst: Node3D = player._cached_weapons["hcl_gun"]["instance"]
	var spear_inst: Node3D = player._cached_weapons["naoh_spear"]["instance"]
	assert(gun_inst.visible == true and spear_inst.visible == false, "Slot 0 visible, Slot 1 hidden")
	assert(gun_inst.is_processing() == false and spear_inst.is_processing() == false, "Idle SwordWeapon _process disabled")

	var aura_mesh := (spear_inst.aura_particles.mesh as SphereMesh)
	assert(aura_mesh.radial_segments == 6 and aura_mesh.rings == 3, "Expected low-poly 6x3 particle SphereMesh")

	# Mid-combat weapon swap [Q] reuses exact same node instances without queue_free
	player._try_swap_weapon(-1)
	assert(is_instance_valid(gun_inst) and is_instance_valid(spear_inst), "Cached weapons preserved across swap")
	assert(gun_inst.visible == false and spear_inst.visible == true, "Swap toggled visibility cleanly")

	# Test shortcut [P] cycles through all 8 weapons cleanly and returns to original weapon
	assert(InputMap.has_action("cycle_test_weapon"), "Expected cycle_test_weapon action mapped to [P]")
	var seen_weapon_ids: Array[String] = []
	for _w_idx in game_data_autoload.WEAPONS.size():
		var p_ev := InputEventKey.new()
		p_ev.physical_keycode = KEY_P
		p_ev.pressed = true
		player._unhandled_input(p_ev)
		var cur_id: String = str(game_data_autoload.get_weapon_data().get("id", ""))
		assert(not seen_weapon_ids.has(cur_id), "Shortcut [P] repeated weapon early: %s" % cur_id)
		seen_weapon_ids.append(cur_id)
	assert(seen_weapon_ids.size() == game_data_autoload.WEAPONS.size(), "Shortcut [P] must visit all %d weapons" % game_data_autoload.WEAPONS.size())
	assert(str(game_data_autoload.get_weapon_data().get("id", "")) == "naoh_spear", "Full cycle returns to starting weapon")
	assert(is_instance_valid(spear_inst) and spear_inst.visible == true, "Starting weapon remains active after full [P] cycle")

	# Normal golem hits can be parried; special golem hits (can_parry = false) bypass parry
	var hp_before: float = player.current_health
	player.attack_cooldown_timer = 0.0
	player.perform_parry()
	assert(player.is_parrying == true, "Melee weapon enters parry state")
	earth_golem._apply_player_hit(player, 20.0, Vector3.ZERO)
	assert(is_equal_approx(player.current_health, hp_before), "Normal golem attack parried cleanly")
	assert(player.is_parrying == false, "Successful parry consumes parry state")

	player.attack_cooldown_timer = 0.0
	player.perform_parry()
	assert(player.is_parrying == true, "Re-entered parry state for special test")
	earth_golem._apply_player_hit(player, 36.0, Vector3.ZERO, false)
	assert(is_equal_approx(player.current_health, hp_before - 36.0), "Special golem attack bypasses parry")
	assert(player.is_parrying == false, "Unparryable hit breaks parry guard")

	# VfxPool bounded node count under stress
	for i in 30:
		game_data_autoload.spawn_spark_burst(main_inst, Vector3.ZERO, Color.CYAN)
		game_data_autoload.spawn_floating_text(main_inst, Vector3.UP, "99", Color.YELLOW, 1.2)
	var pool_node := main_inst.get_node("_CombatVfxPool")
	assert(pool_node != null and pool_node.get_child_count() == 40, "Expected fixed 40 pooled VFX nodes, got %d" % pool_node.get_child_count())

	# Inactive UI _process / _input checks
	var health_ui := main_inst.get_node("HUD/HealthBarUI")
	var battle_ov := main_inst.get_node("HUD/BattleOverlay")
	var settings_ui := battle_ov.get_node("SettingsPanel")
	assert(health_ui.is_processing() == false, "Idle HealthBarUI _process should be off")
	assert(settings_ui.is_processing_input() == false, "Hidden SettingsPanel _input should be off")

	# Combat game-feel checks: all 10 scenarios (miss, normal, heavy, critical, multi-hit, rapid hits, death in hit-stop, continuous combo, zero camera drift, transition/pause safety)
	var cf_script := preload("res://scripts/combat_feedback.gd")
	battle_ov._bind_arena_entities()
	game_data_autoload.reset_time_scale()
	battle_ov._hit_sparks.clear()
	battle_ov._impact_rem = 0.0
	player.shake_intensity = 0.0
	player._fov_punch = 0.0
	player._reset_camera_shake_offsets()
	player.set_process(false)
	assert(game_data_autoload.is_processing() == false and is_equal_approx(Engine.time_scale, 1.0), "Idle GameData time-scale _process off")
	assert(player.is_processing() == false, "Idle PlayerController _process off when not shaking")

	var cam_orig_pos: Vector3 = player.camera.position
	var arm_orig_pos: Vector3 = player.spring_arm.position

	# Switch player to melee spear (neutral 1.0x against Earth when status is empty) and position far away for Scenario 1
	if not player.current_weapon_type in ["sword", "hammer", "spear"]:
		player._try_swap_weapon(-1)
	earth_golem.active_status = ""
	earth_golem.status_timer = 0.0
	earth_golem.max_health = 2000.0
	earth_golem.current_health = 2000.0
	earth_golem._set_state(earth_golem.State.IDLE)

	# Scenario 1: Player attacks but misses -> zero hit-stop, zero spark, zero shake
	player.global_position = Vector3(0.0, 0.5, -30.0)
	earth_golem.global_position = Vector3(0.0, 0.5, 30.0)
	player._detect_sword_hits(45.0, 2.5, 1, false, 6.0)
	assert(is_equal_approx(Engine.time_scale, 1.0) and game_data_autoload._hitstop_rem == 0.0, "Scenario 1: Miss must not trigger hit-stop")
	assert(battle_ov._hit_sparks.is_empty(), "Scenario 1: Miss must not spawn hit spark")
	assert(is_equal_approx(player.shake_intensity, 0.0), "Scenario 1: Miss must not trigger screen shake")

	# Scenario 2: Normal hit (Combo 1) -> 2-4 frames (~0.048s), subtle shake, normal flash & stun
	player.global_position = Vector3(0.0, 0.5, 0.0)
	player.rotation = Vector3.ZERO # forward is -Z
	earth_golem.global_position = Vector3(0.0, 0.5, -1.6)
	player._detect_sword_hits(45.0, 2.8, 1, false, 6.0)
	assert(game_data_autoload._hitstop_rem >= 0.033 and game_data_autoload._hitstop_rem <= 0.067, "Scenario 2: Normal hit-stop within 2-4 frames @60fps")
	assert(is_equal_approx(Engine.time_scale, 0.01), "Scenario 2: Gameplay frozen at 0.01 scale")
	assert(battle_ov._hit_sparks.size() == 1 and int(battle_ov._hit_sparks[0]["tier"]) == cf_script.Tier.NORMAL, "Scenario 2: Normal directional spark spawned")
	assert(is_equal_approx(player.shake_intensity, 0.08), "Scenario 2: Normal subtle camera shake")
	assert(earth_golem.current_state == earth_golem.State.HIT and is_equal_approx(earth_golem.hit_stun_duration, 0.30), "Scenario 2: Normal hit stun applied")
	assert(earth_golem._body_meshes[0].material_override != null, "Scenario 2: Hit flash material override active")
	game_data_autoload.reset_time_scale()
	battle_ov._hit_sparks.clear()
	player.shake_intensity = 0.0

	# Scenario 3: Heavy attack (Combo 3) -> 4-7 frames (~0.085s), interrupts enemy attack + post-stun attack cooldown guard
	earth_golem._set_state(earth_golem.State.ATTACK)
	earth_golem.attack_timer = 0.0
	player._detect_sword_hits(75.0, 3.0, 3, true, 10.0)
	assert(game_data_autoload._hitstop_rem >= 0.066 and game_data_autoload._hitstop_rem <= 0.117, "Scenario 3: Heavy hit-stop within 4-7 frames @60fps")
	assert(battle_ov._hit_sparks.size() == 1 and int(battle_ov._hit_sparks[0]["tier"]) == cf_script.Tier.HEAVY, "Scenario 3: Heavy spark spawned")
	assert(is_equal_approx(player.shake_intensity, 0.135), "Scenario 3: Stronger heavy camera shake")
	assert(earth_golem.current_state == earth_golem.State.HIT and is_equal_approx(earth_golem.hit_stun_duration, 0.48), "Scenario 3: Heavy attack interrupts Golem attack into Hit Stun")
	assert(earth_golem.attack_timer > 0.0, "Scenario 3: Interrupted enemy prevented from immediately re-attacking")
	game_data_autoload.reset_time_scale()
	battle_ov._hit_sparks.clear()
	player.shake_intensity = 0.0

	# Scenario 4: Critical hit (Combo 4 Finisher & Chemical Reaction promotion) -> 6-10 frames (~0.125s)
	earth_golem.active_status = "acid"
	earth_golem.status_timer = 5.0
	player._detect_sword_hits(95.0, 3.2, 4, false, 13.0)
	assert(game_data_autoload._hitstop_rem >= 0.10 and game_data_autoload._hitstop_rem <= 0.167, "Scenario 4: Critical hit-stop within 6-10 frames @60fps")
	assert(battle_ov._hit_sparks.size() == 1 and int(battle_ov._hit_sparks[0]["tier"]) == cf_script.Tier.CRITICAL, "Scenario 4: Critical spark spawned")
	assert(is_equal_approx(player.shake_intensity, 0.185), "Scenario 4: Critical camera shake")
	assert(earth_golem.hit_stun_duration >= 0.72, "Scenario 4: Critical/reaction stagger stun >= 0.72s")
	game_data_autoload.reset_time_scale()
	battle_ov._hit_sparks.clear()
	player.shake_intensity = 0.0

	# Scenario 5: Multiple enemies hit simultaneously -> 1 spark per enemy, non-additive hit-stop & shake
	var second_golem := (load("res://scenes/golem_ice.tscn") as PackedScene).instantiate()
	enemies_node.add_child(second_golem)
	second_golem.max_health = 1000.0
	second_golem.current_health = 1000.0
	earth_golem.global_position = Vector3(-1.0, 0.5, -1.2)
	second_golem.global_position = Vector3(1.0, 0.5, -1.2)
	player._detect_sword_hits(60.0, 3.0, 3, true, 10.0)
	assert(battle_ov._hit_sparks.size() == 2, "Scenario 5: Simultaneous multi-hit spawns exactly 1 spark per hit enemy")
	assert(is_equal_approx(game_data_autoload._hitstop_rem, 0.085), "Scenario 5: Simultaneous multi-hit does not double hit-stop duration")
	assert(is_equal_approx(player.shake_intensity, 0.135), "Scenario 5: Simultaneous multi-hit does not double camera shake")

	# Scenario 6 & 8: Rapid consecutive hits & continuous 4-step combo cycling
	for step_i in [1, 2, 3, 4, 1]:
		player.attack_cooldown_timer = 0.0
		player._pending_hit_timer = 0.0
		player.perform_sword_attack()
		assert(player.is_attacking == true, "Scenario 8: Continuous combo step %d started" % step_i)
		player._detect_sword_hits(40.0, 3.0, step_i, true, 6.0)
	assert(battle_ov._hit_sparks.size() <= 6, "Scenario 6: Rapid hit sparks bounded by ring cap (<= 6)")
	player._cancel_pending_hit()
	player.is_attacking = false

	# Scenario 7: Enemy dies during active hit-stop -> clean DEAD state, removed from enemies group, no invalid refs
	second_golem.current_health = 15.0
	game_data_autoload.trigger_hit_stop(0.08, 0.01)
	second_golem.take_damage(50.0, game_data_autoload.get_weapon_data(), true, -1.0, true, 1, second_golem.global_position, Vector3.FORWARD)
	assert(second_golem.current_state == second_golem.State.DEAD, "Scenario 7: Enemy enters DEAD cleanly during hit-stop")
	assert(not second_golem.is_in_group("enemies"), "Scenario 7: Dead enemy immediately removed from enemies group")
	assert(second_golem.is_processing() == false, "Scenario 7: Dead enemy disables hit-jitter _process")

	# Scenario 9: Repeated camera shake & smooth recovery -> zero camera positional or rotational drift
	for _s in 12:
		player.add_screen_shake(0.18, 3.5)
		player._shake_last_usec = Time.get_ticks_usec() - 16000
		player._process(0.016)
	for _r in 40:
		player._shake_last_usec = Time.get_ticks_usec() - 35000
		player._process(0.035)
	assert(is_equal_approx(player.shake_intensity, 0.0) and player.is_processing() == false, "Scenario 9: Shake decays to 0 and disables _process")
	assert(player.camera.position.is_equal_approx(cam_orig_pos) and player.spring_arm.position.is_equal_approx(arm_orig_pos), "Scenario 9: Zero camera or spring_arm positional drift")
	assert(is_zero_approx(player.camera.h_offset) and is_zero_approx(player.camera.v_offset) and is_zero_approx(player.camera.rotation.z), "Scenario 9: Camera offsets & roll restored exactly to 0")

	# Scenario 10: Pause & transition reset safety while hit-stop, slow-mo, impact frame & sparks are active
	game_data_autoload.trigger_slow_mo(0.5, 0.25, 0.2)
	game_data_autoload.trigger_hit_stop(0.08, 0.01)
	game_data_autoload.trigger_impact_frame(Color.CYAN, 0.32, 0.08, true, true)
	assert(is_equal_approx(Engine.time_scale, 0.01) and battle_ov._impact_rem > 0.0, "Scenario 10: Active freeze & overlay before pause")
	battle_ov._open_pause()
	assert(battle_ov._impact_rem == 0.0 and battle_ov._hit_sparks.is_empty() and is_equal_approx(Engine.time_scale, 1.0) and game_data_autoload.is_processing() == false, "Scenario 10: Pause clears overlays and restores time_scale = 1.0")
	battle_ov._resume_game()

	# Sword smear frame windup delay, spline trail surface & reset check
	spear_inst.play_attack_effect(4, 0.12)
	assert(spear_inst._smear_delay > 0.1 and spear_inst._smear_boost > 1.35, "Smear frame delays for anticipation & boosts finisher arc")
	spear_inst.play_attack_effect(2, 0.0)
	var orig_spear_rot := spear_inst.rotation
	for step_rot in [0.0, 0.45, 0.90, 1.35]:
		spear_inst.rotation.y = orig_spear_rot.y + step_rot
		spear_inst._process(0.016)
	spear_inst.rotation = orig_spear_rot
	assert(spear_inst.trail_material is ShaderMaterial, "Fluid slash trail uses inline ShaderMaterial")
	assert(spear_inst._trail_mesh != null and spear_inst._trail_mesh.get_surface_count() == 1, "Swinging weapon builds smooth spline trail surface")
	spear_inst.set_weapon_active(false)
	assert(spear_inst.is_processing() == false and spear_inst.scale == spear_inst._base_scale, "Deactivating weapon resets smear stretch & _process")
	assert(spear_inst._trail_mesh.get_surface_count() == 0, "Deactivating weapon clears trail surfaces")

	root.remove_child(main_inst)
	main_inst.free()

	# 7. UI scenes smoke instantiation (MainMenu, CampaignMap, CombineElement) and all 8 weapon scenes
	for ui_path in [
		"res://scenes/main_menu.tscn",
		"res://scenes/campaign_map.tscn",
		"res://scenes/combine_element.tscn",
		"res://scenes/weapons/acid_projectile.tscn",
		"res://scenes/weapons/arrow_projectile.tscn",
	]:
		var ps := load(ui_path) as PackedScene
		assert(ps != null, "Failed to load %s" % ui_path)
		var inst := ps.instantiate()
		root.add_child(inst)
		if ui_path.ends_with("campaign_map.tscn"):
			assert(inst.is_processing() == false, "Idle CampaignMap _process should be off")
		root.remove_child(inst)
		inst.free()

	for w in game_data_autoload.WEAPONS:
		var wps := load(w["scene_path"]) as PackedScene
		assert(wps != null, "Failed to load weapon scene %s" % w["scene_path"])
		var winst := wps.instantiate()
		root.add_child(winst)
		var wc := {}
		_collect_material_cull_counts(winst, wc)
		assert(int(wc.get("back", 0)) > 0 and int(wc.get("disabled", 0)) == 0,
			"Expected all solid weapon materials in %s to use CULL_BACK, got %s" % [w["scene_path"], str(wc)])
		root.remove_child(winst)
		winst.free()

	# 8. Mobile Touch UI, 3-finger simultaneous multi-touch, and >= 44px touch targets
	assert(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == 4, "Expected Sensor Landscape (4)")

	var gd_m = wd_script.new()
	gd_m.persistence_enabled = true
	gd_m.save_path = "user://_verify_mobile_tmp.cfg"
	var touch_sig_events: Array[bool] = []
	gd_m.touch_controls_changed.connect(func(active: bool): touch_sig_events.append(active))
	gd_m.set_touch_controls_mode(gd_m.TouchMode.ON)
	assert(gd_m.is_touch_controls_active() == true, "TouchMode.ON should force touch active")
	assert(touch_sig_events.size() >= 1 and touch_sig_events[-1] == true, "touch_controls_changed should emit true")
	gd_m.save_campaign_progress()

	var gd_m2 = wd_script.new()
	gd_m2.persistence_enabled = true
	gd_m2.save_path = "user://_verify_mobile_tmp.cfg"
	gd_m2.load_campaign_progress()
	assert(gd_m2.touch_controls_mode == gd_m.TouchMode.ON and gd_m2.is_touch_controls_active() == true, "Persisted TouchMode.ON")
	gd_m.set_touch_controls_mode(gd_m.TouchMode.OFF)
	assert(gd_m.is_touch_controls_active() == false, "TouchMode.OFF should force touch inactive")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_mobile_tmp.cfg"))
	gd_m.free()
	gd_m2.free()

	# Activate TouchMode.ON globally to verify Arena mobile HUD and multi-touch
	game_data_autoload.set_touch_controls_mode(game_data_autoload.TouchMode.ON)
	game_data_autoload.current_stage_index = 0
	game_data_autoload.loadout_weapons.assign(["hcl_gun", "koh_bow"])
	game_data_autoload.active_slot = 0
	game_data_autoload.selected_weapon_id = "hcl_gun"

	var main_mobile := main_scene.instantiate()
	root.add_child(main_mobile)
	var player_m := main_mobile.get_node("Player")
	var mobile_ctrl := main_mobile.get_node("HUD/MobileControls")
	var battle_ov_m := main_mobile.get_node("HUD/BattleOverlay")
	mobile_ctrl._bind_player()
	battle_ov_m._bind_arena_entities()
	mobile_ctrl._recompute_layout()

	assert(mobile_ctrl.visible == true, "MobileControls must be visible in TouchMode.ON")
	assert(player_m.mouse_captured == false, "Mouse must NOT be captured when touch controls are active")
	assert(battle_ov_m.pause_button.visible == true, "Mobile PauseButton must be visible")
	assert(battle_ov_m.pause_button.custom_minimum_size.y >= 44.0, "PauseButton min height >= 44px")
	assert(battle_ov_m.combat_hints_panel.visible == false, "Desktop keyboard CombatHintsPanel hidden on mobile")
	assert(bool(mobile_ctrl._circle_buttons["reload"]["visible"]) == true, "Reload button visible for HCl Gun")
	assert(mobile_ctrl._circle_buttons["secondary"]["label"] == "CHARGE", "Gun secondary label is CHARGE")
	assert(mobile_ctrl._circle_buttons["attack"]["icon"] == "attack_ranged", "Gun attack icon is attack_ranged")
	assert(mobile_ctrl._circle_buttons["secondary"]["icon"] == "charge", "Gun secondary icon is charge")
	assert(mobile_ctrl._circle_buttons["dodge"]["icon"] == "dodge", "Dodge button uses dodge icon")
	assert(mobile_ctrl._circle_buttons["jump"]["icon"] == "jump", "Jump button uses jump icon")
	assert(mobile_ctrl._circle_buttons["lock_on"]["icon"] == "lock_on", "Lock-on button uses lock_on icon")
	assert(mobile_ctrl._circle_buttons["reload"]["icon"] == "", "Reload button keeps text label")
	for icon_key: String in mobile_ctrl.ICON_TEXTURES:
		assert(mobile_ctrl.ICON_TEXTURES[icon_key] is Texture2D, "Valid Texture2D for mobile icon %s" % icon_key)
	assert(mobile_ctrl._swap_visible == true, "Swap pill visible when 2 weapons equipped")

	# Simultaneous 3-finger test: Finger 0 (joystick sprint) + Finger 1 (camera drag) + Finger 2 (swap & bow aim)
	var st0_down := InputEventScreenTouch.new()
	st0_down.index = 0
	st0_down.pressed = true
	st0_down.position = Vector2(140.0, 500.0)
	mobile_ctrl._input(st0_down)

	var sd0 := InputEventScreenDrag.new()
	sd0.index = 0
	sd0.position = Vector2(140.0, 415.0)
	sd0.relative = Vector2(0.0, -85.0)
	mobile_ctrl._input(sd0)
	assert(player_m.mobile_move_vector.y < -0.8, "Joystick up drag sets forward mobile_move_vector")
	assert(player_m.mobile_sprint_active == true, "Outer ring joystick drag activates auto-sprint")

	var prev_yaw: float = player_m.rotation.y
	var st1_down := InputEventScreenTouch.new()
	st1_down.index = 1
	st1_down.pressed = true
	st1_down.position = Vector2(620.0, 320.0)
	mobile_ctrl._input(st1_down)

	var sd1 := InputEventScreenDrag.new()
	sd1.index = 1
	sd1.position = Vector2(675.0, 310.0)
	sd1.relative = Vector2(55.0, -10.0)
	mobile_ctrl._input(sd1)
	assert(not is_equal_approx(player_m.rotation.y, prev_yaw), "Finger 1 drag rotates camera yaw")
	assert(player_m.mobile_sprint_active == true, "Finger 0 sprint unaffected by Finger 1 camera drag")

	var st2_swap := InputEventScreenTouch.new()
	st2_swap.index = 2
	st2_swap.pressed = true
	st2_swap.position = mobile_ctrl._swap_rect.get_center()
	mobile_ctrl._input(st2_swap)
	st2_swap.pressed = false
	mobile_ctrl._input(st2_swap)

	assert(game_data_autoload.active_slot == 1 and player_m.is_bow_equipped == true, "Finger 2 swap equipped KOH Bow")
	assert(bool(mobile_ctrl._circle_buttons["reload"]["visible"]) == false, "Reload button hidden for Bow")
	assert(mobile_ctrl._circle_buttons["secondary"]["label"] == "BIDIK", "Bow secondary label switched to BIDIK")
	assert(mobile_ctrl._circle_buttons["attack"]["icon"] == "attack_ranged", "Bow attack icon is attack_ranged")
	assert(mobile_ctrl._circle_buttons["secondary"]["icon"] == "aim", "Bow secondary icon switched to aim")
	assert(player_m.mobile_sprint_active == true, "Finger 0 sprint preserved across weapon swap")

	var st2_aim := InputEventScreenTouch.new()
	st2_aim.index = 2
	st2_aim.pressed = true
	st2_aim.position = mobile_ctrl._circle_buttons["secondary"]["pos"]
	mobile_ctrl._input(st2_aim)
	st2_aim.pressed = false
	mobile_ctrl._input(st2_aim)
	assert(player_m.mobile_aim_toggled == true, "Tapping BIDIK toggles bow ADS aim on")

	# Release fingers 0 and 1
	var st0_up := InputEventScreenTouch.new()
	st0_up.index = 0
	st0_up.pressed = false
	mobile_ctrl._input(st0_up)
	var st1_up := InputEventScreenTouch.new()
	st1_up.index = 1
	st1_up.pressed = false
	mobile_ctrl._input(st1_up)
	assert(player_m.mobile_move_vector == Vector2.ZERO and player_m.mobile_sprint_active == false, "Joystick release resets movement")

	# Pause modal hides MobileControls cleanly
	battle_ov_m._open_pause()
	assert(mobile_ctrl.visible == false and paused == true, "Pause hides MobileControls")
	battle_ov_m._resume_game()
	assert(mobile_ctrl.visible == true and paused == false, "Resume restores MobileControls")

	# Melee state switches attack/secondary icons back to sword & parry
	player_m.is_bow_equipped = false
	player_m.is_gun_equipped = false
	mobile_ctrl._recompute_layout()
	assert(mobile_ctrl._circle_buttons["attack"]["icon"] == "attack_melee", "Melee attack icon is attack_melee")
	assert(mobile_ctrl._circle_buttons["secondary"]["icon"] == "parry", "Melee secondary icon is parry")

	root.remove_child(main_mobile)
	main_mobile.free()

	# Menu >= 44px touch targets, cold-boot intro reveal/skip/anti-replay, & touch-friendly Loadout Clear
	game_data_autoload.has_played_intro = false
	var mm_inst := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(mm_inst)
	assert((mm_inst.get_node("%CreditsButton") as Control).custom_minimum_size.y >= 44.0, "CreditsButton >= 44px")
	var sp_inst := mm_inst.get_node("%SettingsPanel")
	assert((sp_inst.get_node("%TouchModeButton") as Control).custom_minimum_size.y >= 44.0, "TouchModeButton >= 44px")
	assert(mm_inst._intro_active == true, "Cold boot starts intro reveal")
	assert(game_data_autoload.has_played_intro == true, "Cold boot marks has_played_intro")
	assert((mm_inst.get_node("%IntroOverlay") as Control).visible == true, "IntroOverlay visible during intro")
	assert(mm_inst.is_processing_input() == true, "Intro listens for skip input while active")
	assert((mm_inst.get_node("%IntroSkipHint") as Label).text.contains("Ketuk"), "Touch mode shows touch skip hint")
	assert((mm_inst.get_node("%IntroSubtitle") as Label).text == "3D Action-Alchemy Arena", "Default real subtitle intact")

	# Modifier key must not skip; Space key skips cleanly and restores menu state
	var shift_ev := InputEventKey.new()
	shift_ev.keycode = KEY_SHIFT
	shift_ev.pressed = true
	mm_inst._input(shift_ev)
	assert(mm_inst._intro_active == true, "Modifier key alone should not skip intro")

	var skip_ev := InputEventKey.new()
	skip_ev.keycode = KEY_SPACE
	skip_ev.pressed = true
	mm_inst._input(skip_ev)
	assert(mm_inst._intro_active == false, "Space key skips intro immediately")
	assert((mm_inst.get_node("%IntroOverlay") as Control).visible == false, "IntroOverlay hidden after skip")
	assert(mm_inst.is_processing_input() == false, "Input processing disabled after intro ends")
	assert(is_equal_approx((mm_inst.get_node("MenuContainer") as Control).modulate.a, 1.0), "MenuContainer restored to full opacity")
	root.remove_child(mm_inst)
	mm_inst.free()

	# Returning to MainMenu in the same session must not replay intro
	var mm_return := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(mm_return)
	assert(mm_return._intro_active == false, "Returning to MainMenu skips intro")
	assert((mm_return.get_node("%IntroOverlay") as Control).visible == false, "IntroOverlay stays hidden on return")
	assert(mm_return.is_processing_input() == false, "Idle MainMenu keeps _input disabled")
	root.remove_child(mm_return)
	mm_return.free()

	var cm_inst := (load("res://scenes/campaign_map.tscn") as PackedScene).instantiate()
	root.add_child(cm_inst)
	assert((cm_inst.get_node("%BackBtn") as Control).custom_minimum_size.y >= 44.0, "Campaign BackBtn >= 44px")
	assert((cm_inst.get_node("%ResetBtn") as Control).custom_minimum_size.y >= 44.0, "Campaign ResetBtn >= 44px")
	assert((cm_inst.get_node("%NavHintLabel") as Label).text.contains("Sentuh"), "Campaign touch hint active")
	root.remove_child(cm_inst)
	cm_inst.free()

	var ce_inst := (load("res://scenes/combine_element.tscn") as PackedScene).instantiate()
	root.add_child(ce_inst)
	assert((ce_inst.get_node("%BackButton") as Control).custom_minimum_size.y >= 44.0, "Combine BackButton >= 44px")
	assert((ce_inst.get_node("%CodexButton") as Control).custom_minimum_size.y >= 44.0, "Combine CodexButton >= 44px")
	assert((ce_inst.get_node("%InfoCloseBtn") as Control).custom_minimum_size.y >= 44.0, "Combine InfoCloseBtn >= 44px")
	ce_inst._loadout_slots.assign(["h2o_sword", "mgo_hammer"])
	ce_inst._update_display()
	var clr_btn1: Button = ce_inst._loadout_clear_buttons[1]
	assert(clr_btn1.visible == true and clr_btn1.custom_minimum_size.y >= 44.0, "Slot 2 clear button visible & >= 44px")
	clr_btn1.pressed.emit()
	ce_inst._sfx_click.stop()
	assert(ce_inst._loadout_slots[1] == "" and clr_btn1.visible == false, "Tapping clear button empties Slot 2")
	root.remove_child(ce_inst)
	ce_inst.free()

	game_data_autoload.set_touch_controls_mode(game_data_autoload.TouchMode.AUTO)
	print("VERIFY_MOBILE_UI_OK")

	# 9. Custom HUD persistence, clamping, live HUD application & HudEditor flow
	var gd_h = wd_script.new()
	gd_h.persistence_enabled = true
	gd_h.save_path = "user://_verify_hud_tmp.cfg"
	var hud_sig_count := [0]
	gd_h.hud_layout_changed.connect(func(): hud_sig_count[0] += 1)
	gd_h.set_hud_layout({
		"health_bar": {"x": 0.25, "y": 0.15, "scale": 1.35},
		"attack": {"x": 2.5, "y": -0.5, "scale": 9.0},
	})
	assert(hud_sig_count[0] == 1, "set_hud_layout should emit hud_layout_changed")

	var gd_h2 = wd_script.new()
	gd_h2.persistence_enabled = true
	gd_h2.save_path = "user://_verify_hud_tmp.cfg"
	gd_h2.load_campaign_progress()
	var hb_loaded: Dictionary = gd_h2.get_hud_item("health_bar")
	var atk_loaded: Dictionary = gd_h2.get_hud_item("attack")
	assert(absf(float(hb_loaded["x"]) - 0.25) < 0.001 and absf(float(hb_loaded["scale"]) - 1.35) < 0.001, "HUD layout round-tripped")
	assert(is_equal_approx(float(atk_loaded["x"]), 1.0) and is_equal_approx(float(atk_loaded["y"]), 0.0), "HUD coordinates clamped to [0, 1]")
	assert(is_equal_approx(float(atk_loaded["scale"]), gd_h.HUD_SCALE_MAX), "HUD scale clamped to HUD_SCALE_MAX")
	gd_h.reset_hud_layout()
	assert(gd_h.hud_layout.is_empty() and hud_sig_count[0] == 2, "reset_hud_layout clears layout and emits signal")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_hud_tmp.cfg"))
	gd_h.free()
	gd_h2.free()

	game_data_autoload.set_touch_controls_mode(game_data_autoload.TouchMode.ON)
	game_data_autoload.loadout_weapons.assign(["hcl_gun", "koh_bow"])
	game_data_autoload.active_slot = 0
	game_data_autoload.selected_weapon_id = "hcl_gun"
	game_data_autoload.reset_hud_layout()

	var main_hud := main_scene.instantiate()
	root.add_child(main_hud)
	var health_ui_h := main_hud.get_node("HUD/HealthBarUI") as Control
	var battle_ov_h := main_hud.get_node("HUD/BattleOverlay")
	var mobile_ctrl_h := main_hud.get_node("HUD/MobileControls")
	var player_h := main_hud.get_node("Player")
	mobile_ctrl_h._bind_player()
	battle_ov_h._bind_arena_entities()
	assert(health_ui_h.scale.is_equal_approx(Vector2(0.3, 0.3)), "Default HealthBarUI scale is 0.3")

	game_data_autoload.set_hud_layout({
		"health_bar": {"x": 0.30, "y": 0.20, "scale": 1.4},
		"pause_btn": {"x": 0.15, "y": 0.10, "scale": 1.25},
		"joystick": {"x": 0.78, "y": 0.72, "scale": 1.3},
		"attack": {"x": 0.22, "y": 0.70, "scale": 1.25},
		"swap": {"x": 0.50, "y": 0.80, "scale": 1.2},
	})
	assert(health_ui_h.scale.is_equal_approx(Vector2(0.42, 0.42)), "Custom HealthBarUI scales relative to base 0.3")
	assert(battle_ov_h.pause_button.scale.is_equal_approx(Vector2(1.25, 1.25)), "Custom PauseButton scale applied")
	assert(mobile_ctrl_h._joy_is_custom == true and is_equal_approx(mobile_ctrl_h._joy_base_radius, 68.0 * 1.3), "Custom joystick radius scaled")
	assert(is_equal_approx(float(mobile_ctrl_h._circle_buttons["attack"]["r"]), 60.0 * 1.25), "Custom attack radius scaled")
	assert(mobile_ctrl_h._is_reserved_top_right_hud(battle_ov_h.pause_button.get_global_rect().get_center()) == true, "Moved PauseButton rect stays reserved")

	# Touch custom joystick at new right-side location
	var custom_joy_down := InputEventScreenTouch.new()
	custom_joy_down.index = 4
	custom_joy_down.pressed = true
	custom_joy_down.position = mobile_ctrl_h._joy_rest_pos
	mobile_ctrl_h._input(custom_joy_down)
	var custom_joy_drag := InputEventScreenDrag.new()
	custom_joy_drag.index = 4
	custom_joy_drag.position = mobile_ctrl_h._joy_rest_pos + Vector2(0.0, -90.0)
	custom_joy_drag.relative = Vector2(0.0, -90.0)
	mobile_ctrl_h._input(custom_joy_drag)
	assert(player_h.mobile_move_vector.y < -0.7, "Moved custom joystick responds to touch at new position")
	custom_joy_down.pressed = false
	mobile_ctrl_h._input(custom_joy_down)

	game_data_autoload.reset_hud_layout()
	assert(health_ui_h.scale.is_equal_approx(Vector2(0.3, 0.3)), "Reset restores default HealthBarUI scale")
	assert(mobile_ctrl_h._joy_is_custom == false and is_equal_approx(mobile_ctrl_h._joy_base_radius, 68.0), "Reset restores default joystick")

	# Test SettingsPanel -> HudEditor open, drag, resize, cancel, save & toolbar controls
	var sp_h = battle_ov_h.settings_panel
	assert((sp_h.get_node("%HudLayoutButton") as Control).custom_minimum_size.y >= 44.0, "HudLayoutButton >= 44px")
	battle_ov_h._open_pause()
	sp_h.open()
	sp_h._on_hud_layout_pressed()
	var ed = sp_h._hud_editor
	assert(ed != null and ed.visible == true, "HudEditor opens from SettingsPanel")
	assert(ed.size.x > 100.0 and ed.size.y > 100.0, "HudEditor fills viewport so _gui_input receives clicks")
	assert(ed.is_processing() == false, "HudEditor keeps _process disabled")
	assert(sp_h.is_processing_input() == false, "SettingsPanel suspends _input while HudEditor is open")
	assert(battle_ov_h.modal_root.visible == false, "Pause ModalRoot hides while editing HUD in Arena")

	# Verify clicking another HUD element switches selection via _gui_input (not stuck on initial item)
	var ammo_center: Vector2 = ed._resolved_items()["ammo_ui"]["center_scaled"]
	assert(not ed._toolbar.get_rect().has_point(ammo_center), "Toolbar must not cover AmmoUI")
	assert(not ed._toolbar.get_rect().has_point(ed._resolved_items()["top_status"]["center_scaled"]), "Toolbar must not cover TopStatusChip")
	assert(not ed._toolbar.get_rect().has_point(ed._resolved_items()["target_panel"]["center_scaled"]), "Toolbar must not cover TargetPanel")
	var click_ammo := InputEventMouseButton.new()
	click_ammo.button_index = MOUSE_BUTTON_LEFT
	click_ammo.pressed = true
	click_ammo.position = ammo_center
	ed._gui_input(click_ammo)
	click_ammo.pressed = false
	ed._gui_input(click_ammo)
	assert(ed._selected_id == "ammo_ui", "Clicking AmmoUI switches HudEditor selection")

	# Modify draft and cancel -> GameData.hud_layout must remain empty
	ed._selected_id = "attack"
	ed._set_item_position("attack", Vector2(300.0, 400.0))
	ed._set_item_scale("attack", 1.3)
	ed._on_flip_toolbar_pressed()
	assert(ed._toolbar_at_bottom == true, "Toolbar flips to bottom")
	ed._on_toggle_mode_pressed()
	assert(ed._mode_mobile == false, "Mode toggles to Desktop")
	ed.close_cancel()
	assert(ed.visible == false and game_data_autoload.hud_layout.is_empty(), "Cancel discards HUD draft")
	assert(battle_ov_h.modal_root.visible == true, "Pause ModalRoot restores after closing HudEditor")

	# Open again, modify draft and save -> GameData.hud_layout updated
	sp_h._on_hud_layout_pressed()
	ed._selected_id = "attack"
	ed._set_item_position("attack", Vector2(260.0, 420.0))
	ed._set_item_scale("attack", 1.2)
	ed.close_save()
	var saved_atk: Dictionary = game_data_autoload.get_hud_item("attack")
	assert(not saved_atk.is_empty() and absf(float(saved_atk["scale"]) - 1.2) < 0.001, "Save commits HUD draft to GameData")
	sp_h.close()
	game_data_autoload.reset_hud_layout()
	game_data_autoload.set_touch_controls_mode(game_data_autoload.TouchMode.AUTO)

	root.remove_child(main_hud)
	main_hud.free()
	print("VERIFY_CUSTOM_HUD_OK")

	# 10. Achievement catalog, unlock/stat/set tracking, persistence, secret masking & MainMenu modal
	var ach_script := preload("res://scripts/achievement_data.gd")
	assert(ach_script.ACHIEVEMENTS.size() == 16, "Expected 16 achievements, got %d" % ach_script.ACHIEVEMENTS.size())
	var ach_ids := {}
	for a in ach_script.ACHIEVEMENTS:
		var aid := str(a.get("id", ""))
		assert(not aid.is_empty() and not ach_ids.has(aid), "Duplicate or empty achievement id: %s" % aid)
		ach_ids[aid] = true
		assert(not str(a.get("title", "")).is_empty() and not str(a.get("description", "")).is_empty(), "Missing title/desc for %s" % aid)
		assert(int(a.get("target", 0)) >= 1, "Invalid target for %s" % aid)
	assert(ach_script.are_weapons_synergistic("hcl_gun", "naoh_spear") == true, "HCl + NaOH must be synergistic")
	assert(ach_script.are_weapons_synergistic("h2o_sword", "h2o_sword") == false, "Same weapon must not be synergistic")

	var gd_a = wd_script.new()
	gd_a.persistence_enabled = true
	gd_a.save_path = "user://_verify_ach_tmp.cfg"
	gd_a.reset_achievements()
	var unlocked_events: Array[String] = []
	gd_a.achievement_unlocked.connect(func(ach: Dictionary): unlocked_events.append(str(ach["id"])))

	assert(gd_a.unlock_achievement("nonexistent_id") == false, "Unknown achievement must not unlock")
	assert(gd_a.unlock_achievement("first_spark") == true, "First unlock returns true")
	assert(gd_a.unlock_achievement("first_spark") == false, "Duplicate unlock returns false")
	assert(unlocked_events.size() == 1 and unlocked_events[0] == "first_spark", "Signal emitted exactly once")

	for _p in 5:
		gd_a.increment_achievement_stat("parries", 1)
	assert(gd_a.is_achievement_unlocked("iron_parry") == true, "5 parries unlocks iron_parry")
	for rx_n in ["NETRALISASI!", "UAP TERMAL!", "HIDROLISIS!", "DETONASI!", "GAS KOROSIF!"]:
		gd_a.record_achievement_set("reaction_types", rx_n)
	assert(gd_a.is_achievement_unlocked("reaction_scientist") == true, "5 unique reactions unlocks reaction_scientist")

	# Campaign reset must preserve achievements
	gd_a.reset_campaign_progress()
	assert(gd_a.is_achievement_unlocked("first_spark") and gd_a.is_achievement_unlocked("iron_parry"), "Campaign reset preserves achievements")

	# Persistence round-trip
	var gd_a2 = wd_script.new()
	gd_a2.persistence_enabled = true
	gd_a2.save_path = "user://_verify_ach_tmp.cfg"
	gd_a2.load_campaign_progress()
	assert(gd_a2.is_achievement_unlocked("first_spark") and gd_a2.is_achievement_unlocked("iron_parry") and gd_a2.is_achievement_unlocked("reaction_scientist"), "Persisted achievements loaded")
	assert(int(gd_a2.achievement_stats.get("parries", 0)) == 5, "Persisted achievement stats loaded")
	assert((gd_a2.achievement_sets.get("reaction_types", []) as Array).size() == 5, "Persisted achievement sets loaded")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_ach_tmp.cfg"))
	gd_a.free()
	gd_a2.free()

	# MainMenu AchievementsButton & AchievementsPanel smoke check (idle off, secret masked, >=44px touch targets)
	game_data_autoload.reset_achievements()
	game_data_autoload.has_played_intro = true
	var mm_ach := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(mm_ach)
	var ach_btn := mm_ach.get_node("%AchievementsButton") as Button
	var ach_panel = mm_ach._achievements_panel
	assert(ach_btn.custom_minimum_size.y >= 44.0, "AchievementsButton >= 44px")
	assert(ach_panel != null and ach_panel.visible == false, "AchievementsPanel starts hidden")
	assert(ach_panel.is_processing() == false and ach_panel.is_processing_input() == false, "Hidden AchievementsPanel disables _process & _input")
	ach_panel.open()
	assert(ach_panel.visible == true and ach_panel.is_processing_input() == true, "Opened AchievementsPanel listens for ESC")
	assert(ach_panel._list_vbox.get_child_count() == 16, "AchievementsPanel lists all 16 achievements")
	assert(ach_panel._close_btn.custom_minimum_size.y >= 44.0, "AchievementsPanel CloseButton >= 44px")
	# Last row is secret gravity_test -> must be masked while locked
	var secret_row: Node = ach_panel._list_vbox.get_child(15)
	var secret_title: String = (secret_row.get_child(0).get_child(1).get_child(0) as Label).text
	assert(secret_title.begins_with("???"), "Locked secret achievement must be masked as ???, got: %s" % secret_title)
	ach_panel.close()
	ach_panel._sfx_click.stop()
	assert(ach_panel.visible == false and ach_panel.is_processing_input() == false, "Closed AchievementsPanel restores idle state")
	root.remove_child(mm_ach)
	mm_ach.free()
	print("VERIFY_ACHIEVEMENTS_OK")

	# 11. Player profile validation, DB-ready schema, persistence & MainMenu onboarding/edit modal
	var gd_p = wd_script.new()
	gd_p.persistence_enabled = true
	gd_p.save_path = "user://_verify_profile_tmp.cfg"
	gd_p.reset_player_profile()
	assert(gd_p.has_player_profile() == false, "Fresh profile should be empty")
	assert(not gd_p.validate_player_name("").is_empty(), "Empty name must fail validation")
	assert(not gd_p.validate_player_name("   ").is_empty(), "Whitespace-only name must fail validation")
	assert(not gd_p.validate_player_name("A").is_empty(), "1-char name must fail validation")
	assert(not gd_p.validate_player_name("123456789012345678901").is_empty(), "21-char name must fail validation")
	assert(gd_p.sanitize_player_name("  Al\n  Kimi\t ") == "Al Kimi", "Name sanitizer strips control chars & collapses spaces")
	assert(gd_p.set_player_profile("X", "H", "Alkemis Pemula") == false, "Invalid name rejected by set_player_profile")

	var prof_events: Array[Dictionary] = []
	gd_p.profile_changed.connect(func(p: Dictionary): prof_events.append(p))
	assert(gd_p.set_player_profile("  Kaelen  ", "invalid_emblem", "Invalid Title") == true, "Valid name saves with fallback emblem/title")
	assert(gd_p.has_player_profile() == true and gd_p.get_player_name() == "Kaelen", "Trimmed name stored")
	assert(gd_p.get_player_emblem_id() == gd_p.DEFAULT_EMBLEM_ID, "Unknown emblem falls back to flask")
	assert(gd_p.get_player_title() == gd_p.DEFAULT_PROFILE_TITLE, "Unknown title falls back to default")
	var orig_id := str(gd_p.player_profile.get("id", ""))
	var orig_created := int(gd_p.player_profile.get("created_at", 0))
	assert(not orig_id.is_empty() and orig_created > 0, "DB-ready id and created_at generated on first create")

	assert(gd_p.set_player_profile("Kaelen Prime", "Mg", "Penempa Unsur") == true, "Profile update succeeds")
	assert(str(gd_p.player_profile.get("id", "")) == orig_id, "Profile edit preserves id")
	assert(int(gd_p.player_profile.get("created_at", 0)) == orig_created, "Profile edit preserves created_at")
	assert(prof_events.size() == 2, "profile_changed emitted on create and update")

	# Campaign reset must preserve player profile
	gd_p.reset_campaign_progress()
	assert(gd_p.has_player_profile() and gd_p.get_player_name() == "Kaelen Prime", "Campaign reset preserves player profile")

	# Persistence round-trip
	var gd_p2 = wd_script.new()
	gd_p2.persistence_enabled = true
	gd_p2.save_path = "user://_verify_profile_tmp.cfg"
	gd_p2.load_campaign_progress()
	assert(gd_p2.has_player_profile() == true, "Persisted profile loaded")
	assert(str(gd_p2.player_profile.get("id", "")) == orig_id, "Persisted profile id matches")
	assert(gd_p2.get_player_name() == "Kaelen Prime" and gd_p2.get_player_emblem_id() == "Mg" and gd_p2.get_player_title() == "Penempa Unsur", "Persisted profile fields match")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_profile_tmp.cfg"))
	gd_p.free()
	gd_p2.free()

	# MainMenu first-time onboarding & edit flow
	game_data_autoload.reset_player_profile()
	game_data_autoload.has_played_intro = true
	var mm_prof := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(mm_prof)
	var prof_panel = mm_prof._profile_panel
	var prof_badge: Button = mm_prof._profile_badge_btn
	assert(prof_panel != null and prof_panel.visible == true and prof_panel._required == true, "First-time MainMenu opens required ProfilePanel")
	assert(prof_panel._cancel_btn.visible == false, "Cancel hidden in required first-time mode")
	assert(prof_panel._save_btn.custom_minimum_size.y >= 44.0 and prof_badge.custom_minimum_size.y >= 44.0, "Profile controls >= 44px")

	var esc_ev := InputEventKey.new()
	esc_ev.physical_keycode = KEY_ESCAPE
	esc_ev.pressed = true
	prof_panel._input(esc_ev)
	assert(prof_panel.visible == true, "ESC must not dismiss required first-time ProfilePanel")

	prof_panel._name_input.text = "A"
	prof_panel._on_save_pressed()
	assert(prof_panel.visible == true and prof_panel._error_label.visible == true, "Short name shows validation error")

	prof_panel._name_input.text = "Aria"
	prof_panel._select_emblem("Cl")
	prof_panel._title_option.select(1)
	prof_panel._on_save_pressed()
	prof_panel._sfx_click.stop()
	assert(prof_panel.visible == false and prof_panel.is_processing_input() == false, "Valid submit closes ProfilePanel and disables _input")
	assert(game_data_autoload.get_player_name() == "Aria" and game_data_autoload.get_player_emblem_id() == "Cl", "Profile saved to GameData")
	assert(mm_prof._profile_name_label.text == "Aria" and mm_prof._profile_title_label.text == game_data_autoload.PROFILE_TITLES[1], "MainMenu badge updated after save")
	root.remove_child(mm_prof)
	mm_prof.free()

	# Returning MainMenu keeps ProfilePanel closed; badge opens edit mode & ESC cancels safely
	var mm_prof_ret := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(mm_prof_ret)
	var prof_panel_ret = mm_prof_ret._profile_panel
	assert(prof_panel_ret.visible == false and prof_panel_ret.is_processing_input() == false, "Returning MainMenu keeps ProfilePanel hidden")
	mm_prof_ret._on_profile_badge_pressed()
	mm_prof_ret._sfx_click_player.stop()
	assert(prof_panel_ret.visible == true and prof_panel_ret._required == false and prof_panel_ret._cancel_btn.visible == true, "Badge opens optional edit mode")
	prof_panel_ret._name_input.text = "ChangedButCancelled"
	prof_panel_ret._input(esc_ev)
	prof_panel_ret._sfx_click.stop()
	assert(prof_panel_ret.visible == false and game_data_autoload.get_player_name() == "Aria", "ESC cancels edit without overwriting profile")
	root.remove_child(mm_prof_ret)
	mm_prof_ret.free()

	# CampaignMap displays active player name & title
	var cm_prof := (load("res://scenes/campaign_map.tscn") as PackedScene).instantiate()
	root.add_child(cm_prof)
	var cm_prog_text: String = (cm_prof.get_node("%ProgressLabel") as Label).text
	assert(cm_prog_text.contains("Aria") and cm_prog_text.contains(game_data_autoload.PROFILE_TITLES[1]), "CampaignMap topbar displays player name & title")
	root.remove_child(cm_prof)
	cm_prof.free()
	game_data_autoload.reset_player_profile()
	print("VERIFY_PROFILE_OK")

	# 11. ApiClient, OtaUpdater (SHA-256 delta/prune/runtime loader), Remote Config & Player CRUD payload verification
	var api_script := preload("res://scripts/api_client.gd")
	var ota_script := preload("res://scripts/ota_updater.gd")

	var api_t = api_script.new()
	api_t.session_path = "user://_verify_session_tmp.cfg"
	api_t.queue_path = "user://_verify_queue_tmp.json"
	api_t.persistence_enabled = true
	api_t.online_enabled = false
	api_t.load_backend_config()
	assert(not api_t.api_base_url.is_empty(), "ApiClient loads api_base_url from config/backend.cfg")
	api_t.set_session("550e8400-e29b-41d4-a716-446655440000", "tok_abc_123")
	assert(api_t.has_session() == true, "ApiClient tracks authenticated session")
	api_t.enqueue_sync("PUT", "/players/1/progress", {"v": 1}, "progress_put")
	api_t.enqueue_sync("PUT", "/players/1/progress", {"v": 2}, "progress_put")
	api_t.enqueue_sync("POST", "/players/1/battle-runs", {"result": "victory"})
	assert(api_t.get_pending_sync_count() == 2, "Offline queue deduplicates matching dedupe_key")

	var api_t2 = api_script.new()
	api_t2.session_path = "user://_verify_session_tmp.cfg"
	api_t2.queue_path = "user://_verify_queue_tmp.json"
	api_t2.persistence_enabled = true
	api_t2.load_session()
	api_t2.load_sync_queue()
	assert(api_t2.player_id == "550e8400-e29b-41d4-a716-446655440000" and api_t2.access_token == "tok_abc_123", "Session persisted round-trip")
	assert(api_t2.get_pending_sync_count() == 2, "Offline sync queue persisted round-trip")
	api_t2.clear_session(true)
	assert(api_t2.has_session() == false, "clear_session clears token & player_id")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_session_tmp.cfg"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_queue_tmp.json"))
	api_t.free()
	api_t2.free()

	# OtaUpdater: path sanitization, SHA-256 diff, prune, and runtime SVG texture loader
	assert(ota_script.sanitize_storage_path("../evil.glb") == "", "Rejects parent traversal")
	assert(ota_script.sanitize_storage_path("C:/abs/path.png") == "", "Rejects drive paths")
	assert(ota_script.sanitize_storage_path("/elements/H/icon.svg") == "elements/H/icon.svg", "Normalizes valid storage path")

	var tmp_ota_dir := "user://_verify_ota_tmp"
	var svg_rel := "elements/H/icon.svg"
	var old_rel := "elements/obsolete/old.svg"
	var svg_full := tmp_ota_dir.path_join(svg_rel)
	var old_full := tmp_ota_dir.path_join(old_rel)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(svg_full.get_base_dir()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(old_full.get_base_dir()))

	var svg_content := "<svg xmlns='http://www.w3.org/2000/svg' width='32' height='32'><circle cx='16' cy='16' r='12' fill='#40b8a6'/></svg>"
	var f_svg := FileAccess.open(svg_full, FileAccess.WRITE)
	f_svg.store_string(svg_content)
	f_svg.close()
	var f_old := FileAccess.open(old_full, FileAccess.WRITE)
	f_old.store_string(svg_content)
	f_old.close()
	var svg_hash := FileAccess.get_sha256(svg_full).to_lower()
	assert(ota_script.verify_file_sha256(svg_full, svg_hash) == true, "SHA-256 verification succeeds for valid file")
	assert(ota_script.verify_file_sha256(svg_full, "0".repeat(64)) == false, "SHA-256 verification fails on hash mismatch")

	var cur_manifest := {
		"config_version": 1,
		"assets": {
			"element/H/icon": {"storage_path": svg_rel, "sha256_hash": svg_hash, "asset_kind": "raw_icon_svg"},
			"element/old/icon": {"storage_path": old_rel, "sha256_hash": svg_hash, "asset_kind": "raw_icon_svg"},
		}
	}
	var srv_assets := [
		{"asset_key": "element/H/icon", "storage_path": svg_rel, "sha256_hash": svg_hash, "file_size_bytes": 100},
		{"asset_key": "element/O/icon", "storage_path": "elements/O/icon.svg", "sha256_hash": "a".repeat(64), "file_size_bytes": 250},
	]
	var diff: Dictionary = ota_script.compute_manifest_diff(srv_assets, cur_manifest, tmp_ota_dir)
	assert((diff["to_download"] as Array).size() == 1 and str(diff["to_download"][0]["asset_key"]) == "element/O/icon", "Manifest diff skips unchanged & queues new asset")
	assert((diff["to_delete"] as Array).size() == 1 and str(diff["to_delete"][0]) == old_rel, "Manifest diff schedules obsolete asset for prune")

	var ota_t = ota_script.new()
	ota_t.cache_dir = tmp_ota_dir
	ota_t.register_local_asset("element/H/icon", svg_rel, "raw_icon_svg", svg_hash)
	var loaded_svg_tex: Texture2D = ota_t.load_texture("element/H/icon", "res://assets/ui/campaign/elements/hydrogen.svg")
	assert(loaded_svg_tex != null and loaded_svg_tex.get_width() > 0, "Runtime loader decodes SVG from user:// ota_cache")
	var fb_tex: Texture2D = ota_t.load_texture("missing/key", "res://assets/ui/campaign/elements/oxygen.svg")
	assert(fb_tex != null, "Runtime loader falls back to res:// when cache missing")
	var pruned_n: int = ota_t.prune_obsolete_paths([old_rel])
	assert(pruned_n == 1 and not FileAccess.file_exists(old_full), "Prune deletes obsolete cached file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(svg_full))
	ota_t.free()

	# Remote Config override (player_base_stats + golems + weapons + elements) & server player state round-trip
	var gd_rc = wd_script.new()
	gd_rc.persistence_enabled = false
	gd_rc.online_sync_enabled = false
	gd_rc.apply_remote_config({
		"player_base_stats": {"max_health": 180.0, "base_attack_power": 60.0, "gun_max_ammo": 14},
		"golems": [{"id": "GolemEarth", "max_health": 420.0, "attack_damage": 40.0, "title": "Ancient Earth Golem"}],
		"elements": [{"symbol": "H", "name": "Hidrogen Remote", "description": "Remote desc", "is_starter": true}],
	})
	assert(is_equal_approx(float(gd_rc.get_player_base_stats()["max_health"]), 180.0), "Remote player max_health override applied")
	assert(int(gd_rc.get_player_base_stats()["gun_max_ammo"]) == 14, "Remote gun_max_ammo override applied")
	assert(is_equal_approx(float(gd_rc.get_golem_config("GolemEarth")["max_health"]), 420.0), "Remote Golem stat override applied")
	assert(el_script.get_info("H")["name"] == "Hidrogen Remote", "Remote element override applied")

	gd_rc.apply_server_player_state({
		"player": {"id": "srv-uuid-1", "display_name": "Nova", "emblem_id": "O", "title": "Pemburu Golem"},
		"campaign": {"highest_unlocked_stage": 3, "cleared_stages": {"stage_1": true}, "stage_best_times": {"stage_1": 31.5}, "unlocked_elements": ["H", "O", "Mg", "C", "Na"]},
		"loadout": {"slot_0_weapon_id": "h2o_sword", "slot_1_weapon_id": "naoh_spear", "active_slot": 1},
		"achievements": {"unlocked": {"first_spark": 1700000000}, "stats": {"reactions": 7}, "sets": {"crafted_weapons": ["h2o_sword"]}},
	})
	assert(gd_rc.get_player_name() == "Nova" and gd_rc.highest_unlocked_stage == 3 and gd_rc.unlocked_elements.has("Na"), "Server player state applied")
	var payload_out: Dictionary = gd_rc.build_progress_payload("mobile")
	assert(payload_out["settings"]["device_profile"] == "mobile" and payload_out["loadout"]["slot_1_weapon_id"] == "naoh_spear", "Progress payload serializes cleanly")

	# Non-destructive merge: local unsynced achievements/stages must survive empty server pull & mark backfill needed
	gd_rc.unlocked_achievements["iron_parry"] = 1700000100
	gd_rc.cleared_stages["stage_2"] = true
	gd_rc.apply_server_player_state({
		"campaign": {"highest_unlocked_stage": 1, "cleared_stages": {"stage_1": true}, "stage_best_times": {"stage_1": 35.0}, "unlocked_elements": ["H", "O", "Mg", "C"]},
		"achievements": {"unlocked": {"first_spark": 1700000000}, "stats": {"reactions": 2}, "sets": {"crafted_weapons": ["h2o_sword"]}},
	})
	assert(gd_rc.is_achievement_unlocked("iron_parry") and gd_rc.is_achievement_unlocked("first_spark"), "Non-destructive merge preserves local & server achievements")
	assert(bool(gd_rc.cleared_stages.get("stage_2", false)) and gd_rc.highest_unlocked_stage == 3, "Non-destructive merge preserves higher local campaign progress")
	assert(is_equal_approx(float(gd_rc.stage_best_times.get("stage_1", 99.0)), 31.5), "Non-destructive merge keeps faster local stage best time")
	assert(gd_rc._local_ahead_after_pull == true, "Flags backfill sync when local is ahead of server")
	gd_rc.set_loadout("h2o_sword", "")
	assert(gd_rc.build_progress_payload("desktop")["loadout"]["slot_1_weapon_id"] == null, "Empty slot_1 serializes as null")
	gd_rc.reset_remote_config()
	gd_rc.free()

	# BootUpdater scene smoke check
	var boot_scene := (load("res://scenes/boot_updater.tscn") as PackedScene).instantiate()
	assert(boot_scene != null and boot_scene.get_node_or_null("%ProgressBar") != null, "BootUpdater scene instantiates cleanly")
	boot_scene.free()

	# Leaderboard cache round-trip & LeaderboardPanel smoke check
	var gd_lb = wd_script.new()
	gd_lb.persistence_enabled = true
	gd_lb.online_sync_enabled = false
	gd_lb.leaderboard_cache_path = "user://_verify_lb_cache_tmp.json"
	gd_lb.stage_best_times["stage_1"] = 41.2
	gd_lb._save_leaderboard_cache_stage("stage_1", [{"rank": 1, "player_id": "p1", "display_name": "Aria", "emblem_id": "H", "title": "Pemburu Golem", "best_time_sec": 30.5}], {"rank": 2, "best_time_sec": 41.2}, 1766062000)
	var cached_lb: Dictionary = gd_lb.get_cached_leaderboard("stage_1")
	assert((cached_lb.get("entries", []) as Array).size() == 1 and str(cached_lb["entries"][0]["display_name"]) == "Aria", "Leaderboard cache round-trip works")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_lb_cache_tmp.json"))
	gd_lb.free()

	game_data_autoload.set_player_profile("Aria", "Cl", game_data_autoload.PROFILE_TITLES[0])
	game_data_autoload.has_played_intro = true
	var mm_lb := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(mm_lb)
	var lb_btn: Button = mm_lb._leaderboard_btn
	var lb_panel = mm_lb._leaderboard_panel
	assert(lb_btn != null and lb_btn.custom_minimum_size.y >= 44.0, "LeaderboardButton >= 44px")
	assert(lb_panel != null and lb_panel.visible == false and lb_panel.is_processing_input() == false, "Hidden LeaderboardPanel disables _input")
	lb_panel.open(0)
	assert(lb_panel.visible == true and lb_panel.is_processing_input() == true and lb_panel._stage_option.item_count == game_data_autoload.CAMPAIGN_STAGES.size() + 1, "Opened LeaderboardPanel lists all stages + Creative & listens for ESC")
	lb_panel._stage_option.select(game_data_autoload.CAMPAIGN_STAGES.size())
	assert(lb_panel._selected_stage_id() == "creative", "Last leaderboard option maps to creative survival scope")
	var esc_lb := InputEventKey.new()
	esc_lb.physical_keycode = KEY_ESCAPE
	esc_lb.pressed = true
	lb_panel._sfx_click.stream = null
	lb_panel._input(esc_lb)
	assert(lb_panel.visible == false and lb_panel.is_processing_input() == false, "ESC closes LeaderboardPanel cleanly")

	# CommandListPanel quick-guide check (3 tabs, >=44px controls, ESC close, idle off)
	var cmd_btn: Button = mm_lb._command_list_btn
	assert(cmd_btn != null and cmd_btn.custom_minimum_size.y >= 44.0, "CommandListButton >= 44px")
	mm_lb._sfx_click_player.stream = null
	mm_lb._on_command_list_pressed()
	var cmd_panel = mm_lb._command_list_panel
	assert(cmd_panel != null and cmd_panel.visible == true and cmd_panel.is_processing_input() == true, "CommandListPanel opens & listens for ESC")
	assert(cmd_panel._list_vbox.get_child_count() == 10, "Controls tab lists all 10 controls")
	cmd_panel.select_tab(1)
	assert(cmd_panel._list_vbox.get_child_count() == 5, "Weapons tab lists all 5 weapon classes")
	cmd_panel.select_tab(2)
	assert(cmd_panel._list_vbox.get_child_count() == 5, "Reactions tab lists all 5 unique chain reactions")
	cmd_panel._sfx_click.stream = null
	cmd_panel._input(esc_lb)
	assert(cmd_panel.visible == false and cmd_panel.is_processing_input() == false, "ESC closes CommandListPanel cleanly")

	root.remove_child(mm_lb)
	mm_lb.free()
	game_data_autoload.reset_player_profile()

	# Creative Endless Survival scaling, player 200 HP + heal, and best survival persistence
	var main_script := load("res://scripts/main.gd")
	var sc0: Dictionary = main_script.get_creative_scales(0)
	var sc1: Dictionary = main_script.get_creative_scales(1)
	var sc3: Dictionary = main_script.get_creative_scales(3)
	assert(int(sc0["tier"]) == 1 and is_equal_approx(float(sc0["hp_scale"]), 1.0) and is_equal_approx(float(sc0["damage_scale"]), 1.0), "Tier 1 creative scale is 1.0x")
	assert(int(sc1["tier"]) == 2 and float(sc1["hp_scale"]) > float(sc0["hp_scale"]) and float(sc1["damage_scale"]) > float(sc0["damage_scale"]), "Tier 2 HP & Damage scale strictly increases")
	assert(float(sc3["hp_scale"]) > float(sc1["hp_scale"]) and float(main_script.get_creative_scales(99)["hp_scale"]) <= main_script.CREATIVE_HP_MAX_MULT + 0.001, "Creative HP scale capped safely")

	var player_script := load("res://scripts/player.gd")
	var p_chk = player_script.new()
	assert(is_equal_approx(float(p_chk.max_health), 200.0), "Player default max_health restored to 200.0")
	p_chk.current_health = 150.0
	var healed_amt: float = p_chk.heal(20.0)
	assert(is_equal_approx(healed_amt, 20.0) and is_equal_approx(p_chk.current_health, 170.0), "Player heal restores HP cleanly")
	p_chk.heal(999.0)
	assert(is_equal_approx(p_chk.current_health, 200.0), "Player heal clamps to max_health")
	p_chk.free()

	var gd_cr = wd_script.new()
	gd_cr.persistence_enabled = true
	gd_cr.online_sync_enabled = false
	gd_cr.save_path = "user://_verify_creative_tmp.cfg"
	var cr_r1: Dictionary = gd_cr.record_creative_survival(185.5, 9, 3)
	assert(bool(cr_r1["is_new_best_time"]) == true and is_equal_approx(float(cr_r1["best_time"]), 185.5), "First creative survival record saved")
	var cr_r2: Dictionary = gd_cr.record_creative_survival(90.0, 4, 2)
	assert(bool(cr_r2["is_new_best_time"]) == false and is_equal_approx(float(cr_r2["best_time"]), 185.5), "Shorter run does not overwrite best survival time")
	var gd_cr2 = wd_script.new()
	gd_cr2.persistence_enabled = true
	gd_cr2.online_sync_enabled = false
	gd_cr2.save_path = "user://_verify_creative_tmp.cfg"
	gd_cr2.load_campaign_progress()
	assert(is_equal_approx(gd_cr2.creative_best_time, 185.5) and gd_cr2.creative_best_kills == 9 and gd_cr2.creative_highest_tier == 3, "Creative survival records persist round-trip")
	var cr_payload: Dictionary = gd_cr2.build_progress_payload("desktop")
	assert(is_equal_approx(float(cr_payload["creative"]["best_survival_sec"]), 185.5), "Progress payload includes creative survival record")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_verify_creative_tmp.cfg"))
	gd_cr.free()
	gd_cr2.free()
	print("VERIFY_API_OTA_OK")

	print("VERIFY_ALL_OPTIMIZATIONS_OK")
	print("VERIFY_CORE_OK")
	quit(0)
