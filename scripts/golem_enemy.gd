extends CharacterBody3D
class_name GolemEnemy

## Script AI Musuh Golem Berbasis Fisik
## Mendukung 5 Varian Elemen: Earth, Ice, Lava, Lightning, Wind
## Dilengkapi sistem State Machine, Navigasi Fisik, Animasi Realistis, Serangan Hantam Tanah, dan Health System

enum Element {EARTH, ICE, LAVA, LIGHTNING, WIND}
enum State {IDLE, PATROL, CHASE, ATTACK, HIT, DEAD}

signal died(golem: Node)
signal hit_taken(golem: Node)

const SPECIAL_ATTACK_SCENES = {
	Element.WIND: preload("res://assets/3dassets/golem/wind/shinra_tensei.glb"),
	Element.EARTH: preload("res://assets/3dassets/golem/earth/doton_doryuheki.glb"),
	Element.ICE: preload("res://assets/3dassets/golem/ice/ice-spike.glb"),
	Element.LAVA: preload("res://assets/3dassets/golem/lava/lava-ball.glb"),
	Element.LIGHTNING: preload("res://assets/3dassets/golem/lightning/lightning_v2.glb"),
}

@export_group("Golem Identity")
@export var element_type: Element = Element.EARTH
@export var golem_title: String = "Stone Colossus"
@export var element_color: Color = Color(0.4, 0.85, 0.4)

@export_group("Combat Stats")
@export var max_health: float = 250.0
@export var attack_damage: float = 30.0
@export var attack_cooldown: float = 0.5
@export var attack_range: float = 1.5
@export var detection_range: float = 10.0
@export var patrol_range: float = 5.0

@export_group("Special Attack")
@export var special_attack_scene: PackedScene = null
@export var special_attack_cooldown: float = 7.0
@export var special_attack_damage: float = 36.0
@export var special_attack_range: float = 4.5

@export_group("Movement")
@export var walk_speed: float = 2.4
@export var chase_speed: float = 3
@export var rotation_speed: float = 4.5
@export var gravity: float = 18.0

var current_health: float = 250.0
var current_state: State = State.IDLE
var player: CharacterBody3D = null
var spawn_point: Vector3 = Vector3.ZERO
var patrol_target: Vector3 = Vector3.ZERO
var is_aggroed: bool = false

var anim_player: AnimationPlayer = null
var state_timer: float = 0.0
var attack_timer: float = 0.0
var special_attack_timer: float = 0.0
var current_attack_variant: String = ""
var current_attack_duration: float = 1.0
var current_attack_hit_time: float = 0.35
var has_dealt_damage_this_attack: bool = false
var label_title: Label3D = null
var label_hp: Label3D = null
var label_status: Label3D = null
var model_node: Node3D = null
var collision_shape: CollisionShape3D = null
var _body_meshes: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D = null
var _flash_seq: int = 0

var active_status: String = ""
var status_timer: float = 0.0
var status_tick_accum: float = 0.0
var status_dps: float = 0.0

func _ready() -> void:
	add_to_group("enemies")
	spawn_point = global_position
	current_health = max_health
	
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = true
	
	model_node = get_node_or_null("Model")
	collision_shape = get_node_or_null("CollisionShape3D")
	if model_node:
		_collect_meshes(model_node)
	
	_find_anim_player(self)
	_setup_overhead_ui()
	_apply_elemental_identity()
	
	if not special_attack_scene and SPECIAL_ATTACK_SCENES.has(element_type):
		special_attack_scene = SPECIAL_ATTACK_SCENES[element_type]
	
	# Cari player di tree
	player = get_tree().get_first_node_in_group("player")
	if not player:
		# Fallback cari berdasarkan nama
		var p = get_parent().find_child("Player", true, false)
		if p is CharacterBody3D:
			player = p

	_set_state(State.IDLE)

func _find_anim_player(node: Node) -> void:
	if node is AnimationPlayer:
		anim_player = node
		return
	for c in node.get_children():
		_find_anim_player(c)
		if anim_player:
			return

func _apply_elemental_identity() -> void:
	match element_type:
		Element.EARTH:
			golem_title = "Mossback Colossus [Earth]"
			element_color = Color(0.45, 0.30, 0.16)
		Element.ICE:
			golem_title = "Frostcrag Colossus [Ice]"
			element_color = Color(0.4, 0.85, 1.0)
		Element.LAVA:
			golem_title = "Molten Titan [Lava]"
			element_color = Color(1.0, 0.45, 0.15)
		Element.LIGHTNING:
			golem_title = "Stormheart Golem [Lightning]"
			element_color = Color(1.0, 0.9, 0.25)
		Element.WIND:
			golem_title = "Cyan Tempest [Wind]"
			element_color = Color(0.3, 0.95, 0.85)

	if label_title:
		label_title.text = golem_title
		label_title.modulate = element_color
	_update_hp_display()

func _setup_overhead_ui() -> void:
	var head_y: float = 2.65
	if collision_shape and collision_shape.shape is CapsuleShape3D:
		var cap = collision_shape.shape as CapsuleShape3D
		head_y = collision_shape.position.y + (cap.height * collision_shape.scale.y) * 0.5 + 0.35
	elif model_node:
		head_y = 1.65 * abs(model_node.scale.y) + 0.35

	# Nama Golem Billboard di atas kepala
	label_title = Label3D.new()
	label_title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_title.position = Vector3(0, head_y + 0.25, 0)
	label_title.font_size = 28
	label_title.outline_size = 6
	label_title.outline_modulate = Color.BLACK
	label_title.text = golem_title
	label_title.modulate = element_color
	add_child(label_title)
	
	# Status Kimia Billboard di atas nama golem
	label_status = Label3D.new()
	label_status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_status.position = Vector3(0, head_y + 0.56, 0)
	label_status.font_size = 22
	label_status.outline_size = 5
	label_status.outline_modulate = Color.BLACK
	label_status.visible = false
	add_child(label_status)

	# Bar HP Text
	label_hp = Label3D.new()
	label_hp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_hp.position = Vector3(0, head_y, 0)
	label_hp.font_size = 22
	label_hp.outline_size = 4
	label_hp.outline_modulate = Color.BLACK
	add_child(label_hp)
	_update_hp_display()

