extends Node3D

const PhysicsLayers = preload("res://scripts/physics_layers.gd")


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
			body.collision_layer = PhysicsLayers.LAYER_TERRAIN
			body.collision_mask = 0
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


func build_terrain_v2(
	core: SWCore,
	mad_path: String,
	splat_tex: Texture2D,
	terrain_v2_material: ShaderMaterial,
	tile_size_m: float = 4.0
) -> Dictionary:
	for child in get_children():
		child.queue_free()

	var terrain_res: Dictionary = core.build_terrain_v2_chunks(mad_path, 16, tile_size_m, 2, 1)
	if not bool(terrain_res.get("ok", false)):
		return {
			"ok": false,
			"error": str(terrain_res.get("error", "Unknown TerrainV2 build error")),
			"chunk_count": 0,
			"mesh_instances": 0,
			"static_bodies": 0,
			"total_triangles": 0,
			"total_surfaces": 0,
			"world_size_m": 0.0,
			"category_counts": {},
		}

	var world_size_m: float = float(terrain_res.get("world_size_m", 512.0))
	if terrain_v2_material != null:
		terrain_v2_material.set_shader_parameter("world_size_m", world_size_m)
		if splat_tex != null:
			terrain_v2_material.set_shader_parameter("splat_tex", splat_tex)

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
			if terrain_v2_material != null and mesh.get_surface_count() > 0:
				mesh.surface_set_material(0, terrain_v2_material)
			var mi := MeshInstance3D.new()
			mi.name = "TerrainMesh"
			mi.mesh = mesh
			chunk_node.add_child(mi)
			mesh_instances += 1

		var col_shape: Shape3D = chunk_dict.get("collision_shape", null)
		if col_shape != null:
			var body := StaticBody3D.new()
			body.name = "TerrainBody"
			body.collision_layer = PhysicsLayers.LAYER_TERRAIN
			body.collision_mask = 0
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
		"world_size_m": world_size_m,
		"category_counts": terrain_res.get("category_counts", {}),
	}


func _crater_height_delta(dist: float, radius_m: float, depth_m: float) -> float:
	if dist >= radius_m or radius_m <= 0.001:
		return 0.0
	var t: float = clampf(dist / radius_m, 0.0, 1.0)
	var bowl: float = pow(1.0 - t, 1.55)
	var rim: float = sin(clampf((t - 0.68) / 0.32, 0.0, 1.0) * PI) * 0.14
	return -depth_m * bowl + depth_m * rim


func deform_crater_mesh(
	old_mesh: ArrayMesh,
	world_pos: Vector3,
	radius_m: float = 5.0,
	depth_m: float = 1.1
) -> Dictionary:
	if old_mesh == null or radius_m <= 0.1 or depth_m <= 0.01:
		return {"touched": false, "mesh": old_mesh}

	var scorch_r: float = radius_m * 1.25
	var scorch_r_sq: float = scorch_r * scorch_r
	var r_sq: float = radius_m * radius_m
	var touched: bool = false
	var new_mesh := ArrayMesh.new()

	for s_idx in range(old_mesh.get_surface_count()):
		var arrays: Array = old_mesh.surface_get_arrays(s_idx)
		var mat: Material = old_mesh.surface_get_material(s_idx)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		if colors.size() != verts.size():
			colors.resize(verts.size())
			colors.fill(Color.WHITE)
		if normals.size() != verts.size():
			normals.resize(verts.size())
			normals.fill(Vector3.UP)

		var surface_touched: bool = false
		var height_touched_indices := PackedByteArray()
		height_touched_indices.resize(verts.size())
		height_touched_indices.fill(0)

		for v_idx in range(verts.size()):
			var v: Vector3 = verts[v_idx]
			var dx: float = v.x - world_pos.x
			var dz: float = v.z - world_pos.z
			var d2: float = dx * dx + dz * dz
			if d2 < scorch_r_sq:
				var dist: float = sqrt(d2)
				if d2 < r_sq:
					v.y = maxf(v.y + _crater_height_delta(dist, radius_m, depth_m), -6.5)
					verts[v_idx] = v
					height_touched_indices[v_idx] = 1
				var c: Color = colors[v_idx]
				c.r = minf(c.r, 1.0 - clampf(1.0 - dist / scorch_r, 0.0, 1.0))
				colors[v_idx] = c
				surface_touched = true

		if surface_touched:
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if not indices.is_empty():
				for t_idx in range(0, indices.size() - 2, 3):
					var i0: int = indices[t_idx]
					var i1: int = indices[t_idx + 1]
					var i2: int = indices[t_idx + 2]
					if height_touched_indices[i0] == 1 or height_touched_indices[i1] == 1 or height_touched_indices[i2] == 1:
						var n: Vector3 = (verts[i2] - verts[i0]).cross(verts[i1] - verts[i0])
						if n.length_squared() > 1e-10:
							n = n.normalized()
							if n.y < 0.0:
								n = -n
						else:
							n = Vector3.UP
						normals[i0] = n
						normals[i1] = n
						normals[i2] = n
			else:
				for v_idx in range(0, verts.size() - 2, 3):
					if height_touched_indices[v_idx] == 1 or height_touched_indices[v_idx + 1] == 1 or height_touched_indices[v_idx + 2] == 1:
						var n: Vector3 = (verts[v_idx + 2] - verts[v_idx]).cross(verts[v_idx + 1] - verts[v_idx])
						if n.length_squared() > 1e-10:
							n = n.normalized()
							if n.y < 0.0:
								n = -n
						else:
							n = Vector3.UP
						normals[v_idx] = n
						normals[v_idx + 1] = n
						normals[v_idx + 2] = n

			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			touched = true

		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mat != null:
			new_mesh.surface_set_material(s_idx, mat)

	return {"touched": touched, "mesh": new_mesh}


func deform_crater(world_pos: Vector3, radius_m: float = 5.0, depth_m: float = 1.1) -> int:
	if radius_m <= 0.1 or depth_m <= 0.01:
		return 0
	var scorch_r: float = radius_m * 1.25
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
		if world_pos.x + scorch_r < x0 or world_pos.x - scorch_r > x0 + 64.0:
			continue
		if world_pos.z + scorch_r < z0 or world_pos.z - scorch_r > z0 + 64.0:
			continue

		var touched: bool = false
		var mi := chunk_node.get_node_or_null("TerrainMesh") as MeshInstance3D
		if mi != null and mi.mesh is ArrayMesh:
			var mesh_res: Dictionary = deform_crater_mesh(mi.mesh as ArrayMesh, world_pos, radius_m, depth_m)
			if bool(mesh_res.get("touched", false)):
				mi.mesh = mesh_res.get("mesh", mi.mesh) as ArrayMesh
				touched = true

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
						fv.y = maxf(fv.y + _crater_height_delta(sqrt(d2), radius_m, depth_m), -6.5)
						faces[f_idx] = fv
						col_touched = true
				if col_touched:
					shape.set_faces(faces)
					touched = true

		if touched:
			deformed += 1

	return deformed
