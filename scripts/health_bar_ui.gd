extends Control
class_name PlayerHealthUI

## UI Health Point Controller dengan Animasi Bar Mengecil, Trailing Ghost Bar, dan Shake Efek.
## _process() dinonaktifkan saat tidak ada efek getaran aktif.

@export_group("Health Stats")
@export var max_health: float = 100.0
@export var current_health: float = 100.0

@export_group("Animation Durations")
@export var hp_bar_tween_duration: float = 0.28
@export var ghost_bar_delay: float = 0.16
@export var ghost_bar_duration: float = 0.48

@export_group("Shake Settings")
@export var shake_duration: float = 0.35
@export var max_shake_offset: float = 9.0
@export var heart_punch_scale: float = 1.32

@onready var background_shake: Control = $ShakeContainer/BackgroundShake
@onready var health_background: TextureRect = $ShakeContainer/BackgroundShake/HealthBackground
@onready var ghost_bar: TextureRect = $ShakeContainer/BackgroundShake/GhostBar
@onready var hp_bar: TextureRect = $ShakeContainer/BackgroundShake/HPBar
@onready var hp_label: Label = $ShakeContainer/BackgroundShake/HPLabel
@onready var heart_shake: Control = $ShakeContainer/HeartShake
@onready var heart_icon: TextureRect = $ShakeContainer/HeartShake/HeartIcon

var displayed_hp_ratio: float = 1.0
var displayed_ghost_ratio: float = 1.0
var displayed_hp_number: float = 100.0

var hp_tween: Tween = null
var ghost_tween: Tween = null
var text_tween: Tween = null
var heart_tween: Tween = null

var current_shake_time: float = 0.0
var current_shake_trauma: float = 0.0
var _shake_last_usec: int = 0
var heart_base_pos: Vector2 = Vector2.ZERO

var hp_bar_mat: ShaderMaterial = null
var ghost_bar_mat: ShaderMaterial = null


func _ready() -> void:
	if heart_shake:
		heart_base_pos = heart_shake.position
		heart_shake.pivot_offset = heart_shake.size * 0.5

	if hp_bar:
		hp_bar.visible = true
	if hp_label:
		hp_label.visible = true

	hp_bar_mat = hp_bar.material as ShaderMaterial if hp_bar else null
	ghost_bar_mat = ghost_bar.material as ShaderMaterial if ghost_bar else null

	set_process(false)
	set_health(current_health, max_health, false)
	call_deferred("_connect_to_player")


func _connect_to_player() -> void:
	if not is_inside_tree():
		return
	var player := get_tree().get_first_node_in_group("player")
	if player:
		if player.has_signal("health_changed") and not player.health_changed.is_connected(_on_player_health_changed):
			player.health_changed.connect(_on_player_health_changed)
		if "current_health" in player and "max_health" in player:
			set_health(player.current_health, player.max_health, false)


func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _shake_last_usec) * 0.000001, 0.0, 0.1)
	_shake_last_usec = now_usec
	if current_shake_time > 0.0:
		current_shake_time = maxf(current_shake_time - real_dt, 0.0)
		var progress := current_shake_time / maxf(0.001, shake_duration)
		var intensity := pow(progress, 1.4) * max_shake_offset * current_shake_trauma

		background_shake.position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * intensity
		heart_shake.position = heart_base_pos + Vector2(randf_range(-1.2, 1.2), randf_range(-1.2, 1.2)) * (intensity * 1.25)
	else:
		background_shake.position = Vector2.ZERO
		heart_shake.position = heart_base_pos
		set_process(false)


func trigger_shake(damage_amount: float = 20.0) -> void:
	current_shake_time = shake_duration
	current_shake_trauma = clampf(damage_amount / 20.0, 0.5, 1.5)
	_shake_last_usec = Time.get_ticks_usec()
	set_process(true)

	if heart_shake and heart_icon:
		if heart_tween and heart_tween.is_valid():
			heart_tween.kill()
		heart_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
		heart_shake.scale = Vector2(heart_punch_scale, heart_punch_scale)
		heart_tween.tween_property(heart_shake, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

		heart_icon.modulate = Color(1.8, 0.4, 0.4, 1.0)
		heart_tween.tween_property(heart_icon, "modulate", Color.WHITE, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func set_health(new_health: float, new_max_health: float = -1.0, animate: bool = true) -> void:
	if new_max_health > 0.0:
		max_health = new_max_health

	var prev_health := current_health
	current_health = clampf(new_health, 0.0, max_health)
	var target_ratio := current_health / max_health if max_health > 0.0 else 0.0
	var is_damage := current_health < prev_health
	var damage_amount := prev_health - current_health

	if hp_bar_mat:
		hp_bar_mat.set_shader_parameter("pulse_intensity", 1.0 if (target_ratio <= 0.30 and current_health > 0.0) else 0.0)

	if not animate:
		displayed_hp_ratio = target_ratio
		displayed_ghost_ratio = target_ratio
		displayed_hp_number = current_health
		_set_hp_fill(target_ratio)
		_set_ghost_fill(target_ratio)
		_set_hp_flash(0.0)
		_update_hp_text(current_health)
		return

	if hp_tween and hp_tween.is_valid():
		hp_tween.kill()
	hp_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	hp_tween.tween_method(_set_hp_fill, displayed_hp_ratio, target_ratio, hp_bar_tween_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if is_damage:
		_set_hp_flash(0.85)
		hp_tween.tween_method(_set_hp_flash, 0.85, 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		trigger_shake(damage_amount)
	else:
		_set_hp_flash(0.0)

	if ghost_tween and ghost_tween.is_valid():
		ghost_tween.kill()
	ghost_tween = create_tween().set_ignore_time_scale(true)

	if is_damage:
		ghost_tween.tween_interval(ghost_bar_delay)
		ghost_tween.tween_method(_set_ghost_fill, displayed_ghost_ratio, target_ratio, ghost_bar_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		ghost_tween.tween_method(_set_ghost_fill, displayed_ghost_ratio, target_ratio, 0.15)

	if text_tween and text_tween.is_valid():
		text_tween.kill()
	text_tween = create_tween().set_ignore_time_scale(true)
	text_tween.tween_method(_update_text_tween_step, displayed_hp_number, current_health, hp_bar_tween_duration)


func _set_hp_fill(val: float) -> void:
	displayed_hp_ratio = val
	if hp_bar_mat:
		hp_bar_mat.set_shader_parameter("fill_amount", val)


func _set_ghost_fill(val: float) -> void:
	displayed_ghost_ratio = val
	if ghost_bar_mat:
		ghost_bar_mat.set_shader_parameter("fill_amount", val)


func _set_hp_flash(val: float) -> void:
	if hp_bar_mat:
		hp_bar_mat.set_shader_parameter("flash_amount", val)


func _update_text_tween_step(val: float) -> void:
	displayed_hp_number = val
	_update_hp_text(val)


func _update_hp_text(val: float) -> void:
	if not hp_label:
		return
	var next_txt := "%d / %d" % [roundi(val), roundi(max_health)]
	if hp_label.text != next_txt:
		hp_label.text = next_txt

	var pct := (val / max_health) * 100.0 if max_health > 0.0 else 0.0
	if pct > 50.0:
		hp_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
	elif pct > 25.0:
		hp_label.modulate = Color(1.0, 0.85, 0.3, 1.0)
	else:
		hp_label.modulate = Color(1.0, 0.35, 0.35, 1.0)


func _on_player_health_changed(curr: float, max_val: float) -> void:
	set_health(curr, max_val, true)
