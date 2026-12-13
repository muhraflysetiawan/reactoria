class_name CombatFeedback
extends RefCounted
## Konfigurasi & helper modular Combat Impact (Normal / Heavy / Critical).
## Mengikuti pola stateless RefCounted seperti ChemistryData & VfxPool tanpa menambah autoload baru.

enum Tier {NORMAL = 0, HEAVY = 1, CRITICAL = 2}

# Durasi hit-stop mengacu @60fps: Normal ~3 frame (2-4), Heavy ~5 frame (4-7), Critical ~7.5 frame (6-10).
const TIER_SPECS: Array[Dictionary] = [
	{
		"stop_sec": 0.048,
		"time_scale": 0.01,
		"shake": 0.080,
		"fov_kick": 1.0,
		"stun_sec": 0.30,
		"interrupt": false,
		"flash_sec": 0.065,
		"spark_scale": 0.88,
		"particles": 12,
		"particle_speed": 5.2,
	},
	{
		"stop_sec": 0.085,
		"time_scale": 0.01,
		"shake": 0.135,
		"fov_kick": 2.4,
		"stun_sec": 0.48,
		"interrupt": true,
		"flash_sec": 0.095,
		"spark_scale": 1.24,
		"particles": 18,
		"particle_speed": 7.0,
	},
	{
		"stop_sec": 0.125,
		"time_scale": 0.01,
		"shake": 0.185,
		"fov_kick": 3.8,
		"stun_sec": 0.72,
		"interrupt": true,
		"flash_sec": 0.130,
		"spark_scale": 1.55,
		"particles": 26,
		"particle_speed": 9.0,
	},
]

const TWEEN_META := &"_cf_flash_tw"

static var _flash_mats: Dictionary = {}


static func get_spec(tier: int) -> Dictionary:
	return TIER_SPECS[clampi(tier, Tier.NORMAL, Tier.CRITICAL)]


static func resolve_tier(base_tier: int, _elem_mult: float = 1.0, has_reaction: bool = false, is_killing_blow: bool = false) -> int:
	var t := clampi(base_tier, Tier.NORMAL, Tier.CRITICAL)
	if is_killing_blow or has_reaction:
		return Tier.CRITICAL
	return t


static func _get_flash_material(key: int) -> StandardMaterial3D:
	var cached: StandardMaterial3D = _flash_mats.get(key)
	if cached != null:
		return cached
	var mat := StandardMaterial3D.new()
	# Single-pass opaque unshaded: bebas biaya pass transparan tambahan di GPU mobile
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	match key:
		-1: # Anticipation telegraph glint
			mat.albedo_color = Color(1.0, 0.72, 0.35, 1.0)
		Tier.NORMAL:
			mat.albedo_color = Color(1.0, 0.94, 0.86, 1.0)
		Tier.HEAVY:
			mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.98, 0.92, 1.0)
			mat.emission_energy_multiplier = 1.4
		_: # Tier.CRITICAL
			mat.albedo_color = Color(1.0, 0.97, 0.80, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.92, 0.62, 1.0)
			mat.emission_energy_multiplier = 2.4
	_flash_mats[key] = mat
	return mat


static func apply_hit_flash(host: Node, meshes: Array[MeshInstance3D], tier: int = Tier.NORMAL, duration_override: float = -1.0, is_glint: bool = false) -> void:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree() or meshes.is_empty():
		return
	if host.has_meta(TWEEN_META):
		var prev_tw = host.get_meta(TWEEN_META)
		if prev_tw is Tween and (prev_tw as Tween).is_valid():
			(prev_tw as Tween).kill()

	var clamped_tier := clampi(tier, Tier.NORMAL, Tier.CRITICAL)
	var dur := duration_override if duration_override > 0.0 else float(TIER_SPECS[clamped_tier]["flash_sec"])
	var mat := _get_flash_material(-1 if is_glint else clamped_tier)

	var mesh_ids := PackedInt64Array()
	for m in meshes:
		if is_instance_valid(m):
			m.material_override = mat
			mesh_ids.append(m.get_instance_id())

	# Bound ke host + ignore_time_scale: otomatis dibatalkan engine jika host dihapus/pindah scene tanpa error lambda freed
	var tw := host.create_tween().set_ignore_time_scale(true)
	host.set_meta(TWEEN_META, tw)
	tw.tween_interval(dur)
	tw.tween_callback(func():
		for mid in mesh_ids:
			var obj := instance_from_id(mid)
			if obj is MeshInstance3D:
				(obj as MeshInstance3D).material_override = null
	)


static func clear_flash(meshes: Array[MeshInstance3D]) -> void:
	for m in meshes:
		if is_instance_valid(m):
			m.material_override = null
