extends CharacterBody3D
class_name PlayerController

signal health_changed(current_hp: float, max_hp: float)
signal damaged(amount: float)
signal died
signal parry_succeeded
signal target_lock_changed(target: Node3D)
signal weapon_equipped_changed(weapon_data: Dictionary, is_gun: bool)
signal gun_ammo_changed(current_ammo: int, max_ammo: int)
signal gun_reload_state_changed(reloading: bool, duration: float)

## Controller Karakter 3D untuk Battle Arena Reactoria.
## Mendukung 5 tipe senjata (Sword, Hammer, Spear, Bow, Gun), 4-hit melee combo, parry, dodge, dan lock-on.
## Dioptimalkan dengan pre-instantiation 2 slot senjata, cache proyektil/audio, dan single center-raycast per tick.

const DEBUG_COMBAT: bool = false
const SURFACE_CHECK_INTERVAL: float = 0.18

@export_group("Movement")
@export var walk_speed: float = 5.0
@export var sprint_speed: float = 8.5
@export var jump_velocity: float = 7.0
@export var acceleration: float = 14.0
@export var friction: float = 15.0

@export_group("Camera")
@export var min_pitch: float = -75.0
@export var max_pitch: float = 60.0
@export var default_zoom: float = 4.5
@export var min_zoom: float = 1.5
@export var max_zoom: float = 10.0
@export var bow_ads_fov: float = 48.0
@export var bow_ads_zoom: float = 2.2
@export var bow_ads_sensitivity_scale: float = 0.6
@export var shoulder_offset: Vector3 = Vector3(0.55, 1.4, 0.0):
	set(val):
		shoulder_offset = val
		if spring_arm and is_instance_valid(spring_arm):
			spring_arm.position = shoulder_offset

@export_group("Combat")
@export var max_health: float = 200.0
@export var base_attack_power: float = 45.0
@export var attack_reach: float = 2.0

@export_group("Dodge")
@export var dodge_speed: float = 10
@export var dodge_duration: float = 0.65
@export var dodge_cooldown: float = 0.5

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D
@onready var visuals: Node3D = $Visuals
@onready var crosshair: Control = get_node_or_null("CrosshairLayer/Crosshair")

const DEFAULT_GRIP := {"pos": Vector3(-1.0, 11.5, 1.0), "rot": Vector3(0, 190, 0), "scale": Vector3(100, 100, 100)}
const WEAPON_GRIPS: Dictionary = {
	"sword": {"pos": Vector3.ZERO, "rot": Vector3(0, 190, 0), "scale": Vector3(100, 100, 100)},
	"bow": {"pos": Vector3.ZERO, "rot": Vector3(0, 90, 0), "scale": Vector3(100, 100, 100)},
	"spear": {"pos": Vector3(-1.66, 8.86, -0.36), "rot": Vector3(64.84, -44.66, -134.74), "scale": Vector3(100, 100, 100)},
}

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

const GUN_SHOTS: Dictionary = {
	"charged": {"anim": "MC_GUNCHARGEDSHOT", "speed": 1.6, "dur": 0.90, "delay": 0.34, "lunge": -3.2, "dmg": 2.15, "cd": 0.75},
	"back": {"anim": "MC_GUNBACKWARDSHOOT", "speed": 1.65, "dur": 0.65, "delay": 0.26, "lunge": -4.2, "dmg": 1.15, "cd": 0.48},
	"fwd": {"anim": "MC_GUNFORWARDSHOOT", "speed": 1.65, "dur": 0.60, "delay": 0.24, "lunge": 3.2, "dmg": 1.15, "cd": 0.45},
	"idle": {"anim": "MC_GUNSHOOT", "speed": 1.75, "dur": 0.55, "delay": 0.22, "lunge": -1.2, "dmg": 1.15, "cd": 0.42},
}

static var _projectile_scene_cache: Dictionary = {}
static var _audio_stream_cache: Dictionary = {}

var current_health: float = 100.0
var anim_player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var sword: Node3D = null
var sword_attachment: BoneAttachment3D = null
var sword_holder: Node3D = null

var _bone_attachments: Dictionary = {} # bone_name -> BoneAttachment3D
var _cached_weapons: Dictionary = {} # weapon_id -> {"instance": Node3D, "holder": Node3D, "attachment": BoneAttachment3D}

var current_weapon_type: String = "sword"
var is_bow_equipped: bool = false
var is_gun_equipped: bool = false
var gun_ammo: int = 10
const GUN_MAX_AMMO: int = 10
var gun_max_ammo: int = GUN_MAX_AMMO
var is_reloading: bool = false

var gravity: float = 15.0
var spawn_position: Vector3 = Vector3(0, 0.4, -5.0)
var mouse_captured: bool = true

# Combo Attack System
var combo_index: int = 1
var is_attacking: bool = false
var attack_timer: float = 0.0
var combo_reset_timer: float = 0.0
var attack_cooldown_timer: float = 0.2
var _atk_elapsed: float = 0.0
var _atk_hit_delay: float = 0.16
var _atk_base_speed: float = 1.0
var _atk_phase_active: bool = false
var _pending_hit_timer: float = 0.0
var _pending_hit_data: Dictionary = {}
var _pending_ranged_timer: float = 0.0
var _pending_ranged_data: Dictionary = {}
var _reload_timer: float = 0.0
var _auto_reload_queued: bool = false
var _auto_reload_timer: float = 0.0
var _burn_ticks_left: int = 0
var _burn_tick_timer: float = 0.0
var _burn_tick_damage: float = 0.0
var _burn_tick_interval: float = 1.0

# Bow ADS
var is_aiming: bool = false
var _base_zoom: float = 4.5
var _base_fov: float = 75.0

# Camera shake & FOV punch (unscaled wall-clock, smooth damped recovery, idle _process off)
var shake_intensity: float = 0.0
var _shake_phase: float = 0.0
var _shake_axes: Vector2 = Vector2(1.0, 0.75)
var _fov_punch: float = 0.0
var _shake_last_usec: int = 0
var is_dead: bool = false

# Hit Reaction System
var is_hit: bool = false
var hit_timer: float = 0.0
var _hit_stun_timer: float = 0.0

# Parry System
var is_parrying: bool = false
var parry_timer: float = 0.0
const PARRY_WINDOW: float = 0.4
const PARRY_COOLDOWN: float = 1.2

# Dodge & Lock-On
var is_dodging: bool = false
var dodge_timer: float = 0.0
var dodge_cooldown_timer: float = 0.0
var _dodge_dir: Vector3 = Vector3.ZERO
var locked_target: Node3D = null
var _was_on_floor: bool = true
var _air_time: float = 0.0
var _min_air_vy: float = 0.0
var _jumped_this_air: bool = false

# Mobile Touch Controls State
var mobile_move_vector: Vector2 = Vector2.ZERO
var mobile_sprint_active: bool = false
var mobile_aim_toggled: bool = false
var _mobile_jump_queued: bool = false

# Reusable physics queries & per-tick aim ray cache
var _aim_ray_query: PhysicsRayQueryParameters3D = null
var _footstep_ray_query: PhysicsRayQueryParameters3D = null
var _aim_cache_frame: int = -1
var _aim_cache_point: Vector3 = Vector3.ZERO
var _aim_cache_is_enemy: bool = false
var _surface_check_timer: float = 0.0
var _cached_surface: String = "grass"

