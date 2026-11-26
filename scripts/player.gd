extends CharacterBody3D
class_name PlayerController

signal health_changed(current_hp: float, max_hp: float)
signal damaged(amount: float)
signal died
signal parry_succeeded
signal dodge_used(cooldown: float)
signal target_lock_changed(target: Node3D)
signal weapon_equipped_changed(weapon_data: Dictionary, is_gun: bool)
signal gun_ammo_changed(current_ammo: int, max_ammo: int)
signal gun_reload_state_changed(reloading: bool, duration: float)

## Controller Karakter 3D untuk Battle Arena Reactoria
## Dilengkapi animasi Run asli, Idle, Jump, serta Sistem Pedang (Aqua Saber) & Animasi Serangan Combo 3-Hit

@export_group("Movement")
@export var walk_speed: float = 5.0
@export var sprint_speed: float = 8.5
@export var jump_velocity: float = 7
@export var acceleration: float = 14.0
@export var friction: float = 15.0

@export_group("Camera")
@export var mouse_sensitivity: float = 0.003
@export var min_pitch: float = -75.0
@export var max_pitch: float = 60.0
@export var default_zoom: float = 4.5
@export var min_zoom: float = 1.5
@export var max_zoom: float = 10.0
@export var bow_ads_fov: float = 48.0
@export var bow_ads_zoom: float = 2.2
@export var bow_ads_sensitivity_scale: float = 0.6
## Posisi offset kamera over-the-shoulder (X: Kanan/Kiri, Y: Atas/Bawah, Z: Maju/Mundur)
@export var shoulder_offset: Vector3 = Vector3(0.55, 1.4, 0.0):
	set(val):
		shoulder_offset = val
		if spring_arm and is_instance_valid(spring_arm):
			spring_arm.position = shoulder_offset

@export_group("Combat")
@export var max_health: float = 100.0
@export var base_attack_power: float = 45.0
@export var attack_reach: float = 2
@export var enable_debug_keys: bool = false

@export_group("Dodge")
@export var dodge_speed: float = 14.5
@export var dodge_duration: float = 0.28
@export var dodge_cooldown: float = 0.9

@export_group("Sword Grip Offset")
## Geser posisi pedang di tangan (X: Kiri/Kanan, Y: Dari pergelangan ke telapak, Z: Maju/Mundur)
@export var sword_position: Vector3 = Vector3(0, 0, 0):
	set(val):
		sword_position = val
		_update_weapon_transform()

## Sudut rotasi kemiringan pedang di tangan (Pitch, Yaw, Roll)
@export var sword_rotation: Vector3 = Vector3(0, 190, 0):
	set(val):
		sword_rotation = val
		_update_weapon_transform()

## Skala ukuran pedang
@export var sword_scale: Vector3 = Vector3(100.0, 100.0, 100.0):
	set(val):
		sword_scale = val
		_update_weapon_transform()

@export_group("Bow Grip Offset")
## Geser posisi busur di tangan kiri
@export var bow_position: Vector3 = Vector3(0, 0, 0):
	set(val):
		bow_position = val
		_update_weapon_transform()

## Sudut rotasi busur di tangan kiri
@export var bow_rotation: Vector3 = Vector3(0, 90, 0):
	set(val):
		bow_rotation = val
		_update_weapon_transform()

## Skala ukuran busur
@export var bow_scale: Vector3 = Vector3(100.0, 100.0, 100.0):
	set(val):
		bow_scale = val
		_update_weapon_transform()

@export_group("Hammer Grip Offset")
@export var hammer_position: Vector3 = Vector3(-1.0, 11.5, 1.0):
	set(val):
		hammer_position = val
		_update_weapon_transform()

@export var hammer_rotation: Vector3 = Vector3(0, 190, 0):
	set(val):
		hammer_rotation = val
		_update_weapon_transform()

@export var hammer_scale: Vector3 = Vector3(100.0, 100.0, 100.0):
	set(val):
		hammer_scale = val
		_update_weapon_transform()

@export_group("Spear Grip Offset")
@export var spear_position: Vector3 = Vector3(-1.0, 11.5, 1.0):
	set(val):
		spear_position = val
		_update_weapon_transform()

@export var spear_rotation: Vector3 = Vector3(0, 190, 0):
	set(val):
		spear_rotation = val
		_update_weapon_transform()

@export var spear_scale: Vector3 = Vector3(100.0, 100.0, 100.0):
	set(val):
		spear_scale = val
		_update_weapon_transform()

@export_group("Gun Grip Offset")
@export var gun_position: Vector3 = Vector3(-1.0, 11.5, 1.0):
	set(val):
		gun_position = val
		_update_weapon_transform()

@export var gun_rotation: Vector3 = Vector3(0, 190, 0):
	set(val):
		gun_rotation = val
		_update_weapon_transform()

@export var gun_scale: Vector3 = Vector3(100.0, 100.0, 100.0):
	set(val):
		gun_scale = val
		_update_weapon_transform()

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D
@onready var visuals: Node3D = $Visuals
@onready var crosshair: Control = get_node_or_null("CrosshairLayer/Crosshair")

const WeaponBaseScript = preload("res://scripts/weapon.gd")

const MELEE_COMBOS: Dictionary = {
	"sword": [
		{"anim": "MC_THRUSTSLASH", "dmg": 1.0, "reach": 1.0, "lunge": 4.0, "speed": 3.0, "dur": 0.60, "hit_delay": 0.16, "cd": 0.50, "aoe360": false, "kb": 6.0, "shake": 0.08},
		{"anim": "MC_SWORDSLASH", "dmg": 1.35, "reach": 1.0, "lunge": 5.0, "speed": 2.0, "dur": 0.38, "hit_delay": 0.14, "cd": 0.30, "aoe360": false, "kb": 6.0, "shake": 0.08},
		{"anim": "MC_CHARGEDSLASH", "dmg": 2.1, "reach": 1.0, "lunge": 2.5, "speed": 2.0, "dur": 0.48, "hit_delay": 0.18, "cd": 0.32, "aoe360": true, "kb": 11.0, "shake": 0.15},
		{"anim": "MC_CHARGEDUPSWORDSLASH", "dmg": 2.5, "reach": 1.0, "lunge": 3.0, "speed": 2.0, "dur": 1.10, "hit_delay": 0.32, "cd": 0.50, "aoe360": false, "kb": 11.0, "shake": 0.15},
	],
	"hammer": [
		{"anim": "MC_HAMMERSWING", "dmg": 1.25, "reach": 1.25, "lunge": 3.0, "speed": 1.85, "dur": 0.56, "hit_delay": 0.20, "cd": 0.42, "aoe360": false, "kb": 9.0, "shake": 0.11},
		{"anim": "MC_HAMMERCRUSH", "dmg": 1.60, "reach": 1.25, "lunge": 3.8, "speed": 1.80, "dur": 0.62, "hit_delay": 0.22, "cd": 0.45, "aoe360": false, "kb": 11.0, "shake": 0.14},
		{"anim": "MC_HAMMERSPIN", "dmg": 2.15, "reach": 1.35, "lunge": 2.2, "speed": 1.90, "dur": 0.72, "hit_delay": 0.26, "cd": 0.48, "aoe360": true, "kb": 13.0, "shake": 0.18},
		{"anim": "MC_HAMMERSLAM", "dmg": 2.75, "reach": 1.45, "lunge": 4.2, "speed": 1.75, "dur": 0.92, "hit_delay": 0.34, "cd": 0.55, "aoe360": true, "kb": 15.0, "shake": 0.22},
	],
	"spear": [
		{"anim": "MC_SPEARTHRUST1", "dmg": 1.05, "reach": 1.45, "lunge": 5.0, "speed": 2.10, "dur": 0.44, "hit_delay": 0.15, "cd": 0.32, "aoe360": false, "kb": 6.5, "shake": 0.08},
		{"anim": "MC_SPEARTHRUST2", "dmg": 1.30, "reach": 1.45, "lunge": 5.5, "speed": 2.10, "dur": 0.48, "hit_delay": 0.16, "cd": 0.34, "aoe360": false, "kb": 7.5, "shake": 0.09},
		{"anim": "MC_SPEARSWEEP", "dmg": 1.85, "reach": 1.40, "lunge": 2.5, "speed": 2.00, "dur": 0.66, "hit_delay": 0.22, "cd": 0.38, "aoe360": true, "kb": 10.5, "shake": 0.14},
		{"anim": "MC_SPEARPIERCE", "dmg": 2.40, "reach": 1.65, "lunge": 7.5, "speed": 1.95, "dur": 0.78, "hit_delay": 0.28, "cd": 0.45, "aoe360": false, "kb": 13.5, "shake": 0.18},
	],
}

