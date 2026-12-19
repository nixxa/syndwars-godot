extends Node3D


func build_from_mad(
	core: SWCore,
	mad_path: String,
	page_materials: Array,
	fallback_material: Material
) -> Dictionary:
	for child in get_children():
		child.queue_free()

	var obj_res: Dictionary = core.build_map_objects(mad_path, 4.0, true)
	if not bool(obj_res.get("ok", false)):
		return {
			"ok": false,
			"error": str(obj_res.get("error", "Unknown buildings build error")),
			"object_count": 0,
			"mesh_instances": 0,
			"static_bodies": 0,
			"total_triangles": 0,
			"total_surfaces": 0,
			"skipped_faces": 0,
		}

	var objects: Array = obj_res.get("objects", [])
	var mesh_instances: int = 0
	var static_bodies: int = 0

	for item in objects:
		var obj_dict: Dictionary = item
		var obj_idx: int = int(obj_dict.get("object_index", 0))
		var world_pos: Vector3 = obj_dict.get("world_pos", Vector3.ZERO)

		var obj_node := Node3D.new()
		obj_node.name = "Building_%d" % obj_idx
		obj_node.position = world_pos
		add_child(obj_node)

		var mesh: ArrayMesh = obj_dict.get("mesh", null)
		if mesh != null:
			var surface_pages: PackedInt32Array = obj_dict.get("surface_pages", PackedInt32Array())
			for s_idx in range(surface_pages.size()):
				var page: int = surface_pages[s_idx]
				var mat: Material = fallback_material
				if page >= 0 and page < page_materials.size() and page_materials[page] != null:
					mat = page_materials[page]
				if mat != null:
					mesh.surface_set_material(s_idx, mat)

			var mi := MeshInstance3D.new()
			mi.name = "BuildingMesh"
			mi.mesh = mesh
			obj_node.add_child(mi)
			mesh_instances += 1

		var col_shape: Shape3D = obj_dict.get("collision_shape", null)
		if col_shape != null:
			var body := StaticBody3D.new()
			body.name = "BuildingBody"
			var col := CollisionShape3D.new()
			col.name = "BuildingCollider"
			col.shape = col_shape
			body.add_child(col)
			obj_node.add_child(body)
			static_bodies += 1

	return {
		"ok": true,
		"error": "",
		"object_count": objects.size(),
		"mesh_instances": mesh_instances,
		"static_bodies": static_bodies,
		"total_triangles": int(obj_res.get("total_triangles", 0)),
		"total_surfaces": int(obj_res.get("total_surfaces", 0)),
		"skipped_faces": int(obj_res.get("skipped_faces", 0)),
	}
