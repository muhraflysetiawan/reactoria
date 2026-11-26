@tool
extends Control
class_name AmmoUI

## UI HUD pojok kanan atas untuk menampilkan siluet senjata gun dan indikator peluru.
## Responsif terhadap jumlah digit peluru dan kapasitas magasin (1 digit, 2 digit, 3+ digit).

@export_group("Ammo Settings")
@export var max_ammo: int = 6:
	set(val):
		max_ammo = max(1, val)
		current_ammo = clampi(current_ammo, 0, max_ammo)
		_refresh_visuals()

@export var current_ammo: int = 6:
	set(val):
		current_ammo = clampi(val, 0, max_ammo)
		_refresh_visuals()

@export var preview_when_no_player: bool = true

@export_group("Theme Colors")
@export var panel_bg_color: Color = Color(0.06, 0.08, 0.11, 0.3)
@export var frame_border_color: Color = Color(0.0, 0.0, 0.0, 0.6)
@export var ready_accent_color: Color = Color(0.22, 1.0, 0.42, 1.0)
@export var low_accent_color: Color = Color(1.0, 0.78, 0.22, 1.0)
@export var empty_accent_color: Color = Color(1.0, 0.34, 0.34, 1.0)
@export var empty_slot_color: Color = Color(0.14, 0.17, 0.21, 0.92)

const DEFAULT_GUN_SILHOUETTE: Texture2D = preload("res://assets/ui/gun/hcl-gun-silhouette.png")
const BASE_PANEL_WIDTH: float = 288.0
const BASE_WEAPON_X: float = 101.0
const WEAPON_WIDTH: float = 159.0
const WEAPON_RIGHT_MARGIN: float = 28.0
const LEFT_TEXT_X: float = 18.0
const WEAPON_GAP: float = 12.0
const MAX_INDIVIDUAL_SLOTS: int = 20
const SEGMENTED_BAR_DIVISIONS: int = 10

@onready var shake_container: Control = $ShakeContainer
@onready var frame_canvas: Control = $ShakeContainer/FrameCanvas
@onready var weapon_container: Control = $ShakeContainer/WeaponContainer
@onready var silhouette_shadow: TextureRect = $ShakeContainer/WeaponContainer/SilhouetteShadow
@onready var weapon_silhouette: TextureRect = $ShakeContainer/WeaponContainer/WeaponSilhouette
@onready var indicator_row: Control = $ShakeContainer/IndicatorRow
@onready var bullet_slots: Control = $ShakeContainer/IndicatorRow/BulletSlots
@onready var ammo_count_row: HBoxContainer = get_node_or_null("ShakeContainer/IndicatorRow/AmmoCountRow") as HBoxContainer
@onready var current_ammo_label: Label = get_node_or_null("ShakeContainer/IndicatorRow/AmmoCountRow/CurrentAmmoLabel") as Label
@onready var max_ammo_label: Label = get_node_or_null("ShakeContainer/IndicatorRow/AmmoCountRow/MaxAmmoLabel") as Label
@onready var reload_label: Label = get_node_or_null("ShakeContainer/IndicatorRow/ReloadLabel") as Label

var is_reloading: bool = false
var reload_progress: float = 0.0

var _shot_tween: Tween = null
var _reload_tween: Tween = null
var _shake_time: float = 0.0
var _shake_duration: float = 0.16
var _weapon_base_pos: Vector2 = Vector2.ZERO
var _connected_player: Node = null


func _ready() -> void:
	_set_ignore_mouse_filter(self)

	if weapon_container:
		_weapon_base_pos = weapon_container.position

	if weapon_silhouette and not weapon_silhouette.texture:
		weapon_silhouette.texture = DEFAULT_GUN_SILHOUETTE
	if silhouette_shadow and not silhouette_shadow.texture:
		silhouette_shadow.texture = DEFAULT_GUN_SILHOUETTE

	if frame_canvas and not frame_canvas.draw.is_connected(_draw_frame):
		frame_canvas.draw.connect(_draw_frame)
	if frame_canvas and not frame_canvas.resized.is_connected(frame_canvas.queue_redraw):
		frame_canvas.resized.connect(frame_canvas.queue_redraw)
	if bullet_slots and not bullet_slots.draw.is_connected(_draw_bullet_slots):
		bullet_slots.draw.connect(_draw_bullet_slots)

	_refresh_visuals()

	if Engine.is_editor_hint():
		return

	_connect_to_player()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _shake_time > 0.0 and shake_container:
		_shake_time = maxf(0.0, _shake_time - delta)
		var strength: float = (_shake_time / _shake_duration) * 3.5
		shake_container.position = Vector2(
			randf_range(-strength, strength),
			randf_range(-strength * 0.6, strength * 0.6)
		)
	elif shake_container and shake_container.position != Vector2.ZERO:
		shake_container.position = Vector2.ZERO