const SFX_DODGE := preload("res://assets/audio/player/dodge.mp3")
const SFX_DODGE_PLAYER := preload("res://assets/audio/player/dodge-player.mp3")
const SFX_PARRY := preload("res://assets/audio/sword_hit.wav")
const SFX_LOCK_ON := preload("res://assets/audio/ui/select-button1.mp3")
const SFX_JUMP := preload("res://assets/audio/player/jump_takeoff.wav")
const SFX_JUMP_LAND := preload("res://assets/audio/player/jump_land.wav")

var footstep_player: AudioStreamPlayer3D = null
var bow_draw_player: AudioStreamPlayer3D = null
var footstep_sounds: Dictionary = {
	"grass": preload("res://assets/audio/player/run-sand.mp3"),
	"rock": preload("res://assets/audio/player/run-rock.mp3"),
	"log": preload("res://assets/audio/player/run-wood.mp3")
}

const SFX_HEART_BEAT := preload("res://assets/audio/player/heart-beat.mp3")
var heartbeat_player: AudioStreamPlayer = null


func _apply_remote_player_stats() -> void:
	var stats: Dictionary = GameData.get_player_base_stats()
	if not bool(stats.get("_remote_applied", false)):
		return
	for prop: String in [
		"max_health", "base_attack_power", "attack_reach",
		"walk_speed", "sprint_speed", "jump_velocity",
		"dodge_speed", "dodge_duration", "dodge_cooldown",
	]:
		if stats.has(prop) and prop in self:
			set(prop, float(stats[prop]))
	if stats.has("gun_max_ammo"):
		gun_max_ammo = maxi(1, int(stats["gun_max_ammo"]))
		gun_ammo = gun_max_ammo


func _ready() -> void:
	set_process(false)
	add_to_group("player")
	_apply_remote_player_stats()
	spawn_position = global_position
	current_health = max_health
	health_changed.emit(current_health, max_health)
	if not GameData.touch_controls_changed.is_connected(_on_touch_controls_changed):
		GameData.touch_controls_changed.connect(_on_touch_controls_changed)
	if not GameData.screen_shake_requested.is_connected(add_screen_shake):
		GameData.screen_shake_requested.connect(add_screen_shake)
	capture_mouse()

	_aim_ray_query = PhysicsRayQueryParameters3D.new()
	_aim_ray_query.collision_mask = 5
	_aim_ray_query.exclude = [get_rid()]

	_footstep_ray_query = PhysicsRayQueryParameters3D.new()
	_footstep_ray_query.collision_mask = 1
	_footstep_ray_query.exclude = [get_rid()]

	if spring_arm:
		spring_arm.position = shoulder_offset
		_base_zoom = clampf(default_zoom, min_zoom, max_zoom)
		spring_arm.spring_length = _base_zoom
	if camera:
		_base_fov = camera.fov

	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	floor_stop_on_slope = true

	var char_model := get_node_or_null("Visuals/CharacterModel")
	if char_model:
		_scan_character_hierarchy(char_model)
		for child in char_model.get_children():
			if child is Node3D:
				child.position = Vector3.ZERO

	if anim_player:
		_setup_animations()

	_preload_loadout_weapons()
	_setup_sword_weapon()
	_setup_footstep_audio()
	_setup_heartbeat_audio()


func _scan_character_hierarchy(node: Node) -> void:
	if node is AnimationPlayer and anim_player == null:
		anim_player = node as AnimationPlayer
	elif node is Skeleton3D and skeleton == null:
		skeleton = node as Skeleton3D
	for c in node.get_children():
		_scan_character_hierarchy(c)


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
	elif heartbeat_player.playing:
		heartbeat_player.stop()


func _setup_footstep_audio() -> void:
	footstep_player = AudioStreamPlayer3D.new()
	footstep_player.name = "FootstepAudio"
	footstep_player.max_distance = 25.0
	footstep_player.bus = "Master"
	add_child(footstep_player)


func _setup_animations() -> void:
	const LOOP_ANIMS: PackedStringArray = [
		"MC_IDLE", "MC_RUN", "MC_RUNFAST",
		"MC_HAMMERIDLE", "MC_HAMMERRUN",
		"MC_SPEARIDLE", "MC_SPEARRUN",
		"MC_GUNIDLE", "MC_GUNRUN",
		"MC_FORWARDBOW", "MC_BACKWARDBOW", "MC_SHOWBOWHOLD",
	]
	const ONE_SHOT_ANIMS: PackedStringArray = [
		"MC_DODGE", "MC_SHOWBOW", "MC_CHARGEDSLASH", "MC_CHARGEDUPSWORDSLASH",
		"MC_DEAD", "MC_HIT1", "MC_HIT2", "MC_HIT3",
		"MC_JUMP", "MC_JUMP2", "MC_PARRY",
		"MC_SWORDSLASH", "MC_THRUSTSLASH",
		"MC_HAMMERSWING", "MC_HAMMERCRUSH", "MC_HAMMERSPIN", "MC_HAMMERSLAM",
		"MC_SPEARTHRUST1", "MC_SPEARTHRUST2", "MC_SPEARSWEEP", "MC_SPEARPIERCE",
		"MC_GUNSHOOT", "MC_GUNFORWARDSHOOT", "MC_GUNBACKWARDSHOOT",
		"MC_GUNCHARGEDSHOT", "MC_GUNRELOAD",
	]

	for anim_name in LOOP_ANIMS:
		if anim_player.has_animation(anim_name):
			anim_player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR

	for anim_name in ONE_SHOT_ANIMS:
		if anim_player.has_animation(anim_name):
			anim_player.get_animation(anim_name).loop_mode = Animation.LOOP_NONE

	anim_player.play("MC_IDLE")


func _get_or_create_bone_attachment(bone_name: String) -> BoneAttachment3D:
	var target_bone := bone_name
	if skeleton.find_bone(target_bone) == -1:
		target_bone = "RightHand"
	if _bone_attachments.has(target_bone):
		return _bone_attachments[target_bone]
	var attach := BoneAttachment3D.new()
	attach.name = target_bone + "WeaponAttachment"
	attach.bone_name = target_bone
	skeleton.add_child(attach)
	_bone_attachments[target_bone] = attach
	return attach


func _ensure_weapon_cached(weapon_data: Dictionary) -> Dictionary:
	if weapon_data.is_empty() or not skeleton:
		return {}
	var wid: String = weapon_data.get("id", "")
	if not wid.is_empty() and _cached_weapons.has(wid):
		return _cached_weapons[wid]

	var wtype: String = weapon_data.get("type", "sword")
	if wid == "koh_bow":
		wtype = "bow"
	var target_bone: String = weapon_data.get("bone_attachment", "LeftHand" if wtype == "bow" else "RightHand")
	var attach := _get_or_create_bone_attachment(target_bone)

	var holder := Node3D.new()
	holder.name = "Holder_" + (wid if not wid.is_empty() else "Default")
	var grip: Dictionary = WEAPON_GRIPS.get(wtype, DEFAULT_GRIP)
	holder.position = grip["pos"]
	holder.rotation_degrees = grip["rot"]
	holder.scale = grip["scale"]
	attach.add_child(holder)

	var scene_path: String = weapon_data.get("scene_path", "res://scenes/weapons/sword_h2o.tscn")
	var weapon_scene := load(scene_path) as PackedScene
	var inst: Node3D = null
	if weapon_scene:
		inst = weapon_scene.instantiate() as Node3D
		holder.add_child(inst)
		if inst.has_method("setup_weapon_effects"):
			inst.setup_weapon_effects(weapon_data)
		if inst.has_method("set_weapon_active"):
			inst.set_weapon_active(false)
		else:
			inst.visible = false

	# Pre-cache projectile scenes dan audio stream agar tembakan pertama maupun selanjutnya bebas I/O stall
	for proj_key in ["arrow_scene", "projectile_scene"]:
		var ppath: String = weapon_data.get(proj_key, "")
		if not ppath.is_empty() and not _projectile_scene_cache.has(ppath):
			var pscene := load(ppath) as PackedScene
			if pscene != null:
				_projectile_scene_cache[ppath] = pscene

	for sdict_key in ["bow_sounds", "gun_sounds"]:
		var sdict: Dictionary = weapon_data.get(sdict_key, {})
		for sk in sdict:
			_load_audio_stream(str(sdict[sk]))

	var entry := {"instance": inst, "holder": holder, "attachment": attach}
	if not wid.is_empty():
		_cached_weapons[wid] = entry
	return entry