const WEAPON_LOCOMOTION: Dictionary = {
	"hammer": {"idle": "MC_HAMMERIDLE", "run": "MC_HAMMERRUN"},
	"spear": {"idle": "MC_SPEARIDLE", "run": "MC_SPEARRUN"},
	"gun": {"idle": "MC_GUNIDLE", "run": "MC_GUNRUN"},
}

var current_health: float = 100.0
var anim_player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var sword: Node3D = null
var sword_attachment: BoneAttachment3D = null
var sword_holder: Node3D = null
var current_weapon_type: String = "sword"
var is_bow_equipped: bool = false
var is_gun_equipped: bool = false
var gun_ammo: int = 10
const GUN_MAX_AMMO: int = 10
var is_reloading: bool = false
var _ammo_by_weapon: Dictionary = {}

var gravity: float = 15.0
var spawn_position: Vector3 = Vector3(0, 0.4, -5.0)
var mouse_captured: bool = true
var run_anim_name: String = "MC_RUN"

# Combo Attack System
var combo_index: int = 1
var is_attacking: bool = false
var attack_timer: float = 0.0
var combo_reset_timer: float = 0.0
var attack_cooldown_timer: float = 0.2
var _pending_hit_timer: float = 0.0
var _pending_hit_data: Dictionary = {}

# Bow ADS
var is_aiming: bool = false
var _base_zoom: float = 4.5
var _base_fov: float = 75.0

# Camera shake
var shake_intensity: float = 0.0
var is_dead: bool = false

# Hit Reaction System
var is_hit: bool = false
var hit_timer: float = 0.0

# Parry System
var is_parrying: bool = false
var parry_timer: float = 0.0
const PARRY_WINDOW: float = 0.4 # detik jendela parry aktif
const PARRY_COOLDOWN: float = 1.2 # cooldown setelah parry

# Dodge & Lock-On
var is_dodging: bool = false
var dodge_timer: float = 0.0
var dodge_cooldown_timer: float = 0.0
var _dodge_dir: Vector3 = Vector3.ZERO
var locked_target: Node3D = null
var _hit_stop_active: bool = false

const SFX_DODGE := preload("res://assets/audio/sword_swing1.wav")
const SFX_PARRY := preload("res://assets/audio/sword_hit.wav")
const SFX_LOCK_ON := preload("res://assets/audio/ui/select-button1.mp3")

# Footstep & Bow Audio
var footstep_player: AudioStreamPlayer3D = null
var bow_draw_player: AudioStreamPlayer3D = null
var footstep_sounds: Dictionary = {
	"grass": preload("res://assets/audio/player/run-sand.mp3"),
	"rock": preload("res://assets/audio/player/run-rock.mp3"),
	"log": preload("res://assets/audio/player/run-wood.mp3")
}

const SFX_HEART_BEAT := preload("res://assets/audio/player/heart-beat.mp3")
var heartbeat_player: AudioStreamPlayer = null

func _ready() -> void:
	add_to_group("player")
	spawn_position = global_position
	current_health = max_health
	health_changed.emit(current_health, max_health)
	# _update_hud_hp()
	capture_mouse()
	
	if spring_arm:
		spring_arm.position = shoulder_offset
		_base_zoom = spring_arm.spring_length
	if camera:
		_base_fov = camera.fov
	
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	floor_stop_on_slope = true

	anim_player = _find_node_of_type(self, AnimationPlayer)
	skeleton = _find_node_of_type(self, Skeleton3D)
	
	# Fix GLB origin offset — Blender export often places armature away from (0,0,0)
	var char_model = $Visuals/CharacterModel
	if char_model:
		for child in char_model.get_children():
			if child is Node3D:
				child.position = Vector3.ZERO
	
	if anim_player:
		_setup_animations()
	
	_setup_sword_weapon()
	_setup_footstep_audio()
	_setup_heartbeat_audio()

func _setup_heartbeat_audio() -> void:
	heartbeat_player = AudioStreamPlayer.new()
	heartbeat_player.name = "HeartbeatAudio"
	heartbeat_player.stream = SFX_HEART_BEAT
	heartbeat_player.bus = "Master"
	add_child(heartbeat_player)

func _update_heartbeat_audio() -> void:
	if not heartbeat_player:
		return
	if current_health <= 20.0 and current_health > 0.0 and not is_dead:
		heartbeat_player.pitch_scale = 1.5 if current_health <= 10.0 else 1.0
		if not heartbeat_player.playing:
			heartbeat_player.play()
	else:
		if heartbeat_player.playing:
			heartbeat_player.stop()

func _setup_footstep_audio() -> void:
	footstep_player = AudioStreamPlayer3D.new()
	footstep_player.name = "FootstepAudio"
	footstep_player.max_distance = 25.0
	footstep_player.bus = "Master"
	add_child(footstep_player)

func _find_node_of_type(node: Node, target_type) -> Node:
	if is_instance_of(node, target_type):
		return node
	for child in node.get_children():
		var found = _find_node_of_type(child, target_type)
		if found:
			return found
	return null

func _setup_animations() -> void:
	# NLA track animations are embedded in MC.glb
	var anim_name_loop = [
		"MC_IDLE", "MC_RUN", "MC_RUNFAST",
		"MC_HAMMERIDLE", "MC_HAMMERRUN",
		"MC_SPEARIDLE", "MC_SPEARRUN",
		"MC_GUNIDLE", "MC_GUNRUN",
	]
	var anim_name_one_shot = [
		"MC_SHOWBOW",
		"MC_BACKWARDBOW",
		"MC_CHARGEDSLASH",
		"MC_CHARGEDUPSWORDSLASH",
		"MC_DEAD",
		"MC_FORWARDBOW",
		"MC_HIT1",
		"MC_HIT2",
		"MC_HIT3",
		"MC_JUMP",
		"MC_JUMP2",
		"MC_PARRY",
		"MC_SWORDSLASH",
		"MC_THRUSTSLASH",
		"MC_HAMMERSWING",
		"MC_HAMMERCRUSH",
		"MC_HAMMERSPIN",
		"MC_HAMMERSLAM",
		"MC_SPEARTHRUST1",
		"MC_SPEARTHRUST2",
		"MC_SPEARSWEEP",
		"MC_SPEARPIERCE",
		"MC_GUNSHOOT",
		"MC_GUNFORWARDSHOOT",
		"MC_GUNBACKWARDSHOOT",
		"MC_GUNCHARGEDSHOT",
		"MC_GUNRELOAD",
	]

	for anim_name in anim_name_loop:
		if anim_player.has_animation(anim_name):
			anim_player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR

	for anim_name in anim_name_one_shot:
		if anim_player.has_animation(anim_name):
			anim_player.get_animation(anim_name).loop_mode = Animation.LOOP_NONE

	print("[Player] Animasi siap: ", anim_player.get_animation_list())
	anim_player.play("MC_IDLE")

