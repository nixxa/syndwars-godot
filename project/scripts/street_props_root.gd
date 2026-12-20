extends Node3D

const Lib = preload("res://scripts/modular_building_library.gd")
const PhysicsLayers = preload("res://scripts/physics_layers.gd")

const LAMP_DEDUP_RADIUS_M: float = 12.0
const PROP_DEDUP_RADIUS_M: float = 16.0
const MAX_SIDEWALK_PROPS: int = 96


func _sample_smooth_height(smooth_heights: PackedFloat32Array, wx: float, wz: float, tile_size_m: float) -> float:
	if smooth_heights.size() < 16384:
		return 0.0
	var tx: int = clampi(int(floor(wx / tile_size_m)), 0, 127)
	var tz: int = clampi(int(floor(wz / tile_size_m)), 0, 127)
	return smooth_heights[tz * 128 + tx]


func _sample_terrain_bilinear(smooth_heights: PackedFloat32Array, wx: float, wz: float, tile_size_m: float) -> float:
	if smooth_heights.size() < 16384:
		return 0.0
	var fx: float = clampf(wx / tile_size_m, 0.0, 127.999)
	var fz: float = clampf(wz / tile_size_m, 0.0, 127.999)
	var tx: int = int(floor(fx))
	var tz: int = int(floor(fz))
	var tx1: int = mini(tx + 1, 127)
	var tz1: int = mini(tz + 1, 127)
	var ux: float = fx - float(tx)
	var uz: float = fz - float(tz)
	var y0: float = smooth_heights[tz * 128 + tx]
	var y1: float = smooth_heights[tz * 128 + tx1]
	var y2: float = smooth_heights[tz1 * 128 + tx1]
	var y3: float = smooth_heights[tz1 * 128 + tx]
	return lerpf(lerpf(y0, y1, ux), lerpf(y3, y2, ux), uz)


func _sample_surface_category(cats: PackedByteArray, wx: float, wz: float, tile_size_m: float) -> int:
	if cats.size() < 16384:
		return 2
	var tx: int = clampi(int(floor(wx / tile_size_m)), 0, 127)
	var tz: int = clampi(int(floor(wz / tile_size_m)), 0, 127)
	return int(cats[tz * 128 + tx])


func _build_building_rects(buildings: Array, bridges_only: bool = false) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for b_item in buildings:
		var b: Dictionary = b_item
		var arch: String = str(b.get("archetype", ""))
		var is_bridge: bool = (arch == "bridge_or_overpass" or arch == "bridge_ramp" or arch == "gate_arch")
		if is_bridge != bridges_only:
			continue
		var bmin: Vector3 = b.get("bounds_min", Vector3.ZERO)
		var bmax: Vector3 = b.get("bounds_max", Vector3.ZERO)
		rects.append(Rect2(bmin.x, bmin.z, maxf(bmax.x - bmin.x, 0.1), maxf(bmax.z - bmin.z, 0.1)))
	return rects


func _is_inside_building(wx: float, wz: float, building_rects: Array[Rect2], margin_m: float) -> bool:
	var pt := Vector2(wx, wz)
	for r in building_rects:
		if r.grow(margin_m).has_point(pt):
			return true
	return false


func _add_oriented_strip(
	acc: Lib.SurfaceAccum,
	p0: Vector3,
	p1: Vector3,
	width: float,
	col: Color
) -> void:
	var flat_dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	var len_sq: float = flat_dir.length_squared()
	if len_sq < 1e-5:
		return
	var dir := flat_dir / sqrt(len_sq)
	var perp := Vector3(-dir.z, 0.0, dir.x)
	var hw: float = width * 0.5
	var lift := Vector3(0.0, 0.07, 0.0)

	# Clockwise when viewed from +Y so normal faces UP
	var a: Vector3 = p0 + perp * hw + lift
	var b: Vector3 = p0 - perp * hw + lift
	var c: Vector3 = p1 - perp * hw + lift
	var d: Vector3 = p1 + perp * hw + lift
	acc.add_quad(a, b, c, d, Vector3.UP, col)