func _preload_loadout_weapons() -> void:
	if not skeleton:
		return
	for i in 2:
		var wid := GameData.get_slot_weapon_id(i)
		if not wid.is_empty():
			_ensure_weapon_cached(GameData.get_weapon_by_id(wid))


func _setup_sword_weapon() -> void:
	if not skeleton:
		return

	var weapon_data: Dictionary = GameData.get_weapon_data()
	var wid: String = weapon_data.get("id", "")
	current_weapon_type = weapon_data.get("type", "sword")
	if wid == "koh_bow":
		current_weapon_type = "bow"
	is_bow_equipped = current_weapon_type == "bow"
	is_gun_equipped = current_weapon_type == "gun"
	is_reloading = false
	if visuals:
		visuals.rotation.y = 0.0

	for cached_id in _cached_weapons:
		var entry: Dictionary = _cached_weapons[cached_id]
		var inst: Node3D = entry.get("instance")
		if is_instance_valid(inst):
			if inst.has_method("set_weapon_active"):
				inst.set_weapon_active(false)
			else:
				inst.visible = false

	var active_entry := _ensure_weapon_cached(weapon_data)
	sword = active_entry.get("instance")
	sword_holder = active_entry.get("holder")
	sword_attachment = active_entry.get("attachment")
	if is_instance_valid(sword):
		if sword.has_method("set_weapon_active"):
			sword.set_weapon_active(true)
		else:
			sword.visible = true

	_update_crosshair_visibility()
	weapon_equipped_changed.emit(weapon_data, is_gun_equipped)
	gun_ammo_changed.emit(gun_ammo, gun_max_ammo)
	gun_reload_state_changed.emit(false, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if is_dead or get_tree().paused:
		return
	var touch_ui := GameData.is_touch_controls_active()
	if touch_ui and (event is InputEventMouseMotion or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventScreenDrag):
		return

	if event is InputEventMouseMotion and mouse_captured:
		var sens: float = GameData.mouse_sensitivity * (bow_ads_sensitivity_scale if is_aiming else 1.0)
		rotate_y(-event.relative.x * sens)
		spring_arm.rotate_x(-event.relative.y * sens)
		spring_arm.rotation.x = clampf(spring_arm.rotation.x, deg_to_rad(min_pitch), deg_to_rad(max_pitch))
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_base_zoom = clampf(_base_zoom - 0.4, min_zoom, max_zoom)
			if not is_aiming:
				spring_arm.spring_length = _base_zoom
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_base_zoom = clampf(_base_zoom + 0.4, min_zoom, max_zoom)
			if not is_aiming:
				spring_arm.spring_length = _base_zoom

	if event.is_action_pressed("attack"):
		if not mouse_captured and not touch_ui:
			capture_mouse()
		perform_sword_attack()
	elif event.is_action_pressed("secondary_action"):
		if not mouse_captured and not touch_ui:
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
	elif event.is_action_pressed("cycle_test_weapon"):
		_cycle_test_weapon()


func apply_look_delta(relative: Vector2) -> void:
	if is_dead or get_tree().paused or not spring_arm:
		return
	var sens: float = GameData.mouse_sensitivity * 1.35 * (bow_ads_sensitivity_scale if is_aiming else 1.0)
	rotate_y(-relative.x * sens)
	spring_arm.rotate_x(-relative.y * sens)
	spring_arm.rotation.x = clampf(spring_arm.rotation.x, deg_to_rad(min_pitch), deg_to_rad(max_pitch))


func request_mobile_jump() -> void:
	if not is_dead and not get_tree().paused:
		_mobile_jump_queued = true


func trigger_mobile_secondary() -> void:
	if is_dead or get_tree().paused:
		return
	if is_bow_equipped:
		mobile_aim_toggled = not mobile_aim_toggled
	else:
		perform_parry()


func _on_touch_controls_changed(active: bool) -> void:
	mobile_move_vector = Vector2.ZERO
	mobile_sprint_active = false
	mobile_aim_toggled = false
	_mobile_jump_queued = false
	if active:
		release_mouse()
	elif not get_tree().paused and not is_dead:
		capture_mouse()


func _try_swap_weapon(target_slot: int = -1) -> void:
	if is_attacking or is_parrying or is_dead or get_tree().paused:
		return
	var next_slot: int = (1 - GameData.active_slot) if target_slot < 0 else target_slot
	if not GameData.switch_slot(next_slot):
		return
	_equip_current_weapon_clean()


func _cycle_test_weapon() -> void:
	if is_dead or get_tree().paused:
		return
	var next_weapon := GameData.cycle_next_weapon()
	if next_weapon.is_empty():
		return
	_equip_current_weapon_clean()
	if is_inside_tree() and get_parent() != null:
		var label_text := "%s (%s)" % [next_weapon.get("name", ""), next_weapon.get("formula", "")]
		GameData.spawn_floating_text(get_parent(), global_position + Vector3(0.0, 2.2, 0.0), label_text, next_weapon.get("color", Color.WHITE), 1.0)
		_play_sfx_3d(SFX_LOCK_ON, global_position, 1.15, -4.0)


func _stop_bow_draw() -> void:
	if bow_draw_player and is_instance_valid(bow_draw_player):
		bow_draw_player.stop()
	bow_draw_player = null


func _equip_current_weapon_clean() -> void:
	_stop_bow_draw()
	combo_index = 1
	is_attacking = false
	_atk_phase_active = false
	is_parrying = false
	parry_timer = 0.0
	attack_timer = 0.0
	attack_cooldown_timer = 0.0
	is_reloading = false
	_reload_timer = 0.0
	_auto_reload_queued = false
	_auto_reload_timer = 0.0
	is_aiming = false
	mobile_aim_toggled = false
	if anim_player:
		anim_player.speed_scale = 1.0
	_cancel_pending_hit()
	_setup_sword_weapon()


func _cancel_pending_hit() -> void:
	_atk_phase_active = false
	_pending_hit_timer = 0.0
	_pending_hit_data.clear()
	_pending_ranged_timer = 0.0
	_pending_ranged_data.clear()


func add_screen_shake(amount: float, fov_kick: float = 0.0) -> void:
	if amount > 0.0:
		shake_intensity = maxf(shake_intensity, minf(amount, 0.35))
		var ang := randf() * TAU
		_shake_axes = Vector2(cos(ang), sin(ang))
	if fov_kick > 0.0:
		_fov_punch = maxf(_fov_punch, minf(fov_kick, 8.0))
	if shake_intensity > 0.0005 or _fov_punch > 0.01:
		_shake_last_usec = Time.get_ticks_usec()
		set_process(true)


func _reset_camera_shake_offsets() -> void:
	if camera:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		camera.rotation.z = 0.0


func _process(_delta: float) -> void:
	if get_tree().paused:
		return
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _shake_last_usec) * 0.000001, 0.0, 0.1)
	_shake_last_usec = now_usec

	var active := false
	if shake_intensity > 0.0005:
		shake_intensity = move_toward(shake_intensity, 0.0, real_dt * (0.55 + shake_intensity * 2.4))
		if shake_intensity <= 0.0005:
			shake_intensity = 0.0
			_shake_phase = 0.0
			_reset_camera_shake_offsets()
		else:
			active = true
			_shake_phase += real_dt * 58.0
			if camera:
				var mag := shake_intensity * (0.38 + shake_intensity * 2.35)
				var target_h := sin(_shake_phase) * _shake_axes.x * mag + cos(_shake_phase * 1.7) * 0.35 * mag
				var target_v := cos(_shake_phase * 1.3) * _shake_axes.y * mag
				var target_roll := sin(_shake_phase * 0.9) * mag * 0.14
				var blend := minf(1.0, real_dt * 34.0)
				camera.h_offset = lerpf(camera.h_offset, target_h, blend)
				camera.v_offset = lerpf(camera.v_offset, target_v, blend)
				camera.rotation.z = lerpf(camera.rotation.z, target_roll, blend)
	elif camera and (not is_zero_approx(camera.h_offset) or not is_zero_approx(camera.v_offset) or not is_zero_approx(camera.rotation.z)):
		_reset_camera_shake_offsets()

	if _fov_punch > 0.01:
		_fov_punch = lerpf(_fov_punch, 0.0, minf(1.0, 14.0 * real_dt))
		if _fov_punch <= 0.01:
			_fov_punch = 0.0
		else:
			active = true

	if not active:
		set_process(false)