## Memasang senjata dari GameData ke tangan yang sesuai (RightHand untuk melee/gun, LeftHand untuk busur)
func _setup_sword_weapon() -> void:
	if not skeleton:
		print("[Player] Warning: Skeleton3D tidak ditemukan untuk memasang senjata!")
		return

	var weapon_data: Dictionary = GameData.get_weapon_data()
	current_weapon_type = weapon_data.get("type", "sword")
	if weapon_data.get("id", "") == "koh_bow":
		current_weapon_type = "bow"
	is_bow_equipped = current_weapon_type == "bow"
	is_gun_equipped = current_weapon_type == "gun"
	gun_ammo = int(_ammo_by_weapon.get(weapon_data.get("id", ""), GUN_MAX_AMMO))
	is_reloading = false
	if visuals:
		visuals.rotation.y = 0.0
	_update_crosshair_visibility()
	weapon_equipped_changed.emit(weapon_data, is_gun_equipped)
	gun_ammo_changed.emit(gun_ammo, GUN_MAX_AMMO)
	gun_reload_state_changed.emit(false, 0.0)
	var target_bone = weapon_data.get("bone_attachment", "LeftHand" if is_bow_equipped else "RightHand")

	var hand_idx = skeleton.find_bone(target_bone)
	if hand_idx == -1:
		print("[Player] Warning: Bone %s tidak ditemukan! Fallback ke RightHand" % target_bone)
		target_bone = "RightHand"

	# Buat BoneAttachment3D ke tangan yang sesuai
	sword_attachment = BoneAttachment3D.new()
	sword_attachment.name = target_bone + "WeaponAttachment"
	sword_attachment.bone_name = target_bone
	skeleton.add_child(sword_attachment)

	# Container pemegang senjata
	sword_holder = Node3D.new()
	sword_holder.name = "WeaponHolder"
	sword_attachment.add_child(sword_holder)
	_update_weapon_transform()

	# Load scene senjata spesifik dari scenes/weapons/
	var scene_path: String = weapon_data.get("scene_path", "res://scenes/weapons/sword_h2o.tscn")
	var weapon_scene = load(scene_path)
	if weapon_scene:
		sword = weapon_scene.instantiate()
		sword_holder.add_child(sword)
		if sword.has_method("setup_weapon_effects"):
			sword.setup_weapon_effects(weapon_data)
		print("[Player] Senjata %s (%s) berhasil dipasang di %s dari %s!" % [weapon_data.get("name", "Unknown"), weapon_data.get("formula", ""), target_bone, scene_path])
	else:
		print("[Player] Error: Gagal load scene senjata dari %s!" % scene_path)

func _update_sword_transform() -> void:
	_update_weapon_transform()

func _update_weapon_transform() -> void:
	if sword_holder and is_instance_valid(sword_holder):
		match current_weapon_type:
			"bow":
				sword_holder.position = bow_position
				sword_holder.rotation_degrees = bow_rotation
				sword_holder.scale = bow_scale
			"hammer":
				sword_holder.position = hammer_position
				sword_holder.rotation_degrees = hammer_rotation
				sword_holder.scale = hammer_scale
			"spear":
				sword_holder.position = spear_position
				sword_holder.rotation_degrees = spear_rotation
				sword_holder.scale = spear_scale
			"gun":
				sword_holder.position = gun_position
				sword_holder.rotation_degrees = gun_rotation
				sword_holder.scale = gun_scale
			_:
				sword_holder.position = sword_position
				sword_holder.rotation_degrees = sword_rotation
				sword_holder.scale = sword_scale

func _input(event: InputEvent) -> void:
	if is_dead or get_tree().paused:
		return
	if event is InputEventMouseMotion and mouse_captured:
		var sens: float = GameData.mouse_sensitivity * (bow_ads_sensitivity_scale if is_aiming else 1.0)
		rotate_y(-event.relative.x * sens)
		spring_arm.rotate_x(-event.relative.y * sens)
		spring_arm.rotation.x = clamp(spring_arm.rotation.x, deg_to_rad(min_pitch), deg_to_rad(max_pitch))
	
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_base_zoom = clamp(_base_zoom - 0.4, min_zoom, max_zoom)
			if not is_aiming:
				spring_arm.spring_length = _base_zoom
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_base_zoom = clamp(_base_zoom + 0.4, min_zoom, max_zoom)
			if not is_aiming:
				spring_arm.spring_length = _base_zoom

	if event.is_action_pressed("attack"):
		if not mouse_captured:
			capture_mouse()
		perform_sword_attack()
	elif event.is_action_pressed("secondary_action"):
		if not mouse_captured:
			capture_mouse()
		if not is_bow_equipped:
			perform_parry()
	elif event.is_action_pressed("reload") and is_gun_equipped:
		perform_gun_reload()
	elif event.is_action_pressed("dodge"):
		perform_dodge()
	elif event.is_action_pressed("lock_on"):
		_toggle_lock_on()
	elif event.is_action_pressed("swap_weapon"):
		_try_swap_weapon(-1)
	elif event.is_action_pressed("slot_1"):
		_try_swap_weapon(0)
	elif event.is_action_pressed("slot_2"):
		_try_swap_weapon(1)

	if enable_debug_keys and event is InputEventKey and event.pressed:
		if event.keycode == KEY_K:
			respawn()
		elif event.keycode == KEY_H:
			take_damage(10.0) # Debug test damage
		elif event.keycode == KEY_J:
			heal(25.0) # Debug test heal
		elif event.keycode == KEY_B:
			var cycle := ["h2o_sword", "mgo_hammer", "c3h8_hammer", "naoh_spear", "cif3_spear", "hcl_gun", "koh_bow", "c10h8_sword"]
			var cur_idx := cycle.find(GameData.selected_weapon_id)
			GameData.selected_weapon_id = cycle[(cur_idx + 1) % cycle.size()]
			_equip_current_weapon_clean()
			print("[Player] Debug switch weapon: ", GameData.selected_weapon_id)

func _try_swap_weapon(target_slot: int = -1) -> void:
	if is_attacking or is_parrying or is_dead or get_tree().paused:
		return
	var prev_data: Dictionary = GameData.get_weapon_data()
	var changed: bool = GameData.swap_active_slot() if target_slot < 0 else GameData.switch_slot(target_slot)
	if not changed:
		return
	if is_gun_equipped:
		_ammo_by_weapon[prev_data.get("id", "")] = gun_ammo
	_equip_current_weapon_clean()

func _equip_current_weapon_clean() -> void:
	if bow_draw_player and is_instance_valid(bow_draw_player):
		bow_draw_player.stop()
		bow_draw_player.queue_free()
		bow_draw_player = null
	combo_index = 1
	is_attacking = false
	is_reloading = false
	is_aiming = false
	_cancel_pending_hit()
	if sword_attachment and is_instance_valid(sword_attachment):
		if sword_attachment.get_parent():
			sword_attachment.get_parent().remove_child(sword_attachment)
		sword_attachment.queue_free()
		sword_attachment = null
	sword = null
	sword_holder = null
	_setup_sword_weapon()

func _cancel_pending_hit() -> void:
	_pending_hit_timer = 0.0
	_pending_hit_data.clear()

