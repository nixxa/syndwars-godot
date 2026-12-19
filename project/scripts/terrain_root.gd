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


func deform_crater(world_pos: Vector3, radius_m: float = 5.0, depth_m: float = 1.1) -> int:
	if radius_m <= 0.1 or depth_m <= 0.01:
		return 0
	var r_sq: float = radius_m * radius_m
	var deformed: int = 0

	for child in get_children():
		var chunk_node := child as Node3D
		if chunk_node == null or not chunk_node.name.begins_with("Chunk_"):
			continue
		var parts: PackedStringArray = chunk_node.name.split("_")
		if parts.size() < 3:
			continue
		var cx: int = int(parts[1])
		var cz: int = int(parts[2])
		var x0: float = float(cx) * 64.0
		var z0: float = float(cz) * 64.0
		if world_pos.x + radius_m < x0 or world_pos.x - radius_m > x0 + 64.0:
			continue
		if world_pos.z + radius_m < z0 or world_pos.z - radius_m > z0 + 64.0:
			continue

		var touched: bool = false
		var mi := chunk_node.get_node_or_null("TerrainMesh") as MeshInstance3D
		if mi != null and mi.mesh is ArrayMesh:
			var old_mesh := mi.mesh as ArrayMesh
			var new_mesh := ArrayMesh.new()
			for s_idx in range(old_mesh.get_surface_count()):
				var arrays: Array = old_mesh.surface_get_arrays(s_idx)
				var mat: Material = old_mesh.surface_get_material(s_idx)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var surface_touched: bool = false
				for v_idx in range(verts.size()):
					var v: Vector3 = verts[v_idx]
					var dx: float = v.x - world_pos.x
					var dz: float = v.z - world_pos.z
					var d2: float = dx * dx + dz * dz
					if d2 < r_sq:
						var falloff: float = pow(1.0 - sqrt(d2) / radius_m, 1.6)
						v.y = maxf(v.y - depth_m * falloff, -6.5)
						verts[v_idx] = v
						surface_touched = true
				if surface_touched:
					arrays[Mesh.ARRAY_VERTEX] = verts
					touched = true
				new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				if mat != null:
					new_mesh.surface_set_material(s_idx, mat)
			if touched:
				mi.mesh = new_mesh

		var body := chunk_node.get_node_or_null("TerrainBody") as StaticBody3D
		if body != null:
			var col := body.get_node_or_null("TerrainCollider") as CollisionShape3D
			if col != null and col.shape is ConcavePolygonShape3D:
				var shape := col.shape as ConcavePolygonShape3D
				var faces: PackedVector3Array = shape.get_faces()
				var col_touched: bool = false
				for f_idx in range(faces.size()):
					var fv: Vector3 = faces[f_idx]
					var dx: float = fv.x - world_pos.x
					var dz: float = fv.z - world_pos.z
					var d2: float = dx * dx + dz * dz
					if d2 < r_sq:
						var falloff: float = pow(1.0 - sqrt(d2) / radius_m, 1.6)
						fv.y = maxf(fv.y - depth_m * falloff, -6.5)
						faces[f_idx] = fv
						col_touched = true
				if col_touched:
					shape.set_faces(faces)
					touched = true

		if touched:
			deformed += 1

	return deformed