func _set_ignore_mouse_filter(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_set_ignore_mouse_filter(child)


func _connect_to_player() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return

	var player := get_tree().get_first_node_in_group("player")
	if not player:
		visible = preview_when_no_player
		return

	_connected_player = player
	if player.has_signal("weapon_equipped_changed") and not player.weapon_equipped_changed.is_connected(_on_weapon_equipped_changed):
		player.weapon_equipped_changed.connect(_on_weapon_equipped_changed)
	if player.has_signal("gun_ammo_changed") and not player.gun_ammo_changed.is_connected(_on_gun_ammo_changed):
		player.gun_ammo_changed.connect(_on_gun_ammo_changed)
	if player.has_signal("gun_reload_state_changed") and not player.gun_reload_state_changed.is_connected(_on_gun_reload_state_changed):
		player.gun_reload_state_changed.connect(_on_gun_reload_state_changed)

	var equipped_gun: bool = bool(player.get("is_gun_equipped"))
	var ammo_val: int = int(player.get("gun_ammo")) if "gun_ammo" in player else max_ammo
	var max_val: int = int(player.get("GUN_MAX_AMMO")) if "GUN_MAX_AMMO" in player else max_ammo
	var reloading_val: bool = bool(player.get("is_reloading")) if "is_reloading" in player else false

	set_gun_visible(equipped_gun)
	set_ammo(ammo_val, max_val, false)
	set_reloading(reloading_val, 1.15)


func set_gun_visible(gun_active: bool) -> void:
	visible = gun_active


func set_ammo(new_ammo: int, new_max_ammo: int = -1, animate: bool = true) -> void:
	if new_max_ammo > 0:
		max_ammo = new_max_ammo

	var prev_ammo: int = current_ammo
	current_ammo = clampi(new_ammo, 0, max_ammo)

	if animate and current_ammo < prev_ammo and not Engine.is_editor_hint():
		_play_shot_feedback()

	_refresh_visuals()


func set_reloading(reloading: bool, duration: float = 1.15) -> void:
	if _reload_tween and _reload_tween.is_valid():
		_reload_tween.kill()
		_reload_tween = null

	is_reloading = reloading
	if reloading and not Engine.is_editor_hint():
		reload_progress = 0.0
		_reload_tween = create_tween()
		_reload_tween.tween_method(_set_reload_progress, 0.0, 1.0, maxf(0.1, duration)) \
			.set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_IN_OUT)
	else:
		reload_progress = 1.0 if not reloading else 0.0

	_refresh_visuals()


func _set_reload_progress(val: float) -> void:
	reload_progress = clampf(val, 0.0, 1.0)
	if bullet_slots:
		bullet_slots.queue_redraw()


func _play_shot_feedback() -> void:
	_shake_time = _shake_duration

	if not weapon_container or not weapon_silhouette:
		return

	if _shot_tween and _shot_tween.is_valid():
		_shot_tween.kill()

	_shot_tween = create_tween().set_parallel(true)
	weapon_container.position = _weapon_base_pos + Vector2(8.0, -1.5)
	_shot_tween.tween_property(weapon_container, "position", _weapon_base_pos, 0.14) \
		.set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT)

	weapon_silhouette.modulate = Color(0.55, 1.0, 0.65, 1.0)
	_shot_tween.tween_property(weapon_silhouette, "modulate", Color.WHITE, 0.16) \
		.set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT)


func _get_low_ammo_threshold() -> int:
	return maxi(1, ceili(float(max_ammo) * 0.25))


func _get_state_accent_color() -> Color:
	if is_reloading or current_ammo <= 0:
		return empty_accent_color
	if current_ammo <= _get_low_ammo_threshold():
		return low_accent_color
	return ready_accent_color


func _refresh_visuals() -> void:
	if not is_inside_tree():
		return

	if current_ammo_label and max_ammo_label:
		current_ammo_label.text = str(current_ammo)
		max_ammo_label.text = "/%d" % max_ammo
		if current_ammo <= 0:
			current_ammo_label.modulate = empty_accent_color
		elif current_ammo <= _get_low_ammo_threshold():
			current_ammo_label.modulate = low_accent_color
		else:
			current_ammo_label.modulate = Color.WHITE

	if reload_label:
		if Engine.is_editor_hint():
			reload_label.visible = true
			reload_label.modulate = Color.WHITE
		else:
			reload_label.visible = is_reloading
			reload_label.modulate = empty_accent_color

	_update_responsive_layout()

	if frame_canvas:
		frame_canvas.queue_redraw()
	if bullet_slots:
		bullet_slots.queue_redraw()