func _physics_process(delta: float) -> void:
	is_aiming = is_bow_equipped and not is_dead and mouse_captured and Input.is_action_pressed("secondary_action")
	if crosshair and "is_aiming" in crosshair:
		crosshair.is_aiming = is_aiming
	if camera:
		var target_fov: float = bow_ads_fov if is_aiming else _base_fov
		camera.fov = lerp(camera.fov, target_fov, 12.0 * delta)
	if spring_arm:
		var target_zoom: float = minf(_base_zoom, bow_ads_zoom) if is_aiming else _base_zoom
		spring_arm.spring_length = lerp(spring_arm.spring_length, target_zoom, 12.0 * delta)

	# Track locked target cleanly
	if locked_target != null:
		if not is_instance_valid(locked_target) or not locked_target.is_in_group("enemies") or is_dead or global_position.distance_to(locked_target.global_position) > 26.0:
			locked_target = null
			target_lock_changed.emit(null)
		elif mouse_captured:
			var to_tgt: Vector3 = locked_target.global_position - global_position
			to_tgt.y = 0.0
			if to_tgt.length_squared() > 0.04:
				var desired_yaw: float = atan2(-to_tgt.x, -to_tgt.z)
				rotation.y = lerp_angle(rotation.y, desired_yaw, 8.5 * delta)

	# Rotate visuals toward crosshair aim when aiming Bow or firing Bow/Gun
	if (is_aiming or (is_attacking and (is_bow_equipped or is_gun_equipped))) and visuals:
		var aim_dir: Vector3 = _get_aim_direction(global_position)
		# MC_SHOWBOW aims sideways (+X), whereas Gun animations already face forward (-Y)
		var angle_offset: float = deg_to_rad(-90.0) if is_bow_equipped else 0.0
		var target_rot: float = atan2(-aim_dir.x, -aim_dir.z) - rotation.y + angle_offset
		visuals.rotation.y = lerp_angle(visuals.rotation.y, target_rot, 20.0 * delta)

	# Update target bidikan crosshair saat busur atau gun aktif
	if (is_bow_equipped or is_gun_equipped) and crosshair and crosshair.visible and not is_dead:
		_update_crosshair_target()

	# Update timers
	if attack_cooldown_timer > 0.0:
		attack_cooldown_timer -= delta
	if dodge_cooldown_timer > 0.0:
		dodge_cooldown_timer = maxf(0.0, dodge_cooldown_timer - delta)
	if is_dodging:
		dodge_timer -= delta
		if dodge_timer <= 0.0:
			is_dodging = false
			if anim_player:
				anim_player.speed_scale = 1.0
	
	if combo_reset_timer > 0.0:
		combo_reset_timer -= delta
		if combo_reset_timer <= 0.0 and not is_attacking:
			combo_index = 1

	if _pending_hit_timer > 0.0:
		_pending_hit_timer -= delta
		if _pending_hit_timer <= 0.0 and not _pending_hit_data.is_empty():
			var hd := _pending_hit_data
			_pending_hit_data = {}
			_detect_sword_hits(hd["dmg"], hd["reach"], hd["step"], hd["aoe360"], hd["kb"], hd["shake"])
			
	if is_attacking:
		attack_timer -= delta
		if attack_timer <= 0.0:
			is_attacking = false
			if is_reloading:
				is_reloading = false
				gun_reload_state_changed.emit(false, 0.0)

	if is_parrying:
		parry_timer -= delta
		if parry_timer <= 0.0:
			is_parrying = false

	if is_hit:
		hit_timer -= delta
		if hit_timer <= 0.0:
			is_hit = false
			
	# Camera shake decay
	if shake_intensity > 0.0:
		shake_intensity = lerp(shake_intensity, 0.0, 10.0 * delta)
		if camera:
			camera.h_offset = randf_range(-shake_intensity, shake_intensity)
			camera.v_offset = randf_range(-shake_intensity, shake_intensity)
	elif camera:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	if not is_on_floor():
		velocity.y -= gravity * delta

	if is_dead:
		velocity.x = lerp(velocity.x, 0.0, friction * delta)
		velocity.z = lerp(velocity.z, 0.0, friction * delta)
		move_and_slide()
		return
	
	var jump_pressed: bool = Input.is_action_just_pressed("jump")
	if jump_pressed and is_on_floor() and not is_attacking and not is_parrying and not is_dodging:
		velocity.y = jump_velocity

	var is_sprinting: bool = Input.is_action_pressed("sprint")
	var current_speed: float = sprint_speed if is_sprinting else walk_speed

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var move_direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	if is_dodging:
		velocity.x = lerp(velocity.x, _dodge_dir.x * dodge_speed * 0.72, 6.0 * delta)
		velocity.z = lerp(velocity.z, _dodge_dir.z * dodge_speed * 0.72, 6.0 * delta)
	elif move_direction != Vector3.ZERO:
		if not is_attacking and not is_parrying:
			velocity.x = lerp(velocity.x, move_direction.x * current_speed, acceleration * delta)
			velocity.z = lerp(velocity.z, move_direction.z * current_speed, acceleration * delta)
			if visuals and not is_aiming:
				var target_rot: float = atan2(-move_direction.x, -move_direction.z) - rotation.y
				visuals.rotation.y = lerp_angle(visuals.rotation.y, target_rot, 15.0 * delta)
		else:
			# Saat menyerang, tetap ada momentum pelan
			velocity.x = lerp(velocity.x, 0.0, 5.0 * delta)
			velocity.z = lerp(velocity.z, 0.0, 5.0 * delta)
	else:
		velocity.x = lerp(velocity.x, 0.0, friction * delta)
		velocity.z = lerp(velocity.z, 0.0, friction * delta)
		if visuals and not is_attacking and not is_parrying and not is_aiming and current_weapon_type in ["bow", "gun"]:
			visuals.rotation.y = lerp_angle(visuals.rotation.y, 0.0, 15.0 * delta)

	move_and_slide()

	# Suara Langkah Kaki (Footsteps)
	_update_footsteps(delta, move_direction != Vector3.ZERO, is_sprinting)

	# Kontrol Animasi
	_update_animation(delta, move_direction != Vector3.ZERO, is_sprinting)

	if global_position.y < -15.0:
		respawn()

func _update_animation(_delta: float, is_moving: bool, is_sprinting: bool) -> void:
	if not anim_player:
		return

	# Jangan override jika sedang mati, menyerang, reload, parry, dodge, atau terkena hit
	if is_dead or is_attacking or is_reloading or is_parrying or is_dodging or is_hit:
		return

	var loco: Dictionary = WEAPON_LOCOMOTION.get(current_weapon_type, {})

	if not is_on_floor():
		# Jika sedang bergerak (lari/jalan), gunakan animasi lompat lari (MC_JUMP2)
		# Jika diam di tempat, gunakan animasi lompat vertikal di tempat (MC_JUMP)
		var jump_anim = "MC_JUMP2" if is_moving else "MC_JUMP"
		if anim_player.has_animation(jump_anim) and anim_player.current_animation != jump_anim:
			anim_player.play(jump_anim, 0.15)
	elif is_moving:
		var custom_run: String = loco.get("run", "")
		if custom_run != "" and anim_player.has_animation(custom_run):
			anim_player.speed_scale = 1.3 if is_sprinting else 1.0
			if anim_player.current_animation != custom_run:
				anim_player.play(custom_run, 0.2)
		else:
			var target_anim = "MC_RUNFAST" if is_sprinting else "MC_RUN"
			anim_player.speed_scale = 1.0
			if anim_player.has_animation(target_anim) and anim_player.current_animation != target_anim:
				anim_player.play(target_anim, 0.2)
	else:
		var custom_idle: String = loco.get("idle", "MC_IDLE")
		var idle_anim = custom_idle if anim_player.has_animation(custom_idle) else "MC_IDLE"
		anim_player.speed_scale = 1.0
		if anim_player.has_animation(idle_anim) and anim_player.current_animation != idle_anim:
			anim_player.play(idle_anim, 0.25)