func _physics_process(delta: float) -> void:
	var touch_ui := GameData.is_touch_controls_active()
	if not is_bow_equipped:
		mobile_aim_toggled = false
	is_aiming = is_bow_equipped and not is_dead and ((mouse_captured and Input.is_action_pressed("secondary_action")) or mobile_aim_toggled)
	if crosshair and "is_aiming" in crosshair:
		crosshair.is_aiming = is_aiming
	if camera:
		var target_fov: float = (bow_ads_fov if is_aiming else _base_fov) - _fov_punch
		if not is_equal_approx(camera.fov, target_fov):
			camera.fov = lerpf(camera.fov, target_fov, minf(1.0, 14.0 * delta))
	if spring_arm:
		var target_zoom: float = minf(_base_zoom, bow_ads_zoom) if is_aiming else _base_zoom
		if not is_equal_approx(spring_arm.spring_length, target_zoom):
			spring_arm.spring_length = lerpf(spring_arm.spring_length, target_zoom, 12.0 * delta)

	if locked_target != null:
		if not is_instance_valid(locked_target) or not locked_target.is_in_group("enemies") or is_dead or global_position.distance_to(locked_target.global_position) > 26.0:
			locked_target = null
			target_lock_changed.emit(null)
		elif mouse_captured or touch_ui:
			var to_tgt: Vector3 = locked_target.global_position - global_position
			to_tgt.y = 0.0
			if to_tgt.length_squared() > 0.04:
				var desired_yaw: float = atan2(-to_tgt.x, -to_tgt.z)
				rotation.y = lerp_angle(rotation.y, desired_yaw, 8.5 * delta)

	if (is_bow_equipped or is_gun_equipped) and not is_dead:
		_refresh_aim_ray_cache()
		if crosshair and crosshair.visible:
			crosshair.is_targeting_enemy = _aim_cache_is_enemy

	if (is_aiming or (is_attacking and (is_bow_equipped or is_gun_equipped))) and visuals:
		var aim_dir: Vector3 = _get_aim_direction(global_position)
		var active_anim: String = anim_player.current_animation if anim_player else ""
		var angle_offset: float = deg_to_rad(-90.0) if (is_bow_equipped and (active_anim in ["MC_SHOWBOW", "MC_SHOWBOWHOLD"] or is_attacking)) else 0.0
		var target_rot: float = atan2(-aim_dir.x, -aim_dir.z) - rotation.y + angle_offset
		visuals.rotation.y = lerp_angle(visuals.rotation.y, target_rot, 20.0 * delta)

	if attack_cooldown_timer > 0.0:
		attack_cooldown_timer = maxf(0.0, attack_cooldown_timer - delta)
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

	if _pending_ranged_timer > 0.0:
		_pending_ranged_timer -= delta
		if _pending_ranged_timer <= 0.0 and not _pending_ranged_data.is_empty():
			var rd := _pending_ranged_data
			_pending_ranged_data = {}
			if rd.get("kind", "") == "bow":
				_fire_arrow(float(rd["dmg"]), rd["weapon_data"])
			elif rd.get("kind", "") == "gun":
				_fire_acid_projectile(float(rd["dmg"]), bool(rd["charged"]), rd["weapon_data"])

	if is_reloading and _reload_timer > 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_gun_reload()

	if _auto_reload_queued:
		_auto_reload_timer -= delta
		if _auto_reload_timer <= 0.0 and not is_attacking and not is_dodging and not is_hit and not is_parrying:
			_auto_reload_queued = false
			perform_gun_reload()

	if _burn_ticks_left > 0 and not is_dead:
		_burn_tick_timer -= delta
		if _burn_tick_timer <= 0.0:
			_burn_ticks_left -= 1
			_burn_tick_timer += _burn_tick_interval
			apply_hazard_damage(_burn_tick_damage)

	if is_attacking:
		attack_timer -= delta
		if _atk_phase_active and anim_player:
			_atk_elapsed += delta
			if _atk_elapsed < _atk_hit_delay * 0.65:
				anim_player.speed_scale = _atk_base_speed * 0.72
			elif _atk_elapsed < _atk_hit_delay + 0.10:
				anim_player.speed_scale = _atk_base_speed * 1.40
			else:
				anim_player.speed_scale = _atk_base_speed
		if attack_timer <= 0.0:
			is_attacking = false
			_atk_phase_active = false
			if anim_player:
				anim_player.speed_scale = 1.0
			if is_reloading and _reload_timer <= 0.0:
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

	if _hit_stun_timer > 0.0:
		_hit_stun_timer = maxf(0.0, _hit_stun_timer - delta)

	if not is_on_floor():
		velocity.y -= gravity * delta

	if is_dead:
		velocity.x = lerpf(velocity.x, 0.0, friction * delta)
		velocity.z = lerpf(velocity.z, 0.0, friction * delta)
		move_and_slide()
		_was_on_floor = is_on_floor()
		return

	var jump_pressed: bool = Input.is_action_just_pressed("jump") or _mobile_jump_queued
	_mobile_jump_queued = false
	if jump_pressed and is_on_floor() and not is_attacking and not is_parrying and not is_dodging and _hit_stun_timer <= 0.0:
		velocity.y = jump_velocity
		_jumped_this_air = true
		_air_time = 0.0
		_min_air_vy = 0.0
		_play_sfx_3d(SFX_JUMP, global_position, randf_range(0.96, 1.05))

	if not is_on_floor():
		_air_time += delta
		_min_air_vy = minf(_min_air_vy, velocity.y)

	var is_sprinting: bool = (Input.is_action_pressed("sprint") or mobile_sprint_active) and not is_aiming
	var current_speed: float = 2.0 if is_aiming else (sprint_speed if is_sprinting else walk_speed)

	var kb_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var input_dir := mobile_move_vector if mobile_move_vector.length_squared() > kb_dir.length_squared() else kb_dir
	var move_direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	if is_dodging:
		velocity.x = lerpf(velocity.x, _dodge_dir.x * dodge_speed * 0.72, 6.0 * delta)
		velocity.z = lerpf(velocity.z, _dodge_dir.z * dodge_speed * 0.72, 6.0 * delta)
	elif move_direction != Vector3.ZERO:
		if not is_attacking and not is_parrying and _hit_stun_timer <= 0.0:
			velocity.x = lerpf(velocity.x, move_direction.x * current_speed, acceleration * delta)
			velocity.z = lerpf(velocity.z, move_direction.z * current_speed, acceleration * delta)
			if visuals and not is_aiming:
				var target_rot: float = atan2(-move_direction.x, -move_direction.z) - rotation.y
				visuals.rotation.y = lerp_angle(visuals.rotation.y, target_rot, 15.0 * delta)
		else:
			velocity.x = lerpf(velocity.x, 0.0, 5.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 5.0 * delta)
	else:
		velocity.x = lerpf(velocity.x, 0.0, friction * delta)
		velocity.z = lerpf(velocity.z, 0.0, friction * delta)
		if visuals and not is_attacking and not is_parrying and not is_aiming and current_weapon_type in ["bow", "gun"]:
			visuals.rotation.y = lerp_angle(visuals.rotation.y, 0.0, 15.0 * delta)

	move_and_slide()

	var now_on_floor: bool = is_on_floor()
	if not _was_on_floor and now_on_floor:
		if (_jumped_this_air and _air_time >= 0.14) or (_air_time >= 0.25 and _min_air_vy <= -3.5):
			var fall_speed := absf(_min_air_vy)
			var vol_db := clampf(remap(fall_speed, 3.0, 11.0, -4.5, 1.5), -4.5, 1.5)
			_play_sfx_3d(SFX_JUMP_LAND, global_position, randf_range(0.95, 1.05), vol_db)
		_air_time = 0.0
		_min_air_vy = 0.0
		_jumped_this_air = false
	elif now_on_floor:
		_air_time = 0.0
		_min_air_vy = 0.0
		_jumped_this_air = false
	_was_on_floor = now_on_floor

	var real_v := get_real_velocity()
	var is_actually_moving: bool = move_direction != Vector3.ZERO and (real_v.x * real_v.x + real_v.z * real_v.z) > 0.25

	_update_footsteps(delta, is_actually_moving, is_sprinting)
	_update_animation(delta, is_actually_moving, is_sprinting, input_dir.y)

	if global_position.y < -15.0:
		_handle_void_fall()


