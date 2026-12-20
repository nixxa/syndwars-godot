extends Node3D

signal chunk_rebaked(cx: int, cz: int, polygons: int, bake_ms: float)

const CHUNK_SIZE_M: float = 64.0
const GRID_CHUNKS: int = 8
const NAV_BORDER_M: float = 2.0
const NAV_MIN_Y_M: float = -3.2
const NAV_MAX_Y_M: float = 48.0

var _terrain_root: Node3D = null
var _buildings_root: Node3D = null
var _regions: Dictionary = {}
var _debug_root: Node3D = null
var _debug_meshes: Dictionary = {}
var _debug_visible: bool = false
var _debug_mat: StandardMaterial3D = null

var _generation: int = 0
var _inflight_chunks: Dictionary = {}
var _queued_chunks: Dictionary = {}
var _async_bakes_started: int = 0
var _async_bakes_completed: int = 0
var _last_async_bake_ms: float = 0.0
var _is_headless: bool = false


func _ready() -> void:
	_is_headless = DisplayServer.get_name() == "headless"

	_debug_root = Node3D.new()
	_debug_root.name = "NavDebug"
	_debug_root.visible = false
	add_child(_debug_root)

	_debug_mat = StandardMaterial3D.new()
	_debug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_debug_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_debug_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_debug_mat.albedo_color = Color(0.10, 0.88, 1.0, 0.30)


func _exit_tree() -> void:
	_generation += 1
	_inflight_chunks.clear()
	_queued_chunks.clear()


func _chunk_bake_aabb(cx: int, cz: int) -> AABB:
	# Expand baking AABB by border_size so chunks meet flush at exact 64m boundaries.
	var x0: float = float(cx) * CHUNK_SIZE_M - NAV_BORDER_M
	var z0: float = float(cz) * CHUNK_SIZE_M - NAV_BORDER_M
	var span: float = CHUNK_SIZE_M + NAV_BORDER_M * 2.0
	return AABB(
		Vector3(x0, NAV_MIN_Y_M, z0),
		Vector3(span, NAV_MAX_Y_M - NAV_MIN_Y_M, span)
	)


func _create_chunk_navmesh(cx: int, cz: int) -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 45.0
	nm.border_size = NAV_BORDER_M
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nm.filter_baking_aabb = _chunk_bake_aabb(cx, cz)
	return nm


func _collect_source_geometry_for_bounds(bounds: AABB) -> NavigationMeshSourceGeometryData3D:
	var sg := NavigationMeshSourceGeometryData3D.new()
	var expand_bounds := bounds.grow(NAV_BORDER_M)

	if _terrain_root != null:
		for chunk_child in _terrain_root.get_children():
			var c_node := chunk_child as Node3D
			if c_node == null or c_node.is_queued_for_deletion() or not c_node.name.begins_with("Chunk_"):
				continue
			var parts: PackedStringArray = c_node.name.split("_")
			if parts.size() >= 3:
				var tcx: int = int(parts[1])
				var tcz: int = int(parts[2])
				var chunk_rect := AABB(
					Vector3(float(tcx) * CHUNK_SIZE_M, NAV_MIN_Y_M - 8.0, float(tcz) * CHUNK_SIZE_M),
					Vector3(CHUNK_SIZE_M, 80.0, CHUNK_SIZE_M)
				)
				if not chunk_rect.intersects(expand_bounds):
					continue

			var body := c_node.get_node_or_null("TerrainBody") as StaticBody3D
			if body == null or body.is_queued_for_deletion():
				continue
			var col := body.get_node_or_null("TerrainCollider") as CollisionShape3D
			if col == null or col.disabled or not (col.shape is ConcavePolygonShape3D):
				continue
			var faces: PackedVector3Array = (col.shape as ConcavePolygonShape3D).get_faces()
			if not faces.is_empty():
				sg.add_faces(faces, c_node.transform * body.transform * col.transform)

	if _buildings_root != null:
		for b_child in _buildings_root.get_children():
			var b_node := b_child as Node3D
			if b_node == null or b_node.is_queued_for_deletion():
				continue
			var mi := b_node.get_node_or_null("BuildingMesh") as MeshInstance3D
			if mi != null and mi.mesh != null:
				var b_aabb: AABB = mi.mesh.get_aabb()
				b_aabb.position += b_node.position
				if not b_aabb.intersects(expand_bounds):
					continue

			var body := b_node.get_node_or_null("BuildingBody") as StaticBody3D
			if body == null or body.is_queued_for_deletion():
				continue
			var col := body.get_node_or_null("BuildingCollider") as CollisionShape3D
			if col == null or col.disabled or not (col.shape is ConcavePolygonShape3D):
				continue
			var faces: PackedVector3Array = (col.shape as ConcavePolygonShape3D).get_faces()
			if not faces.is_empty():
				sg.add_faces(faces, b_node.transform * body.transform * col.transform)

	return sg


