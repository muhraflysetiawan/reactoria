extends Area3D
class_name ArrowProjectile

## Proyektil panah (KOH Bow) & peluru kabut asam (HCl Musket).
## Menggunakan PhysicsRayQueryParameters3D yang digunakan ulang tanpa alokasi per-tick.

@export var speed: float = 42.0
@export var damage: float = 45.0
@export var knockback_force: float = 8.0
@export var max_lifetime: float = 4.0
@export var trail_color: Color = Color(0.85, 0.45, 1.0)

var direction: Vector3 = Vector3.FORWARD
var _alive_timer: float = 0.0
var _has_hit: bool = false
var _ray_query: PhysicsRayQueryParameters3D = null

var hit_sfx: AudioStream = null
var source_weapon: Dictionary = {}
var is_heavy_hit: bool = false

@onready var trail_particles: CPUParticles3D = get_node_or_null("TrailParticles")
@onready var hit_audio: AudioStreamPlayer3D = get_node_or_null("HitAudio")


func _ready() -> void:
	top_level = true
	monitorable = false
	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = collision_mask
	_ray_query.collide_with_areas = true
	_ray_query.exclude = [get_rid()]

	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

	if trail_particles:
		trail_particles.emitting = true


func setup(spawn_pos: Vector3, shoot_dir: Vector3, dmg: float = 45.0, knockback: float = 8.0, col: Color = Color(0.85, 0.45, 1.0), sfx_hit: AudioStream = null, weapon_data: Dictionary = {}) -> void:
	global_position = spawn_pos
	direction = shoot_dir.normalized()
	damage = dmg
	knockback_force = knockback
	trail_color = col
	hit_sfx = sfx_hit
	source_weapon = weapon_data

	if not direction.is_zero_approx():
		var up_vec := Vector3.UP
		if absf(direction.dot(Vector3.UP)) > 0.99:
			up_vec = Vector3.FORWARD
		look_at(global_position + direction, up_vec)


func _physics_process(delta: float) -> void:
	if _has_hit:
		return

	_alive_timer += delta
	if _alive_timer >= max_lifetime:
		queue_free()
		return

	var next_pos := global_position + direction * speed * delta
	var space_state := get_world_3d().direct_space_state
	if space_state and _ray_query:
		_ray_query.from = global_position
		_ray_query.to = next_pos
		_ray_query.collision_mask = collision_mask
		var hit := space_state.intersect_ray(_ray_query)
		if hit and not _is_ignored_collider(hit.collider):
			global_position = hit.position
			_handle_collision(hit.collider)
			return

	global_position = next_pos


func _on_body_entered(body: Node) -> void:
	_handle_collision(body)


func _on_area_entered(area: Area3D) -> void:
	_handle_collision(area)


func _is_ignored_collider(target: Node) -> bool:
	return target == null or target.is_in_group("player") or target is ArrowProjectile


func _handle_collision(target: Node) -> void:
	if _has_hit or _is_ignored_collider(target):
		return

	_has_hit = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)

	var enemy := target
	if not enemy.has_method("take_damage") and enemy.get_parent() and enemy.get_parent().has_method("take_damage"):
		enemy = enemy.get_parent()

	if enemy.has_method("take_damage"):
		var push := Vector3(direction.x, 0.25, direction.z).normalized()
		var base_tier := 1 if is_heavy_hit else 0
		enemy.take_damage(damage, source_weapon, true, -1.0, is_heavy_hit, base_tier, global_position, direction)
		if "velocity" in enemy:
			enemy.velocity += push * knockback_force
	elif get_parent():
		# Environment miss impact: minor dust burst only, no hit-stop or screen shake
		GameData.spawn_spark_burst(get_parent(), global_position, trail_color, 8, 0.24, 0.035, 1.8, 3.8, -5.0)

	if hit_sfx and hit_audio:
		hit_audio.stream = hit_sfx
		hit_audio.play()
		if trail_particles:
			trail_particles.emitting = false
		var glow := get_node_or_null("GlowLight") as Light3D
		if glow:
			glow.visible = false
		hide()
		set_physics_process(false)
		hit_audio.finished.connect(queue_free)
	else:
		queue_free()
