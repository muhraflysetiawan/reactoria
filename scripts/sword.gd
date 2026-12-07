extends Node3D
class_name SwordWeapon

## Controller Pengelola Senjata di Reactoria
## Menangani Efek Tebasan (Slash Trail VFX), Efek Suara (Audio Swing/Hit),
## dan Efek Partikel (Aura Particles) secara dinamis untuk semua senjata.

@export_group("Weapon Identification")
@export var weapon_id: String = "h2o_sword"

@export_group("Slash Trail Settings")
@export var trail_color: Color = Color(0.2, 0.85, 1.0)
@export var trail_duration: float = 0.22

@export_group("Particle Settings")
@export var particle_color: Color = Color(0.3, 0.9, 1.0)
@export var particle_amount: int = 16

# Referensi Node (bisa ada di scene atau dibuat dinamis)
var sword_mesh: MeshInstance3D = null
var _weapon_meshes: Array[MeshInstance3D] = []
var _weapon_local_aabb: AABB = AABB()
var _has_weapon_aabb: bool = false
var aura_particles: CPUParticles3D = null
var audio_swing: AudioStreamPlayer3D = null
var audio_hit: AudioStreamPlayer3D = null

# Data Suara Ayunan
var swing_sfx: Array[AudioStream] = []
var sound_speed_multipliers: Array[float] = []

# Status Animasi Tebasan & Trail
var is_slashing: bool = false
var slash_timer: float = 0.0
var trail_mesh_inst: MeshInstance3D = null
var _trail_mesh: ImmediateMesh = null
var trail_points: Array[Dictionary] = [] # Array dari {base: Vector3, tip: Vector3, time: float}
var trail_material: StandardMaterial3D = null

func _ready() -> void:
	for m in find_children("", "MeshInstance3D", true, false):
		if m.name != "SwordTrail" and m is MeshInstance3D:
			var mi := m as MeshInstance3D
			_weapon_meshes.append(mi)
			var local_aabb := _local_transform_to_self(mi) * mi.get_aabb()
			if not _has_weapon_aabb:
				_weapon_local_aabb = local_aabb
				_has_weapon_aabb = true
			else:
				_weapon_local_aabb = _weapon_local_aabb.merge(local_aabb)
	if not _weapon_meshes.is_empty():
		sword_mesh = _weapon_meshes[0]
	aura_particles = get_node_or_null("AuraParticles") as CPUParticles3D
	audio_swing = get_node_or_null("AudioSwing") as AudioStreamPlayer3D
	audio_hit = get_node_or_null("AudioHit") as AudioStreamPlayer3D

func _local_transform_to_self(node: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != self:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


## -------------------------------------------------------------
## 1. FUNGSI UTAMA: Konfigurasi Semua Efek dari Data Senjata
## -------------------------------------------------------------
func setup_weapon_effects(config: Dictionary = {}) -> void:
	if config.has("id"):
		weapon_id = config["id"]

	# 1. Konfigurasi Efek Tebasan (Slash Trail)
	var t_col: Color = config.get("trail_color", config.get("color", trail_color))
	var t_dur: float = config.get("trail_duration", trail_duration)
	setup_slash_effect(t_col, t_dur)

	# 2. Konfigurasi Efek Partikel (Aura Glow)
	var p_col: Color = config.get("particle_color", config.get("color", particle_color))
	var p_amount: int = config.get("particle_amount", particle_amount)
	setup_particle_effect(p_col, p_amount)

	# 3. Konfigurasi Efek Suara Ayunan (Audio Swing)
	var sounds: Array = config.get("sounds", [])
	var speeds: Array = config.get("sound_speeds", [])
	setup_sound_effect(sounds, speeds)


## -------------------------------------------------------------
## 2. FUNGSI EFEK TEBASAN (Slash Trail VFX)
## -------------------------------------------------------------
func setup_slash_effect(col: Color, duration: float = 0.22) -> void:
	trail_color = col
	trail_duration = duration

	if not trail_mesh_inst:
		trail_mesh_inst = get_node_or_null("SwordTrail") as MeshInstance3D

	if not trail_mesh_inst:
		trail_mesh_inst = MeshInstance3D.new()
		trail_mesh_inst.name = "SwordTrail"
		trail_mesh_inst.top_level = true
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


## -------------------------------------------------------------
## 3. FUNGSI EFEK SUARA (Audio Swing & Hit)
## -------------------------------------------------------------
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

	swing_sfx.clear()
	sound_speed_multipliers.clear()

	for sp in sound_paths:
		if sp is String and ResourceLoader.exists(sp):
			var stream = load(sp)
			if stream is AudioStream:
				swing_sfx.append(stream)
		elif sp is AudioStream:
			swing_sfx.append(sp)

	# Fallback ke audio swing bawaan jika belum ada
	if swing_sfx.is_empty():
		var fallback_paths := [
			"res://assets/audio/sword_swing1.wav",
			"res://assets/audio/sword_swing2.wav",
			"res://assets/audio/sword_swing3.wav",
		]
		for fp in fallback_paths:
			if ResourceLoader.exists(fp):
				swing_sfx.append(load(fp))

	for s in speeds:
		sound_speed_multipliers.append(float(s))


## -------------------------------------------------------------
## 4. FUNGSI EFEK PARTIKEL (Aura Particles)
## -------------------------------------------------------------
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

	# Sesuaikan dimensi emisi partikel dengan ukuran penuh seluruh mesh senjata
	if _has_weapon_aabb:
		var longest: float = _weapon_local_aabb.get_longest_axis_size()
		aura_particles.emission_box_extents = Vector3(longest * 0.12, longest * 0.45, longest * 0.12)
		aura_particles.position = _weapon_local_aabb.get_center()
	else:
		aura_particles.emission_box_extents = Vector3(0.08, 0.5, 0.04)
		aura_particles.position = Vector3(0, 0.5, 0)

	var mat = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.5

	var sphere = SphereMesh.new()
	sphere.radius = 0.02
	sphere.height = 0.04
	sphere.material = mat
	aura_particles.mesh = sphere

	var curve = Curve.new()
	curve.add_point(Vector2(0, 0.2))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	aura_particles.scale_amount_curve = curve

	var grad = Gradient.new()
	grad.set_color(0, Color(col.r, col.g, col.b, 0.9))
	grad.set_color(1, Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, 0.0))
	aura_particles.color_ramp = grad

	aura_particles.emitting = true