func _emit_street_lamp(
	facade: Lib.SurfaceAccum,
	neon: Lib.SurfaceAccum,
	base_pos: Vector3,
	arm_dir: Vector3,
	is_cyan_accent: bool
) -> void:
	var col_pole := Color(0.11, 0.13, 0.17, 1.0)
	var col_trim := Color(0.19, 0.22, 0.28, 1.0)
	var col_lens := Color(0.157, 0.878, 1.000, 1.0) if is_cyan_accent else Color(1.000, 0.620, 0.239, 1.0)

	var h_pole: float = 5.8
	# Plinth + vertical pole
	facade.add_box(base_pos + Vector3(0.0, 0.28, 0.0), Vector3(0.42, 0.56, 0.42), col_trim)
	facade.add_box(base_pos + Vector3(0.0, h_pole * 0.5, 0.0), Vector3(0.18, h_pole, 0.18), col_pole)

	# Cantilever arm & head oriented along arm_dir
	var arm_len: float = 1.45
	var arm_center: Vector3 = base_pos + Vector3(0.0, h_pole - 0.12, 0.0) + arm_dir * (arm_len * 0.5)
	var arm_sx: float = maxf(absf(arm_dir.x) * arm_len, 0.16)
	var arm_sz: float = maxf(absf(arm_dir.z) * arm_len, 0.16)
	facade.add_box(arm_center, Vector3(arm_sx, 0.14, arm_sz), col_trim)

	var head_pos: Vector3 = base_pos + Vector3(0.0, h_pole - 0.16, 0.0) + arm_dir * arm_len
	facade.add_box(head_pos, Vector3(0.46, 0.16, 0.46), col_trim)
	neon.add_box(head_pos + Vector3(0.0, -0.10, 0.0), Vector3(0.36, 0.08, 0.36), col_lens, true)


func _emit_neon_totem(facade: Lib.SurfaceAccum, neon: Lib.SurfaceAccum, base_pos: Vector3, seed_val: int) -> void:
	var col_frame := Color(0.13, 0.15, 0.20, 1.0)
	var ncol := Color(0.157, 0.878, 1.000, 1.0) if (seed_val % 2 == 0) else Color(1.000, 0.231, 0.604, 1.0)
	facade.add_box(base_pos + Vector3(0.0, 0.22, 0.0), Vector3(0.85, 0.44, 0.48), col_frame)
	facade.add_box(base_pos + Vector3(0.0, 1.65, 0.0), Vector3(0.72, 2.45, 0.22), col_frame * 1.15)
	neon.add_box(base_pos + Vector3(0.0, 1.72, 0.0), Vector3(0.56, 2.05, 0.28), ncol, true)


func _emit_street_terminal(facade: Lib.SurfaceAccum, neon: Lib.SurfaceAccum, base_pos: Vector3, seed_val: int) -> void:
	var col_box := Color(0.16, 0.19, 0.24, 1.0)
	var ncol := Color(1.000, 0.722, 0.302, 1.0) if (seed_val % 3 == 0) else Color(0.157, 0.878, 1.000, 1.0)
	facade.add_box(base_pos + Vector3(0.0, 0.72, 0.0), Vector3(0.68, 1.44, 0.56), col_box)
	neon.add_box(base_pos + Vector3(0.0, 1.15, 0.0), Vector3(0.72, 0.16, 0.60), ncol, true)


