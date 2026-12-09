extends Node3D
class_name Arena

## Pengelola Arena 3D.
## Menggunakan collision StaticBody3D hasil bake saat import (arena_post_import.gd),
## dengan fallback pembuatan trimesh bila ada mesh dinamis yang belum memiliki StaticBody3D.

const NON_COLLIDABLE_KEYS: PackedStringArray = ["cloud", "grass", "bush", "water_surface", "banner"]

var generated_collision_count: int = 0


func _ready() -> void:
	setup_collisions()


func setup_collisions() -> void:
	generated_collision_count = _count_existing_static_bodies(self)
	if generated_collision_count > 0:
		return
	_process_node_recursive(self)


func _count_existing_static_bodies(node: Node) -> int:
	var total := 1 if node is StaticBody3D else 0
	for child in node.get_children():
		total += _count_existing_static_bodies(child)
	return total


func _process_node_recursive(node: Node) -> void:
	if node is MeshInstance3D and node.mesh:
		_configure_mesh_collision(node)

	for child in node.get_children():
		if child is StaticBody3D:
			continue
		_process_node_recursive(child)


func _configure_mesh_collision(mesh_node: MeshInstance3D) -> void:
	var node_name: String = mesh_node.name.to_lower()
	if _is_non_collidable(node_name):
		return

	for child in mesh_node.get_children():
		if child is StaticBody3D:
			return

	mesh_node.create_trimesh_collision()
	generated_collision_count += 1

	var body := mesh_node.get_node_or_null(str(mesh_node.name) + "_col")
	if not body:
		for child in mesh_node.get_children():
			if child is StaticBody3D:
				body = child
				break
	if body:
		var surface := "grass"
		if "rock" in node_name or "cliff" in node_name:
			surface = "rock"
		elif "log" in node_name or "wood" in node_name or "bridge" in node_name:
			surface = "log"
		body.set_meta("surface_type", surface)


func _is_non_collidable(name_lower: String) -> bool:
	for key in NON_COLLIDABLE_KEYS:
		if key in name_lower:
			return true
	return false
