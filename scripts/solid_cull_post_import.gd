@tool
extends EditorScenePostImport
## Post-import optimizer for solid 3D GLB models (character, golems, weapons, solid VFX):
## Re-enables backface culling (CULL_BACK) on materials exported from Blender with doubleSided=true.


func _post_import(scene: Node) -> Object:
	if scene == null:
		return scene
	_apply_cull_back_recursive(scene)
	return scene


func _apply_cull_back_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is BaseMaterial3D:
			(mi.material_override as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_BACK
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var ov := mi.get_surface_override_material(s)
				if ov is BaseMaterial3D:
					(ov as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_BACK
				var mat := mi.mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_BACK

	for child in node.get_children():
		_apply_cull_back_recursive(child)