func _update_status_display() -> void:
	if not label_status:
		return
	if active_status.is_empty() or status_timer <= 0.0 or current_state == State.DEAD:
		label_status.visible = false
		return
	var meta: Dictionary = GameData.STATUS_DISPLAY.get(active_status, {})
	var lbl: String = meta.get("label", active_status.to_upper())
	label_status.text = "[%s %ds]" % [lbl, ceili(status_timer)]
	label_status.modulate = meta.get("color", Color.WHITE)
	label_status.visible = true

func _update_hp_display() -> void:
	if not label_hp:
		return
	var pct = max(0, int((current_health / max_health) * 100.0))
	var bar_filled = int(pct / 10.0)
	var bar_empty = 10 - bar_filled
	var bar_str = "█".repeat(bar_filled) + "░".repeat(bar_empty)
	label_hp.text = "[%s] %d / %d HP" % [bar_str, int(current_health), int(max_health)]
	if pct > 50:
		label_hp.modulate = Color(0.3, 0.95, 0.4)
	elif pct > 25:
		label_hp.modulate = Color(1.0, 0.8, 0.2)
	else:
		label_hp.modulate = Color(0.95, 0.25, 0.2)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	if current_state == State.DEAD:
		velocity.x = lerp(velocity.x, 0.0, 10.0 * delta)
		velocity.z = lerp(velocity.z, 0.0, 10.0 * delta)
		if not is_on_floor() or velocity.length_squared() > 0.001:
			move_and_slide()
		if model_node:
			model_node.position.y = lerp(model_node.position.y, 0.35, 3.0 * delta)
		return

	if attack_timer > 0.0:
		attack_timer -= delta
	if special_attack_timer > 0.0:
		special_attack_timer -= delta
	state_timer += delta
	_process_chemical_status(delta)
	if current_state == State.DEAD:
		return

	# Cari player jika belum terdeteksi
	if not is_instance_valid(player):
		var p = get_parent().find_child("Player", true, false)
		if p is CharacterBody3D:
			player = p

	var player_alive = _is_player_alive()
	var dist_to_player = 999.0
	if player_alive:
		dist_to_player = global_position.distance_to(player.global_position)

	# State Machine Logic
	match current_state:
		State.IDLE:
			velocity.x = lerp(velocity.x, 0.0, 8.0 * delta)
			velocity.z = lerp(velocity.z, 0.0, 8.0 * delta)
			
			if player_alive and (dist_to_player <= detection_range or is_aggroed):
				if attack_timer > 0.0:
					# Masih cooldown serangan: tetap IDLE dan tetap menghadap player
					if is_instance_valid(player):
						var to_p = player.global_position - global_position
						to_p.y = 0.0
						_rotate_towards(to_p.normalized(), delta * 3.0)
				elif dist_to_player <= attack_range or (dist_to_player <= special_attack_range and special_attack_timer <= 0.0):
					_set_state(State.ATTACK)
				else:
					_set_state(State.CHASE)
			elif state_timer >= 3.5:
				_pick_patrol_target()
				_set_state(State.PATROL)

		State.PATROL:
			if player_alive and (dist_to_player <= detection_range or is_aggroed):
				_set_state(State.CHASE)
			else:
				var to_target = patrol_target - global_position
				to_target.y = 0.0
				var dist = to_target.length()
				if dist <= 1.2 or state_timer >= 8.0:
					_set_state(State.IDLE)
				else:
					var dir = to_target.normalized()
					var spd_mult: float = 0.85 if active_status == "wet" else 1.0
					velocity.x = dir.x * walk_speed * spd_mult
					velocity.z = dir.z * walk_speed * spd_mult
					_rotate_towards(dir, delta)

		State.CHASE:
			if not player_alive or (dist_to_player > detection_range * 1.35 and not is_aggroed):
				is_aggroed = false
				_set_state(State.IDLE)
			elif dist_to_player <= attack_range or (dist_to_player <= special_attack_range and special_attack_timer <= 0.0):
				if attack_timer <= 0.0:
					_set_state(State.ATTACK)
				else:
					# Player sudah dalam jangkauan tapi masih cooldown: beralih ke IDLE agar tidak lari di tempat
					_set_state(State.IDLE)
			else:
				var to_player = player.global_position - global_position
				to_player.y = 0.0
				var dir = to_player.normalized()
				var spd_mult: float = 0.85 if active_status == "wet" else 1.0
				velocity.x = dir.x * chase_speed * spd_mult
				velocity.z = dir.z * chase_speed * spd_mult
				_rotate_towards(dir, delta)

		State.ATTACK:
			if not player_alive:
				_set_state(State.IDLE)
				return

			velocity.x = lerp(velocity.x, 0.0, 12.0 * delta)
			velocity.z = lerp(velocity.z, 0.0, 12.0 * delta)
			
			# Orientasikan badan ke player di awal serangan
			var aim_dur = 0.85 if (element_type == Element.LAVA and current_attack_variant == "Spesial Attack") else 0.4
			if state_timer < aim_dur and is_instance_valid(player):
				var to_p = player.global_position - global_position
				to_p.y = 0.0
				_rotate_towards(to_p.normalized(), delta * 2.0)

			# Frame hentakan serangan
			if state_timer >= current_attack_hit_time and not has_dealt_damage_this_attack:
				has_dealt_damage_this_attack = true
				if current_attack_variant == "Spesial Attack":
					_execute_special_attack()
				else:
					_execute_ground_slam()

			# Selesai animasi serangan
			if state_timer >= current_attack_duration:
				attack_timer = attack_cooldown
				_set_state(State.IDLE)

		State.HIT:
			velocity.x = lerp(velocity.x, 0.0, 8.0 * delta)
			velocity.z = lerp(velocity.z, 0.0, 8.0 * delta)
			if state_timer >= 0.4:
				if dist_to_player <= attack_range:
					_set_state(State.ATTACK if attack_timer <= 0.0 else State.IDLE)
				elif player_alive:
					_set_state(State.CHASE)
				else:
					_set_state(State.IDLE)

	move_and_slide()