func _update_responsive_layout() -> void:
	var text_w: float = 0.0
	if current_ammo_label and max_ammo_label:
		var sep: float = float(ammo_count_row.get_theme_constant("separation")) if ammo_count_row else 2.0
		text_w = current_ammo_label.get_minimum_size().x + sep + max_ammo_label.get_minimum_size().x

	if ammo_count_row:
		ammo_count_row.size.x = maxf(40.0, text_w)

	var reload_w: float = 0.0
	if reload_label and reload_label.visible:
		reload_w = reload_label.get_minimum_size().x

	var left_col_w: float = maxf(text_w, reload_w)
	var target_weapon_x: float = maxf(BASE_WEAPON_X, LEFT_TEXT_X + left_col_w + WEAPON_GAP)
	var target_panel_w: float = maxf(BASE_PANEL_WIDTH, target_weapon_x + WEAPON_WIDTH + WEAPON_RIGHT_MARGIN)

	# Pertahankan tepi kanan tetap menempel di pojok kanan atas saat lebar panel melebar ke kiri
	var right_offset: float = offset_right
	offset_left = right_offset - target_panel_w
	size.x = target_panel_w

	if weapon_container:
		var weapon_y: float = weapon_container.position.y
		_weapon_base_pos = Vector2(target_weapon_x, weapon_y)
		if not (_shot_tween and _shot_tween.is_valid()):
			weapon_container.position.x = target_weapon_x
		weapon_container.size.x = target_panel_w - WEAPON_RIGHT_MARGIN - target_weapon_x

	if bullet_slots and indicator_row:
		bullet_slots.size.x = maxf(64.0, target_panel_w - 32.0)


func _draw_frame() -> void:
	if not frame_canvas:
		return

	var w: float = frame_canvas.size.x
	var h: float = frame_canvas.size.y
	if w <= 32.0 or h <= 24.0:
		return

	var skew: float = 16.0
	var b: float = 3.5
	var slope: float = skew / h
	var inset_x: float = b * sqrt(1.0 + slope * slope)

	var outer_poly := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(w - skew, 0.0),
		Vector2(w, h),
		Vector2(skew, h),
	])
	frame_canvas.draw_colored_polygon(outer_poly, frame_border_color)

	var inner_tl := Vector2(b * slope + inset_x, b)
	var inner_tr := Vector2((w - skew) + b * slope - inset_x, b)
	var inner_br := Vector2((w - skew) + (h - b) * slope - inset_x, h - b)
	var inner_bl := Vector2((h - b) * slope + inset_x, h - b)
	var inner_poly := PackedVector2Array([inner_tl, inner_tr, inner_br, inner_bl])
	frame_canvas.draw_colored_polygon(inner_poly, panel_bg_color)

	# Aksen garis bawah flush di dalam bingkai untuk menandakan status amunisi
	var accent_h: float = 3.5
	var y_top: float = h - b - accent_h
	var accent_poly := PackedVector2Array([
		Vector2(y_top * slope + inset_x, y_top),
		Vector2((w - skew) + y_top * slope - inset_x, y_top),
		inner_br,
		inner_bl,
	])
	frame_canvas.draw_colored_polygon(accent_poly, _get_state_accent_color())

	# Sorotan bevel tipis pada sisi atas dalam panel
	frame_canvas.draw_line(
		inner_tl + Vector2(2.0, 1.5),
		inner_tr + Vector2(-2.0, 1.5),
		Color(1.0, 1.0, 1.0, 0.14),
		1.5,
		true
	)


