extends Node3D


func build_from_mad(
	core: SWCore,
	mad_path: String,
	category_materials: Dictionary,
	fallback_material: Material
) -> Dictionary:
	for child in get_children():
		child.queue_free()

	var terrain_res: Dictionary = core.build_terrain_chunks(mad_path, 16, 4.0)
	if not bool(terrain_res.get("ok", false)):
		return {
			"ok": false,
			"error": str(terrain_res.get("error", "Unknown terrain build error")),
			"chunk_count": 0,
			"mesh_instances": 0,
			"static_bodies": 0,
			"total_triangles": 0,
			"total_surfaces": 0,
			"world_size_m": 0.0,
			"category_counts": {},
		}

	var chunks: Array = terrain_res.get("chunks", [])
	var mesh_instances: int = 0
	var static_bodies: int = 0

	for chunk in chunks:
		var chunk_dict: Dictionary = chunk
		var cx: int = int(chunk_dict.get("cx", 0))
		var cz: int = int(chunk_dict.get("cz", 0))

		var chunk_node := Node3D.new()
		chunk_node.name = "Chunk_%d_%d" % [cx, cz]
		add_child(chunk_node)

		var mesh: ArrayMesh = chunk_dict.get("mesh", null)
		if mesh != null:
			var mi := MeshInstance3D.new()
			mi.name = "TerrainMesh"
			mi.mesh = mesh

			var surface_pages: PackedInt32Array = chunk_dict.get("surface_pages", PackedInt32Array())
			var surface_categories: PackedInt32Array = chunk_dict.get("surface_categories", PackedInt32Array())
			for s_idx in range(surface_pages.size()):
				var page: int = surface_pages[s_idx]
				var cat: int = surface_categories[s_idx] if s_idx < surface_categories.size() else 2
				var mat: Material = fallback_material
				var cat_pages: Array = category_materials.get(cat, [])
				if page >= 0 and page < cat_pages.size() and cat_pages[page] != null:
					mat = cat_pages[page]
				if mat != null:
					mesh.surface_set_material(s_idx, mat)

			chunk_node.add_child(mi)
			mesh_instances += 1

		var col_shape: Shape3D = chunk_dict.get("collision_shape", null)
		if col_shape != null:
			var body := StaticBody3D.new()
			body.name = "TerrainBody"
			var col := CollisionShape3D.new()
			col.name = "TerrainCollider"
			col.shape = col_shape
			body.add_child(col)
			chunk_node.add_child(body)
			static_bodies += 1

	return {
		"ok": true,
		"error": "",
		"chunk_count": chunks.size(),
		"mesh_instances": mesh_instances,
		"static_bodies": static_bodies,
		"total_triangles": int(terrain_res.get("total_triangles", 0)),
		"total_surfaces": int(terrain_res.get("total_surfaces", 0)),
		"world_size_m": float(terrain_res.get("world_size_m", 0.0)),
		"category_counts": terrain_res.get("category_counts", {}),
	}
