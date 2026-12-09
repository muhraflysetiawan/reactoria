extends Control
class_name AmmoUI
## HUD pojok kanan atas untuk indikator peluru & reload Acid Mist Musket.

const COL_READY := Color(0.22, 1.0, 0.42, 1.0)
const COL_LOW := Color(1.0, 0.78, 0.22, 1.0)
const COL_EMPTY := Color(1.0, 0.34, 0.34, 1.0)

@onready var ammo_label: Label = %AmmoLabel
@onready var reload_label: Label = %ReloadLabel
@onready var ammo_bar: ProgressBar = %AmmoBar
@onready var weapon_silhouette: TextureRect = %WeaponSilhouette

var max_ammo: int = 10
var current_ammo: int = 10
var is_reloading: bool = false
var _reload_tween: Tween = null
var _fill_sb: StyleBoxFlat = null


func _ready() -> void:
	var base_fill := ammo_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if base_fill:
		_fill_sb = base_fill.duplicate() as StyleBoxFlat
		ammo_bar.add_theme_stylebox_override("fill", _fill_sb)
	_refresh()
	call_deferred("_connect_to_player")


func _connect_to_player() -> void:
	if not is_inside_tree():
		return
	var player := get_tree().get_first_node_in_group("player")
	if not player:
		return
	if player.has_signal("weapon_equipped_changed"):
		player.weapon_equipped_changed.connect(func(_d: Dictionary, is_gun: bool): visible = is_gun)
	if player.has_signal("gun_ammo_changed"):
		player.gun_ammo_changed.connect(func(curr: int, max_v: int): set_ammo(curr, max_v))
	if player.has_signal("gun_reload_state_changed"):
		player.gun_reload_state_changed.connect(set_reloading)

	var st: Dictionary = player.get_hud_state() if player.has_method("get_hud_state") else {}
	visible = bool(st.get("is_gun", false))
	set_ammo(int(st.get("gun_ammo", max_ammo)), int(st.get("gun_max_ammo", max_ammo)))
	set_reloading(bool(st.get("is_reloading", false)), 1.15)


func set_ammo(new_ammo: int, new_max: int = -1) -> void:
	if new_max > 0:
		max_ammo = new_max
	current_ammo = clampi(new_ammo, 0, max_ammo)
	_refresh()


func set_reloading(reloading: bool, duration: float = 1.15) -> void:
	if _reload_tween and _reload_tween.is_valid():
		_reload_tween.kill()
	is_reloading = reloading
	if reloading:
		ammo_bar.max_value = 1.0
		ammo_bar.value = 0.0
		_reload_tween = create_tween()
		_reload_tween.tween_property(ammo_bar, "value", 1.0, maxf(0.1, duration))
	_refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return
	var low_thresh := maxi(1, ceili(float(max_ammo) * 0.25))
	var accent := COL_EMPTY if (is_reloading or current_ammo <= 0) else (COL_LOW if current_ammo <= low_thresh else COL_READY)

	ammo_label.text = "%d / %d" % [current_ammo, max_ammo]
	ammo_label.modulate = accent
	reload_label.visible = is_reloading
	reload_label.modulate = COL_EMPTY

	if not is_reloading:
		ammo_bar.max_value = maxf(1.0, float(max_ammo))
		ammo_bar.value = float(current_ammo)

	if _fill_sb:
		_fill_sb.bg_color = accent
	weapon_silhouette.modulate = accent if is_reloading else Color.WHITE