func _update_footsteps(delta: float, is_moving: bool, is_sprinting: bool) -> void:
	var horizontal_speed = Vector2(velocity.x, velocity.z).length()
	var actually_moving = is_moving and horizontal_speed > 0.5 and is_on_floor() and not is_dead and not is_attacking and not is_parrying

	if not actually_moving:
		if footstep_player and footstep_player.playing:
			footstep_player.stop()
		return

	var surface = _detect_surface_type()
	var desired_stream: AudioStream = footstep_sounds.get(surface, footstep_sounds["grass"])

	if is_dead == true:
		if footstep_player and footstep_player.playing:
			footstep_player.stop()
		return

	if not footstep_player.playing or footstep_player.stream != desired_stream:
		footstep_player.stream = desired_stream
		footstep_player.play()

	# Pitch sedikit lebih tinggi saat sprint untuk sensasi kecepatan
	footstep_player.pitch_scale = 1.25 if is_sprinting else 1.0

func _detect_surface_type() -> String:
	# 1. Cek metadata dari collider lantai
	for i in range(get_slide_collision_count()):
		var col = get_slide_collision(i)
		var collider = col.get_collider()
		if collider:
			if collider.has_meta("surface_type"):
				return collider.get_meta("surface_type")
			var cname = collider.name.to_lower()
			if "rock" in cname or "cliff" in cname:
				return "rock"
			if "log" in cname or "wood" in cname or "bridge" in cname:
				return "log"
			var parent = collider.get_parent()
			if parent:
				if parent.has_meta("surface_type"):
					return parent.get_meta("surface_type")
				var pname = parent.name.to_lower()
				if "rock" in pname or "cliff" in pname:
					return "rock"
				if "log" in pname or "wood" in pname or "bridge" in pname:
					return "log"

	# 2. Fallback direct RayCast3D ke bawah
	var space_state = get_world_3d().direct_space_state
	var ray_params = PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.5, 0), global_position + Vector3(0, -1.5, 0))
	ray_params.exclude = [get_rid()]
	var result = space_state.intersect_ray(ray_params)
	if result:
		var collider = result.collider
		if collider:
			if collider.has_meta("surface_type"):
				return collider.get_meta("surface_type")
			var cname = collider.name.to_lower()
			if "rock" in cname or "cliff" in cname:
				return "rock"
			if "log" in cname or "wood" in cname or "bridge" in cname:
				return "log"
			var parent = collider.get_parent()
			if parent:
				if parent.has_meta("surface_type"):
					return parent.get_meta("surface_type")
				var pname = parent.name.to_lower()
				if "rock" in pname or "cliff" in pname:
					return "rock"
				if "log" in pname or "wood" in pname or "bridge" in pname:
					return "log"

	return "grass"

## Eksekusi Serangan (Melee: Sword / Hammer / Spear, atau Ranged: Bow / Gun)
func perform_sword_attack() -> void:
	if _pending_hit_timer > 0.0 or attack_cooldown_timer > 0.0 or is_dead or is_reloading:
		return

	if is_bow_equipped:
		perform_bow_attack()
		return
	if is_gun_equipped:
		perform_gun_attack(false)
		return

	var combo_table: Array = MELEE_COMBOS.get(current_weapon_type, MELEE_COMBOS["sword"])
	var current_combo: int = ((combo_index - 1) % combo_table.size()) + 1
	var step: Dictionary = combo_table[current_combo - 1]

	var current_anim: String = step["anim"]
	var current_damage: float = base_attack_power * float(step["dmg"])
	var current_reach: float = attack_reach * float(step["reach"])
	var lunge_force: float = float(step["lunge"])
	var anim_speed: float = float(step["speed"])
	var duration: float = float(step["dur"])
	var hit_delay: float = float(step.get("hit_delay", 0.16))
	var is_360: bool = bool(step["aoe360"])
	var kb_power: float = float(step["kb"])
	var hit_shake: float = float(step["shake"])
	attack_cooldown_timer = float(step["cd"])

	is_attacking = true
	attack_timer = duration
	combo_reset_timer = 0.85

	if visuals:
		visuals.rotation.y = 0.0

	if anim_player and anim_player.has_animation(current_anim):
		anim_player.play(current_anim, 0.08, anim_speed)

	if sword and sword.has_method("play_attack_effect"):
		sword.play_attack_effect(current_combo)

	var forward_dir = -global_transform.basis.z
	velocity += forward_dir * lunge_force

	_pending_hit_timer = hit_delay
	_pending_hit_data = {
		"dmg": current_damage,
		"reach": current_reach,
		"step": current_combo,
		"aoe360": is_360,
		"kb": kb_power,
		"shake": hit_shake,
	}
	combo_index = (current_combo % combo_table.size()) + 1

## Eksekusi Serangan Busur (Bow & Arrow) dengan 3 Animasi Taktis
func perform_bow_attack() -> void:
	var weapon_data: Dictionary = GameData.get_weapon_data()
	# var current_combo = combo_index
	var anim_name = "MC_SHOWBOW"
	var duration = 0.5
	var release_delay = 0.32
	var lunge_force = 0.0
	var dmg_mult = 1.0
	var cooldown = 0.45

	# match current_combo:
	# 	1:
	# 		# Combo 1: Standing Rapid Shot
	# 		anim_name = "MC_ARCHERYSHOT"
	# 		duration = 0.3
	# 		release_delay = 0.32
	# 		dmg_mult = 1.0
	# 		lunge_force = 0.0
	# 		cooldown = 0.45
	# 	2:
	# 		# Combo 2: Tactical Disengage Shot (Langkah/lompat mundur)
	# 		anim_name = "MC_BACKWARD"
	# 		duration = 0.95
	# 		release_delay = 0.40
	# 		dmg_mult = 1.3
	# 		lunge_force = -5.0 # Dorong ke belakang
	# 		cooldown = 0.50
	# 	3:
	# 		# Combo 3: Advancing Power Shot (Melangkah maju agresif)
	# 		anim_name = "MC_FORWARDBOW"
	# 		duration = 0.90
	# 		release_delay = 0.38
	# 		dmg_mult = 1.8
	# 		lunge_force = 5.5 # Dorong ke depan
	# 		cooldown = 0.55

	if is_attacking == true:
		print("[Player] sedang menyerang, tidak bisa menumpuk")
		return

	is_attacking = true
	attack_timer = duration
	attack_cooldown_timer = cooldown
	combo_reset_timer = 1.1

	if visuals:
		var aim_dir: Vector3 = _get_aim_direction(global_position)
		visuals.rotation.y = atan2(-aim_dir.x, -aim_dir.z) - rotation.y + deg_to_rad(-90.0)
	
	if anim_player and anim_player.has_animation(anim_name):
		anim_player.play(anim_name, 0.08, 2)

	# Mainkan audio busur ditarik jika disiapkan
	if bow_draw_player and is_instance_valid(bow_draw_player):
		bow_draw_player.queue_free()
	bow_draw_player = _play_bow_audio("draw", weapon_data)

	# Terapkan dorongan gerak
	var forward_dir = - global_transform.basis.z
	velocity += forward_dir * lunge_force

	# Jadwalkan rilis panah sesuai timing tarikan busur
	var calculated_damage = base_attack_power * dmg_mult
	get_tree().create_timer(release_delay, false).timeout.connect(
		func(): _fire_arrow(calculated_damage, 1, weapon_data)
	)

	# Majukan kombo busur (1 -> 2 -> 3 -> 1)
	# combo_index = (combo_index % 3) + 1

