extends Node3D
class_name SwordWeapon

## Controller Pengelola Senjata di Reactoria.
## Menangani Efek Tebasan (Slash Trail VFX khusus melee), Efek Suara (Audio Swing/Hit),
## dan Efek Partikel (Aura Particles low-poly) tanpa pemrosesan _process() saat idle.

const HIT_SFX_PATH := "res://assets/audio/sword_hit.wav"
const FALLBACK_SWING_PATHS: PackedStringArray = [
	"res://assets/audio/sword_swing1.wav",
	"res://assets/audio/sword_swing2.wav",
	"res://assets/audio/sword_swing3.wav",
]
const SLASH_DURATIONS: PackedFloat32Array = [0.7, 0.42, 0.48, 1.0]

static var _audio_cache: Dictionary = {}

@export_group("Weapon Identification")
@export var weapon_id: String = "h2o_sword"

@export_group("Slash Trail Settings")
@export var trail_color: Color = Color(0.2, 0.85, 1.0)
@export var trail_duration: float = 0.22

@export_group("Particle Settings")
@export var particle_color: Color = Color(0.3, 0.9, 1.0)
@export var particle_amount: int = 16

var sword_mesh: MeshInstance3D = null
var _weapon_meshes: Array[MeshInstance3D] = []
var _weapon_local_aabb: AABB = AABB()
var _has_weapon_aabb: bool = false
var _blade_local_base: Vector3 = Vector3.ZERO
var _blade_local_tip: Vector3 = Vector3(0.0, 1.0, 0.0)
var _is_melee: bool = true

var aura_particles: CPUParticles3D = null
var audio_swing: AudioStreamPlayer3D = null
var audio_hit: AudioStreamPlayer3D = null

var swing_sfx: Array[AudioStream] = []
var sound_speed_multipliers: Array[float] = []

var is_slashing: bool = false
var slash_timer: float = 0.0
var trail_mesh_inst: MeshInstance3D = null
var _trail_mesh: ImmediateMesh = null
var _trail_bases := PackedVector3Array()
var _trail_tips := PackedVector3Array()
var _trail_times := PackedFloat32Array()
var trail_material: StandardMaterial3D = null


static func _get_cached_audio(path: String) -> AudioStream:
	if path.is_empty():
		return null
	var cached: AudioStream = _audio_cache.get(path)
	if cached != null:
		return cached
	var loaded := load(path) as AudioStream
	if loaded != null:
		_audio_cache[path] = loaded
	return loaded


func _ready() -> void:
	_collect_weapon_meshes(self)
	if not _weapon_meshes.is_empty():
		sword_mesh = _weapon_meshes[0]
	if _has_weapon_aabb:
		var center: Vector3 = _weapon_local_aabb.get_center()
		var offset := Vector3.ZERO
		offset[_weapon_local_aabb.get_longest_axis_index()] = _weapon_local_aabb.get_longest_axis_size() * 0.45
		_blade_local_base = center - offset
		_blade_local_tip = center + offset

	aura_particles = get_node_or_null("AuraParticles") as CPUParticles3D
	audio_swing = get_node_or_null("AudioSwing") as AudioStreamPlayer3D
	audio_hit = get_node_or_null("AudioHit") as AudioStreamPlayer3D
	set_process(false)


func _collect_weapon_meshes(node: Node) -> void:
	if node is MeshInstance3D and node.name != "SwordTrail":
		var mi := node as MeshInstance3D
		_weapon_meshes.append(mi)
		var local_aabb := _local_transform_to_self(mi) * mi.get_aabb()
		if not _has_weapon_aabb:
			_weapon_local_aabb = local_aabb
			_has_weapon_aabb = true
		else:
			_weapon_local_aabb = _weapon_local_aabb.merge(local_aabb)
	for child in node.get_children():
		_collect_weapon_meshes(child)


