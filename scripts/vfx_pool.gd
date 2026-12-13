class_name VfxPool
extends RefCounted
## Object pool ringan (ring-buffer per scene) untuk partikel percikan, SFX 3D, dan angka damage mengambang.
## Container pool ditempatkan sebagai anak scene arena sehingga otomatis dibersihkan saat keluar arena.

const SPARK_POOL_SIZE: int = 12
const SFX_POOL_SIZE: int = 12
const TEXT_POOL_SIZE: int = 16
const POOL_NODE_NAME := "_CombatVfxPool"

static var _spark_mesh_cache: Dictionary = {}


class PoolContainer extends Node3D:
	var sparks: Array[CPUParticles3D] = []
	var spark_cursor: int = 0
	var sfx_players: Array[AudioStreamPlayer3D] = []
	var sfx_cursor: int = 0
	var labels: Array[Label3D] = []
	var label_tweens: Array[Tween] = []
	var label_cursor: int = 0


static func _get_pool(parent_node: Node) -> PoolContainer:
	if parent_node == null or not parent_node.is_inside_tree():
		return null
	var existing := parent_node.get_node_or_null(POOL_NODE_NAME) as PoolContainer
	if existing != null:
		return existing

	var pool := PoolContainer.new()
	pool.name = POOL_NODE_NAME
	parent_node.add_child(pool)

	for _i in SPARK_POOL_SIZE:
		var sp := CPUParticles3D.new()
		sp.emitting = false
		sp.one_shot = true
		pool.add_child(sp)
		pool.sparks.append(sp)

	for _i in SFX_POOL_SIZE:
		var ap := AudioStreamPlayer3D.new()
		ap.bus = "Master"
		pool.add_child(ap)
		pool.sfx_players.append(ap)

	for _i in TEXT_POOL_SIZE:
		var lbl := Label3D.new()
		lbl.visible = false
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font_size = 32
		lbl.outline_size = 6
		lbl.outline_modulate = Color.BLACK
		pool.add_child(lbl)
		pool.labels.append(lbl)
		pool.label_tweens.append(null)

	return pool


static func get_spark_sphere_mesh(col: Color, radius: float, emission_energy: float) -> SphereMesh:
	var cache_key := "%s|%.3f|%.1f" % [col.to_html(), radius, emission_energy]
	var sphere: SphereMesh = _spark_mesh_cache.get(cache_key)
	if sphere == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = emission_energy

		sphere = SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 2.0
		sphere.radial_segments = 6
		sphere.rings = 3
		sphere.material = mat
		_spark_mesh_cache[cache_key] = sphere
	return sphere


static func spawn_spark_burst(parent_node: Node, pos: Vector3, col: Color, amount: int = 14, lifetime: float = 0.35, radius: float = 0.04, speed_min: float = 2.0, speed_max: float = 5.0, gravity_y: float = -4.0, spread: float = 180.0, explosiveness: float = 0.95, emission_energy: float = 3.0, dir: Vector3 = Vector3(1, 0, 0)) -> CPUParticles3D:
	var pool := _get_pool(parent_node)
	if pool == null:
		return null

	var spark := pool.sparks[pool.spark_cursor]
	pool.spark_cursor = (pool.spark_cursor + 1) % SPARK_POOL_SIZE

	spark.emitting = false
	spark.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	spark.direction = Vector3(1, 0, 0) if dir.is_zero_approx() else dir.normalized()
	spark.global_position = pos
	spark.one_shot = true
	spark.explosiveness = explosiveness
	spark.lifetime = lifetime
	if spark.amount != amount:
		spark.amount = amount
	spark.spread = spread
	spark.gravity = Vector3(0, gravity_y, 0)
	spark.initial_velocity_min = speed_min
	spark.initial_velocity_max = speed_max
	spark.mesh = get_spark_sphere_mesh(col, radius, emission_energy)
	spark.restart()
	return spark


static func play_sfx_3d(parent_node: Node, stream: AudioStream, pos: Vector3, pitch: float = 1.0, vol_db: float = 0.0, max_dist: float = 0.0) -> AudioStreamPlayer3D:
	if stream == null:
		return null
	var pool := _get_pool(parent_node)
	if pool == null:
		return null

	var sfx: AudioStreamPlayer3D = null
	for i in SFX_POOL_SIZE:
		var idx := (pool.sfx_cursor + i) % SFX_POOL_SIZE
		if not pool.sfx_players[idx].playing:
			sfx = pool.sfx_players[idx]
			pool.sfx_cursor = (idx + 1) % SFX_POOL_SIZE
			break
	if sfx == null:
		sfx = pool.sfx_players[pool.sfx_cursor]
		pool.sfx_cursor = (pool.sfx_cursor + 1) % SFX_POOL_SIZE
		sfx.stop()

	sfx.stream = stream
	sfx.pitch_scale = pitch
	sfx.volume_db = vol_db
	sfx.max_distance = max_dist if max_dist > 0.0 else 0.0
	sfx.global_position = pos
	sfx.play()
	return sfx


static func spawn_floating_text(parent_node: Node, pos: Vector3, msg: String, col: Color, scale_mult: float = 1.0) -> Label3D:
	var pool := _get_pool(parent_node)
	if pool == null:
		return null

	var idx := pool.label_cursor
	pool.label_cursor = (idx + 1) % TEXT_POOL_SIZE

	var prev_tw := pool.label_tweens[idx]
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()

	var lbl := pool.labels[idx]
	lbl.global_position = pos
	lbl.scale = Vector3.ONE * scale_mult
	lbl.text = msg
	lbl.modulate = Color(col.r, col.g, col.b, 1.0)
	lbl.visible = true

	var tw := pool.create_tween().set_parallel(true)
	tw.tween_property(lbl, "global_position:y", pos.y + 1.1, 0.85).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.85).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func():
		if is_instance_valid(lbl):
			lbl.visible = false
	)
	pool.label_tweens[idx] = tw
	return lbl