func _fire_arrow(dmg: float, combo_step: int, weapon_data: Dictionary) -> void:
	if bow_draw_player and is_instance_valid(bow_draw_player):
		bow_draw_player.stop()
		bow_draw_player.queue_free()
		bow_draw_player = null

	if is_dead or not is_inside_tree():
		return

	var arrow_scene_path: String = weapon_data.get("arrow_scene", "res://scenes/weapons/arrow_projectile.tscn")
	var arrow_res = load(arrow_scene_path)
	if not arrow_res:
		print("[Player] Warning: Gagal load scene arrow dari %s!" % arrow_scene_path)
		return

	var arrow = arrow_res.instantiate()

	# Titik spawn dari posisi busur/tangan
	var spawn_pos = global_position + Vector3(0, 1.2, 0)
	if sword_holder and is_instance_valid(sword_holder):
		spawn_pos = sword_holder.global_position + (-global_transform.basis.z * 0.3)

	var shoot_dir = _get_aim_direction(spawn_pos)
	var arrow_col: Color = weapon_data.get("trail_color", Color(0.85, 0.45, 1.0))
	var sfx_dict: Dictionary = weapon_data.get("bow_sounds", {})
	var sfx_fly = _load_audio_stream(sfx_dict.get("fly", ""))
	var sfx_hit = _load_audio_stream(sfx_dict.get("hit", ""))

	_play_bow_audio("release", weapon_data, spawn_pos)

	var parent_scene = get_parent()
	if not parent_scene:
		parent_scene = get_tree().current_scene
	parent_scene.add_child(arrow)

	var knockback = 7.0 if combo_step < 3 else 12.0
	if arrow.has_method("setup"):
		arrow.setup(spawn_pos, shoot_dir, dmg, knockback, arrow_col, sfx_fly, sfx_hit, weapon_data)

	shake_intensity = 0.05 if combo_step < 3 else 0.1
	# print("[Player] Panah Combo %d ditembakkan! Damage: %d" % [combo_step, int(dmg)])

## Eksekusi Tembakan Acid Mist Musket (Gun)
func perform_gun_attack(is_charged: bool = false) -> void:
	if is_attacking or is_reloading or is_dead:
		return
	if gun_ammo <= 0:
		perform_gun_reload()
		return

	var weapon_data: Dictionary = GameData.get_weapon_data()
	var anim_name: String = "MC_GUNSHOOT"
	var anim_speed: float = 1.75
	var duration: float = 0.55
	var release_delay: float = 0.22
	var lunge_force: float = -1.2
	var dmg_mult: float = 1.15
	var cooldown: float = 0.42

	if is_charged:
		anim_name = "MC_GUNCHARGEDSHOT"
		anim_speed = 1.6
		duration = 0.90
		release_delay = 0.34
		lunge_force = -3.2
		dmg_mult = 2.15
		cooldown = 0.75
	else:
		var moving_forward := Input.is_action_pressed("move_forward")
		var moving_backward := Input.is_action_pressed("move_backward")
		if moving_backward:
			anim_name = "MC_GUNBACKWARDSHOOT"
			anim_speed = 1.65
			duration = 0.65
			release_delay = 0.26
			lunge_force = -4.2
			cooldown = 0.48
		elif moving_forward:
			anim_name = "MC_GUNFORWARDSHOOT"
			anim_speed = 1.65
			duration = 0.60
			release_delay = 0.24
			lunge_force = 3.2
			cooldown = 0.45

	is_attacking = true
	attack_timer = duration
	attack_cooldown_timer = cooldown
	gun_ammo = max(0, gun_ammo - 1)
	gun_ammo_changed.emit(gun_ammo, GUN_MAX_AMMO)

	if visuals:
		var aim_dir: Vector3 = _get_aim_direction(global_position)
		visuals.rotation.y = atan2(-aim_dir.x, -aim_dir.z) - rotation.y

	if anim_player and anim_player.has_animation(anim_name):
		anim_player.play(anim_name, 0.08, anim_speed)

	var forward_dir = -global_transform.basis.z
	velocity += forward_dir * lunge_force

	var calculated_damage = base_attack_power * dmg_mult
	get_tree().create_timer(release_delay, false).timeout.connect(
		func(): _fire_acid_projectile(calculated_damage, is_charged, weapon_data)
	)

func perform_gun_reload() -> void:
	if not is_gun_equipped or is_reloading or is_attacking or is_dead or gun_ammo >= GUN_MAX_AMMO:
		return
	var weapon_data: Dictionary = GameData.get_weapon_data()
	is_reloading = true
	is_attacking = true
	attack_timer = 1.25
	attack_cooldown_timer = 1.25
	gun_reload_state_changed.emit(true, 1.15)

	if anim_player and anim_player.has_animation("MC_GUNRELOAD"):
		anim_player.play("MC_GUNRELOAD", 0.1, 1.6)

	var sfx_dict: Dictionary = weapon_data.get("gun_sounds", {})
	var reload_stream = _load_audio_stream(sfx_dict.get("reload", ""))
	if reload_stream:
		_play_sfx_3d(reload_stream, global_position, 1.15)

	get_tree().create_timer(1.15, false).timeout.connect(func():
		if is_inside_tree() and not is_dead and is_reloading:
			gun_ammo = GUN_MAX_AMMO
			is_reloading = false
			gun_ammo_changed.emit(gun_ammo, GUN_MAX_AMMO)
			gun_reload_state_changed.emit(false, 0.0)
			print("[Player] Acid Mist Musket reloaded (%d/%d)" % [gun_ammo, GUN_MAX_AMMO])
	)

func _fire_acid_projectile(dmg: float, is_charged: bool, weapon_data: Dictionary) -> void:
	if is_dead or not is_inside_tree():
		return

	var proj_path: String = weapon_data.get("projectile_scene", "res://scenes/weapons/acid_projectile.tscn")
	var proj_res = load(proj_path)
	if not proj_res:
		print("[Player] Warning: Gagal load projectile dari %s!" % proj_path)
		return

	var proj = proj_res.instantiate()
	var base_pos = global_position + Vector3(0, 1.22, 0)
	if sword_holder and is_instance_valid(sword_holder):
		base_pos = sword_holder.global_position
	var shoot_dir = _get_aim_direction(base_pos)
	var spawn_pos = base_pos + shoot_dir * 0.65
	var proj_col: Color = weapon_data.get("trail_color", Color(0.25, 1.0, 0.35))
	var sfx_dict: Dictionary = weapon_data.get("gun_sounds", {})
	var shoot_key = "charged" if is_charged else "shoot"
	var shoot_stream = _load_audio_stream(sfx_dict.get(shoot_key, ""))
	if shoot_stream:
		_play_sfx_3d(shoot_stream, spawn_pos, 1.25 if is_charged else 1.6)
	var sfx_hit = _load_audio_stream(sfx_dict.get("hit", ""))

	var parent_scene = get_parent()
	if not parent_scene:
		parent_scene = get_tree().current_scene
	parent_scene.add_child(proj)

	var knockback = 13.5 if is_charged else 6.5
	if proj.has_method("setup"):
		proj.setup(spawn_pos, shoot_dir, dmg, knockback, proj_col, null, sfx_hit, weapon_data)
	if is_charged:
		proj.scale = Vector3(1.6, 1.6, 1.6)

	shake_intensity = 0.14 if is_charged else 0.06
	if gun_ammo <= 0:
		get_tree().create_timer(0.32, false).timeout.connect(perform_gun_reload)