func _emit_canal_parapet_segment(
	facade: Lib.SurfaceAccum,
	bound: Vector3,
	land_y: float,
	water_y: float,
	along_x: bool,
	water_dir: Vector3,
	tile_size_m: float,
	emit_top_parapet: bool,
	emit_wall_details: bool,
	with_post: bool,
	_with_moss: bool,
	with_pipe: bool
) -> void:
	# Tag canal concrete ledges & parapets with alpha=0.90 so neo_building.gdshader applies seamless bump-mapped moss
	var col_wall := Color(0.36, 0.40, 0.46, 0.90)
	var col_cap := Color(0.48, 0.52, 0.58, 0.90)
	var col_ledge_wall := Color(0.33, 0.37, 0.42, 0.90)
	var col_ledge_cap := Color(0.45, 0.49, 0.55, 0.90)
	var col_pipe := Color(0.20, 0.24, 0.29, 1.0)
	var col_pipe_collar := Color(0.41, 0.44, 0.49, 1.0)

	var span: float = tile_size_m + 0.04

	# Continuous thin concrete/stone ledge along the bottom waterline (even under bridges)
	var ledge_center := Vector3(bound.x + water_dir.x * 0.34, water_y - 0.115, bound.z + water_dir.z * 0.34)
	var ledge_sz := Vector3(span, 0.87, 0.68) if along_x else Vector3(0.68, 0.87, span)
	var ledge_cap_sz := Vector3(span + 0.04, 0.10, 0.74) if along_x else Vector3(0.74, 0.10, span + 0.04)
	facade.add_box(ledge_center, ledge_sz, col_ledge_wall)
	facade.add_box(Vector3(ledge_center.x, water_y + 0.35, ledge_center.z), ledge_cap_sz, col_ledge_cap)

	# Top sidewalk low concrete curb parapet & industrial metal handrail along the horizontal brink
	if emit_top_parapet:
		var top_base := Vector3(bound.x - water_dir.x * 0.22, land_y, bound.z - water_dir.z * 0.22)
		var curb_sz := Vector3(span, 0.42, 0.44) if along_x else Vector3(0.44, 0.42, span)
		var cap_sz := Vector3(span + 0.04, 0.10, 0.52) if along_x else Vector3(0.52, 0.10, span + 0.04)
		facade.add_box(top_base + Vector3(0.0, 0.21, 0.0), curb_sz, col_wall)
		facade.add_box(top_base + Vector3(0.0, 0.45, 0.0), cap_sz, col_cap)

		if with_post:
			var post_off := Vector3(tile_size_m * 0.5, 0.36, 0.0) if along_x else Vector3(0.0, 0.36, tile_size_m * 0.5)
			facade.add_box(top_base + post_off, Vector3(0.50, 0.72, 0.50), col_cap)

		var rail_sz := Vector3(span, 0.10, 0.10) if along_x else Vector3(0.10, 0.10, span)
		facade.add_box(top_base + Vector3(0.0, 0.80, 0.0), rail_sz, col_pipe)
		facade.add_box(top_base + Vector3(0.0, 0.62, 0.0), Vector3(0.08, 0.34, 0.08), col_pipe)

	# Drain pipes protruding slightly from vertical canal wall (moss & algae are procedural bump-mapped in shaders)
	if emit_wall_details and with_pipe:
		var pipe_sz := Vector3(span, 0.30, 0.30) if along_x else Vector3(0.30, 0.30, span)
		var pipe_pos := Vector3(bound.x + water_dir.x * 0.16, water_y + 1.35, bound.z + water_dir.z * 0.16)
		facade.add_box(pipe_pos, pipe_sz, col_pipe)
		facade.add_box(pipe_pos, Vector3(0.38, 0.42, 0.38), col_pipe_collar)


func _emit_concrete_fence_segment(
	facade: Lib.SurfaceAccum,
	col_boxes: Array,
	center: Vector3,
	length: float,
	along_x: bool,
	with_post: bool
) -> void:
	var col_wall := Color(0.36, 0.40, 0.46, 1.0)
	var col_cap := Color(0.48, 0.52, 0.58, 1.0)
	var col_steel := Color(0.18, 0.21, 0.26, 1.0)
	var seg_len: float = length + 0.04
	var plinth_sz := Vector3(seg_len, 1.10, 0.78) if along_x else Vector3(0.78, 1.10, seg_len)
	var wall_sz := Vector3(seg_len, 5.70, 0.62) if along_x else Vector3(0.62, 5.70, seg_len)
	var cap_sz := Vector3(seg_len + 0.04, 0.24, 0.76) if along_x else Vector3(0.76, 0.24, seg_len + 0.04)
	var bar_sz := Vector3(seg_len, 0.12, 0.12) if along_x else Vector3(0.12, 0.12, seg_len)

	facade.add_box(center + Vector3(0.0, 0.55, 0.0), plinth_sz, col_wall * 0.78)
	facade.add_box(center + Vector3(0.0, 2.85, 0.0), wall_sz, col_wall * 0.90)
	facade.add_box(center + Vector3(0.0, 5.82, 0.0), cap_sz, col_cap)
	facade.add_box(center + Vector3(0.0, 6.24, 0.0), bar_sz, col_steel)
	facade.add_box(center + Vector3(0.0, 6.06, 0.0), Vector3(0.11, 0.34, 0.11), col_steel)

	if with_post:
		var post_off := Vector3(length * 0.5, 3.10, 0.0) if along_x else Vector3(0.0, 3.10, length * 0.5)
		facade.add_box(center + post_off, Vector3(0.86, 6.20, 0.86), col_cap)
		facade.add_box(center + post_off + Vector3(0.0, 3.18, 0.0), Vector3(0.96, 0.20, 0.96), col_cap * 1.06)

	var col_sz := Vector3(seg_len, 6.20, 0.80) if along_x else Vector3(0.80, 6.20, seg_len)
	col_boxes.append({"center": center + Vector3(0.0, 3.10, 0.0), "size": col_sz})


