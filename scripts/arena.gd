extends Node3D
class_name Arena

## Script pengelola Arena 3D
## Mengatur mesh arena dan membuat collision (bentuk pijakan) presisi sesuai model 3D (Trimesh / ConcavePolygonShape3D)

var generated_collision_count: int = 0

func _ready() -> void:
	setup_collisions()

## saya akan lawan
## Fungsi untuk membuat collision shape secara otomatis untuk setiap mesh
func setup_collisions() -> void:
	generated_collision_count = 0
	_process_node_recursive(self)
	print("[Arena] Berhasil membuat %d collision shapes presisi untuk arena!" % generated_collision_count)

func _process_node_recursive(node: Node) -> void:
	if node is MeshInstance3D and node.mesh:
		_configure_mesh_collision(node)
	
	for child in node.get_children():
		# Jangan proses StaticBody yang sudah kita buat
		if child is StaticBody3D:
			continue
		_process_node_recursive(child)

func _configure_mesh_collision(mesh_node: MeshInstance3D) -> void:
	var node_name: String = mesh_node.name.to_lower()
	
	# Lewati objek yang tidak boleh memiliki tabrakan (awan di langit, rumput dekoratif, air)
	if _is_non_collidable(node_name):
		return
	
	# Periksa apakah node sudah memiliki StaticBody3D sebagai anak
	for child in mesh_node.get_children():
		if child is StaticBody3D:
			return
		
	# Buat Trimesh (ConcavePolygonShape3D) collision agar bentuk pijakan 100% presisi sesuai lekukan mesh
	mesh_node.create_trimesh_collision()
	generated_collision_count += 1

	var body = mesh_node.get_node_or_null(str(mesh_node.name) + "_col")
	if not body:
		for child in mesh_node.get_children():
			if child is StaticBody3D:
				body = child
				break
	if body:
		var surface = "grass"
		if "rock" in node_name or "cliff" in node_name:
			surface = "rock"
		elif "log" in node_name or "wood" in node_name or "bridge" in node_name:
			surface = "log"
		body.set_meta("surface_type", surface)

func _is_non_collidable(name_lower: String) -> bool:
	return ["cloud", "grass", "bush", "water_surface", "banner"].any(func(k): return k in name_lower)