func _get_aim_direction(from_pos: Vector3) -> Vector3:
	if not camera:
		return -global_transform.basis.z

	var space_state = get_world_3d().direct_space_state
	var center_vp = get_viewport().get_visible_rect().size / 2.0
	var ray_origin = camera.project_ray_origin(center_vp)
	var ray_dir = camera.project_ray_normal(center_vp)
	var ray_target = ray_origin + ray_dir * 120.0

	var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_target)
	query.exclude = [get_rid()]
	var hit = space_state.intersect_ray(query)

	var target_point = hit.position if hit else ray_target
	var dir = (target_point - from_pos).normalized()
	if dir.is_zero_approx():
		return -global_transform.basis.z
	return dir

func _update_crosshair_visibility() -> void:
	if not crosshair:
		crosshair = get_node_or_null("CrosshairLayer/Crosshair")
	if crosshair:
		crosshair.visible = (is_bow_equipped or is_gun_equipped) and not is_dead

func _update_crosshair_target() -> void:
	if not camera or not crosshair:
		return
	var space_state = get_world_3d().direct_space_state
	var center_vp = get_viewport().get_visible_rect().size / 2.0
	var ray_origin = camera.project_ray_origin(center_vp)
	var ray_dir = camera.project_ray_normal(center_vp)
	var ray_target = ray_origin + ray_dir * 100.0

	var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_target)
	query.exclude = [get_rid()]
	query.collision_mask = 5 # World (1) & Enemies (4)
	var hit = space_state.intersect_ray(query)

	var is_enemy = false
	if hit and hit.collider:
		var col = hit.collider
		is_enemy = col.is_in_group("enemies") or (col.get_parent() and col.get_parent().is_in_group("enemies"))
	crosshair.is_targeting_enemy = is_enemy

func _load_audio_stream(path: String) -> AudioStream:
	if path != "" and ResourceLoader.exists(path):
		return load(path) as AudioStream
	return null

func _get_sound_speed(weapon_data: Dictionary, sound_key: String) -> float:
	var speeds = weapon_data.get("sound_speeds", [])
	if speeds is Dictionary:
		return float(speeds.get(sound_key, 1.0))
	if speeds is Array and not speeds.is_empty():
		var key_map := {"draw": 0, "release": 1, "fly": 2, "hit": 3}
		var idx: int = key_map.get(sound_key, 0)
		if idx < speeds.size():
			return float(speeds[idx])
		return float(speeds[0])
	return 1.0

func _play_bow_audio(sound_key: String, weapon_data: Dictionary, pos: Vector3 = Vector3.ZERO) -> AudioStreamPlayer3D:
	var sfx_dict: Dictionary = weapon_data.get("bow_sounds", {})
	var path: String = sfx_dict.get(sound_key, "")
	var stream = _load_audio_stream(path)
	if stream:
		var target_pos = global_position if pos == Vector3.ZERO else pos
		var speed = _get_sound_speed(weapon_data, sound_key)
		return _play_sfx_3d(stream, target_pos, speed)
	return null

func _play_sfx_3d(stream: AudioStream, pos: Vector3, pitch: float = 1.0) -> AudioStreamPlayer3D:
	if not stream or not is_inside_tree():
		return null
	var parent_node = get_parent()
	if not parent_node:
		return null
	var audio_player = AudioStreamPlayer3D.new()
	audio_player.stream = stream
	audio_player.bus = "Master"
	audio_player.pitch_scale = pitch
	parent_node.add_child(audio_player)
	audio_player.global_position = pos
	audio_player.play()
	audio_player.finished.connect(audio_player.queue_free)
	return audio_player

func perform_parry() -> void:
	if is_gun_equipped:
		perform_gun_attack(true)
		return
	if is_bow_equipped == true:
		return
	if is_parrying or is_attacking or attack_cooldown_timer > 0.0:
		return

	is_parrying = true
	parry_timer = PARRY_WINDOW
	attack_cooldown_timer = PARRY_COOLDOWN

	# Hadapkan ke depan
	if visuals:
		visuals.rotation.y = 0.0

	if anim_player and anim_player.has_animation("MC_PARRY"):
		anim_player.play("MC_PARRY", 0.08)

	print("[Player] Parry aktif! (%.1fs window)" % PARRY_WINDOW)

## Counter-stagger musuh terdekat setelah parry berhasil
func _parry_counter() -> void:
	if not is_inside_tree() or not get_tree():
		return
	var enemies = get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var dist = global_position.distance_to(enemy.global_position)
		if dist <= attack_reach * 1.5:
			# Knockback
			var push = (enemy.global_position - global_position).normalized()
			push.y = 0.3
			if "velocity" in enemy:
				enemy.velocity += push * 10.0
			# Force stagger state (GolemEnemy has _set_state)
			if enemy.has_method("_set_state"):
				enemy._set_state(enemy.State.HIT)
			# Bonus damage dari parry counter
			var weapon_data: Dictionary = GameData.get_weapon_data()
			if enemy.has_method("take_damage"):
				enemy.take_damage(base_attack_power * 0.5, weapon_data)
			_spawn_hit_spark(enemy.global_position + Vector3(0, 1.2, 0), weapon_data.get("trail_color", Color(0.2, 0.85, 1.0)))
			print("[Player] Parry counter! Musuh terstagger!")

func _detect_sword_hits(dmg: float, reach: float, combo_step: int, is_360: bool = false, kb_power: float = 6.0, hit_shake: float = 0.08) -> void:
	if not is_inside_tree() or not get_tree():
		return
		
	var enemies = get_tree().get_nodes_in_group("enemies")
	var hit_count = 0
	var player_forward = - global_transform.basis.z
	var weapon_data: Dictionary = GameData.get_weapon_data()
	var spark_col: Color = weapon_data.get("trail_color", Color(0.2, 0.85, 1.0))
	var last_hit_pos: Vector3 = Vector3.ZERO
	
	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy.has_method("take_damage"):
			continue
			
		var to_enemy = enemy.global_position - global_position
		to_enemy.y = 0.0
		var dist = to_enemy.length()
		
		if dist <= reach:
			var can_hit = false
			if is_360 or combo_step == 3:
				# Serangan putar/slam 360 derajat penuh mengenai semua musuh di sekeliling
				can_hit = true
			else:
				# Kombo arah depan memerlukan musuh berada di busur depan pemain (~130 derajat)
				var angle = rad_to_deg(player_forward.angle_to(to_enemy.normalized()))
				if angle <= 65.0:
					can_hit = true
			
			if can_hit:
				enemy.take_damage(dmg, weapon_data)
				hit_count += 1
				last_hit_pos = enemy.global_position + Vector3(0, 1.2, 0)
				
				# Berikan efek knockback
				var push_dir = to_enemy.normalized()
				push_dir.y = 0.25
				if "velocity" in enemy:
					enemy.velocity += push_dir * kb_power
					
				# Partikel kilat / percikan hantaman pada musuh
				_spawn_hit_spark(last_hit_pos, spark_col)

	if hit_count > 0:
		shake_intensity = hit_shake
		if sword and sword.has_method("play_hit_effect"):
			sword.play_hit_effect(last_hit_pos)
		if combo_step >= 3:
			trigger_hit_stop(0.045, 0.18)
		print("[Player] Combo %d Berhasil! Menghantam %d musuh dengan %d damage!" % [combo_step, hit_count, int(dmg)])
	else:
		print("[Player] Ayunan Combo %d!" % combo_step)