func _local_transform_to_self(node: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != self:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


func setup_weapon_effects(config: Dictionary = {}) -> void:
	if config.has("id"):
		weapon_id = config["id"]
	var wtype: String = config.get("type", "")
	_is_melee = not (wtype in ["bow", "gun"] or weapon_id in ["koh_bow", "hcl_gun"])

	var p_col: Color = config.get("particle_color", config.get("color", particle_color))
	var p_amount: int = config.get("particle_amount", particle_amount)
	setup_particle_effect(p_col, p_amount)

	if _is_melee:
		var t_col: Color = config.get("trail_color", config.get("color", trail_color))
		var t_dur: float = config.get("trail_duration", trail_duration)
		setup_slash_effect(t_col, t_dur)

		var sounds: Array = config.get("sounds", [])
		var speeds: Array = config.get("sound_speeds", [])
		setup_sound_effect(sounds, speeds)
	else:
		set_process(false)


func set_weapon_active(active: bool) -> void:
	visible = active
	if not active:
		is_slashing = false
		slash_timer = 0.0
		_clear_trail_immediate()
		set_process(false)
	if aura_particles:
		aura_particles.emitting = active


func _clear_trail_immediate() -> void:
	_trail_bases.clear()
	_trail_tips.clear()
	_trail_times.clear()
	if _trail_mesh != null:
		_trail_mesh.clear_surfaces()


func setup_slash_effect(col: Color, duration: float = 0.22) -> void:
	trail_color = col
	trail_duration = duration

	if not trail_mesh_inst:
		trail_mesh_inst = get_node_or_null("SwordTrail") as MeshInstance3D

	if not trail_mesh_inst:
		trail_mesh_inst = MeshInstance3D.new()
		trail_mesh_inst.name = "SwordTrail"
		trail_mesh_inst.top_level = true
		trail_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(trail_mesh_inst)

	if not trail_material:
		trail_material = StandardMaterial3D.new()
		trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		trail_material.vertex_color_use_as_albedo = true
		trail_material.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		trail_material.emission_enabled = true

	trail_material.emission = col
	trail_material.emission_energy_multiplier = 3.0
	trail_mesh_inst.material_override = trail_material


func setup_sound_effect(sound_paths: Array = [], speeds: Array = []) -> void:
	if not audio_swing:
		audio_swing = get_node_or_null("AudioSwing") as AudioStreamPlayer3D
	if not audio_swing:
		audio_swing = AudioStreamPlayer3D.new()
		audio_swing.name = "AudioSwing"
		audio_swing.unit_size = 8.0
		audio_swing.max_distance = 40.0
		add_child(audio_swing)

	if not audio_hit:
		audio_hit = get_node_or_null("AudioHit") as AudioStreamPlayer3D
	if not audio_hit:
		audio_hit = AudioStreamPlayer3D.new()
		audio_hit.name = "AudioHit"
		audio_hit.max_distance = 50.0
		add_child(audio_hit)
	if audio_hit.stream == null:
		audio_hit.stream = _get_cached_audio(HIT_SFX_PATH)

	swing_sfx.clear()
	sound_speed_multipliers.clear()

	for sp in sound_paths:
		if sp is String:
			var stream := _get_cached_audio(sp)
			if stream != null:
				swing_sfx.append(stream)
		elif sp is AudioStream:
			swing_sfx.append(sp)

	if swing_sfx.is_empty() and _is_melee:
		for fp in FALLBACK_SWING_PATHS:
			var fallback_stream := _get_cached_audio(fp)
			if fallback_stream != null:
				swing_sfx.append(fallback_stream)

	for s in speeds:
		sound_speed_multipliers.append(float(s))


func setup_particle_effect(col: Color, amount: int = 16) -> void:
	particle_color = col
	particle_amount = amount

	if not aura_particles:
		aura_particles = get_node_or_null("AuraParticles") as CPUParticles3D
	if not aura_particles:
		aura_particles = CPUParticles3D.new()
		aura_particles.name = "AuraParticles"
		add_child(aura_particles)

	aura_particles.amount = particle_amount
	aura_particles.lifetime = 0.8
	aura_particles.direction = Vector3(0, 1, 0)
	aura_particles.spread = 35.0
	aura_particles.gravity = Vector3(0, 0.4, 0)
	aura_particles.initial_velocity_min = 0.2
	aura_particles.initial_velocity_max = 0.5
	aura_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX

	if _has_weapon_aabb:
		var longest: float = _weapon_local_aabb.get_longest_axis_size()
		aura_particles.emission_box_extents = Vector3(longest * 0.12, longest * 0.45, longest * 0.12)
		aura_particles.position = _weapon_local_aabb.get_center()
	else:
		aura_particles.emission_box_extents = Vector3(0.08, 0.5, 0.04)
		aura_particles.position = Vector3(0, 0.5, 0)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.5

	var sphere := SphereMesh.new()
	sphere.radius = 0.02
	sphere.height = 0.04
	sphere.radial_segments = 6
	sphere.rings = 3
	sphere.material = mat
	aura_particles.mesh = sphere

	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.2))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	aura_particles.scale_amount_curve = curve

	var grad := Gradient.new()
	grad.set_color(0, Color(col.r, col.g, col.b, 0.9))
	grad.set_color(1, Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, 0.0))
	aura_particles.color_ramp = grad

	aura_particles.emitting = true