func _update_animation(_delta: float, is_moving: bool, is_sprinting: bool, input_y: float = 0.0) -> void:
	if not anim_player:
		return
	if is_dead or is_attacking or is_reloading or is_parrying or is_dodging or is_hit:
		return

	var loco: Dictionary = WEAPON_LOCOMOTION.get(current_weapon_type, {})

	if not is_on_floor():
		var jump_anim := "MC_JUMP2" if is_moving else "MC_JUMP"
		if anim_player.has_animation(jump_anim) and anim_player.current_animation != jump_anim:
			anim_player.play(jump_anim, 0.15)
	elif is_aiming and is_bow_equipped:
		var aim_anim := "MC_SHOWBOWHOLD"
		if input_y > 0.1:
			aim_anim = "MC_BACKWARDBOW"
		elif is_moving:
			aim_anim = "MC_FORWARDBOW"
		anim_player.speed_scale = 1.0
		if anim_player.has_animation(aim_anim) and anim_player.current_animation != aim_anim:
			anim_player.play(aim_anim, 0.12)
	elif is_moving:
		var custom_run: String = loco.get("run", "")
		if custom_run != "" and anim_player.has_animation(custom_run):
			anim_player.speed_scale = 1.3 if is_sprinting else 1.0
			if anim_player.current_animation != custom_run:
				anim_player.play(custom_run, 0.2)
		else:
			var target_anim := "MC_RUNFAST" if is_sprinting else "MC_RUN"
			anim_player.speed_scale = 1.0
			if anim_player.has_animation(target_anim) and anim_player.current_animation != target_anim:
				anim_player.play(target_anim, 0.2)
	else:
		var custom_idle: String = loco.get("idle", "MC_IDLE")
		var idle_anim := custom_idle if anim_player.has_animation(custom_idle) else "MC_IDLE"
		anim_player.speed_scale = 1.0
		if anim_player.has_animation(idle_anim) and anim_player.current_animation != idle_anim:
			anim_player.play(idle_anim, 0.25)


func _update_footsteps(delta: float, is_moving: bool, is_sprinting: bool) -> void:
	var horiz_sq := velocity.x * velocity.x + velocity.z * velocity.z
	var actually_moving := is_moving and horiz_sq > 0.25 and is_on_floor() and not is_dead and not is_attacking and not is_parrying

	if not actually_moving:
		if footstep_player and footstep_player.playing:
			footstep_player.stop()
		return

	_surface_check_timer -= delta
	if _surface_check_timer <= 0.0:
		_surface_check_timer = SURFACE_CHECK_INTERVAL
		_cached_surface = _detect_surface_type()

	var desired_stream: AudioStream = footstep_sounds.get(_cached_surface, footstep_sounds["grass"])
	if not footstep_player.playing or footstep_player.stream != desired_stream:
		footstep_player.stream = desired_stream
		footstep_player.play()

	footstep_player.pitch_scale = 0.6 if is_aiming else (1.25 if is_sprinting else 1.0)


func _surface_from_node(node: Object) -> String:
	if not (node is Node):
		return ""
	var cur := node as Node
	for _depth in 2:
		if cur == null:
			break
		if cur.has_meta("surface_type"):
			return str(cur.get_meta("surface_type"))
		var cname: String = cur.name.to_lower()
		if "rock" in cname or "cliff" in cname:
			return "rock"
		if "log" in cname or "wood" in cname or "bridge" in cname:
			return "log"
		cur = cur.get_parent()
	return ""


func _detect_surface_type() -> String:
	for i in get_slide_collision_count():
		var hit_type := _surface_from_node(get_slide_collision(i).get_collider())
		if hit_type != "":
			return hit_type

	var space_state := get_world_3d().direct_space_state
	if space_state and _footstep_ray_query:
		_footstep_ray_query.from = global_position + Vector3(0, 0.5, 0)
		_footstep_ray_query.to = global_position + Vector3(0, -1.5, 0)
		var result := space_state.intersect_ray(_footstep_ray_query)
		if result:
			var hit_type := _surface_from_node(result.collider)
			if hit_type != "":
				return hit_type

	return "grass"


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
	_atk_elapsed = 0.0
	_atk_hit_delay = hit_delay
	_atk_base_speed = anim_speed
	_atk_phase_active = true

	if visuals:
		visuals.rotation.y = 0.0

	if anim_player and anim_player.has_animation(current_anim):
		anim_player.play(current_anim, 0.08, anim_speed * 0.72)

	if sword and sword.has_method("play_attack_effect"):
		sword.play_attack_effect(current_combo, hit_delay * 0.60)

	var forward_dir := -global_transform.basis.z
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


