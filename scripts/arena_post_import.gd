@tool
extends EditorScenePostImport
## Post-import optimizer for arenas.glb:
## - Auto-repairs inverted winding/normals on inside-out closed solid components (signed volume < 0)
##   and upside-down ground paths so CULL_BACK renders every solid cleanly with correct lighting.
## - Splits visual meshes into 64m x 64m spatial chunks batched by material so frustum culling
##   discards off-screen arena regions while keeping active draw calls low.
## - Enables backface culling (CULL_BACK) on solid arena materials, preserving CULL_DISABLED
##   only for thin single-plane materials (grass tufts, tent canvas, banners, water).
## - Pre-bakes 3 Jolt trimesh StaticBody3D colliders (grass, rock, log) with surface_type metadata.

const CHUNK_SIZE: float = 64.0
const NON_COLLIDABLE_KEYS: PackedStringArray = ["cloud", "grass", "bush", "water_surface", "banner"]
const DOUBLE_SIDED_MAT_KEYS: PackedStringArray = ["grass_tuft", "canvas", "banner", "water"]
const UPWARD_SHEET_PREFIXES: PackedStringArray = ["path", "water"]
const COLLIDER_CATEGORIES: PackedStringArray = ["grass", "rock", "log"]
const NULL_MAT_KEY := "__null_material__"


func _post_import(scene: Node) -> Object:
	if scene == null:
		return scene

	var chunk_buckets: Dictionary = {} # Vector2i -> Dictionary (mat_key -> {"st": SurfaceTool, "mat": Material})
	var col_buckets: Dictionary = {} # cat -> SurfaceTool
	for cat in COLLIDER_CATEGORIES:
		var col_st := SurfaceTool.new()
		col_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		col_buckets[cat] = col_st

	_collect_surfaces_recursive(scene, Transform3D.IDENTITY, scene, chunk_buckets, col_buckets)

	var old_children := scene.get_children()
	for child in old_children:
		scene.remove_child(child)
		child.free()

	# Build chunked visual MeshInstance3D nodes sorted deterministically by chunk coord
	var chunk_keys := chunk_buckets.keys()
	chunk_keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y if a.x == b.x else a.x < b.x
	)

	var configured_mats: Dictionary = {}
	for ck in chunk_keys:
		var mat_map: Dictionary = chunk_buckets[ck]
		if mat_map.is_empty():
			continue

		var merged_mesh := ArrayMesh.new()
		for key in mat_map:
			var entry: Dictionary = mat_map[key]
			var st: SurfaceTool = entry["st"]
			var mat: Material = entry["mat"]
			st.index()
			var surf_idx := merged_mesh.get_surface_count()
			st.commit(merged_mesh)
			if mat != null and merged_mesh.get_surface_count() > surf_idx:
				if not configured_mats.has(mat):
					_configure_material_culling(mat)
					configured_mats[mat] = true
				merged_mesh.surface_set_material(surf_idx, mat)

		if merged_mesh.get_surface_count() == 0:
			continue

		var mi := MeshInstance3D.new()
		mi.name = "ArenaChunk_%d_%d" % [ck.x, ck.y]
		mi.mesh = merged_mesh
		scene.add_child(mi)
		mi.owner = scene

	# Build 3 pre-baked Jolt trimesh StaticBody3D colliders (decoupled from visual chunks)
	for cat in COLLIDER_CATEGORIES:
		var col_st: SurfaceTool = col_buckets[cat]
		var col_mesh := col_st.commit()
		if col_mesh == null or col_mesh.get_surface_count() == 0:
			continue
		var trimesh_shape := col_mesh.create_trimesh_shape()
		if trimesh_shape == null:
			continue

		var body := StaticBody3D.new()
		body.name = "Col_" + cat.capitalize().replace(" ", "")
		body.set_meta("surface_type", cat)
		scene.add_child(body)
		body.owner = scene

		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		col.shape = trimesh_shape
		body.add_child(col)
		col.owner = scene

	return scene