func play_attack_effect(combo_index: int) -> void:
	if not _is_melee:
		return
	if audio_swing and not swing_sfx.is_empty():
		var sfx_idx: int = (combo_index - 1) % swing_sfx.size()
		var speed: float = sound_speed_multipliers[sfx_idx] if sfx_idx < sound_speed_multipliers.size() else 1.0
		audio_swing.stream = swing_sfx[sfx_idx]
		audio_swing.pitch_scale = randf_range(0.95, 1.1) * speed
		audio_swing.play()

	is_slashing = true
	slash_timer = SLASH_DURATIONS[(combo_index - 1) % SLASH_DURATIONS.size()]
	set_process(true)


func play_hit_effect(hit_pos: Vector3 = Vector3.ZERO) -> void:
	if not audio_hit:
		return
	if audio_hit.stream == null:
		audio_hit.stream = _get_cached_audio(HIT_SFX_PATH)
	if audio_hit.stream:
		if hit_pos != Vector3.ZERO and audio_hit.is_inside_tree():
			audio_hit.global_position = hit_pos
		audio_hit.pitch_scale = randf_range(0.92, 1.12)
		audio_hit.play()


func _process(delta: float) -> void:
	if is_slashing:
		slash_timer -= delta
		if slash_timer <= 0.0:
			is_slashing = false

	if is_slashing:
		_trail_bases.append(to_global(_blade_local_base))
		_trail_tips.append(to_global(_blade_local_tip))
		_trail_times.append(trail_duration)

	var count := _trail_times.size()
	var expired := 0
	for i in count:
		var rem := _trail_times[i] - delta
		_trail_times[i] = rem
		if rem <= 0.0 and i == expired:
			expired += 1

	if expired > 0:
		if expired >= count:
			_trail_bases.clear()
			_trail_tips.clear()
			_trail_times.clear()
		else:
			_trail_bases = _trail_bases.slice(expired)
			_trail_tips = _trail_tips.slice(expired)
			_trail_times = _trail_times.slice(expired)

	_render_trail()

	if not is_slashing and _trail_times.is_empty():
		set_process(false)


func _render_trail() -> void:
	if not trail_mesh_inst:
		return
	if _trail_mesh == null:
		_trail_mesh = ImmediateMesh.new()
		trail_mesh_inst.mesh = _trail_mesh
	_trail_mesh.clear_surfaces()

	var total := _trail_times.size()
	if total < 2:
		return

	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var inv_span := 1.0 / float(total - 1)
	var inv_dur := 1.0 / maxf(0.001, trail_duration)

	# Iterasi dari titik terbaru (ujung pisau) ke titik terlama (ekor jejak)
	for step in total:
		var idx := total - 1 - step
		var life_ratio := clampf(_trail_times[idx] * inv_dur, 0.0, 1.0)
		var t := float(step) * inv_span
		var alpha := sin(life_ratio * PI * 0.5) * (1.0 - t * 0.7)
		var vert_color := Color(trail_color.r, trail_color.g, trail_color.b, alpha * 0.85)

		_trail_mesh.surface_set_color(vert_color)
		_trail_mesh.surface_set_uv(Vector2(t, 0.0))
		_trail_mesh.surface_add_vertex(_trail_bases[idx])

		_trail_mesh.surface_set_color(vert_color)
		_trail_mesh.surface_set_uv(Vector2(t, 1.0))
		_trail_mesh.surface_add_vertex(_trail_tips[idx])

	_trail_mesh.surface_end()