func perform_bow_attack() -> void:
	if is_attacking:
		return

	var weapon_data: Dictionary = GameData.get_weapon_data()
	var calculated_damage := base_attack_power
	is_attacking = true
	combo_reset_timer = 1.1

	if visuals:
		var aim_dir: Vector3 = _get_aim_direction(global_position)
		visuals.rotation.y = atan2(-aim_dir.x, -aim_dir.z) - rotation.y + deg_to_rad(-90.0)

	if is_aiming:
		attack_timer = 0.22
		attack_cooldown_timer = 0.28
		_stop_bow_draw()
		if anim_player and anim_player.has_animation("MC_SHOWBOW"):
			var release_t: float = anim_player.get_animation("MC_SHOWBOW").length * (20.0 / 30.0)
			anim_player.play("MC_SHOWBOW", 0.06, 2.0)
			anim_player.seek(release_t, true)
		_fire_arrow(calculated_damage, weapon_data)
		return

	attack_timer = 0.5
	attack_cooldown_timer = 0.45
	if anim_player and anim_player.has_animation("MC_SHOWBOW"):
		anim_player.play("MC_SHOWBOW", 0.08, 2.0)
		anim_player.seek(0.0, true)

	_stop_bow_draw()
	bow_draw_player = _play_bow_audio("draw", weapon_data)

	_pending_ranged_timer = 0.32
	_pending_ranged_data = {
		"kind": "bow",
		"dmg": calculated_damage,
		"weapon_data": weapon_data,
	}


func _get_cached_projectile_scene(path: String) -> PackedScene:
	if path.is_empty():
		return null
	var cached: PackedScene = _projectile_scene_cache.get(path)
	if cached != null:
		return cached
	var loaded := load(path) as PackedScene
	if loaded != null:
		_projectile_scene_cache[path] = loaded
	return loaded


func _fire_arrow(dmg: float, weapon_data: Dictionary) -> void:
	_stop_bow_draw()
	if is_dead or not is_inside_tree():
		return

	var arrow_scene_path: String = weapon_data.get("arrow_scene", "res://scenes/weapons/arrow_projectile.tscn")
	var arrow_res := _get_cached_projectile_scene(arrow_scene_path)
	if not arrow_res:
		return

	var arrow := arrow_res.instantiate()
	var spawn_pos := global_position + Vector3(0, 1.2, 0)
	if sword_holder and is_instance_valid(sword_holder):
		spawn_pos = sword_holder.global_position + (-global_transform.basis.z * 0.3)

	var shoot_dir := _get_aim_direction(spawn_pos)
	var arrow_col: Color = weapon_data.get("trail_color", Color(0.85, 0.45, 1.0))
	var sfx_dict: Dictionary = weapon_data.get("bow_sounds", {})
	var sfx_hit := _load_audio_stream(sfx_dict.get("hit", ""))

	_play_bow_audio("release", weapon_data, spawn_pos)

	var parent_scene := get_parent()
	if not parent_scene:
		parent_scene = get_tree().current_scene
	parent_scene.add_child(arrow)

	if arrow.has_method("setup"):
		arrow.setup(spawn_pos, shoot_dir, dmg, 7.0, arrow_col, sfx_hit, weapon_data)


func perform_gun_attack(is_charged: bool = false) -> void:
	if is_attacking or is_reloading or is_dead:
		return
	if gun_ammo <= 0:
		perform_gun_reload()
		return

	var weapon_data: Dictionary = GameData.get_weapon_data()
	var moving_back := Input.is_action_pressed("move_backward") or mobile_move_vector.y > 0.35
	var moving_fwd := Input.is_action_pressed("move_forward") or mobile_move_vector.y < -0.35
	var shot_key := "charged" if is_charged else ("back" if moving_back else ("fwd" if moving_fwd else "idle"))
	var shot: Dictionary = GUN_SHOTS[shot_key]

	is_attacking = true
	attack_timer = float(shot["dur"])
	attack_cooldown_timer = float(shot["cd"])
	gun_ammo = maxi(0, gun_ammo - 1)
	gun_ammo_changed.emit(gun_ammo, gun_max_ammo)

	if visuals:
		var aim_dir: Vector3 = _get_aim_direction(global_position)
		visuals.rotation.y = atan2(-aim_dir.x, -aim_dir.z) - rotation.y

	if anim_player and anim_player.has_animation(shot["anim"]):
		anim_player.play(shot["anim"], 0.08, float(shot["speed"]))

	var forward_dir := -global_transform.basis.z
	velocity += forward_dir * float(shot["lunge"])

	var calculated_damage := base_attack_power * float(shot["dmg"])
	_auto_reload_queued = false
	_pending_ranged_timer = float(shot["delay"])
	_pending_ranged_data = {
		"kind": "gun",
		"dmg": calculated_damage,
		"charged": is_charged,
		"weapon_data": weapon_data,
	}


func perform_gun_reload() -> void:
	if not is_gun_equipped or is_reloading or is_attacking or is_dodging or is_hit or is_parrying or is_dead or gun_ammo >= gun_max_ammo:
		return
	var weapon_data: Dictionary = GameData.get_weapon_data()
	_auto_reload_queued = false
	_auto_reload_timer = 0.0
	is_reloading = true
	is_attacking = true
	attack_timer = 1.25
	attack_cooldown_timer = 1.25
	_reload_timer = 1.15
	gun_reload_state_changed.emit(true, 1.15)

	if anim_player and anim_player.has_animation("MC_GUNRELOAD"):
		anim_player.play("MC_GUNRELOAD", 0.1, 1.6)

	var sfx_dict: Dictionary = weapon_data.get("gun_sounds", {})
	var reload_stream := _load_audio_stream(sfx_dict.get("reload", ""))
	if reload_stream:
		_play_sfx_3d(reload_stream, global_position, 1.0)


func _finish_gun_reload() -> void:
	_reload_timer = 0.0
	if not is_inside_tree() or is_dead or not is_reloading:
		return
	gun_ammo = gun_max_ammo
	is_reloading = false
	gun_ammo_changed.emit(gun_ammo, gun_max_ammo)
	gun_reload_state_changed.emit(false, 0.0)


func _fire_acid_projectile(dmg: float, is_charged: bool, weapon_data: Dictionary) -> void:
	if is_dead or not is_inside_tree():
		return

	var proj_path: String = weapon_data.get("projectile_scene", "res://scenes/weapons/acid_projectile.tscn")
	var proj_res := _get_cached_projectile_scene(proj_path)
	if not proj_res:
		return

	var proj := proj_res.instantiate()
	var base_pos := global_position + Vector3(0, 1.22, 0)
	if sword_holder and is_instance_valid(sword_holder):
		base_pos = sword_holder.global_position
	var shoot_dir := _get_aim_direction(base_pos)
	var spawn_pos := base_pos + shoot_dir * 0.65
	var proj_col: Color = weapon_data.get("trail_color", Color(0.25, 1.0, 0.35))
	var sfx_dict: Dictionary = weapon_data.get("gun_sounds", {})
	var shoot_key := "charged" if is_charged else "shoot"
	var shoot_stream := _load_audio_stream(sfx_dict.get(shoot_key, ""))
	if shoot_stream:
		_play_sfx_3d(shoot_stream, spawn_pos, 0.85 if is_charged else 1.0)
	var sfx_hit := _load_audio_stream(sfx_dict.get("hit", ""))

	var parent_scene := get_parent()
	if not parent_scene:
		parent_scene = get_tree().current_scene
	parent_scene.add_child(proj)

	var knockback := 13.5 if is_charged else 6.5
	if proj.has_method("setup"):
		proj.setup(spawn_pos, shoot_dir, dmg, knockback, proj_col, sfx_hit, weapon_data)
	if is_charged:
		proj.scale = Vector3(1.6, 1.6, 1.6)
		if "is_heavy_hit" in proj:
			proj.is_heavy_hit = true
	if gun_ammo <= 0 and not is_reloading:
		_auto_reload_queued = true
		_auto_reload_timer = 0.32