func _collect_surfaces_recursive(
	node: Node,
	parent_xform: Transform3D,
	root: Node,
	chunk_buckets: Dictionary,
	col_buckets: Dictionary
) -> void:
	var accum_xform := parent_xform
	if node != root and node is Node3D:
		accum_xform = parent_xform * (node as Node3D).transform

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var arr_mesh := mi.mesh as ArrayMesh
		if arr_mesh != null:
			var name_lower := mi.name.to_lower()
			var cat := _classify_mesh_category(name_lower)
			var col_st: SurfaceTool = col_buckets[cat] if cat != "non_collidable" else null
			var force_upward := _is_upward_sheet(name_lower)

			for s in arr_mesh.get_surface_count():
				if arr_mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
					continue
				var mat: Material = mi.get_surface_override_material(s)
				if mat == null:
					mat = arr_mesh.surface_get_material(s)
				var mat_key: Variant = mat if mat != null else NULL_MAT_KEY
				_process_surface(arr_mesh, s, accum_xform, force_upward, chunk_buckets, mat_key, mat, col_st)

	for child in node.get_children():
		if child is StaticBody3D:
			continue
		_collect_surfaces_recursive(child, accum_xform, root, chunk_buckets, col_buckets)


func _process_surface(
	arr_mesh: ArrayMesh,
	surface_idx: int,
	xform: Transform3D,
	force_upward: bool,
	chunk_buckets: Dictionary,
	mat_key: Variant,
	mat: Material,
	col_st: SurfaceTool
) -> void:
	var mdt := MeshDataTool.new()
	if mdt.create_from_surface(arr_mesh, surface_idx) != OK:
		return

	var v_count := mdt.get_vertex_count()
	var f_count := mdt.get_face_count()
	if f_count == 0:
		return

	var fmt := mdt.get_format()
	var has_normals := (fmt & Mesh.ARRAY_FORMAT_NORMAL) != 0
	var has_tangents := (fmt & Mesh.ARRAY_FORMAT_TANGENT) != 0
	var has_uv := (fmt & Mesh.ARRAY_FORMAT_TEX_UV) != 0
	var has_uv2 := (fmt & Mesh.ARRAY_FORMAT_TEX_UV2) != 0
	var has_color := (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0

	var normal_basis := xform.basis.inverse().transposed()
	var base_flip := xform.basis.determinant() < 0.0

	# Pre-transform world positions and weld coincident vertices for component topology analysis
	var wpos := PackedVector3Array()
	wpos.resize(v_count)
	var weld_ids := PackedInt32Array()
	weld_ids.resize(v_count)
	var weld_map: Dictionary = {}
	var next_weld_id := 0
	for i in v_count:
		var p := xform * mdt.get_vertex(i)
		wpos[i] = p
		var key := Vector3i(int(roundf(p.x * 1000.0)), int(roundf(p.y * 1000.0)), int(roundf(p.z * 1000.0)))
		var wid: int = weld_map.get(key, -1)
		if wid == -1:
			wid = next_weld_id
			weld_map[key] = wid
			next_weld_id += 1
		weld_ids[i] = wid

	var f_i0 := PackedInt32Array()
	var f_i1 := PackedInt32Array()
	var f_i2 := PackedInt32Array()
	f_i0.resize(f_count)
	f_i1.resize(f_count)
	f_i2.resize(f_count)
	var edge_to_faces: Dictionary = {} # int -> PackedInt32Array
	var edge_counts: Dictionary = {} # int -> int

	for f in f_count:
		var i0 := mdt.get_face_vertex(f, 0)
		var i1 := mdt.get_face_vertex(f, 2 if base_flip else 1)
		var i2 := mdt.get_face_vertex(f, 1 if base_flip else 2)
		f_i0[f] = i0
		f_i1[f] = i1
		f_i2[f] = i2
		var w0 := weld_ids[i0]
		var w1 := weld_ids[i1]
		var w2 := weld_ids[i2]
		for ek in [_edge_key(w0, w1), _edge_key(w1, w2), _edge_key(w2, w0)]:
			edge_counts[ek] = int(edge_counts.get(ek, 0)) + 1
			if edge_to_faces.has(ek):
				(edge_to_faces[ek] as Array).append(f)
			else:
				edge_to_faces[ek] = [f]

	# Detect inverted winding per connected component (closed negative volume or upside-down path)
	var face_flip := PackedByteArray()
	face_flip.resize(f_count)
	var visited := PackedByteArray()
	visited.resize(f_count)

	for start in f_count:
		if visited[start] != 0:
			continue
		var comp: Array[int] = [start]
		visited[start] = 1
		var head := 0
		var has_open_edge := false
		var center_sum := Vector3.ZERO
		while head < comp.size():
			var f := comp[head]
			head += 1
			var i0 := f_i0[f]
			var i1 := f_i1[f]
			var i2 := f_i2[f]
			center_sum += wpos[i0] + wpos[i1] + wpos[i2]
			var w0 := weld_ids[i0]
			var w1 := weld_ids[i1]
			var w2 := weld_ids[i2]
			for ek in [_edge_key(w0, w1), _edge_key(w1, w2), _edge_key(w2, w0)]:
				if int(edge_counts[ek]) == 1:
					has_open_edge = true
				for nb in edge_to_faces[ek]:
					if visited[nb] == 0:
						visited[nb] = 1
						comp.append(nb)

		var centroid := center_sum / float(comp.size() * 3)
		var signed_vol := 0.0
		var up_y := 0.0
		# Godot ArrayMesh uses clockwise (CW) front-face winding: outward normal is (c - a).cross(b - a)
		for f in comp:
			var a := wpos[f_i0[f]] - centroid
			var b := wpos[f_i1[f]] - centroid
			var c := wpos[f_i2[f]] - centroid
			signed_vol += a.dot(c.cross(b)) / 6.0
			up_y += (c - a).cross(b - a).y

		var invert := false
		if not has_open_edge and signed_vol < -1e-5:
			invert = true
		elif has_open_edge and force_upward and up_y < 0.0:
			invert = true

		if invert:
			for f in comp:
				face_flip[f] = 1

	# Emit repaired faces into spatial visual chunks (and collider bucket if collidable)
	for f in f_count:
		var flip := face_flip[f] != 0
		var i0 := f_i0[f]
		var i1 := f_i2[f] if flip else f_i1[f]
		var i2 := f_i1[f] if flip else f_i2[f]

		var v0 := wpos[i0]
		var v1 := wpos[i1]
		var v2 := wpos[i2]
		var center := (v0 + v1 + v2) / 3.0
		var ck := _chunk_coord(center.x, center.z)
		var st := _get_chunk_surface_tool(chunk_buckets, ck, mat_key, mat)

		var indices: PackedInt32Array = [i0, i1, i2]
		var verts: Array[Vector3] = [v0, v1, v2]
		var n_sign := -1.0 if flip else 1.0
		var t_flip := base_flip != flip
		for k in 3:
			var vi := indices[k]
			if has_normals:
				st.set_normal((normal_basis * mdt.get_vertex_normal(vi)).normalized() * n_sign)
			if has_tangents:
				var t := mdt.get_vertex_tangent(vi)
				var tn := (normal_basis * t.normal).normalized() * n_sign
				st.set_tangent(Plane(tn, -t.d if t_flip else t.d))
			if has_uv:
				st.set_uv(mdt.get_vertex_uv(vi))
			if has_uv2:
				st.set_uv2(mdt.get_vertex_uv2(vi))
			if has_color:
				st.set_color(mdt.get_vertex_color(vi))
			st.add_vertex(verts[k])
			if col_st != null:
				col_st.add_vertex(verts[k])


func _edge_key(a: int, b: int) -> int:
	return (mini(a, b) << 24) | maxi(a, b)


func _get_chunk_surface_tool(
	chunk_buckets: Dictionary,
	ck: Vector2i,
	mat_key: Variant,
	mat: Material
) -> SurfaceTool:
	if not chunk_buckets.has(ck):
		chunk_buckets[ck] = {}
	var mat_map: Dictionary = chunk_buckets[ck]
	if not mat_map.has(mat_key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		mat_map[mat_key] = {"st": st, "mat": mat}
	return mat_map[mat_key]["st"] as SurfaceTool


func _chunk_coord(x: float, z: float) -> Vector2i:
	return Vector2i(int(floorf(x / CHUNK_SIZE)), int(floorf(z / CHUNK_SIZE)))


func _configure_material_culling(mat: Material) -> void:
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		if _is_double_sided_material(bm.resource_name.to_lower()):
			bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		else:
			bm.cull_mode = BaseMaterial3D.CULL_BACK


func _is_double_sided_material(name_lower: String) -> bool:
	for k in DOUBLE_SIDED_MAT_KEYS:
		if k in name_lower:
			return true
	return false


func _is_upward_sheet(name_lower: String) -> bool:
	for p in UPWARD_SHEET_PREFIXES:
		if name_lower.begins_with(p):
			return true
	return false


func _classify_mesh_category(name_lower: String) -> String:
	for k in NON_COLLIDABLE_KEYS:
		if k in name_lower:
			return "non_collidable"
	if "rock" in name_lower or "cliff" in name_lower:
		return "rock"
	if "log" in name_lower or "wood" in name_lower or "bridge" in name_lower:
		return "log"
	return "grass"