func _set_state(new_state: State) -> void:
	current_state = new_state
	state_timer = 0.0
	
	if not anim_player:
		return
		
	match new_state:
		State.IDLE:
			anim_player.speed_scale = 1.0
			if anim_player.has_animation("Idle"):
				anim_player.play("Idle", 0.3)
		State.PATROL:
			anim_player.speed_scale = 0.85
			if anim_player.has_animation("Walking"):
				anim_player.play("Walking", 0.25)
		State.CHASE:
			anim_player.speed_scale = 1
			if anim_player.has_animation("Running"):
				anim_player.play("Running", 0.2)
		State.ATTACK:
			anim_player.speed_scale = 1.0
			has_dealt_damage_this_attack = false
			
			var can_special = special_attack_timer <= 0.0 and (special_attack_scene != null or anim_player.has_animation("Spesial Attack"))
			if can_special:
				current_attack_variant = "Spesial Attack"
				special_attack_timer = special_attack_cooldown
				if element_type == Element.LAVA:
					current_attack_duration = 1.35
					current_attack_hit_time = 0.0
				else:
					current_attack_duration = 1.0
					current_attack_hit_time = 0.35
			else:
				var normals: Array[String] = []
				if anim_player.has_animation("Attack1"):
					normals.append("Attack1")
				if anim_player.has_animation("Attack2"):
					normals.append("Attack2")
				if anim_player.has_animation("Attack 1"):
					normals.append("Attack 1")
				if anim_player.has_animation("Attack 2"):
					normals.append("Attack 2")
				if normals.is_empty() and anim_player.has_animation("Attack"):
					normals.append("Attack")
				
				current_attack_variant = normals.pick_random() if not normals.is_empty() else "Attack1"
				current_attack_duration = 0.67
				current_attack_hit_time = 0.32
			
			if anim_player.has_animation(current_attack_variant):
				anim_player.play(current_attack_variant, 0.15)
			elif anim_player.has_animation("Attack"):
				anim_player.play("Attack", 0.15)
			_spawn_attack_telegraph()
		State.HIT:
			anim_player.speed_scale = 1.0
			_play_golem_sfx("res://assets/audio/sword_hit.wav", 0.7, -3.0)
			if anim_player.has_animation("Hit"):
				anim_player.play("Hit", 0.1)
		State.DEAD:
			remove_from_group("enemies")
			active_status = ""
			status_timer = 0.0
			status_dps = 0.0
			if label_status:
				label_status.hide()
			_play_golem_sfx("res://assets/audio/water_sword/charged-up-sword-slash.MP3", 0.48, 0.0)
			died.emit(self)
			collision_layer = 0
			collision_mask = 1
			if anim_player:
				anim_player.speed_scale = 1.0
				if anim_player.has_animation("Dead"):
					anim_player.play("Dead", 0.1)
					await anim_player.animation_finished
				elif anim_player.has_animation("Die"):
					anim_player.play("Die", 0.1)
					await anim_player.animation_finished

			_spawn_death_particles()

			if model_node:
				model_node.hide()
			if label_title:
				label_title.hide()
			if label_hp:
				label_hp.hide()
			if collision_shape:
				collision_shape.set_deferred("disabled", true)
			set_physics_process(false)