func _refresh_aim_ray_cache() -> void:
	var phys_frame := Engine.get_physics_frames()
	if _aim_cache_frame == phys_frame:
		return
	_aim_cache_frame = phys_frame
	_aim_cache_is_enemy = false

	if not camera:
		_aim_cache_point = global_position - global_transform.basis.z * 120.0
		return

	var center_vp := get_viewport().get_visible_rect().size * 0.5
	var ray_origin := camera.project_ray_origin(center_vp)
	var ray_dir := camera.project_ray_normal(center_vp)
	var ray_target := ray_origin + ray_dir * 120.0

	var space_state := get_world_3d().direct_space_state
	if space_state and _aim_ray_query:
		_aim_ray_query.from = ray_origin
		_aim_ray_query.to = ray_target
		var hit := space_state.intersect_ray(_aim_ray_query)
		if hit:
			_aim_cache_point = hit.position
			var col: Node = hit.collider as Node
			if col != null:
				_aim_cache_is_enemy = col.is_in_group("enemies") or (col.get_parent() != null and col.get_parent().is_in_group("enemies"))
			return

	_aim_cache_point = ray_target


func _get_aim_direction(from_pos: Vector3) -> Vector3:
	if not camera:
		return -global_transform.basis.z
	_refresh_aim_ray_cache()
	var dir := (_aim_cache_point - from_pos).normalized()
	if dir.is_zero_approx():
		return -global_transform.basis.z
	return dir


func _update_crosshair_visibility() -> void:
	if not crosshair:
		crosshair = get_node_or_null("CrosshairLayer/Crosshair")
	if crosshair:
		crosshair.visible = (is_bow_equipped or is_gun_equipped) and not is_dead


func _load_audio_stream(path: String) -> AudioStream:
	if path.is_empty():
		return null
	var cached: AudioStream = _audio_stream_cache.get(path)
	if cached != null:
		return cached
	var stream := load(path) as AudioStream
	if stream != null:
		_audio_stream_cache[path] = stream
	return stream


func _play_bow_audio(sound_key: String, weapon_data: Dictionary, pos: Vector3 = Vector3.ZERO) -> AudioStreamPlayer3D:
	var sfx_dict: Dictionary = weapon_data.get("bow_sounds", {})
	var stream := _load_audio_stream(sfx_dict.get(sound_key, ""))
	if not stream:
		return null
	var speeds: Array = weapon_data.get("sound_speeds", [])
	var idx: int = 0
	if sound_key == "release":
		idx = 1
	elif sound_key == "fly":
		idx = 2
	elif sound_key == "hit":
		idx = 3
	var speed: float = float(speeds[idx]) if idx < speeds.size() else (float(speeds[0]) if not speeds.is_empty() else 1.0)
	return _play_sfx_3d(stream, global_position if pos == Vector3.ZERO else pos, speed)


func _play_sfx_3d(stream: AudioStream, pos: Vector3, pitch: float = 1.0, vol_db: float = 0.0) -> AudioStreamPlayer3D:
	return GameData.play_sfx_3d(get_parent(), stream, pos, pitch, vol_db)


func perform_parry() -> void:
	if is_gun_equipped:
		perform_gun_attack(true)
		return
	if is_bow_equipped:
		return
	if is_parrying or is_attacking or attack_cooldown_timer > 0.0:
		return

	is_parrying = true
	parry_timer = PARRY_WINDOW
	attack_cooldown_timer = PARRY_COOLDOWN

	if visuals:
		visuals.rotation.y = 0.0

	if anim_player and anim_player.has_animation("MC_PARRY"):
		anim_player.play("MC_PARRY", 0.08)


func _parry_counter() -> int:
	if not is_inside_tree() or not get_tree():
		return 0
	var weapon_data: Dictionary = GameData.get_weapon_data()
	var countered := 0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		if global_position.distance_to(enemy.global_position) <= attack_reach * 1.5:
			var push_vec: Vector3 = enemy.global_position - global_position
			push_vec.y = 0.0
			var horiz: Vector3 = push_vec.normalized() if push_vec.length_squared() > 0.0001 else -global_transform.basis.z
			var push := Vector3(horiz.x, 0.3, horiz.z).normalized()
			if "velocity" in enemy:
				enemy.velocity += push * 10.0
			if enemy.has_method("take_damage"):
				var contact_pos: Vector3 = enemy.global_position + Vector3(0, 1.2, 0) - horiz * 0.55
				enemy.take_damage(base_attack_power * 0.5, weapon_data, true, 0.80, true, 2, contact_pos, push)
				countered += 1
	return countered


func _detect_sword_hits(dmg: float, reach: float, combo_step: int, is_360: bool = false, kb_power: float = 6.0, _hit_shake: float = 0.08) -> void:
	if not is_inside_tree() or not get_tree():
		return

	var enemies := get_tree().get_nodes_in_group("enemies")
	var hit_count := 0
	var seen_ids: Dictionary = {}
	var player_forward := -global_transform.basis.z
	var weapon_data: Dictionary = GameData.get_weapon_data()
	var last_hit_pos := Vector3.ZERO
	var reach_sq := reach * reach
	var base_tier := 2 if combo_step >= 4 else (1 if combo_step == 3 else 0)

	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy.has_method("take_damage"):
			continue
		var eid := enemy.get_instance_id()
		if seen_ids.has(eid):
			continue

		var to_enemy: Vector3 = enemy.global_position - global_position
		to_enemy.y = 0.0
		var dist_sq := to_enemy.length_squared()

		if dist_sq <= reach_sq:
			var zero_xz := dist_sq <= 0.0001
			var horiz_dir: Vector3 = player_forward if zero_xz else to_enemy.normalized()
			var can_hit := false
			if is_360 or combo_step == 3 or zero_xz:
				can_hit = true
			elif rad_to_deg(player_forward.angle_to(horiz_dir)) <= 65.0:
				can_hit = true

			if can_hit:
				seen_ids[eid] = true
				var contact_pos: Vector3 = enemy.global_position + Vector3(0, 1.2, 0) - horiz_dir * 0.55
				var push_dir := Vector3(horiz_dir.x, 0.25, horiz_dir.z).normalized()
				last_hit_pos = contact_pos
				enemy.take_damage(dmg, weapon_data, true, -1.0, combo_step >= 3, base_tier, contact_pos, push_dir)
				hit_count += 1
				if "velocity" in enemy:
					enemy.velocity += push_dir * kb_power

	if hit_count > 0:
		if sword and sword.has_method("play_hit_effect"):
			sword.play_hit_effect(last_hit_pos)
		if DEBUG_COMBAT:
			print("[Player] Combo %d hit %d enemies (%d dmg)" % [combo_step, hit_count, int(dmg)])


func _spawn_hit_spark(pos: Vector3, col: Color = Color(0.2, 0.85, 1.0)) -> void:
	GameData.spawn_spark_burst(get_parent(), pos, col)


