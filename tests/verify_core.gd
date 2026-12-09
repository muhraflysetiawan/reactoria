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
	print("VERIFY_ALL_OPTIMIZATIONS_OK")
	print("VERIFY_CORE_OK")
	quit(0)
