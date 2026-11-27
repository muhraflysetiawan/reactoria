extends Area3D
class_name ArrowProjectile

## Projectile Arrow untuk Senjata Bow di Reactoria
## Menangani lintasan terbang, efek partikel meluncur (Trail VFX), tabrakan musuh/lingkungan, dan audio hook.

@export var speed: float = 42.0
@export var damage: float = 45.0
@export var knockback_force: float = 8.0
@export var max_lifetime: float = 4.0
@export var trail_color: Color = Color(0.85, 0.45, 1.0)

var direction: Vector3 = Vector3.FORWARD
var _alive_timer: float = 0.0
var _has_hit: bool = false

# SFX Streams (Akan aktif otomatis saat file audio telah diisi)
var fly_sfx: AudioStream = null
var hit_sfx: AudioStream = null
var source_weapon: Dictionary = {}

@onready var trail_particles: CPUParticles3D = get_node_or_null("TrailParticles")
@onready var fly_audio: AudioStreamPlayer3D = get_node_or_null("FlyAudio")
@onready var hit_audio: AudioStreamPlayer3D = get_node_or_null("HitAudio")

func _ready() -> void:
	top_level = true
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	
	if trail_particles:
		trail_particles.emitting = true
		
	if fly_sfx and fly_audio:
		fly_audio.stream = fly_sfx
		fly_audio.play()

## Inisialisasi posisi tembak, arah laju panah, dan parameter damage
func setup(spawn_pos: Vector3, shoot_dir: Vector3, dmg: float = 45.0, knockback: float = 8.0, col: Color = Color(0.85, 0.45, 1.0), sfx_fly: AudioStream = null, sfx_hit: AudioStream = null, weapon_data: Dictionary = {}) -> void:
	global_position = spawn_pos
	direction = shoot_dir.normalized()
	damage = dmg
	knockback_force = knockback
	trail_color = col
	fly_sfx = sfx_fly
	hit_sfx = sfx_hit
	source_weapon = weapon_data
	
	if not direction.is_zero_approx():
		var up_vec = Vector3.UP
		if abs(direction.dot(Vector3.UP)) > 0.99:
			up_vec = Vector3.FORWARD
		look_at(global_position + direction, up_vec)

func _physics_process(delta: float) -> void:
	if _has_hit:
		return
		
	_alive_timer += delta
	if _alive_timer >= max_lifetime:
		queue_free()
		return
		
	global_position += direction * speed * delta

func _on_body_entered(body: Node) -> void:
	_handle_collision(body)

func _on_area_entered(area: Area3D) -> void:
	_handle_collision(area)

func _handle_collision(target: Node) -> void:
	if _has_hit:
		return
	if target.is_in_group("player") or target is ArrowProjectile:
		return
		
	_has_hit = true
	
	var enemy = target
	if not enemy.has_method("take_damage") and enemy.get_parent() and enemy.get_parent().has_method("take_damage"):
		enemy = enemy.get_parent()
		
	if enemy.has_method("take_damage"):
		enemy.take_damage(damage, source_weapon)
		if "velocity" in enemy:
			var push = direction
			push.y = 0.25
			enemy.velocity += push.normalized() * knockback_force
			
	if get_parent():
		GameData.spawn_spark_burst(get_parent(), global_position, trail_color, 16, 0.35, 0.05, 3.0, 6.0, -5.0)
	
	if hit_sfx and hit_audio:
		hit_audio.stream = hit_sfx
		hit_audio.play()
		hide()
		set_physics_process(false)
		hit_audio.finished.connect(queue_free)
	else:
		queue_free()