func _handle_void_fall() -> void:
	_stop_bow_draw()
	global_position = spawn_position
	velocity = Vector3.ZERO
	_was_on_floor = true
	_air_time = 0.0
	_min_air_vy = 0.0
	_jumped_this_air = false
	is_attacking = false
	is_dodging = false
	dodge_timer = 0.0
	is_parrying = false
	mobile_aim_toggled = false
	_cancel_pending_hit()
	if is_reloading:
		is_reloading = false
		_reload_timer = 0.0
		gun_reload_state_changed.emit(false, 0.0)
	GameData.unlock_achievement("gravity_test")
	apply_hazard_damage(20.0)


func apply_burn(damage_per_tick: float, ticks: int = 3, interval: float = 1.0) -> void:
	if is_dead or ticks <= 0:
		return
	_burn_tick_damage = damage_per_tick
	_burn_tick_interval = maxf(0.1, interval)
	_burn_ticks_left = ticks
	_burn_tick_timer = _burn_tick_interval


func apply_hazard_damage(amount: float) -> void:
	if is_dead:
		return
	current_health = maxf(0.0, current_health - amount)
	add_screen_shake(0.09, 1.0)
	damaged.emit(amount)
	health_changed.emit(current_health, max_health)
	_update_heartbeat_audio()
	if current_health <= 0.0:
		_trigger_death()


func _trigger_death() -> void:
	is_dead = true
	is_attacking = false
	is_reloading = false
	_reload_timer = 0.0
	_auto_reload_queued = false
	_burn_ticks_left = 0
	is_aiming = false
	mobile_aim_toggled = false
	mobile_move_vector = Vector2.ZERO
	mobile_sprint_active = false
	_stop_bow_draw()
	_cancel_pending_hit()
	_update_crosshair_visibility()
	gun_reload_state_changed.emit(false, 0.0)
	if anim_player and anim_player.has_animation("MC_DEAD"):
		anim_player.play("MC_DEAD", 0.1)
		if not anim_player.animation_finished.is_connected(_on_death_anim_finished):
			anim_player.animation_finished.connect(_on_death_anim_finished, CONNECT_ONE_SHOT)
	else:
		died.emit()


func take_damage(amount: float, can_parry: bool = true) -> void:
	if is_dead or is_dodging:
		if is_dodging and not is_dead:
			_spawn_hit_spark(global_position + Vector3(0, 0.8, 0), Color(0.85, 0.95, 1.0))
			GameData.increment_achievement_stat("dodge_evades", 1)
		return

	if is_parrying and can_parry:
		is_parrying = false
		var parry_pos := global_position + Vector3(0, 1.2, 0) - global_transform.basis.z * 0.5
		_play_sfx_3d(SFX_PARRY, parry_pos, 1.45)
		var countered := _parry_counter()
		if countered == 0:
			GameData.emit_combat_feedback(get_parent(), parry_pos, -global_transform.basis.z, Color(0.45, 0.98, 0.90), 2, true)
		else:
			GameData.trigger_impact_frame(Color(0.45, 0.98, 0.90), 0.34, 0.08, true, true)
		GameData.trigger_slow_mo(0.22, 0.42, 0.16)
		GameData.increment_achievement_stat("parries", 1)
		parry_succeeded.emit()
		return
	is_parrying = false

	current_health = maxf(0.0, current_health - amount)
	add_screen_shake(0.14, 2.2)
	_play_sfx_3d(SFX_PARRY, global_position + Vector3(0, 1.2, 0), 0.65)
	damaged.emit(amount)
	health_changed.emit(current_health, max_health)
	_update_heartbeat_audio()
	if current_health <= 0.0:
		_trigger_death()
	else:
		_play_hit_reaction(amount)


func heal(amount: float) -> float:
	if is_dead or amount <= 0.0:
		return 0.0
	var prev_hp := current_health
	current_health = minf(max_health, current_health + amount)
	var gained := current_health - prev_hp
	if gained > 0.001:
		health_changed.emit(current_health, max_health)
		_update_heartbeat_audio()
	return gained


func _play_hit_reaction(amount: float) -> void:
	if not anim_player:
		return

	var hit_anim := "MC_HIT1"
	var dur := 0.45
	if amount >= 35.0:
		hit_anim = "MC_HIT3"
		dur = 0.75
	elif amount >= 20.0:
		hit_anim = "MC_HIT2"
		dur = 0.60

	if anim_player.has_animation(hit_anim):
		is_hit = true
		hit_timer = dur
		if amount >= 20.0:
			_hit_stun_timer = 0.28 if amount >= 35.0 else 0.20
			is_attacking = false
			_atk_phase_active = false
			mobile_aim_toggled = false
			_stop_bow_draw()
			_cancel_pending_hit()
			if is_reloading:
				is_reloading = false
				_reload_timer = 0.0
				gun_reload_state_changed.emit(false, 0.0)
		anim_player.speed_scale = 1.0
		anim_player.play(hit_anim, 0.06)


func _on_death_anim_finished(_anim_name: String) -> void:
	GameData.reset_time_scale()
	died.emit()


func _exit_tree() -> void:
	_reset_camera_shake_offsets()
	GameData.reset_time_scale()


func perform_dodge() -> void:
	if is_dead or is_dodging or dodge_cooldown_timer > 0.0 or is_reloading or is_parrying:
		return
	var kb_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var input_dir := mobile_move_vector if mobile_move_vector.length_squared() > kb_dir.length_squared() else kb_dir
	var move_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	_dodge_dir = move_dir if move_dir != Vector3.ZERO else -global_transform.basis.z

	is_attacking = false
	mobile_aim_toggled = false
	_stop_bow_draw()
	_cancel_pending_hit()
	is_dodging = true
	dodge_timer = dodge_duration
	dodge_cooldown_timer = dodge_cooldown

	velocity.x = _dodge_dir.x * dodge_speed
	velocity.z = _dodge_dir.z * dodge_speed
	if visuals:
		visuals.rotation.y = atan2(-_dodge_dir.x, -_dodge_dir.z) - rotation.y
	if anim_player and anim_player.has_animation("MC_DODGE"):
		var dodge_anim_len: float = anim_player.get_animation("MC_DODGE").length
		var dodge_anim_speed: float = dodge_anim_len / maxf(dodge_duration, 0.1) if dodge_anim_len > 0.0 else 1.0
		anim_player.play("MC_DODGE", 0.06, dodge_anim_speed)
	elif anim_player and anim_player.has_animation("MC_RUNFAST"):
		anim_player.play("MC_RUNFAST", 0.06, 1.75)

	_play_sfx_3d(SFX_DODGE, global_position, 1)
	_play_sfx_3d(SFX_DODGE_PLAYER, global_position, 1)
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
		if not is_instance_valid(e) or not (e is Node3D):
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


func trigger_hit_stop(duration: float = 0.048, time_scale: float = 0.01) -> void:
	GameData.trigger_hit_stop(duration, time_scale)


func get_hud_state() -> Dictionary:
	return {
		"dodge_cooldown": dodge_cooldown_timer,
		"attack_cooldown": attack_cooldown_timer,
		"is_bow": is_bow_equipped,
		"is_gun": is_gun_equipped,
		"is_aiming": is_aiming,
		"is_reloading": is_reloading,
		"gun_ammo": gun_ammo,
		"gun_max_ammo": gun_max_ammo,
		"locked_target": locked_target,
	}


func capture_mouse() -> void:
	if GameData.is_touch_controls_active():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		mouse_captured = false
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	mouse_captured = true


func release_mouse() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	mouse_captured = false