func _spawn_hit_spark(pos: Vector3, col: Color = Color(0.2, 0.85, 1.0)) -> void:
	var parent_node = get_parent()
	if not parent_node:
		return
		
	var spark = CPUParticles3D.new()
	parent_node.add_child(spark)
	spark.global_position = pos
	spark.emitting = true
	spark.one_shot = true
	spark.explosiveness = 0.95
	spark.lifetime = 0.35
	spark.amount = 14
	spark.spread = 180.0
	spark.gravity = Vector3(0, -4.0, 0)
	spark.initial_velocity_min = 2.0
	spark.initial_velocity_max = 5.0
	
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.0
	
	var sphere = SphereMesh.new()
	sphere.radius = 0.04
	sphere.height = 0.08
	sphere.material = mat
	spark.mesh = sphere
	
	# Auto free after particles
	get_tree().create_timer(0.4, false).timeout.connect(spark.queue_free)

func respawn() -> void:
	if bow_draw_player and is_instance_valid(bow_draw_player):
		bow_draw_player.stop()
		bow_draw_player.queue_free()
		bow_draw_player = null

	global_position = spawn_position
	velocity = Vector3.ZERO
	current_health = max_health
	is_attacking = false
	is_reloading = false
	is_aiming = false
	is_dodging = false
	dodge_timer = 0.0
	dodge_cooldown_timer = 0.0
	locked_target = null
	target_lock_changed.emit(null)
	Engine.time_scale = 1.0
	_hit_stop_active = false
	_cancel_pending_hit()
	_ammo_by_weapon.clear()
	gun_ammo = GUN_MAX_AMMO
	is_parrying = false
	is_hit = false
	hit_timer = 0.0
	is_dead = false
	combo_index = 1
	_update_crosshair_visibility()
	health_changed.emit(current_health, max_health)
	gun_ammo_changed.emit(gun_ammo, GUN_MAX_AMMO)
	gun_reload_state_changed.emit(false, 0.0)
	_update_heartbeat_audio()
	# _update_hud_hp()

func heal(amount: float) -> void:
	current_health = min(max_health, current_health + amount)
	print("[Player] Menyembuhkan HP! HP tersisa: ", current_health)
	health_changed.emit(current_health, max_health)
	_update_heartbeat_audio()
	# _update_hud_hp()

func take_damage(amount: float) -> void:
	if is_dead or is_dodging:
		if is_dodging:
			_spawn_hit_spark(global_position + Vector3(0, 0.8, 0), Color(0.85, 0.95, 1.0))
		return

	# Parry berhasil — blok damage, stagger musuh terdekat
	if is_parrying:
		print("[Player] PARRY BERHASIL! Damage %d diblok!" % int(amount))
		is_parrying = false
		shake_intensity = 0.16
		_play_sfx_3d(SFX_PARRY, global_position + Vector3(0, 1.2, 0), 1.45)
		trigger_hit_stop(0.055, 0.14)
		parry_succeeded.emit()
		_spawn_hit_spark(global_position + Vector3(0, 1.2, 0), Color(0.4, 0.95, 0.85))
		_parry_counter()
		return

	current_health = max(0.0, current_health - amount)
	print("[Player] Terkena serangan! HP tersisa: ", current_health)
	shake_intensity = 0.12
	damaged.emit(amount)
	health_changed.emit(current_health, max_health)
	_update_heartbeat_audio()
	# _update_hud_hp()
	if current_health <= 0.0:
		is_dead = true
		is_reloading = false
		is_aiming = false
		_cancel_pending_hit()
		_update_crosshair_visibility()
		gun_reload_state_changed.emit(false, 0.0)
		if anim_player and anim_player.has_animation("MC_DEAD"):
			anim_player.play("MC_DEAD", 0.1)
			anim_player.animation_finished.connect(_on_death_anim_finished, CONNECT_ONE_SHOT)
		else:
			died.emit()
	else:
		_play_hit_reaction(amount)

func _play_hit_reaction(amount: float) -> void:
	if not anim_player:
		return

	var hit_anim = "MC_HIT1"
	var dur = 0.45
	if amount >= 35.0:
		hit_anim = "MC_HIT3" # Lontaran vertikal / shockwave knockup
		dur = 0.75
	elif amount >= 20.0:
		hit_anim = "MC_HIT2" # Ayunan samping berat / pukulan keras
		dur = 0.60
	else:
		hit_anim = "MC_HIT1" # Sentakan dada depan / proyektil cepat
		dur = 0.45

	if anim_player.has_animation(hit_anim):
		is_hit = true
		hit_timer = dur
		# Batalkan status menyerang jika terkena stagger berat
		if amount >= 20.0:
			is_attacking = false
			_cancel_pending_hit()
			if is_reloading:
				is_reloading = false
				gun_reload_state_changed.emit(false, 0.0)
		anim_player.play(hit_anim, 0.06)

func _on_death_anim_finished(_anim_name: String) -> void:
	Engine.time_scale = 1.0
	_hit_stop_active = false
	died.emit()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func perform_dodge() -> void:
	if is_dead or is_dodging or dodge_cooldown_timer > 0.0 or is_reloading or is_parrying:
		return
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var move_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	_dodge_dir = move_dir if move_dir != Vector3.ZERO else -global_transform.basis.z

	is_attacking = false
	_cancel_pending_hit()
	is_dodging = true
	dodge_timer = dodge_duration
	dodge_cooldown_timer = dodge_cooldown
	dodge_used.emit(dodge_cooldown)

	velocity.x = _dodge_dir.x * dodge_speed
	velocity.z = _dodge_dir.z * dodge_speed
	if visuals:
		visuals.rotation.y = atan2(-_dodge_dir.x, -_dodge_dir.z) - rotation.y
	if anim_player and anim_player.has_animation("MC_RUNFAST"):
		anim_player.play("MC_RUNFAST", 0.06, 1.75)

	_play_sfx_3d(SFX_DODGE, global_position, 1.45)
	_spawn_hit_spark(global_position + Vector3(0, 0.35, 0), Color(0.85, 0.92, 1.0))

func _toggle_lock_on() -> void:
	if is_dead or get_tree().paused:
		return
	if locked_target != null:
		locked_target = null
		target_lock_changed.emit(null)
		return

	var enemies := get_tree().get_nodes_in_group("enemies")
	var cam_fwd: Vector3 = -camera.global_transform.basis.z if camera else -global_transform.basis.z
	cam_fwd.y = 0.0
	cam_fwd = cam_fwd.normalized()

	var best: Node3D = null
	var best_score: float = -999.0
	for e in enemies:
		if not is_instance_valid(e) or not e is Node3D:
			continue
		var dist := global_position.distance_to(e.global_position)
		if dist > 22.0:
			continue
		var dir: Vector3 = e.global_position - global_position
		dir.y = 0.0
		if dir.length_squared() < 0.001:
			continue
		var align: float = cam_fwd.dot(dir.normalized())
		if align < 0.25:
			continue
		var score: float = align * 2.0 - (dist / 22.0) * 0.6
		if score > best_score:
			best_score = score
			best = e

	if best != null:
		locked_target = best
		target_lock_changed.emit(best)
		_play_sfx_3d(SFX_LOCK_ON, global_position, 1.35)

func trigger_hit_stop(duration: float = 0.045, time_scale: float = 0.18) -> void:
	if _hit_stop_active or not is_inside_tree() or not get_tree():
		return
	_hit_stop_active = true
	Engine.time_scale = time_scale
	get_tree().create_timer(duration, true, false, true).timeout.connect(func():
		Engine.time_scale = 1.0
		_hit_stop_active = false
	)

func capture_mouse() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	mouse_captured = true

func release_mouse() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	mouse_captured = false

func toggle_mouse_capture() -> void:
	if mouse_captured:
		release_mouse()
	else:
		capture_mouse()