func _spawn_death_particles() -> void:
	var parent_node = get_parent()
	if not parent_node:
		parent_node = self

	# Partikel cahaya elemen terbang ke atas
	var p = CPUParticles3D.new()
	parent_node.add_child(p)
	p.global_position = global_position + Vector3(0, 0.4, 0)
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 0.2
	p.lifetime = 1.8
	p.amount = 32
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.8, 0.3, 0.8)
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3(0, 3.5, 0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = element_color
	mat.emission_enabled = true
	mat.emission = element_color
	mat.emission_energy_multiplier = 4.5
	
	var sphere = SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.16
	sphere.material = mat
	p.mesh = sphere
	var tree = get_tree()
	if tree:
		tree.create_timer(2.0, false).timeout.connect(p.queue_free)
	else:
		p.queue_free()

	# Efek cahaya OmniLight3D mengikuti warna elemen
	var light = OmniLight3D.new()
	parent_node.add_child(light)
	light.global_position = global_position + Vector3(0, 0.8, 0)
	light.light_color = element_color
	light.light_energy = 4.0
	light.omni_range = 8.0
	
	if tree:
		var tw = light.create_tween()
		tw.tween_property(light, "global_position:y", light.global_position.y + 3.0, 1.8)
		tw.parallel().tween_property(light, "light_energy", 0.0, 1.8)
		tw.tween_callback(light.queue_free)
	else:
		light.queue_free()

func _rotate_towards(target_dir: Vector3, delta: float) -> void:
	if target_dir.length_squared() < 0.001:
		return
	var target_yaw = atan2(-target_dir.x, -target_dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, rotation_speed * delta)

func _pick_patrol_target() -> void:
	var angle = randf() * TAU
	var dist = randf_range(3.0, patrol_range)
	patrol_target = spawn_point + Vector3(cos(angle) * dist, 0, sin(angle) * dist)

func _is_player_alive() -> bool:
	if not is_instance_valid(player):
		return false
	if "is_dead" in player and player.is_dead:
		return false
	if "current_health" in player and player.current_health <= 0.0:
		return false
	return true

func _get_outgoing_damage(base_dmg: float) -> float:
	return base_dmg * (0.8 if active_status == "alkali" else 1.0)

func _execute_ground_slam() -> void:
	_play_golem_sfx("res://assets/audio/sword_swing3.wav", 0.55, 1.0)
	# Efek hantam tanah: cek jarak ke player
	if _is_player_alive():
		var d = global_position.distance_to(player.global_position)
		if d <= attack_range * 1.25:
			# Player terkena hantaman golem!
			var knock_dir = (player.global_position - global_position).normalized()
			knock_dir.y = 0.4
			if "velocity" in player:
				player.velocity += knock_dir * 12.0
			var dmg := _get_outgoing_damage(attack_damage)
			if player.has_method("take_damage"):
				player.take_damage(dmg)
			print("[Golem %s] Menghantam player dengan damage %d!" % [golem_title, dmg])

func _execute_special_attack() -> void:
	var parent_scene = get_parent()
	if not parent_scene:
		parent_scene = self
	
	match element_type:
		Element.WIND:
			_execute_shinra_tensei(parent_scene)
		Element.EARTH:
			_execute_doton_doryuheki(parent_scene)
		Element.ICE:
			_execute_ice_spike(parent_scene)
		Element.LAVA:
			_execute_throw_lava_ball(parent_scene)
		Element.LIGHTNING:
			_execute_thunderstruck(parent_scene)
		_:
			_execute_fallback_special(parent_scene)

func _execute_shinra_tensei(parent_scene: Node) -> void:
	_play_golem_sfx("res://assets/audio/water_sword/charged-up-sword-slash.MP3", 0.6, 2.0)
	if special_attack_scene:
		var effect = special_attack_scene.instantiate()
		parent_scene.add_child(effect)
		var center_y: float = collision_shape.position.y if collision_shape else 1.2
		effect.global_position = global_position + Vector3(0, center_y, 0)
		effect.global_rotation = global_rotation
		effect.scale = Vector3(1.8, 1.8, 1.8)
		
		# Putar animasi model Shinra Tensei
		var eff_anim: AnimationPlayer = null
		if effect is AnimationPlayer:
			eff_anim = effect
		else:
			eff_anim = effect.find_child("AnimationPlayer", true, false) as AnimationPlayer
		
		if eff_anim:
			if eff_anim.has_animation("Spesial Attack"):
				eff_anim.play("Spesial Attack")
			elif not eff_anim.get_animation_list().is_empty():
				eff_anim.play(eff_anim.get_animation_list()[0])
		
		var tree = get_tree()
		if tree:
			tree.create_timer(1.1, false).timeout.connect(effect.queue_free)
		else:
			effect.queue_free()

	# Efek tolak Shinra Tensei (Almighty Push) ke player
	if _is_player_alive():
		var dist = global_position.distance_to(player.global_position)
		if dist <= 7.0:
			var push_dir = (player.global_position - global_position).normalized()
			if push_dir.length_squared() < 0.001:
				push_dir = -global_transform.basis.z
			push_dir.y = 0.35
			
			if "velocity" in player:
				player.velocity += push_dir.normalized() * 22.0
			var dmg := _get_outgoing_damage(special_attack_damage)
			if player.has_method("take_damage"):
				player.take_damage(dmg)
			print("[Golem %s] Shinra Tensei menghempaskan player! Damage %d" % [golem_title, dmg])

func _execute_doton_doryuheki(parent_scene: Node) -> void:
	_play_golem_sfx("res://assets/audio/sword_swing3.wav", 0.48, 3.0)
	var forward = -global_transform.basis.z.normalized()
	if special_attack_scene:
		var wall = special_attack_scene.instantiate()
		parent_scene.add_child(wall)
		var forward_dist = 2.8 if (collision_shape and collision_shape.position.y > 1.3) else 2.2
		wall.global_position = global_position + forward * forward_dist
		wall.global_rotation = global_rotation
		if collision_shape and collision_shape.position.y > 1.3:
			wall.scale = Vector3(1.3, 1.3, 1.3)
		
		# Tambahkan StaticBody3D collision agar menjadi rintangan fisik nyata
		var static_body = StaticBody3D.new()
		var col_shape = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(2.4, 2.2, 1.0)
		col_shape.shape = box
		col_shape.position = Vector3(0, 1.0, 0)
		static_body.add_child(col_shape)
		wall.add_child(static_body)
		
		# Putar animasi model Doton Doryuheki (dinding bangkit dari tanah)
		var wall_anim: AnimationPlayer = null
		if wall is AnimationPlayer:
			wall_anim = wall
		else:
			wall_anim = wall.find_child("AnimationPlayer", true, false) as AnimationPlayer
		
		if wall_anim:
			if wall_anim.has_animation("Doton_Doryuheki"):
				wall_anim.play("Doton_Doryuheki")
			elif not wall_anim.get_animation_list().is_empty():
				wall_anim.play(wall_anim.get_animation_list()[0])
		
		# Dinding bertahan selama ~2.5s lalu tenggelam mulus ke tanah
		var tree = get_tree()
		if tree:
			var tw = wall.create_tween()
			tw.tween_interval(2.5)
			tw.tween_property(wall, "position:y", wall.position.y - 2.8, 0.6)
			tw.tween_callback(wall.queue_free)
		else:
			wall.queue_free()

	# Efek lontaran tanah Doton Doryuheki ke player jika berada di dekat area kemunculan dinding
	if _is_player_alive():
		var forward_dist = 2.8 if (collision_shape and collision_shape.position.y > 1.3) else 2.2
		var wall_spawn_pos = global_position + forward * forward_dist
		var dist_to_wall = wall_spawn_pos.distance_to(player.global_position)
		if dist_to_wall <= 3.6:
			var launch_dir = (player.global_position - global_position).normalized()
			if launch_dir.length_squared() < 0.001:
				launch_dir = forward
			launch_dir.y = 0.8
			
			if "velocity" in player:
				player.velocity += launch_dir.normalized() * 16.0
			var dmg := _get_outgoing_damage(special_attack_damage)
			if player.has_method("take_damage"):
				player.take_damage(dmg)
			print("[Golem %s] Doton Doryuheki menghantam player dari tanah! Damage %d" % [golem_title, dmg])

func _execute_ice_spike(parent_scene: Node) -> void:
	if not special_attack_scene:
		_execute_fallback_special(parent_scene)
		return
	
	var spike_count: int = 5
	var spikes: Array[Node3D] = []
	var back = global_transform.basis.z.normalized()
	var right = global_transform.basis.x.normalized()
	
	# Phase 1: 5 Ice Spike muncul bersamaan secara vertikal di belakang golem
	for i in range(spike_count):
		var spike_root = Node3D.new()
		parent_scene.add_child(spike_root)
		
		var offset_x = (i - 2) * 1.5
		var offset_z = 2.0 + abs(i - 2) * 0.25
		var spawn_height_y: float = 4
		spike_root.global_position = global_position + back * offset_z + right * offset_x + Vector3(0, spawn_height_y, 0)
		
		# Putar model internal agar ujung lancip spike (+Y) searah dengan local -Z wrapper
		var model = special_attack_scene.instantiate()
		model.rotation.x = -PI * 0.5
		spike_root.add_child(model)
		
		# Orientasi awal berdiri tegak lurus secara vertikal
		spike_root.rotation.x = PI * 0.5
		
		var anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim and anim.has_animation("IceAppear"):
			anim.play("IceAppear")
		
		spikes.append(spike_root)
	
	var tree = get_tree()
	if not tree:
		return
	
	# Tunggu animasi kemunculan es selesai
	await tree.create_timer(0.65, false).timeout
	if not is_instance_valid(self) or current_state == State.DEAD:
		for spike in spikes:
			if is_instance_valid(spike):
				spike.queue_free()
		return
	
	# Tentukan target bidikan ke arah tubuh player
	var target_pos: Vector3
	if _is_player_alive():
		target_pos = player.global_position + Vector3(0, 1.0, 0)
	else:
		target_pos = global_position - back * 15.0 + Vector3(0, 1.0, 0)
	
	# Phase 2: Berputar mengarah ke player serempak
	for spike in spikes:
		if not is_instance_valid(spike):
			continue
		var aim_dir = (target_pos - spike.global_position).normalized()
		if aim_dir.is_zero_approx():
			aim_dir = -back
		var look_t = Transform3D.IDENTITY.looking_at(aim_dir, Vector3.UP)
		var rot_tw = spike.create_tween()
		rot_tw.tween_property(spike, "quaternion", look_t.basis.get_rotation_quaternion(), 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	
	# Tunggu proses bidik selesai
	await tree.create_timer(0.4, false).timeout
	if not is_instance_valid(self) or current_state == State.DEAD:
		for spike in spikes:
			if is_instance_valid(spike):
				spike.queue_free()
		return
	
	# Phase 3: Menyerang maju bersamaan
	var spike_dmg = _get_outgoing_damage(special_attack_damage) * 0.45 # ~16 damage per spike
	for spike in spikes:
		if not is_instance_valid(spike):
			continue
		
		var shoot_dir = -spike.global_transform.basis.z.normalized()
		var fly_dist = 28.0
		var fly_target = spike.global_position + shoot_dir * fly_dist
		
		# Area3D untuk deteksi tabrakan
		var area = Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 1 | 2 # Environment & Player
		var col = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 0.65
		col.shape = sphere
		area.add_child(col)
		spike.add_child(area)
		
		var hit_callable = func(body: Node3D):
			if not is_instance_valid(spike):
				return
			if body.is_in_group("player") or body == player:
				if body.has_method("take_damage"):
					body.take_damage(spike_dmg)
				if "velocity" in body:
					body.velocity += shoot_dir * 8.0 + Vector3.UP * 2.5
				print("[Golem %s] Ice Spike mengenai player! Damage %d" % [golem_title, int(spike_dmg)])
			spike.queue_free()
		
		area.body_entered.connect(hit_callable)
		
		var fly_tw = spike.create_tween()
		fly_tw.tween_property(spike, "global_position", fly_target, 1.0)
		fly_tw.tween_callback(spike.queue_free)
	_play_golem_sfx("res://assets/audio/water_sword/charged-slash.MP3", 1.35, -2.0)

func _execute_throw_lava_ball(parent_scene: Node) -> void:
	if not special_attack_scene:
		_execute_fallback_special(parent_scene)
		return

	if anim_player and anim_player.has_animation("Spesial Attack") and anim_player.current_animation != "Spesial Attack":
		anim_player.play("Spesial Attack", 0.15)

	var tree = get_tree()
	if not tree:
		return

	# Pasang ke tangan kanan via BoneAttachment3D
	var skeleton = find_child("Skeleton3D", true, false) as Skeleton3D
	var hand_attach: BoneAttachment3D = null
	if skeleton:
		hand_attach = BoneAttachment3D.new()
		var bone_idx = skeleton.find_bone("RightHand")
		if bone_idx != -1:
			hand_attach.bone_idx = bone_idx
		hand_attach.bone_name = "RightHand"
		skeleton.add_child(hand_attach)

	var ball = special_attack_scene.instantiate()
	var ground_glow = ball.find_child("GroundGlow", true, false)
	if ground_glow:
		ground_glow.visible = false

	# Kompensasi skala armature skeleton (Armature GLB berskala 0.01, Model 1.5 -> total ~0.015)
	# Target ukuran bola lava di dunia nyata: diameter ~1.6m (skala dunia 0.8)
	var target_world_scale: float = 0.8
	var skel_scale: float = 0.015
	if hand_attach and hand_attach.is_inside_tree():
		var s = hand_attach.global_transform.basis.get_scale().x
		if s > 0.0001:
			skel_scale = s
	var target_local_scale = Vector3.ONE * (target_world_scale / skel_scale)

	ball.scale = Vector3.ZERO
	if hand_attach:
		# Posisikan tepat di cekungan telapak tangan (offset lokal bone armature)
		ball.position = Vector3(0, 80, 10)
		hand_attach.add_child(ball)
	else:
		parent_scene.add_child(ball)
		ball.global_position = global_position + Vector3(0, 1.5, 0) - global_transform.basis.z * 1.0

	# Keyframe 0-4 (0.167s): Tunggu tangan membuka dan menadah
	await tree.create_timer(4.0 / 24.0, false).timeout
	if not is_instance_valid(self) or current_state == State.DEAD:
		if is_instance_valid(ball): ball.queue_free()
		if is_instance_valid(hand_attach): hand_attach.queue_free()
		return

	# Keyframe 4-10 (durasi 0.25s): Bola membesar dari scale 0 ke ukuran penuh di telapak tangan
	var tw = ball.create_tween()
	tw.tween_property(ball, "scale", target_local_scale, 18.0 / 24.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Keyframe 10-22 (durasi 0.50s): Bola mengikuti pergerakan tangan saat ancang-ancang lempar
	await tree.create_timer(18.0 / 24.0, false).timeout
	if not is_instance_valid(self) or current_state == State.DEAD:
		if is_instance_valid(ball): ball.queue_free()
		if is_instance_valid(hand_attach): hand_attach.queue_free()
		return

	# Keyframe 22: Lepas bola dari telapak tangan ke scene utama dengan skala dunia nyata
	if hand_attach and is_instance_valid(hand_attach):
		var throw_pos = ball.global_position
		var throw_rot = ball.global_rotation
		hand_attach.remove_child(ball)
		parent_scene.add_child(ball)
		ball.global_position = throw_pos
		ball.global_rotation = throw_rot
		ball.scale = Vector3.ONE * target_world_scale
		hand_attach.queue_free()

	# Tentukan arah tembakan ke target/player
	var target_pos: Vector3
	if _is_player_alive():
		target_pos = player.global_position + Vector3(0, 1.0, 0)
	else:
		target_pos = ball.global_position - global_transform.basis.z * 25.0

	var throw_dir = (target_pos - ball.global_position).normalized()
	if throw_dir.is_zero_approx():
		throw_dir = -global_transform.basis.z

	var fly_dist = 28.0
	var fly_target = ball.global_position + throw_dir * fly_dist

	# Area3D untuk deteksi tabrakan
	var area = Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 1 | 2 # Environment & Player
	var col = CollisionShape3D.new()
	var sphere = SphereShape3D.new()
	sphere.radius = 0.8
	col.shape = sphere
	area.add_child(col)
	ball.add_child(area)

	var lava_dmg := _get_outgoing_damage(special_attack_damage)
	var hit_callable = func(body: Node3D):
		if not is_instance_valid(ball):
			return
		if body.is_in_group("player") or body == player:
			if body.has_method("take_damage"):
				body.take_damage(lava_dmg)
				var burn_tw = body.create_tween()
				for i in 3:
					burn_tw.tween_interval(1.0)
					burn_tw.tween_callback(func():
						if is_instance_valid(body) and body.has_method("take_damage"):
							if "is_dead" in body and body.is_dead:
								burn_tw.kill()
								return
							body.take_damage(5.0)
					)
			if "velocity" in body:
				body.velocity += throw_dir * 14.0 + Vector3.UP * 3.0
			print("[Golem %s] Lava Ball mengenai player! Damage %d" % [golem_title, int(special_attack_damage)])
		ball.queue_free()

	area.body_entered.connect(hit_callable)

	var fly_tw = ball.create_tween()
	fly_tw.tween_property(ball, "global_position", fly_target, 0.9)
	fly_tw.parallel().tween_property(ball, "rotation:x", ball.rotation.x + PI * 4.0, 0.9)
	fly_tw.tween_callback(ball.queue_free)
	_play_golem_sfx("res://assets/audio/water_sword/charged-slash.MP3", 0.65, 0.0, ball.global_position)

static var _thunderstruck_anim: Animation = null

func _execute_thunderstruck(parent_scene: Node) -> void:
	if not special_attack_scene:
		_execute_fallback_special(parent_scene)
		return
	
	var tree = get_tree()
	if not tree:
		return

	var strike_pos = player.global_position if _is_player_alive() else (global_position - global_transform.basis.z * 4.0)
	_spawn_telegraph_ring(strike_pos, 4.2, 0.37, Color(1.0, 0.88, 0.25))
	var effect = special_attack_scene.instantiate()
	parent_scene.add_child(effect)
	effect.global_position = strike_pos

	var eff_anim = effect.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if eff_anim:
		var lib = eff_anim.get_animation_library("")
		if _thunderstruck_anim == null:
			_thunderstruck_anim = Animation.new()
			var max_len = 0.0
			for anim_name in lib.get_animation_list():
				var anim = lib.get_animation(anim_name)
				max_len = max(max_len, anim.length)
				for t in anim.get_track_count():
					if anim.track_get_key_count(t) > 1:
						var nt = _thunderstruck_anim.add_track(anim.track_get_type(t))
						_thunderstruck_anim.track_set_path(nt, anim.track_get_path(t))
						_thunderstruck_anim.track_set_interpolation_type(nt, anim.track_get_interpolation_type(t))
						for k in anim.track_get_key_count(t):
							_thunderstruck_anim.track_insert_key(nt, anim.track_get_key_time(t, k), anim.track_get_key_value(t, k), anim.track_get_key_transition(t, k))
			_thunderstruck_anim.length = max_len
		if not lib.has_animation("Thunderstruck"):
			lib.add_animation("Thunderstruck", _thunderstruck_anim)
		eff_anim.play("Thunderstruck")

	var cloud_light = effect.find_child("VFX_Light_Cloud", true, false) as OmniLight3D
	var impact_light = effect.find_child("VFX_Light_Impact", true, false) as OmniLight3D
	if cloud_light:
		cloud_light.light_energy = 2.5

	await tree.create_timer(0.37, false).timeout
	if not is_instance_valid(effect):
		return

	_play_golem_sfx("res://assets/audio/golem/lightning/lightning-skill_golem.mp3", 1.0, 2.0, strike_pos)

	if impact_light:
		impact_light.light_energy = 8.0
		var tw = effect.create_tween()
		tw.tween_property(impact_light, "light_energy", 0.0, 0.5)

	if _is_player_alive():
		var dist = strike_pos.distance_to(player.global_position)
		if dist <= 4.2:
			var knock_dir = (player.global_position - strike_pos).normalized()
			if knock_dir.is_zero_approx():
				knock_dir = -global_transform.basis.z
			knock_dir.y = 0.6
			if "velocity" in player:
				player.velocity += knock_dir.normalized() * 16.0
			var dmg := _get_outgoing_damage(special_attack_damage)
			if player.has_method("take_damage"):
				player.take_damage(dmg)
			print("[Golem %s] Thunderstruck menyambar player! Damage %d" % [golem_title, int(dmg)])

	tree.create_timer(1.0, false).timeout.connect(func():
		if is_instance_valid(effect):
			effect.queue_free()
	)
	

func _execute_fallback_special(parent_scene: Node) -> void:
	if special_attack_scene:
		var eff = special_attack_scene.instantiate()
		parent_scene.add_child(eff)
		eff.global_position = global_position
		eff.global_rotation = global_rotation
		var anim = eff.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim and not anim.get_animation_list().is_empty():
			anim.play(anim.get_animation_list()[0])
		var tree = get_tree()
		if tree:
			tree.create_timer(1.5, false).timeout.connect(eff.queue_free)
	
	_execute_ground_slam()

func _process_chemical_status(delta: float) -> void:
	if active_status.is_empty():
		return
	status_timer -= delta
	if status_dps > 0.0:
		status_tick_accum += delta
		while status_tick_accum >= 1.0:
			status_tick_accum -= 1.0
			_apply_status_dot(status_dps)
			if current_state == State.DEAD:
				return
	if status_timer <= 0.0:
		active_status = ""
		status_timer = 0.0
		status_dps = 0.0
		status_tick_accum = 0.0
	_update_status_display()

func _apply_status_dot(dot_dmg: float) -> void:
	if current_state == State.DEAD:
		return
	current_health = max(0.0, current_health - dot_dmg)
	_update_hp_display()
	var meta: Dictionary = GameData.STATUS_DISPLAY.get(active_status, {})
	_spawn_floating_text("-%d" % roundi(dot_dmg), meta.get("color", Color.ORANGE), 0.85)
	if current_health <= 0.0:
		is_aggroed = false
		_set_state(State.DEAD)

func take_damage(amount: float, weapon_data: Dictionary = {}, allow_reaction: bool = true) -> void:
	if current_state == State.DEAD:
		return

	var vuln_mult := 1.0
	if active_status == "acid":
		vuln_mult = 1.25
	elif active_status == "brittle":
		vuln_mult = 1.20

	var total_damage := amount * vuln_mult
	var triggered_stagger := false

	if not weapon_data.is_empty() and allow_reaction:
		var eval: Dictionary = GameData.evaluate_hit(weapon_data, element_type, active_status)
		var elem_mult: float = float(eval["multiplier"])
		var rx_bonus: float = float(eval["reaction_bonus"])
		total_damage = amount * vuln_mult * elem_mult + rx_bonus

		var next_status: String = eval["apply_status"]
		if bool(eval["consumed_status"]) and next_status.is_empty():
			active_status = ""
			status_timer = 0.0
			status_dps = 0.0
			status_tick_accum = 0.0
		elif not next_status.is_empty():
			if active_status != next_status:
				status_tick_accum = 0.0
			active_status = next_status
			status_timer = float(eval["status_duration"])
			status_dps = float(eval["status_dps"])
		_update_status_display()

		var rx_name: String = eval["reaction_name"]
		var eff_tag: String = eval["effectiveness_tag"]
		if not rx_name.is_empty():
			triggered_stagger = bool(eval["reaction_stagger"])
			var rx_col: Color = eval["reaction_color"]
			_spawn_floating_text("%s %d" % [rx_name, roundi(total_damage)], rx_col, 1.35)
			_spawn_reaction_burst(rx_col)
			var aoe_rad: float = float(eval["reaction_aoe"])
			if aoe_rad > 0.0 and is_inside_tree() and get_tree():
				var splash := rx_bonus * 0.75
				for other in get_tree().get_nodes_in_group("enemies"):
					if other != self and is_instance_valid(other) and other.has_method("take_damage"):
						if global_position.distance_to(other.global_position) <= aoe_rad:
							other.take_damage(splash, {}, false)
		elif not eff_tag.is_empty():
			var col := Color(0.45, 1.0, 0.6) if elem_mult > 1.0 else Color(0.75, 0.75, 0.78)
			_spawn_floating_text("%d %s" % [roundi(total_damage), eff_tag], col, 1.1 if elem_mult > 1.0 else 0.9)
		else:
			_spawn_floating_text("%d" % roundi(total_damage), Color(0.95, 0.92, 0.85), 1.0)
	else:
		_spawn_floating_text("%d" % roundi(total_damage), Color(0.95, 0.92, 0.85), 0.95)

	current_health = max(0.0, current_health - total_damage)
	_update_hp_display()
	_flash_hit_material()
	hit_taken.emit(self)
	
	if current_health <= 0.0:
		is_aggroed = false
		_set_state(State.DEAD)
	else:
		is_aggroed = true
		if is_instance_valid(player):
			var to_p = player.global_position - global_position
			to_p.y = 0.0
			if not to_p.is_zero_approx():
				_rotate_towards(to_p.normalized(), 1.0)
		if triggered_stagger or current_state != State.ATTACK:
			_set_state(State.HIT)

func _spawn_floating_text(msg: String, col: Color, scale_mult: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var parent_node := get_parent()
	if not parent_node:
		parent_node = self
	var lbl := Label3D.new()
	parent_node.add_child(lbl)
	var base_y: float = (label_title.position.y + 0.3) if label_title else 2.8
	lbl.global_position = global_position + Vector3(randf_range(-0.35, 0.35), base_y, randf_range(-0.2, 0.2))
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.text = msg
	lbl.font_size = roundi(32 * scale_mult)
	lbl.outline_size = 6
	lbl.outline_modulate = Color.BLACK
	lbl.modulate = col
	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.1, 0.85).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.85).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)

func _spawn_reaction_burst(col: Color) -> void:
	if not is_inside_tree():
		return
	var parent_node := get_parent()
	if not parent_node:
		return
	var burst := CPUParticles3D.new()
	parent_node.add_child(burst)
	burst.global_position = global_position + Vector3(0, 1.25, 0)
	burst.emitting = true
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.lifetime = 0.55
	burst.amount = 28
	burst.spread = 180.0
	burst.gravity = Vector3(0, -2.5, 0)
	burst.initial_velocity_min = 3.5
	burst.initial_velocity_max = 7.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.0
	var sphere := SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.16
	sphere.material = mat
	burst.mesh = sphere
	get_tree().create_timer(0.65, false).timeout.connect(burst.queue_free)

	if ResourceLoader.exists("res://assets/audio/water_sword/charged-slash.MP3"):
		var sfx := AudioStreamPlayer3D.new()
		sfx.stream = load("res://assets/audio/water_sword/charged-slash.MP3")
		sfx.pitch_scale = 1.35
		sfx.volume_db = -4.0
		sfx.max_distance = 45.0
		parent_node.add_child(sfx)
		sfx.global_position = global_position + Vector3(0, 1.25, 0)
		sfx.play()
		sfx.finished.connect(sfx.queue_free)

func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		_body_meshes.append(node)
	for c in node.get_children():
		_collect_meshes(c)

func _flash_hit_material() -> void:
	if _body_meshes.is_empty() or not is_inside_tree() or not get_tree():
		return
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.albedo_color = Color(1.0, 0.96, 0.88, 0.55)
		_flash_mat.emission_enabled = true
		_flash_mat.emission = Color(1.0, 0.96, 0.88)
		_flash_mat.emission_energy_multiplier = 1.8
	_flash_seq += 1
	var my_seq := _flash_seq
	for m in _body_meshes:
		if is_instance_valid(m):
			m.material_overlay = _flash_mat
	get_tree().create_timer(0.09, false).timeout.connect(func():
		if my_seq == _flash_seq:
			for m in _body_meshes:
				if is_instance_valid(m):
					m.material_overlay = null
	)

func _spawn_attack_telegraph() -> void:
	if current_attack_variant == "Spesial Attack":
		match element_type:
			Element.WIND:
				_spawn_telegraph_ring(global_position, 7.0, current_attack_hit_time, element_color)
			Element.EARTH:
				var forward := -global_transform.basis.z.normalized()
				var dist := 2.8 if (collision_shape and collision_shape.position.y > 1.3) else 2.2
				_spawn_telegraph_ring(global_position + forward * dist, 3.6, current_attack_hit_time, Color(0.95, 0.6, 0.25))
	else:
		_spawn_telegraph_ring(global_position, attack_range * 1.25, current_attack_hit_time, Color(0.95, 0.3, 0.25))

func _spawn_telegraph_ring(pos: Vector3, radius: float, duration: float, col: Color) -> void:
	if duration <= 0.05 or not is_inside_tree():
		return
	var parent_node := get_parent()
	if not parent_node:
		return

	var root_ring := Node3D.new()
	parent_node.add_child(root_ring)
	root_ring.global_position = Vector3(pos.x, pos.y + 0.06, pos.z)

	var outer_mesh := CylinderMesh.new()
	outer_mesh.top_radius = radius
	outer_mesh.bottom_radius = radius
	outer_mesh.height = 0.02
	outer_mesh.radial_segments = 24
	var outer_mat := StandardMaterial3D.new()
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.albedo_color = Color(col.r, col.g, col.b, 0.18)
	var outer_inst := MeshInstance3D.new()
	outer_inst.mesh = outer_mesh
	outer_inst.material_override = outer_mat
	root_ring.add_child(outer_inst)

	var inner_mesh := CylinderMesh.new()
	inner_mesh.top_radius = radius
	inner_mesh.bottom_radius = radius
	inner_mesh.height = 0.03
	inner_mesh.radial_segments = 24
	var inner_mat := StandardMaterial3D.new()
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.albedo_color = Color(col.r, col.g, col.b, 0.36)
	var inner_inst := MeshInstance3D.new()
	inner_inst.mesh = inner_mesh
	inner_inst.material_override = inner_mat
	inner_inst.scale = Vector3(0.1, 1.0, 0.1)
	root_ring.add_child(inner_inst)

	var tw := root_ring.create_tween()
	tw.tween_property(inner_inst, "scale", Vector3.ONE, duration).set_ease(Tween.EASE_OUT)
	tw.tween_callback(root_ring.queue_free)

func _play_golem_sfx(path: String, pitch: float = 1.0, vol_db: float = 0.0, pos: Vector3 = Vector3.ZERO) -> void:
	if not is_inside_tree() or not ResourceLoader.exists(path):
		return
	var parent_node := get_parent()
	if not parent_node:
		return
	var sfx := AudioStreamPlayer3D.new()
	sfx.stream = load(path)
	sfx.pitch_scale = pitch
	sfx.volume_db = vol_db
	sfx.max_distance = 45.0
	parent_node.add_child(sfx)
	sfx.global_position = global_position + Vector3(0, 1.2, 0) if pos == Vector3.ZERO else pos
	sfx.play()
	sfx.finished.connect(sfx.queue_free)