## -------------------------------------------------------------
## 5. EKSEKUSI SERANGAN (Memicu Suara & Jejak Tebasan)
## -------------------------------------------------------------
func play_attack_effect(combo_index: int) -> void:
	# Putar audio ayunan
	if audio_swing and swing_sfx.size() > 0:
		var sfx_idx: int = (combo_index - 1) % swing_sfx.size()
		var speed: float = 1.0
		if sfx_idx < sound_speed_multipliers.size():
			speed = sound_speed_multipliers[sfx_idx]
		audio_swing.stream = swing_sfx[sfx_idx]
		audio_swing.pitch_scale = randf_range(0.95, 1.1) * speed
		audio_swing.play()

	# Aktifkan jejak tebasan pedang
	is_slashing = true
	var slash_durations := [0.7, 0.42, 0.48, 1.0]
	slash_timer = slash_durations[(combo_index - 1) % slash_durations.size()]


func play_hit_effect(hit_pos: Vector3 = Vector3.ZERO) -> void:
	if not audio_hit:
		return
	if not audio_hit.stream and ResourceLoader.exists("res://assets/audio/sword_hit.wav"):
		audio_hit.stream = load("res://assets/audio/sword_hit.wav")
	if audio_hit.stream:
		if hit_pos != Vector3.ZERO and audio_hit.is_inside_tree():
			audio_hit.global_position = hit_pos
		audio_hit.pitch_scale = randf_range(0.92, 1.12)
		audio_hit.play()


## -------------------------------------------------------------
## 6. PROSES FRAME: Perekaman Titik & Rendering Trail Tebasan
## -------------------------------------------------------------
func _process(delta: float) -> void:
	if is_slashing:
		slash_timer -= delta
		if slash_timer <= 0.0:
			is_slashing = false

	if is_slashing:
		var current_base: Vector3 = Vector3.ZERO
		var current_tip: Vector3 = Vector3.ZERO

		if _has_weapon_aabb:
			var center: Vector3 = _weapon_local_aabb.get_center()
			var offset := Vector3.ZERO
			offset[_weapon_local_aabb.get_longest_axis_index()] = _weapon_local_aabb.get_longest_axis_size() * 0.45
			current_base = to_global(center - offset)
			current_tip = to_global(center + offset)
		else:
			current_base = to_global(Vector3.ZERO)
			current_tip = to_global(Vector3(0, 1.0, 0))

		trail_points.push_front({
			"base": current_base,
			"tip": current_tip,
			"time": trail_duration
		})

	# Hapus titik yang sudah kedaluwarsa
	var i = 0
	while i < trail_points.size():
		trail_points[i]["time"] -= delta
		if trail_points[i]["time"] <= 0.0:
			trail_points.remove_at(i)
		else:
			i += 1

	_render_trail()


func _render_trail() -> void:
	if not trail_mesh_inst:
		return
	if _trail_mesh == null:
		_trail_mesh = ImmediateMesh.new()
		trail_mesh_inst.mesh = _trail_mesh
	_trail_mesh.clear_surfaces()
	if trail_points.size() < 2:
		return

	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)

	var total = trail_points.size()
	for idx in range(total):
		var p = trail_points[idx]
		var life_ratio = clamp(p["time"] / trail_duration, 0.0, 1.0)
		var t = float(idx) / float(total - 1)

		var alpha = sin(life_ratio * PI * 0.5) * (1.0 - t * 0.7)
		var vert_color = Color(trail_color.r, trail_color.g, trail_color.b, alpha * 0.85)

		_trail_mesh.surface_set_color(vert_color)
		_trail_mesh.surface_set_uv(Vector2(t, 0.0))
		_trail_mesh.surface_add_vertex(p["base"])

		_trail_mesh.surface_set_color(vert_color)
		_trail_mesh.surface_set_uv(Vector2(t, 1.0))
		_trail_mesh.surface_add_vertex(p["tip"])

	_trail_mesh.surface_end()