func _draw_bullet_slots() -> void:
	if not bullet_slots:
		return

	var n: int = maxi(1, max_ammo)
	var w: float = bullet_slots.size.x
	var h: float = bullet_slots.size.y
	if w <= 16.0 or h <= 8.0:
		return

	var pad_y: float = 3.0
	var slot_h: float = maxf(6.0, h - pad_y * 2.0)
	var is_low: bool = (not is_reloading) and (current_ammo <= _get_low_ammo_threshold())
	var fill_color: Color = low_accent_color if is_low else ready_accent_color

	# Gunakan segmen gauge proporsional jika kapasitas peluru > 20 agar tidak padat/meluap
	if n > MAX_INDIVIDUAL_SLOTS:
		var ratio: float = reload_progress if is_reloading else clampf(float(current_ammo) / float(n), 0.0, 1.0)
		_draw_segmented_slots(w, pad_y, slot_h, SEGMENTED_BAR_DIVISIONS, ratio, ready_accent_color if is_reloading else fill_color)
		return

	var gap: float = 5.0 if n <= 10 else (3.5 if n <= 15 else 2.5)
	var skew_x: float = 3.5 if n <= 12 else 2.5
	var usable_w: float = maxf(12.0, w - skew_x)
	var slot_w: float = maxf(2.0, (usable_w - gap * float(n - 1)) / float(n))
	var float_reload_slots: float = reload_progress * float(n)

	for i in range(n):
		var x0: float = float(i) * (slot_w + gap)
		var poly := PackedVector2Array([
			Vector2(x0, pad_y),
			Vector2(x0 + slot_w, pad_y),
			Vector2(x0 + slot_w + skew_x, pad_y + slot_h),
			Vector2(x0 + skew_x, pad_y + slot_h),
		])
		var border_poly := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])

		if is_reloading:
			var slot_fill: float = clampf(float_reload_slots - float(i), 0.0, 1.0)
			_draw_partial_slot(poly, x0, slot_w, skew_x, pad_y, slot_h, slot_fill, ready_accent_color, border_poly)
		elif i < current_ammo:
			_draw_filled_slot(poly, fill_color, border_poly)
		else:
			bullet_slots.draw_colored_polygon(poly, empty_slot_color)
			bullet_slots.draw_polyline(border_poly, Color(0.32, 0.37, 0.43, 0.8), 1.5, true)


func _draw_segmented_slots(w: float, pad_y: float, slot_h: float, segments: int, ratio: float, fill_color: Color) -> void:
	var gap: float = 4.0
	var skew_x: float = 3.5
	var usable_w: float = maxf(12.0, w - skew_x)
	var seg_w: float = (usable_w - gap * float(segments - 1)) / float(segments)
	var filled_segments: float = ratio * float(segments)

	for i in range(segments):
		var x0: float = float(i) * (seg_w + gap)
		var poly := PackedVector2Array([
			Vector2(x0, pad_y),
			Vector2(x0 + seg_w, pad_y),
			Vector2(x0 + seg_w + skew_x, pad_y + slot_h),
			Vector2(x0 + skew_x, pad_y + slot_h),
		])
		var border_poly := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])
		var seg_fill: float = clampf(filled_segments - float(i), 0.0, 1.0)
		if seg_fill >= 0.99:
			_draw_filled_slot(poly, fill_color, border_poly)
		elif seg_fill > 0.01:
			_draw_partial_slot(poly, x0, seg_w, skew_x, pad_y, slot_h, seg_fill, fill_color, border_poly)
		else:
			bullet_slots.draw_colored_polygon(poly, empty_slot_color)
			bullet_slots.draw_polyline(border_poly, Color(0.32, 0.37, 0.43, 0.8), 1.5, true)


func _draw_filled_slot(poly: PackedVector2Array, fill_color: Color, border_poly: PackedVector2Array) -> void:
	bullet_slots.draw_colored_polygon(poly, fill_color)
	var sheen_poly := PackedVector2Array([
		poly[0] + Vector2(1.5, 1.5),
		poly[1] + Vector2(-1.5, 1.5),
		poly[1] + Vector2(-0.5, 4.5),
		poly[0] + Vector2(2.5, 4.5),
	])
	bullet_slots.draw_colored_polygon(sheen_poly, Color(1.0, 1.0, 1.0, 0.34))
	bullet_slots.draw_polyline(border_poly, frame_border_color, 1.8, true)


func _draw_partial_slot(poly: PackedVector2Array, x0: float, slot_w: float, skew_x: float, pad_y: float, slot_h: float, fill_ratio: float, fill_color: Color, border_poly: PackedVector2Array) -> void:
	bullet_slots.draw_colored_polygon(poly, empty_slot_color)
	if fill_ratio > 0.01:
		var top_shift: float = skew_x * (1.0 - fill_ratio)
		var top_y: float = pad_y + slot_h * (1.0 - fill_ratio)
		var partial_poly := PackedVector2Array([
			Vector2(x0 + top_shift, top_y),
			Vector2(x0 + slot_w + top_shift, top_y),
			poly[2],
			poly[3],
		])
		bullet_slots.draw_colored_polygon(partial_poly, fill_color)
	var outline_col := fill_color if fill_ratio >= 0.99 else Color(0.35, 0.42, 0.48, 0.85)
	bullet_slots.draw_polyline(border_poly, frame_border_color if fill_ratio >= 0.99 else outline_col, 1.8, true)


func _on_weapon_equipped_changed(_weapon_data: Dictionary, is_gun: bool) -> void:
	set_gun_visible(is_gun)


func _on_gun_ammo_changed(curr: int, max_val: int) -> void:
	set_ammo(curr, max_val, true)


func _on_gun_reload_state_changed(reloading: bool, duration: float) -> void:
	set_reloading(reloading, duration)