func _is_fence_tile(fence_mask: PackedByteArray, tx: int, tz: int) -> bool:
	if tx < 0 or tx >= 128 or tz < 0 or tz >= 128:
		return false
	return int(fence_mask[tz * 128 + tx]) != 0


func build_from_blueprint(bp: Dictionary, role_materials: Dictionary) -> Dictionary:
	for child in get_children():
		child.queue_free()

	if not bool(bp.get("ok", false)):
		return {
			"ok": false,
			"error": "Invalid MapBlueprint dictionary",
			"lamp_count": 0,
			"road_dash_count": 0,
			"prop_count": 0,
			"canal_parapet_count": 0,
			"perimeter_fence_count": 0,
			"triangle_count": 0,
			"surface_count": 0,
		}

	var tile_size_m: float = float(bp.get("tile_size_m", 4.0))
	var world_size_m: float = float(bp.get("world_size_m", 512.0))
	var smooth_heights: PackedFloat32Array = bp.get("smooth_heights_m", PackedFloat32Array())
	var cats: PackedByteArray = bp.get("surface_categories", PackedByteArray())
	var fence_mask: PackedByteArray = bp.get("perimeter_fence_mask", PackedByteArray())
	var building_rects: Array[Rect2] = _build_building_rects(bp.get("buildings", []), false)
	var bridge_rects: Array[Rect2] = _build_building_rects(bp.get("buildings", []), true)

	var facade := Lib.SurfaceAccum.new()
	var neon := Lib.SurfaceAccum.new()

	# 1. Street Lamps from MapBlueprint lights
	var lights: Array = bp.get("lights", [])
	var lamp_positions: Array[Vector2] = []
	var dedup_sq: float = LAMP_DEDUP_RADIUS_M * LAMP_DEDUP_RADIUS_M
	var lamp_count: int = 0

	for l_item in lights:
		var fl: Dictionary = l_item
		var wp: Vector3 = fl.get("world_pos", Vector3.ZERO)
		if wp.x < 2.0 or wp.x > world_size_m - 2.0 or wp.z < 2.0 or wp.z > world_size_m - 2.0:
			continue
		if _sample_surface_category(cats, wp.x, wp.z, tile_size_m) == 0:
			continue
		if _is_inside_building(wp.x, wp.z, building_rects, 0.8) or _is_inside_building(wp.x, wp.z, bridge_rects, 1.5):
			continue

		var pos2 := Vector2(wp.x, wp.z)
		var too_close: bool = false
		for prev in lamp_positions:
			if pos2.distance_squared_to(prev) < dedup_sq:
				too_close = true
				break
		if too_close:
			continue

		lamp_positions.append(pos2)
		var gy: float = _sample_smooth_height(smooth_heights, wp.x, wp.z, tile_size_m)
		var arm_dir: Vector3 = Vector3(1.0, 0.0, 0.0) if (lamp_count % 2 == 0) else Vector3(0.0, 0.0, 1.0)
		var is_cyan: bool = (str(fl.get("light_kind", "")) == "neon_accent")
		_emit_street_lamp(facade, neon, Vector3(wp.x, gy, wp.z), arm_dir, is_cyan)
		lamp_count += 1

	# 2. Glowing yellow-white road lane strips along TrafficNode edges
	var traffic_nodes: Array = bp.get("traffic_nodes", [])
	var node_by_index: Dictionary = {}
	for tn_item in traffic_nodes:
		var tn: Dictionary = tn_item
		node_by_index[int(tn.get("index", 0))] = tn

	var col_yellow := Color(1.000, 0.722, 0.302, 1.0) # #FFB84D
	var col_white := Color(0.949, 0.965, 1.000, 1.0)  # #F2F6FF
	var seen_edges: Dictionary = {}
	var road_dash_count: int = 0

	for tn_item in traffic_nodes:
		var tn: Dictionary = tn_item
		var idx_a: int = int(tn.get("index", 0))
		var pos_a: Vector3 = tn.get("world_pos", Vector3.ZERO)
		var neighbors: PackedInt32Array = tn.get("neighbor_nodes", PackedInt32Array())

		for idx_b in neighbors:
			if not node_by_index.has(idx_b):
				continue
			var lo: int = mini(idx_a, idx_b)
			var hi: int = maxi(idx_a, idx_b)
			var edge_key := Vector2i(lo, hi)
			if seen_edges.has(edge_key):
				continue
			seen_edges[edge_key] = true

			var tn_b: Dictionary = node_by_index[idx_b]
			var pos_b: Vector3 = tn_b.get("world_pos", Vector3.ZERO)
			var seg_len: float = Vector2(pos_a.x, pos_a.z).distance_to(Vector2(pos_b.x, pos_b.z))
			if seg_len < 3.5 or seg_len > 72.0:
				continue

			var mid_x: float = (pos_a.x + pos_b.x) * 0.5
			var mid_z: float = (pos_a.z + pos_b.z) * 0.5
			if _sample_surface_category(cats, mid_x, mid_z, tile_size_m) == 0:
				continue

			var step_m: float = 3.8
			var dash_len: float = 1.65
			var n_steps: int = maxi(1, int(floor(seg_len / step_m)))
			var dir2 := Vector2(pos_b.x - pos_a.x, pos_b.z - pos_a.z).normalized()

			for s in range(n_steps):
				var d0: float = float(s) * step_m + 0.6
				var d1: float = minf(d0 + dash_len, seg_len - 0.5)
				if d1 <= d0 + 0.3:
					continue
				var x0: float = pos_a.x + dir2.x * d0
				var z0: float = pos_a.z + dir2.y * d0
				var x1: float = pos_a.x + dir2.x * d1
				var z1: float = pos_a.z + dir2.y * d1
				var y0: float = _sample_smooth_height(smooth_heights, x0, z0, tile_size_m)
				var y1: float = _sample_smooth_height(smooth_heights, x1, z1, tile_size_m)
				var is_endpoint: bool = (s == 0 or s == n_steps - 1)
				_add_oriented_strip(
					neon,
					Vector3(x0, y0, z0),
					Vector3(x1, y1, z1),
					0.16 if not is_endpoint else 0.22,
					col_white if is_endpoint else col_yellow
				)
				road_dash_count += 1

	# 3. Sidewalk neon totems & street utility terminals along road corridors
	var prop_positions: Array[Vector2] = []
	var prop_dedup_sq: float = PROP_DEDUP_RADIUS_M * PROP_DEDUP_RADIUS_M
	var prop_count: int = 0

	for tn_item in traffic_nodes:
		if prop_count >= MAX_SIDEWALK_PROPS:
			break
		var tn: Dictionary = tn_item
		var pos_a: Vector3 = tn.get("world_pos", Vector3.ZERO)
		var neighbors: PackedInt32Array = tn.get("neighbor_nodes", PackedInt32Array())
		if neighbors.is_empty():
			continue
		var first_nb: int = neighbors[0]
		if not node_by_index.has(first_nb):
			continue
		var pos_b: Vector3 = (node_by_index[first_nb] as Dictionary).get("world_pos", Vector3.ZERO)
		var dir2 := Vector2(pos_b.x - pos_a.x, pos_b.z - pos_a.z)
		if dir2.length_squared() < 1.0:
			continue
		dir2 = dir2.normalized()
		var side2 := Vector2(-dir2.y, dir2.x)

		for sign_val in [-1.0, 1.0]:
			if prop_count >= MAX_SIDEWALK_PROPS:
				break
			var px: float = pos_a.x + side2.x * 4.4 * sign_val
			var pz: float = pos_a.z + side2.y * 4.4 * sign_val
			if px < 4.0 or px > world_size_m - 4.0 or pz < 4.0 or pz > world_size_m - 4.0:
				continue
			if _sample_surface_category(cats, px, pz, tile_size_m) != 2:
				continue
			if _is_inside_building(px, pz, building_rects, 1.0) or _is_inside_building(px, pz, bridge_rects, 1.5):
				continue

			var p2 := Vector2(px, pz)
			var too_close: bool = false
			for prev in prop_positions:
				if p2.distance_squared_to(prev) < prop_dedup_sq:
					too_close = true
					break
			if too_close:
				continue

			prop_positions.append(p2)
			var gy: float = _sample_smooth_height(smooth_heights, px, pz, tile_size_m)
			if (prop_count % 2) == 0:
				_emit_neon_totem(facade, neon, Vector3(px, gy, pz), prop_count)
			else:
				_emit_street_terminal(facade, neon, Vector3(px, gy, pz), prop_count)
			prop_count += 1

	# 4. Canal 3D parapets, posts & wall moss along WATER <-> LAND boundaries
	var canal_parapet_count: int = 0
	if cats.size() >= 16384:
		var dirs: Array[Vector2i] = [
			Vector2i(1, 0),
			Vector2i(-1, 0),
			Vector2i(0, 1),
			Vector2i(0, -1),
		]
		for tz in range(1, 127):
			var row_off: int = tz * 128
			for tx in range(1, 127):
				if int(cats[row_off + tx]) == 0:
					continue
				var wx: float = (float(tx) + 0.5) * tile_size_m
				var wz: float = (float(tz) + 0.5) * tile_size_m
				var on_building: bool = _is_inside_building(wx, wz, building_rects, 0.2)
				var land_y: float = smooth_heights[row_off + tx] if smooth_heights.size() >= 16384 else 0.0
				for d in dirs:
					var n_idx: int = (tz + d.y) * 128 + (tx + d.x)
					if int(cats[n_idx]) != 0:
						continue
					var bound_x: float = (float(tx) + 0.5 + float(d.x) * 0.5) * tile_size_m
					var bound_z: float = (float(tz) + 0.5 + float(d.y) * 0.5) * tile_size_m
					var on_bridge: bool = _is_inside_building(bound_x, bound_z, bridge_rects, 1.0)
					var emit_top_parapet: bool = (not on_bridge) and (not on_building)
					var emit_wall_details: bool = not on_building
					var water_y: float = smooth_heights[n_idx] if smooth_heights.size() >= 16384 else -6.7
					var along_x: bool = (d.y != 0)
					var with_post: bool = ((tx + tz) % 2 == 0)
					var moss_hash: int = (tx * 31 + tz * 17 + d.x * 5 + d.y * 7) & 7
					var with_pipe: bool = ((tx * 13 + tz * 29) & 7) < 2
					_emit_canal_parapet_segment(
						facade,
						Vector3(bound_x, 0.0, bound_z),
						land_y,
						water_y,
						along_x,
						Vector3(float(d.x), 0.0, float(d.y)),
						tile_size_m,
						emit_top_parapet,
						emit_wall_details,
						with_post,
						moss_hash < 4,
						with_pipe
					)
					canal_parapet_count += 1

	# 5. Brutalist 3D concrete perimeter fence replacing flattened island embankments
	var perimeter_fence_count: int = 0
	var fence_col_boxes: Array = []
	if fence_mask.size() >= 16384:
		var col_pillar := Color(0.48, 0.52, 0.58, 1.0)
		for tz in range(1, 127):
			for tx in range(1, 127):
				if not _is_fence_tile(fence_mask, tx, tz):
					continue
				var gy_f: float = smooth_heights[tz * 128 + tx] if smooth_heights.size() >= 16384 else 0.0
				# Horizontal wall medial line between two N-S adjacent embankment tiles
				if _is_fence_tile(fence_mask, tx, tz + 1) and not _is_fence_tile(fence_mask, tx, tz - 1) and not _is_fence_tile(fence_mask, tx, tz + 2):
					var fx: float = (float(tx) + 0.5) * tile_size_m
					var fz: float = float(tz + 1) * tile_size_m
					if not _is_inside_building(fx, fz, bridge_rects, 0.5):
						_emit_concrete_fence_segment(facade, fence_col_boxes, Vector3(fx, gy_f, fz), tile_size_m, true, (tx % 2) == 0)
						perimeter_fence_count += 1
				# Vertical wall medial line between two E-W adjacent embankment tiles
				if _is_fence_tile(fence_mask, tx + 1, tz) and not _is_fence_tile(fence_mask, tx - 1, tz) and not _is_fence_tile(fence_mask, tx + 2, tz):
					var fx_v: float = float(tx + 1) * tile_size_m
					var fz_v: float = (float(tz) + 0.5) * tile_size_m
					if not _is_inside_building(fx_v, fz_v, bridge_rects, 0.5):
						_emit_concrete_fence_segment(facade, fence_col_boxes, Vector3(fx_v, gy_f, fz_v), tile_size_m, false, (tz % 2) == 0)
						perimeter_fence_count += 1
				# 2x2 corner joins linking orthogonal perimeter fence arms
				if _is_fence_tile(fence_mask, tx + 1, tz) and _is_fence_tile(fence_mask, tx, tz + 1) and _is_fence_tile(fence_mask, tx + 1, tz + 1):
					var cont_w: bool = _is_fence_tile(fence_mask, tx - 1, tz) and _is_fence_tile(fence_mask, tx - 1, tz + 1)
					var cont_e: bool = _is_fence_tile(fence_mask, tx + 2, tz) and _is_fence_tile(fence_mask, tx + 2, tz + 1)
					var cont_n: bool = _is_fence_tile(fence_mask, tx, tz - 1) and _is_fence_tile(fence_mask, tx + 1, tz - 1)
					var cont_s: bool = _is_fence_tile(fence_mask, tx, tz + 2) and _is_fence_tile(fence_mask, tx + 1, tz + 2)
					if (cont_w or cont_e) and (cont_n or cont_s):
						var cx: float = float(tx + 1) * tile_size_m
						var cz: float = float(tz + 1) * tile_size_m
						if not _is_inside_building(cx, cz, bridge_rects, 0.5):
							facade.add_box(Vector3(cx, gy_f + 3.25, cz), Vector3(1.15, 6.50, 1.15), col_pillar)
							facade.add_box(Vector3(cx, gy_f + 6.61, cz), Vector3(1.28, 0.22, 1.28), col_pillar * 1.06)
							fence_col_boxes.append({"center": Vector3(cx, gy_f + 3.25, cz), "size": Vector3(1.15, 6.50, 1.15)})
							if cont_w:
								_emit_concrete_fence_segment(facade, fence_col_boxes, Vector3(cx - tile_size_m * 0.5, gy_f, cz), tile_size_m, true, false)
								perimeter_fence_count += 1
							if cont_e:
								_emit_concrete_fence_segment(facade, fence_col_boxes, Vector3(cx + tile_size_m * 0.5, gy_f, cz), tile_size_m, true, false)
								perimeter_fence_count += 1
							if cont_n:
								_emit_concrete_fence_segment(facade, fence_col_boxes, Vector3(cx, gy_f, cz - tile_size_m * 0.5), tile_size_m, false, false)
								perimeter_fence_count += 1
							if cont_s:
								_emit_concrete_fence_segment(facade, fence_col_boxes, Vector3(cx, gy_f, cz + tile_size_m * 0.5), tile_size_m, false, false)
								perimeter_fence_count += 1

	# Batch all street props into a single ArrayMesh (max 2 surfaces)
	var mesh := ArrayMesh.new()
	var tri_count: int = 0
	var surface_idx: int = 0

	var batches: Array = [
		{"role": Lib.ROLE_FACADE, "acc": facade},
		{"role": Lib.ROLE_NEON, "acc": neon},
	]
	for batch in batches:
		var acc: Lib.SurfaceAccum = batch["acc"]
		if acc.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = acc.verts
		arrays[Mesh.ARRAY_NORMAL] = acc.normals
		arrays[Mesh.ARRAY_TEX_UV] = acc.uvs
		arrays[Mesh.ARRAY_COLOR] = acc.colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat: Material = role_materials.get(int(batch["role"]), null)
		if mat != null:
			mesh.surface_set_material(surface_idx, mat)
		tri_count += acc.verts.size() / 3
		surface_idx += 1

	if surface_idx > 0 and DisplayServer.get_name() != "headless":
		var mi := MeshInstance3D.new()
		mi.name = "StreetPropsMesh"
		mi.mesh = mesh
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

	if not fence_col_boxes.is_empty():
		var fence_body := StaticBody3D.new()
		fence_body.name = "PerimeterFenceBody"
		fence_body.collision_layer = PhysicsLayers.LAYER_BUILDINGS
		fence_body.collision_mask = 0
		for fb_item in fence_col_boxes:
			var fb: Dictionary = fb_item
			var col_shape := CollisionShape3D.new()
			var box_shape := BoxShape3D.new()
			box_shape.size = fb["size"]
			col_shape.shape = box_shape
			col_shape.position = fb["center"]
			fence_body.add_child(col_shape)
		add_child(fence_body)

	return {
		"ok": true,
		"error": "",
		"lamp_count": lamp_count,
		"road_dash_count": road_dash_count,
		"prop_count": prop_count,
		"canal_parapet_count": canal_parapet_count,
		"perimeter_fence_count": perimeter_fence_count,
		"triangle_count": tri_count,
		"surface_count": surface_idx,
	}