func _update_chunk_debug_mesh(cx: int, cz: int, nm: NavigationMesh) -> void:
	if _is_headless or _debug_root == null or not _debug_visible:
		return
	var key := Vector2i(cx, cz)
	if _debug_meshes.has(key):
		var old_mi := _debug_meshes[key] as MeshInstance3D
		if is_instance_valid(old_mi):
			old_mi.queue_free()
		_debug_meshes.erase(key)

	if nm == null or nm.get_polygon_count() == 0:
		return
	var verts: PackedVector3Array = nm.get_vertices()
	var tri_verts := PackedVector3Array()
	var tri_normals := PackedVector3Array()
	for p_idx in range(nm.get_polygon_count()):
		var poly: PackedInt32Array = nm.get_polygon(p_idx)
		if poly.size() < 3:
			continue
		var a: Vector3 = verts[poly[0]] + Vector3(0.0, 0.14, 0.0)
		for k in range(1, poly.size() - 1):
			var b: Vector3 = verts[poly[k]] + Vector3(0.0, 0.14, 0.0)
			var c: Vector3 = verts[poly[k + 1]] + Vector3(0.0, 0.14, 0.0)
			tri_verts.append(a)
			tri_verts.append(b)
			tri_verts.append(c)
			tri_normals.append(Vector3.UP)
			tri_normals.append(Vector3.UP)
			tri_normals.append(Vector3.UP)

	if tri_verts.is_empty():
		return
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tri_verts
	arrays[Mesh.ARRAY_NORMAL] = tri_normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mi := MeshInstance3D.new()
	mi.name = "NavDebug_%d_%d" % [cx, cz]
	mi.mesh = mesh
	mi.material_override = _debug_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debug_root.add_child(mi)
	_debug_meshes[key] = mi


func _bake_single_chunk(cx: int, cz: int) -> Dictionary:
	var key := Vector2i(cx, cz)
	if not _regions.has(key):
		return {"ok": false, "vertices": 0, "polygons": 0, "bake_ms": 0.0}

	var t0: int = Time.get_ticks_usec()
	var region := _regions[key] as NavigationRegion3D
	var nm: NavigationMesh = _create_chunk_navmesh(cx, cz)
	var sg: NavigationMeshSourceGeometryData3D = _collect_source_geometry_for_bounds(nm.filter_baking_aabb)
	NavigationServer3D.bake_from_source_geometry_data(nm, sg)
	region.navigation_mesh = nm
	_update_chunk_debug_mesh(cx, cz, nm)
	var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0

	return {
		"ok": true,
		"cx": cx,
		"cz": cz,
		"vertices": nm.get_vertices().size(),
		"polygons": nm.get_polygon_count(),
		"bake_ms": dt_ms,
	}


func build_from_scene(terrain_root: Node3D, buildings_root: Node3D) -> Dictionary:
	_terrain_root = terrain_root
	_buildings_root = buildings_root
	_generation += 1
	_inflight_chunks.clear()
	_queued_chunks.clear()
	_async_bakes_started = 0
	_async_bakes_completed = 0
	_last_async_bake_ms = 0.0

	for key in _regions.keys():
		var r := _regions[key] as Node
		if is_instance_valid(r):
			r.queue_free()
	_regions.clear()
	for key in _debug_meshes.keys():
		var m := _debug_meshes[key] as Node
		if is_instance_valid(m):
			m.queue_free()
	_debug_meshes.clear()

	if is_inside_tree() and get_world_3d() != null:
		var nav_map: RID = get_world_3d().navigation_map
		NavigationServer3D.map_set_cell_size(nav_map, 0.5)
		NavigationServer3D.map_set_cell_height(nav_map, 0.25)
		NavigationServer3D.map_set_edge_connection_margin(nav_map, 0.5)

	var t_start: int = Time.get_ticks_usec()
	var active_chunks: int = 0
	var total_vertices: int = 0
	var total_polygons: int = 0

	for cz in range(GRID_CHUNKS):
		for cx in range(GRID_CHUNKS):
			var region := NavigationRegion3D.new()
			region.name = "NavChunk_%d_%d" % [cx, cz]
			add_child(region)
			_regions[Vector2i(cx, cz)] = region

			var b_res: Dictionary = _bake_single_chunk(cx, cz)
			var polys: int = int(b_res.get("polygons", 0))
			if polys > 0:
				active_chunks += 1
			total_vertices += int(b_res.get("vertices", 0))
			total_polygons += polys

	var total_ms: float = float(Time.get_ticks_usec() - t_start) / 1000.0
	return {
		"ok": total_polygons > 0,
		"total_chunks": GRID_CHUNKS * GRID_CHUNKS,
		"active_chunks": active_chunks,
		"total_vertices": total_vertices,
		"total_polygons": total_polygons,
		"bake_ms": total_ms,
	}


func rebake_chunk(cx: int, cz: int) -> Dictionary:
	if cx < 0 or cx >= GRID_CHUNKS or cz < 0 or cz >= GRID_CHUNKS:
		return {"ok": false, "cx": cx, "cz": cz, "vertices": 0, "polygons": 0, "bake_ms": 0.0}
	return _bake_single_chunk(cx, cz)


func rebake_chunk_async(cx: int, cz: int) -> Dictionary:
	var key := Vector2i(cx, cz)
	if cx < 0 or cx >= GRID_CHUNKS or cz < 0 or cz >= GRID_CHUNKS or not _regions.has(key):
		return {"ok": false, "cx": cx, "cz": cz, "async": true, "queued": false, "collect_ms": 0.0}

	if _inflight_chunks.has(key):
		_queued_chunks[key] = true
		return {"ok": true, "cx": cx, "cz": cz, "async": true, "queued": true, "collect_ms": 0.0}

	if not is_inside_tree():
		var sync_res: Dictionary = _bake_single_chunk(cx, cz)
		sync_res["async"] = false
		sync_res["queued"] = false
		sync_res["collect_ms"] = float(sync_res.get("bake_ms", 0.0))
		return sync_res

	var t0: int = Time.get_ticks_usec()
	_inflight_chunks[key] = true
	var nm: NavigationMesh = _create_chunk_navmesh(cx, cz)
	var sg: NavigationMeshSourceGeometryData3D = _collect_source_geometry_for_bounds(nm.filter_baking_aabb)
	var collect_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_async_bakes_started += 1
	NavigationServer3D.bake_from_source_geometry_data_async(
		nm,
		sg,
		_on_async_chunk_baked.bind(cx, cz, nm, _generation, t0)
	)
	return {
		"ok": true,
		"cx": cx,
		"cz": cz,
		"async": true,
		"queued": false,
		"collect_ms": collect_ms,
	}


func _on_async_chunk_baked(cx: int, cz: int, nm: NavigationMesh, gen: int, t0: int) -> void:
	if gen != _generation or not is_inside_tree():
		return

	var key := Vector2i(cx, cz)
	_inflight_chunks.erase(key)
	_async_bakes_completed += 1
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_last_async_bake_ms = elapsed_ms

	if _regions.has(key):
		var region := _regions[key] as NavigationRegion3D
		if is_instance_valid(region):
			region.navigation_mesh = nm
		_update_chunk_debug_mesh(cx, cz, nm)
		chunk_rebaked.emit(cx, cz, nm.get_polygon_count(), elapsed_ms)

	if _queued_chunks.has(key):
		_queued_chunks.erase(key)
		rebake_chunk_async(cx, cz)


func rebake_world_area(world_pos: Vector3, radius_m: float = 8.0, use_async: bool = true) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var margin: float = maxf(radius_m, 0.0) + NAV_BORDER_M
	var min_cx: int = clampi(int(floor((world_pos.x - margin) / CHUNK_SIZE_M)), 0, GRID_CHUNKS - 1)
	var max_cx: int = clampi(int(floor((world_pos.x + margin) / CHUNK_SIZE_M)), 0, GRID_CHUNKS - 1)
	var min_cz: int = clampi(int(floor((world_pos.z - margin) / CHUNK_SIZE_M)), 0, GRID_CHUNKS - 1)
	var max_cz: int = clampi(int(floor((world_pos.z + margin) / CHUNK_SIZE_M)), 0, GRID_CHUNKS - 1)

	var rebaked: int = 0
	var queued: int = 0
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			var r_res: Dictionary = rebake_chunk_async(cx, cz) if use_async else rebake_chunk(cx, cz)
			if bool(r_res.get("ok", false)):
				rebaked += 1
			if bool(r_res.get("queued", false)):
				queued += 1

	var total_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	return {
		"ok": rebaked > 0,
		"async": use_async,
		"rebaked_chunks": rebaked,
		"queued_chunks": queued,
		"total_ms": total_ms,
	}


func get_async_stats() -> Dictionary:
	return {
		"inflight": _inflight_chunks.size(),
		"queued": _queued_chunks.size(),
		"started": _async_bakes_started,
		"completed": _async_bakes_completed,
		"last_bake_ms": _last_async_bake_ms,
		"generation": _generation,
	}


func find_path(from_pos: Vector3, to_pos: Vector3, optimize: bool = true) -> PackedVector3Array:
	if not is_inside_tree() or get_world_3d() == null:
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(get_world_3d().navigation_map, from_pos, to_pos, optimize)


func set_debug_visible(enabled: bool) -> void:
	_debug_visible = enabled
	if _debug_root != null:
		_debug_root.visible = enabled
	if enabled and _debug_meshes.size() < _regions.size():
		for key in _regions.keys():
			if not _debug_meshes.has(key):
				var region := _regions[key] as NavigationRegion3D
				if region != null:
					var k: Vector2i = key
					_update_chunk_debug_mesh(k.x, k.y, region.navigation_mesh)


func is_debug_visible() -> bool:
	return _debug_visible
