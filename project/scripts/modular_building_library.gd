extends RefCounted

const ROLE_FACADE: int = 0
const ROLE_WINDOW: int = 1
const ROLE_NEON: int = 2


class SurfaceAccum:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()

	func is_empty() -> bool:
		return verts.is_empty()

	func add_quad(
		a: Vector3,
		b: Vector3,
		c: Vector3,
		d: Vector3,
		normal: Vector3,
		col: Color
	) -> void:
		# Godot front faces use clockwise winding (a -> b -> c, a -> c -> d)
		verts.append(a)
		verts.append(b)
		verts.append(c)
		verts.append(a)
		verts.append(c)
		verts.append(d)

		for _i in range(6):
			normals.append(normal)
			colors.append(col)

		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 0.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.0, 1.0))

	func add_box(center: Vector3, size: Vector3, col: Color, include_bottom: bool = false) -> void:
		var hx: float = size.x * 0.5
		var hy: float = size.y * 0.5
		var hz: float = size.z * 0.5
		var x0: float = center.x - hx
		var x1: float = center.x + hx
		var y0: float = center.y - hy
		var y1: float = center.y + hy
		var z0: float = center.z - hz
		var z1: float = center.z + hz

		# Top (+Y)
		add_quad(
			Vector3(x0, y1, z0),
			Vector3(x1, y1, z0),
			Vector3(x1, y1, z1),
			Vector3(x0, y1, z1),
			Vector3.UP,
			col
		)
		if include_bottom:
			add_quad(
				Vector3(x0, y0, z1),
				Vector3(x1, y0, z1),
				Vector3(x1, y0, z0),
				Vector3(x0, y0, z0),
				Vector3.DOWN,
				col
			)
		# Front (+Z)
		add_quad(
			Vector3(x0, y1, z1),
			Vector3(x1, y1, z1),
			Vector3(x1, y0, z1),
			Vector3(x0, y0, z1),
			Vector3.BACK,
			col
		)
		# Back (-Z)
		add_quad(
			Vector3(x1, y1, z0),
			Vector3(x0, y1, z0),
			Vector3(x0, y0, z0),
			Vector3(x1, y0, z0),
			Vector3.FORWARD,
			col
		)
		# Right (+X)
		add_quad(
			Vector3(x1, y1, z1),
			Vector3(x1, y1, z0),
			Vector3(x1, y0, z0),
			Vector3(x1, y0, z1),
			Vector3.RIGHT,
			col
		)
		# Left (-X)
		add_quad(
			Vector3(x0, y1, z0),
			Vector3(x0, y1, z1),
			Vector3(x0, y0, z1),
			Vector3(x0, y0, z0),
			Vector3.LEFT,
			col
		)


class BuildingMeshAccum:
	var facade := SurfaceAccum.new()
	var window := SurfaceAccum.new()
	var neon := SurfaceAccum.new()
	var col_faces := PackedVector3Array()

	func add_collision_box(center: Vector3, size: Vector3) -> void:
		var hx: float = size.x * 0.5
		var hy: float = size.y * 0.5
		var hz: float = size.z * 0.5
		var x0: float = center.x - hx
		var x1: float = center.x + hx
		var y0: float = center.y - hy
		var y1: float = center.y + hy
		var z0: float = center.z - hz
		var z1: float = center.z + hz

		var quads: Array = [
			[Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1)],
			[Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1)],
			[Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0)],
			[Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1)],
			[Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0)],
		]
		for q in quads:
			col_faces.append(q[0])
			col_faces.append(q[1])
			col_faces.append(q[2])
			col_faces.append(q[0])
			col_faces.append(q[2])
			col_faces.append(q[3])

	func to_array_mesh() -> Dictionary:
		var mesh := ArrayMesh.new()
		var surface_roles := PackedInt32Array()
		var tri_count: int = 0

		var buckets: Array = [
			{"role": ROLE_FACADE, "acc": facade},
			{"role": ROLE_WINDOW, "acc": window},
			{"role": ROLE_NEON, "acc": neon},
		]
		for b in buckets:
			var acc: SurfaceAccum = b["acc"]
			if acc.is_empty():
				continue
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = acc.verts
			arrays[Mesh.ARRAY_NORMAL] = acc.normals
			arrays[Mesh.ARRAY_TEX_UV] = acc.uvs
			arrays[Mesh.ARRAY_COLOR] = acc.colors
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			surface_roles.append(int(b["role"]))
			tri_count += acc.verts.size() / 3

		return {
			"mesh": mesh,
			"surface_roles": surface_roles,
			"triangle_count": tri_count,
		}

	func to_collision_shape() -> ConcavePolygonShape3D:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		return shape


static func add_plinth(acc: BuildingMeshAccum, hx: float, hz: float, y0: float, h: float, col_plinth: Color) -> void:
	var cy: float = y0 + h * 0.5
	acc.facade.add_box(Vector3(0.0, cy, 0.0), Vector3(hx * 2.0 + 0.45, h, hz * 2.0 + 0.45), col_plinth)


static func add_podium_steps(acc: BuildingMeshAccum, hx: float, hz: float, y0: float, step_h: float, col_trim: Color) -> void:
	var w: float = clampf(hx * 0.72, 1.4, 7.0)
	acc.facade.add_box(Vector3(0.0, y0 + step_h * 0.5, hz + 0.55), Vector3(w, step_h, 0.75), col_trim)
	acc.facade.add_box(Vector3(0.0, y0 + step_h * 0.25, hz + 1.10), Vector3(w + 0.6, step_h * 0.5, 0.55), col_trim * 0.92)


static func add_corner_columns(
	acc: BuildingMeshAccum,
	hx: float,
	hz: float,
	y0: float,
	y1: float,
	col_w: float,
	col_trim: Color
) -> void:
	var h: float = maxf(y1 - y0, 0.2)
	var cy: float = (y0 + y1) * 0.5
	var offs_x: Array[float] = [-hx + col_w * 0.35, hx - col_w * 0.35]
	var offs_z: Array[float] = [-hz + col_w * 0.35, hz - col_w * 0.35]
	for ox in offs_x:
		for oz in offs_z:
			acc.facade.add_box(Vector3(ox, cy, oz), Vector3(col_w, h, col_w), col_trim)

	# Mid-wall buttresses on wide facades
	if hx * 2.0 >= 11.0:
		acc.facade.add_box(Vector3(0.0, cy, hz - col_w * 0.25), Vector3(col_w * 0.85, h, col_w * 0.75), col_trim)
		acc.facade.add_box(Vector3(0.0, cy, -hz + col_w * 0.25), Vector3(col_w * 0.85, h, col_w * 0.75), col_trim)
	if hz * 2.0 >= 11.0:
		acc.facade.add_box(Vector3(hx - col_w * 0.25, cy, 0.0), Vector3(col_w * 0.75, h, col_w * 0.85), col_trim)
		acc.facade.add_box(Vector3(-hx + col_w * 0.25, cy, 0.0), Vector3(col_w * 0.75, h, col_w * 0.85), col_trim)


static func add_windowed_tier(
	acc: BuildingMeshAccum,
	hx: float,
	hz: float,
	y0: float,
	y1: float,
	floor_h: float,
	col_wall: Color,
	col_trim: Color,
	seed_val: int
) -> void:
	var h: float = maxf(y1 - y0, 1.0)
	var recess: float = minf(0.18, minf(hx, hz) * 0.14)
	var core_hx: float = maxf(hx - recess, 0.4)
	var core_hz: float = maxf(hz - recess, 0.4)
	var cy: float = (y0 + y1) * 0.5

	# Structural wall core
	acc.facade.add_box(Vector3(0.0, cy, 0.0), Vector3(core_hx * 2.0, h, core_hz * 2.0), col_wall)

	# Physically recessed window bands per floor (inset slightly outside core so mullions frame them)
	var num_floors: int = maxi(1, int(floor(h / maxf(floor_h, 2.0))))
	var actual_fh: float = h / float(num_floors)
	var win_col := Color(0.95, 0.98, 1.0, 1.0)

	for f_idx in range(num_floors):
		var fy0: float = y0 + float(f_idx) * actual_fh
		var fy1: float = fy0 + actual_fh
		# Horizontal spandrel ledge protruding flush to outer footprint
		acc.facade.add_box(
			Vector3(0.0, fy0 + 0.22, 0.0),
			Vector3(hx * 2.0, 0.42, hz * 2.0),
			col_trim
		)

		var wy0: float = fy0 + 0.52
		var wy1: float = fy1 - 0.35
		if wy1 - wy0 < 0.8 or hx < 1.0 or hz < 1.0:
			continue

		var span_x: float = maxf(core_hx - 0.45, 0.3)
		var span_z: float = maxf(core_hz - 0.45, 0.3)
		var w_offset_z: float = core_hz + 0.03
		var w_offset_x: float = core_hx + 0.03

		# +Z and -Z recessed window strips
		acc.window.add_quad(
			Vector3(-span_x, wy1, w_offset_z),
			Vector3(span_x, wy1, w_offset_z),
			Vector3(span_x, wy0, w_offset_z),
			Vector3(-span_x, wy0, w_offset_z),
			Vector3.BACK,
			win_col
		)
		acc.window.add_quad(
			Vector3(span_x, wy1, -w_offset_z),
			Vector3(-span_x, wy1, -w_offset_z),
			Vector3(-span_x, wy0, -w_offset_z),
			Vector3(span_x, wy0, -w_offset_z),
			Vector3.FORWARD,
			win_col
		)
		# +X and -X recessed window strips
		acc.window.add_quad(
			Vector3(w_offset_x, wy1, span_z),
			Vector3(w_offset_x, wy1, -span_z),
			Vector3(w_offset_x, wy0, -span_z),
			Vector3(w_offset_x, wy0, span_z),
			Vector3.RIGHT,
			win_col
		)
		acc.window.add_quad(
			Vector3(-w_offset_x, wy1, -span_z),
			Vector3(-w_offset_x, wy1, span_z),
			Vector3(-w_offset_x, wy0, span_z),
			Vector3(-w_offset_x, wy0, -span_z),
			Vector3.LEFT,
			win_col
		)

		# Vertical mullions across wide spans
		var m_count_x: int = clampi(int(floor(span_x / 2.2)), 0, 4)
		for mx in range(1, m_count_x + 1):
			var px: float = lerpf(-span_x, span_x, float(mx) / float(m_count_x + 1))
			if (seed_val + mx) % 5 == 0 and m_count_x >= 2:
				continue
			acc.facade.add_box(Vector3(px, (wy0 + wy1) * 0.5, hx * 0.0 + hz - recess * 0.4), Vector3(0.24, wy1 - wy0, recess * 0.9), col_trim)
			acc.facade.add_box(Vector3(px, (wy0 + wy1) * 0.5, -hz + recess * 0.4), Vector3(0.24, wy1 - wy0, recess * 0.9), col_trim)


static func add_cornice(acc: BuildingMeshAccum, hx: float, hz: float, y0: float, h: float, overhang: float, col_trim: Color) -> void:
	acc.facade.add_box(
		Vector3(0.0, y0 + h * 0.5, 0.0),
		Vector3((hx + overhang) * 2.0, h, (hz + overhang) * 2.0),
		col_trim
	)


static func add_roof_details(
	acc: BuildingMeshAccum,
	hx: float,
	hz: float,
	roof_y: float,
	archetype: String,
	col_roof: Color,
	col_trim: Color,
	seed_val: int
) -> void:
	# Perimeter parapet walls
	var pw: float = 0.28
	var ph: float = 0.55 if archetype == "tower" else 0.40
	var py: float = roof_y + ph * 0.5
	acc.facade.add_box(Vector3(0.0, py, hz - pw * 0.5), Vector3(hx * 2.0, ph, pw), col_trim)
	acc.facade.add_box(Vector3(0.0, py, -hz + pw * 0.5), Vector3(hx * 2.0, ph, pw), col_trim)
	acc.facade.add_box(Vector3(hx - pw * 0.5, py, 0.0), Vector3(pw, ph, maxf(hz * 2.0 - pw * 2.0, 0.2)), col_trim)
	acc.facade.add_box(Vector3(-hx + pw * 0.5, py, 0.0), Vector3(pw, ph, maxf(hz * 2.0 - pw * 2.0, 0.2)), col_trim)

	# Rooftop HVAC / mechanical penthouse
	if hx >= 2.2 and hz >= 2.2:
		var box_w: float = clampf(hx * 0.45, 1.0, 4.2)
		var box_d: float = clampf(hz * 0.42, 1.0, 3.8)
		var box_h: float = 1.4 if archetype == "tower" else 0.95
		var off_x: float = ((seed_val % 3) - 1) * hx * 0.22
		var off_z: float = (((seed_val / 3) % 3) - 1) * hz * 0.22
		acc.facade.add_box(Vector3(off_x, roof_y + box_h * 0.5, off_z), Vector3(box_w, box_h, box_d), col_roof)

	# Secondary vent + antenna mast for taller structures
	if archetype == "tower" or archetype == "plaza_block" or (seed_val % 3 == 0 and hx >= 2.5):
		var ant_h: float = 4.2 if archetype == "tower" else 2.4
		var ax: float = -hx * 0.38
		var az: float = -hz * 0.38
		acc.facade.add_box(Vector3(ax, roof_y + ant_h * 0.5, az), Vector3(0.18, ant_h, 0.18), col_trim * 1.1)


static func add_neon_sign(acc: BuildingMeshAccum, hx: float, hz: float, y: float, archetype: String, seed_val: int) -> void:
	var neon_palette: Array[Color] = [
		Color(0.157, 0.878, 1.000, 1.0), # Cyan #28E0FF
		Color(1.000, 0.231, 0.604, 1.0), # Magenta #FF3B9A
		Color(1.000, 0.620, 0.239, 1.0), # Amber #FF9E3D
	]
	var ncol: Color = neon_palette[abs(seed_val) % neon_palette.size()]

	var bar_w: float = clampf(hx * 0.85, 1.2, 6.0)
	if archetype == "tower" and (seed_val % 2 == 0):
		# Vertical neon blade sign on corner
		var blade_h: float = clampf(y * 0.45, 2.2, 7.0)
		acc.neon.add_box(Vector3(hx + 0.16, y * 0.65, hz * 0.5), Vector3(0.14, blade_h, 0.48), ncol, true)
	else:
		# Horizontal fascia neon strip above podium/entrance
		acc.neon.add_box(Vector3(0.0, y, hz + 0.12), Vector3(bar_w, 0.34, 0.12), ncol, true)
		if hx * 2.0 >= 8.0:
			acc.neon.add_box(Vector3(hx + 0.12, y, 0.0), Vector3(0.12, 0.34, clampf(hz * 0.8, 1.2, 5.0)), ncol, true)


static func _add_octagonal_pipe(
	acc: SurfaceAccum,
	center: Vector3,
	length: float,
	radius: float,
	along_x: bool,
	col: Color
) -> void:
	var hl: float = length * 0.5
	var sides: int = 8
	for i in range(sides):
		var t0: float = TAU * float(i) / float(sides)
		var t1: float = TAU * float(i + 1) / float(sides)
		var c0: float = cos(t0) * radius
		var s0: float = sin(t0) * radius
		var c1: float = cos(t1) * radius
		var s1: float = sin(t1) * radius
		var mid_t: float = (t0 + t1) * 0.5
		if along_x:
			var n := Vector3(0.0, cos(mid_t), sin(mid_t)).normalized()
			var a := Vector3(center.x - hl, center.y + c0, center.z + s0)
			var b := Vector3(center.x + hl, center.y + c0, center.z + s0)
			var c := Vector3(center.x + hl, center.y + c1, center.z + s1)
			var d := Vector3(center.x - hl, center.y + c1, center.z + s1)
			acc.add_quad(a, b, c, d, n, col)
		else:
			var n := Vector3(cos(mid_t), sin(mid_t), 0.0).normalized()
			var a := Vector3(center.x + c0, center.y + s0, center.z - hl)
			var b := Vector3(center.x + c0, center.y + s0, center.z + hl)
			var c := Vector3(center.x + c1, center.y + s1, center.z + hl)
			var d := Vector3(center.x + c1, center.y + s1, center.z - hl)
			acc.add_quad(a, b, c, d, n, col)


static func add_bridge_structure(
	acc: BuildingMeshAccum,
	hx: float,
	hz: float,
	y0: float,
	y1: float,
	ground_y: float,
	col_wall: Color,
	col_trim: Color,
	bridge_axis: String = "",
	is_road_bridge: bool = false,
	abutment_neg: bool = false,
	abutment_pos: bool = false,
	shore_neg: bool = false,
	shore_pos: bool = false
) -> void:
	var deck_h: float = clampf(y1 - y0, 0.8, 2.4)
	var deck_cy: float = y0 + deck_h * 0.5
	var deck_top: float = y0 + deck_h
	var deck_col: Color = (col_wall * 0.85) if is_road_bridge else col_wall
	acc.facade.add_box(Vector3(0.0, deck_cy, 0.0), Vector3(hx * 2.0, deck_h, hz * 2.0), deck_col, true)
	acc.add_collision_box(Vector3(0.0, deck_cy, 0.0), Vector3(hx * 2.0, deck_h, hz * 2.0))

	# Guardrails, side concrete beams, corner posts & twin 8-sided industrial utility pipes
	# along the outer bridge sides.
	var rail_h: float = 0.72
	var col_pipe := Color(0.24, 0.28, 0.33, 1.0)
	var col_flange := col_trim * 0.88
	var beam_y: float = y0 + deck_h * 0.45
	var pipe_y: float = y0 + deck_h * 0.62
	var is_slice: bool = minf(hx, hz) <= 3.2 and maxf(hx, hz) >= minf(hx, hz) * 1.35
	var rails_on_z_sides: bool = (hz > hx) if is_slice else (hx >= hz)
	if bridge_axis == "x":
		rails_on_z_sides = true
	elif bridge_axis == "z":
		rails_on_z_sides = false

	# Automobile road surface, raised sidewalk curbs & dashed lane markings
	if is_road_bridge:
		var bridge_width: float = (hz * 2.0) if rails_on_z_sides else (hx * 2.0)
		var bridge_len: float = (hx * 2.0) if rails_on_z_sides else (hz * 2.0)
		var curb_w: float = clampf(bridge_width * 0.13, 0.65, 2.2)
		var road_w: float = maxf(bridge_width - curb_w * 2.0 - 0.5, 2.0)
		var col_asphalt := Color(0.11, 0.13, 0.16, 0.45)
		var col_curb := col_trim * 0.92
		var col_mark := Color(0.76, 0.80, 0.84, 0.72)
		var asphalt_y: float = deck_top + 0.03
		var curb_y: float = deck_top + 0.07
		var mark_y: float = deck_top + 0.064
		var step_len: float = 4.0
		var num_dashes: int = maxi(1, int(floor(bridge_len / step_len)))
		var dash_len: float = minf(2.1, bridge_len / float(num_dashes) * 0.55)

		if rails_on_z_sides:
			acc.facade.add_box(Vector3(0.0, asphalt_y, 0.0), Vector3(bridge_len, 0.06, road_w), col_asphalt)
			var curb_z: float = hz - 0.28 - curb_w * 0.5
			for sz_k in [-1.0, 1.0]:
				acc.facade.add_box(Vector3(0.0, curb_y, sz_k * curb_z), Vector3(bridge_len, 0.14, curb_w), col_curb)
			for di in range(num_dashes):
				var dx_pos: float = -hx + (float(di) + 0.5) * (bridge_len / float(num_dashes))
				acc.facade.add_box(Vector3(dx_pos, mark_y, 0.0), Vector3(dash_len, 0.008, 0.24), col_mark)
			if road_w >= 9.0:
				var edge_z: float = road_w * 0.5 - 0.65
				for sz_e in [-1.0, 1.0]:
					acc.facade.add_box(Vector3(0.0, mark_y, sz_e * edge_z), Vector3(bridge_len, 0.008, 0.20), col_mark * 0.88)
		else:
			acc.facade.add_box(Vector3(0.0, asphalt_y, 0.0), Vector3(road_w, 0.06, bridge_len), col_asphalt)
			var curb_x: float = hx - 0.28 - curb_w * 0.5
			for sx_k in [-1.0, 1.0]:
				acc.facade.add_box(Vector3(sx_k * curb_x, curb_y, 0.0), Vector3(curb_w, 0.14, bridge_len), col_curb)
			for di in range(num_dashes):
				var dz_pos: float = -hz + (float(di) + 0.5) * (bridge_len / float(num_dashes))
				acc.facade.add_box(Vector3(0.0, mark_y, dz_pos), Vector3(0.24, 0.008, dash_len), col_mark)
			if road_w >= 9.0:
				var edge_x: float = road_w * 0.5 - 0.65
				for sx_e in [-1.0, 1.0]:
					acc.facade.add_box(Vector3(sx_e * edge_x, mark_y, 0.0), Vector3(0.20, 0.008, bridge_len), col_mark * 0.88)
	elif minf(hx, hz) >= 2.5:
		var walk_col := Color(0.18, 0.21, 0.25, 0.45)
		var walk_y: float = deck_top + 0.02
		if rails_on_z_sides:
			acc.facade.add_box(Vector3(0.0, walk_y, 0.0), Vector3(hx * 2.0, 0.04, maxf(hz * 2.0 - 0.68, 1.2)), walk_col)
		else:
			acc.facade.add_box(Vector3(0.0, walk_y, 0.0), Vector3(maxf(hx * 2.0 - 0.68, 1.2), 0.04, hz * 2.0), walk_col)

	if rails_on_z_sides:
		acc.facade.add_box(Vector3(0.0, y0 + deck_h + rail_h * 0.5, hz - 0.18), Vector3(hx * 2.0, rail_h, 0.32), col_trim)
		acc.facade.add_box(Vector3(0.0, y0 + deck_h + rail_h * 0.5, -hz + 0.18), Vector3(hx * 2.0, rail_h, 0.32), col_trim)
		for sz_s in [-1.0, 1.0]:
			acc.facade.add_box(Vector3(0.0, beam_y, sz_s * (hz + 0.06)), Vector3(hx * 2.0, 0.55, 0.36), col_trim * 0.94)
			var pz_pipe: float = sz_s * (hz + 0.32)
			_add_octagonal_pipe(acc.facade, Vector3(0.0, pipe_y, pz_pipe), hx * 2.0, 0.22, true, col_pipe)
			_add_octagonal_pipe(acc.facade, Vector3(0.0, pipe_y - 0.50, pz_pipe), hx * 2.0, 0.18, true, col_pipe * 0.92)
			var bracket_xs: Array = [0.0] if is_slice else [-0.55, 0.0, 0.55]
			for b_t in bracket_xs:
				_add_octagonal_pipe(acc.facade, Vector3(hx * b_t, pipe_y, pz_pipe), 0.26, 0.30, true, col_flange)
				_add_octagonal_pipe(acc.facade, Vector3(hx * b_t, pipe_y - 0.50, pz_pipe), 0.24, 0.25, true, col_flange)
	else:
		acc.facade.add_box(Vector3(hx - 0.18, y0 + deck_h + rail_h * 0.5, 0.0), Vector3(0.32, rail_h, hz * 2.0), col_trim)
		acc.facade.add_box(Vector3(-hx + 0.18, y0 + deck_h + rail_h * 0.5, 0.0), Vector3(0.32, rail_h, hz * 2.0), col_trim)
		for sx_s in [-1.0, 1.0]:
			acc.facade.add_box(Vector3(sx_s * (hx + 0.06), beam_y, 0.0), Vector3(0.36, 0.55, hz * 2.0), col_trim * 0.94)
			var px_pipe: float = sx_s * (hx + 0.32)
			_add_octagonal_pipe(acc.facade, Vector3(px_pipe, pipe_y, 0.0), hz * 2.0, 0.22, false, col_pipe)
			_add_octagonal_pipe(acc.facade, Vector3(px_pipe, pipe_y - 0.50, 0.0), hz * 2.0, 0.18, false, col_pipe * 0.92)
			var bracket_zs: Array = [0.0] if is_slice else [-0.55, 0.0, 0.55]
			for b_t in bracket_zs:
				_add_octagonal_pipe(acc.facade, Vector3(px_pipe, pipe_y, hz * b_t), 0.26, 0.30, false, col_flange)
				_add_octagonal_pipe(acc.facade, Vector3(px_pipe, pipe_y - 0.50, hz * b_t), 0.24, 0.25, false, col_flange)

	# Outer parapet posts
	if is_slice:
		if rails_on_z_sides:
			for sz_c in [-1.0, 1.0]:
				acc.facade.add_box(
					Vector3(0.0, y0 + deck_h + rail_h * 0.62, sz_c * (hz - 0.22)),
					Vector3(0.50, rail_h * 1.28, 0.50),
					col_trim * 1.05
				)
		else:
			for sx_c in [-1.0, 1.0]:
				acc.facade.add_box(
					Vector3(sx_c * (hx - 0.22), y0 + deck_h + rail_h * 0.62, 0.0),
					Vector3(0.50, rail_h * 1.28, 0.50),
					col_trim * 1.05
				)
	else:
		for sx_c in [-1.0, 1.0]:
			for sz_c in [-1.0, 1.0]:
				acc.facade.add_box(
					Vector3(sx_c * (hx - 0.22), y0 + deck_h + rail_h * 0.62, sz_c * (hz - 0.22)),
					Vector3(0.48, rail_h * 1.28, 0.48),
					col_trim * 1.05
				)

	# Heavy bank anchor pedestals (тумбы) & full-depth shore supports (опоры у берегов) on each canal bank
	if abutment_neg or abutment_pos:
		var ped_w: float = 1.65 if is_road_bridge else 1.25
		var ped_top: float = deck_top + rail_h + 0.72
		var ped_bot: float = minf(ground_y - 8.5, y0 - 7.5)
		var ped_h: float = ped_top - ped_bot
		var ped_cy: float = ped_bot + ped_h * 0.5
		var pier_shaft_h: float = maxf(y0 - ped_bot, 1.0)
		var pier_shaft_cy: float = ped_bot + pier_shaft_h * 0.5
		var col_ped_shaft: Color = col_wall * 0.62
		var col_ped_upper: Color = col_wall * 0.68
		var col_shore_pier: Color = col_wall * 0.56
		var col_ped_cap: Color = col_trim * 1.15
		var col_corbel: Color = col_trim * 0.84
		var col_beacon: Color = Color(0.95, 0.70, 0.30, 1.0) if is_road_bridge else Color(0.157, 0.878, 1.0, 1.0)
		var shore_off: float = 0.25 if is_road_bridge else 0.75
		var shore_w: float = ped_w + 0.42
		var shore_top: float = deck_top + rail_h + (1.45 if is_road_bridge else 1.15)
		var shore_upper_h: float = shore_top - y0
		var shore_upper_cy: float = y0 + shore_upper_h * 0.5
		var shore_full_h: float = shore_top - ped_bot
		var shore_full_cy: float = ped_bot + shore_full_h * 0.5
		var collar_y: float = deck_top + rail_h + 0.12
		var ped_ends: Array[float] = []
		if abutment_neg:
			ped_ends.append(-1.0)
		if abutment_pos:
			ped_ends.append(1.0)
		for end_s in ped_ends:
			var is_shore: bool = (end_s < 0.0 and shore_neg) or (end_s > 0.0 and shore_pos)
			if rails_on_z_sides:
				if is_shore:
					var pier_x: float = end_s * (hx + shore_off)
					acc.facade.add_box(Vector3(pier_x, y0 - 0.80, 0.0), Vector3(1.10, 1.60, hz * 2.0 + 0.30), col_corbel)
					acc.facade.add_box(Vector3(pier_x + end_s * 0.30, y0 - 0.45, 0.0), Vector3(1.65, 0.90, hz * 1.85), col_ped_shaft)
					for sz_a in [-1.0, 1.0]:
						var pz_a: float = sz_a * (hz + 0.06)
						acc.facade.add_box(Vector3(pier_x, pier_shaft_cy, pz_a), Vector3(shore_w, pier_shaft_h, shore_w), col_shore_pier)
						acc.facade.add_box(Vector3(pier_x + end_s * 0.45, y0 - 0.675, pz_a), Vector3(1.65, 1.35, ped_w + 0.32), col_corbel)
						acc.facade.add_box(Vector3(pier_x, shore_upper_cy, pz_a), Vector3(shore_w, shore_upper_h, shore_w), col_ped_upper)
						acc.facade.add_box(Vector3(pier_x, collar_y, pz_a), Vector3(shore_w + 0.16, 0.26, shore_w + 0.16), col_trim)
						acc.facade.add_box(Vector3(pier_x, shore_top + 0.15, pz_a), Vector3(shore_w + 0.34, 0.30, shore_w + 0.34), col_ped_cap)
						acc.facade.add_box(Vector3(pier_x, shore_top + 0.39, pz_a), Vector3(0.68, 0.18, 0.68), col_trim * 0.78)
						acc.neon.add_box(Vector3(pier_x, shore_top + 0.62, pz_a), Vector3(0.52, 0.28, 0.52), col_beacon, true)
						acc.add_collision_box(Vector3(pier_x, shore_full_cy, pz_a), Vector3(shore_w, shore_full_h, shore_w))
				else:
					var px_a: float = end_s * maxf(hx - ped_w * 0.48, 0.2)
					for sz_a in [-1.0, 1.0]:
						var pz_a: float = sz_a * (hz + 0.06)
						acc.facade.add_box(Vector3(px_a, ped_cy, pz_a), Vector3(ped_w, ped_h, ped_w), col_ped_shaft)
						acc.facade.add_box(Vector3(px_a, ped_top + 0.11, pz_a), Vector3(ped_w + 0.22, 0.22, ped_w + 0.22), col_ped_cap)
						acc.add_collision_box(Vector3(px_a, ped_cy, pz_a), Vector3(ped_w, ped_h, ped_w))
						acc.neon.add_box(Vector3(px_a, ped_top + 0.28, pz_a), Vector3(0.46, 0.14, 0.46), col_beacon, true)
			else:
				if is_shore:
					var pier_z: float = end_s * (hz + shore_off)
					acc.facade.add_box(Vector3(0.0, y0 - 0.80, pier_z), Vector3(hx * 2.0 + 0.30, 1.60, 1.10), col_corbel)
					acc.facade.add_box(Vector3(0.0, y0 - 0.45, pier_z + end_s * 0.30), Vector3(hx * 1.85, 0.90, 1.65), col_ped_shaft)
					for sx_a in [-1.0, 1.0]:
						var px_a: float = sx_a * (hx + 0.06)
						acc.facade.add_box(Vector3(px_a, pier_shaft_cy, pier_z), Vector3(shore_w, pier_shaft_h, shore_w), col_shore_pier)
						acc.facade.add_box(Vector3(px_a, y0 - 0.675, pier_z + end_s * 0.45), Vector3(ped_w + 0.32, 1.35, 1.65), col_corbel)
						acc.facade.add_box(Vector3(px_a, shore_upper_cy, pier_z), Vector3(shore_w, shore_upper_h, shore_w), col_ped_upper)
						acc.facade.add_box(Vector3(px_a, collar_y, pier_z), Vector3(shore_w + 0.16, 0.26, shore_w + 0.16), col_trim)
						acc.facade.add_box(Vector3(px_a, shore_top + 0.15, pier_z), Vector3(shore_w + 0.34, 0.30, shore_w + 0.34), col_ped_cap)
						acc.facade.add_box(Vector3(px_a, shore_top + 0.39, pier_z), Vector3(0.68, 0.18, 0.68), col_trim * 0.78)
						acc.neon.add_box(Vector3(px_a, shore_top + 0.62, pier_z), Vector3(0.52, 0.28, 0.52), col_beacon, true)
						acc.add_collision_box(Vector3(px_a, shore_full_cy, pier_z), Vector3(shore_w, shore_full_h, shore_w))
				else:
					var pz_a: float = end_s * maxf(hz - ped_w * 0.48, 0.2)
					for sx_a in [-1.0, 1.0]:
						var px_a: float = sx_a * (hx + 0.06)
						acc.facade.add_box(Vector3(px_a, ped_cy, pz_a), Vector3(ped_w, ped_h, ped_w), col_ped_shaft)
						acc.facade.add_box(Vector3(px_a, ped_top + 0.11, pz_a), Vector3(ped_w + 0.22, 0.22, ped_w + 0.22), col_ped_cap)
						acc.add_collision_box(Vector3(px_a, ped_cy, pz_a), Vector3(ped_w, ped_h, ped_w))
						acc.neon.add_box(Vector3(px_a, ped_top + 0.28, pz_a), Vector3(0.46, 0.14, 0.46), col_beacon, true)


static func add_ad_arch_structure(
	acc: BuildingMeshAccum,
	hx: float,
	hz: float,
	y0: float,
	y1: float,
	ground_y: float,
	col_wall: Color,
	col_trim: Color,
	bridge_axis: String,
	abutment_neg: bool,
	abutment_pos: bool,
	seed_val: int
) -> void:
	var span_along_x: bool = (bridge_axis == "x") if bridge_axis != "" else (hx >= hz)
	var beam_y0: float = maxf(y0, 4.4)
	var beam_h: float = clampf(y1 - y0, 1.8, 3.2)
	var beam_y1: float = beam_y0 + beam_h
	var beam_cy: float = beam_y0 + beam_h * 0.5
	var col_frame: Color = col_wall * 0.68

	var ad_colors: Array[Color] = [
		Color(0.157, 0.878, 1.000, 1.0),
		Color(1.000, 0.231, 0.604, 1.0),
		Color(1.000, 0.680, 0.240, 1.0),
	]
	var ad_col: Color = ad_colors[seed_val % ad_colors.size()]

	if span_along_x:
		var beam_d: float = clampf(hz * 2.0, 0.95, 1.65)
		var beam_sz := Vector3(hx * 2.0, beam_h, beam_d)
		acc.facade.add_box(Vector3(0.0, beam_cy, 0.0), beam_sz, col_frame, true)
		acc.facade.add_box(Vector3(0.0, beam_y1 + 0.14, 0.0), Vector3(hx * 2.0 + 0.24, 0.28, beam_d + 0.24), col_trim)
		acc.facade.add_box(Vector3(0.0, beam_y0 - 0.10, 0.0), Vector3(hx * 2.0 + 0.16, 0.20, beam_d + 0.16), col_trim * 0.88, true)
		acc.add_collision_box(Vector3(0.0, beam_cy, 0.0), beam_sz)

		var screen_w: float = maxf(hx * 2.0 - 1.4, 1.2)
		var screen_h: float = maxf(beam_h - 0.52, 0.8)
		for sz_face in [-1.0, 1.0]:
			acc.neon.add_box(Vector3(0.0, beam_cy, sz_face * (beam_d * 0.5 + 0.04)), Vector3(screen_w, screen_h, 0.12), ad_col, true)
	else:
		var beam_d: float = clampf(hx * 2.0, 0.95, 1.65)
		var beam_sz := Vector3(beam_d, beam_h, hz * 2.0)
		acc.facade.add_box(Vector3(0.0, beam_cy, 0.0), beam_sz, col_frame, true)
		acc.facade.add_box(Vector3(0.0, beam_y1 + 0.14, 0.0), Vector3(beam_d + 0.24, 0.28, hz * 2.0 + 0.24), col_trim)
		acc.facade.add_box(Vector3(0.0, beam_y0 - 0.10, 0.0), Vector3(beam_d + 0.16, 0.20, hz * 2.0 + 0.16), col_trim * 0.88, true)
		acc.add_collision_box(Vector3(0.0, beam_cy, 0.0), beam_sz)

		var screen_len: float = maxf(hz * 2.0 - 1.4, 1.2)
		var screen_h: float = maxf(beam_h - 0.52, 0.8)
		for sx_face in [-1.0, 1.0]:
			acc.neon.add_box(Vector3(sx_face * (beam_d * 0.5 + 0.04), beam_cy, 0.0), Vector3(0.12, screen_h, screen_len), ad_col, true)

	# Pi-shaped side support legs ONLY at the outer span ends (no center pillar obstructing the road)
	var leg_w: float = 0.95
	var leg_d: float = clampf(minf(hx, hz) * 1.4, 0.95, 1.65)
	var leg_y0: float = ground_y - 0.5
	var leg_h: float = maxf(beam_y0 - leg_y0, 1.0)
	var leg_cy: float = leg_y0 + leg_h * 0.5
	var leg_ends: Array[float] = []
	if abutment_neg:
		leg_ends.append(-1.0)
	if abutment_pos:
		leg_ends.append(1.0)
	for end_s in leg_ends:
		if span_along_x:
			var lx: float = end_s * maxf(hx - leg_w * 0.5, 0.4)
			acc.facade.add_box(Vector3(lx, leg_cy, 0.0), Vector3(leg_w, leg_h, leg_d), col_wall * 0.80)
			acc.facade.add_box(Vector3(lx, leg_y0 + 0.55, 0.0), Vector3(leg_w + 0.24, 1.10, leg_d + 0.24), col_trim * 0.92)
			acc.add_collision_box(Vector3(lx, leg_cy, 0.0), Vector3(leg_w, leg_h, leg_d))
		else:
			var lz: float = end_s * maxf(hz - leg_w * 0.5, 0.4)
			acc.facade.add_box(Vector3(0.0, leg_cy, lz), Vector3(leg_d, leg_h, leg_w), col_wall * 0.80)
			acc.facade.add_box(Vector3(0.0, leg_y0 + 0.55, lz), Vector3(leg_d + 0.24, 1.10, leg_w + 0.24), col_trim * 0.92)
			acc.add_collision_box(Vector3(0.0, leg_cy, lz), Vector3(leg_d, leg_h, leg_w))


static func _add_sloped_parapet_wall(
	acc: SurfaceAccum,
	along_x: bool,
	u0: float,
	u1: float,
	v0: float,
	v1: float,
	yb0: float,
	yb1: float,
	yt0: float,
	yt1: float,
	col: Color
) -> void:
	var du: float = u1 - u0
	var dt: float = yt1 - yt0
	if along_x:
		var n_top := Vector3(-dt, du, 0.0).normalized()
		acc.add_quad(Vector3(u0, yt0, v0), Vector3(u1, yt1, v0), Vector3(u1, yt1, v1), Vector3(u0, yt0, v1), n_top, col)
		acc.add_quad(Vector3(u0, yt0, v1), Vector3(u1, yt1, v1), Vector3(u1, yb1, v1), Vector3(u0, yb0, v1), Vector3.BACK, col)
		acc.add_quad(Vector3(u1, yt1, v0), Vector3(u0, yt0, v0), Vector3(u0, yb0, v0), Vector3(u1, yb1, v0), Vector3.FORWARD, col)
		acc.add_quad(Vector3(u1, yt1, v1), Vector3(u1, yt1, v0), Vector3(u1, yb1, v0), Vector3(u1, yb1, v1), Vector3.RIGHT, col)
		acc.add_quad(Vector3(u0, yt0, v0), Vector3(u0, yt0, v1), Vector3(u0, yb0, v1), Vector3(u0, yb0, v0), Vector3.LEFT, col)
	else:
		var n_top := Vector3(0.0, du, -dt).normalized()
		acc.add_quad(Vector3(v0, yt0, u0), Vector3(v1, yt0, u0), Vector3(v1, yt1, u1), Vector3(v0, yt1, u1), n_top, col)
		acc.add_quad(Vector3(v1, yt1, u1), Vector3(v1, yt0, u0), Vector3(v1, yb0, u0), Vector3(v1, yb1, u1), Vector3.RIGHT, col)
		acc.add_quad(Vector3(v0, yt0, u0), Vector3(v0, yt1, u1), Vector3(v0, yb1, u1), Vector3(v0, yb0, u0), Vector3.LEFT, col)
		acc.add_quad(Vector3(v0, yt1, u1), Vector3(v1, yt1, u1), Vector3(v1, yb1, u1), Vector3(v0, yb1, u1), Vector3.BACK, col)
		acc.add_quad(Vector3(v1, yt0, u0), Vector3(v0, yt0, u0), Vector3(v0, yb0, u0), Vector3(v1, yb0, u0), Vector3.FORWARD, col)


static func add_bridge_ramp_structure(
	acc: BuildingMeshAccum,
	hx: float,
	hz: float,
	y_bottom: float,
	y_top: float,
	col_wall: Color,
	col_trim: Color,
	ramp_up_dir: String = "+z"
) -> void:
	var rise: float = maxf(y_top - y_bottom, 1.0)
	var num_steps: int = clampi(int(round(rise / 0.32)), 8, 22)
	var along_x: bool = (ramp_up_dir == "+x" or ramp_up_dir == "-x")
	var sign_dir: float = 1.0 if (ramp_up_dir == "+x" or ramp_up_dir == "+z") else -1.0
	var half_span: float = hx if along_x else hz
	var half_w: float = hz if along_x else hx
	var span_len: float = half_span * 2.0
	var stair_w: float = maxf(half_w * 2.0 - 0.68, 1.2)
	var step_len: float = span_len / float(num_steps)
	var col_tread := Color(0.18, 0.21, 0.25, 0.45)
	var col_neon := Color(0.157, 0.878, 1.000, 1.0)
	var rail_h: float = 0.72

	# Stepped concrete staircase + non-slip treads
	for i in range(num_steps):
		var frac_top: float = float(i + 1) / float(num_steps)
		var sy_top: float = lerpf(y_bottom, y_top, frac_top)
		var step_h: float = maxf(sy_top - y_bottom, 0.12)
		var step_cy: float = y_bottom + step_h * 0.5
		var u_c: float = sign_dir * (-half_span + (float(i) + 0.5) * step_len)

		if along_x:
			acc.facade.add_box(Vector3(u_c, step_cy, 0.0), Vector3(step_len + 0.02, step_h, stair_w), col_wall)
			acc.facade.add_box(Vector3(u_c, sy_top + 0.02, 0.0), Vector3(step_len + 0.02, 0.04, stair_w), col_tread)
		else:
			acc.facade.add_box(Vector3(0.0, step_cy, u_c), Vector3(stair_w, step_h, step_len + 0.02), col_wall)
			acc.facade.add_box(Vector3(0.0, sy_top + 0.02, u_c), Vector3(stair_w, 0.04, step_len + 0.02), col_tread)

	# Smooth sloped side balustrade parapet walls (no sawtooth edge artifacts)
	var y_neg: float = y_top if sign_dir < 0.0 else y_bottom
	var y_pos: float = y_bottom if sign_dir < 0.0 else y_top
	for s_side in [-1.0, 1.0]:
		var vc: float = s_side * (half_w - 0.17)
		_add_sloped_parapet_wall(
			acc.facade,
			along_x,
			-half_span,
			half_span,
			vc - 0.16,
			vc + 0.16,
			y_bottom,
			y_bottom,
			y_neg + rail_h,
			y_pos + rail_h,
			col_trim
		)

	# Ground entrance bollards with subtle cyan accent strips so bridge access is clearly visible
	var u_entry: float = -sign_dir * (half_span - 0.28)
	var b_cy: float = y_bottom + 0.55
	if along_x:
		for sz_b in [-1.0, 1.0]:
			acc.facade.add_box(Vector3(u_entry, b_cy, sz_b * (half_w - 0.20)), Vector3(0.46, 1.10, 0.46), col_trim * 1.08)
			acc.neon.add_box(Vector3(u_entry, y_bottom + 0.92, sz_b * (half_w - 0.20)), Vector3(0.50, 0.18, 0.50), col_neon, true)
		for sz_r in [-1.0, 1.0]:
			acc.add_collision_box(Vector3(0.0, y_bottom + (rise + rail_h) * 0.5, sz_r * (half_w - 0.17)), Vector3(span_len, rise + rail_h, 0.32))
	else:
		for sx_b in [-1.0, 1.0]:
			acc.facade.add_box(Vector3(sx_b * (half_w - 0.20), b_cy, u_entry), Vector3(0.46, 1.10, 0.46), col_trim * 1.08)
			acc.neon.add_box(Vector3(sx_b * (half_w - 0.20), y_bottom + 0.92, u_entry), Vector3(0.50, 0.18, 0.50), col_neon, true)
		for sx_r in [-1.0, 1.0]:
			acc.add_collision_box(Vector3(sx_r * (half_w - 0.17), y_bottom + (rise + rail_h) * 0.5, 0.0), Vector3(0.32, rise + rail_h, span_len))

	# Smooth sloped walkable collision surface from ground entrance to upper bridge deck
	var iw: float = stair_w * 0.5
	var y_top_surface: float = y_top + 0.03
	var qa: Vector3
	var qb: Vector3
	var qc: Vector3
	var qd: Vector3
	if ramp_up_dir == "+z":
		qa = Vector3(-iw, y_bottom, -hz)
		qb = Vector3(iw, y_bottom, -hz)
		qc = Vector3(iw, y_top_surface, hz)
		qd = Vector3(-iw, y_top_surface, hz)
	elif ramp_up_dir == "-z":
		qa = Vector3(-iw, y_top_surface, -hz)
		qb = Vector3(iw, y_top_surface, -hz)
		qc = Vector3(iw, y_bottom, hz)
		qd = Vector3(-iw, y_bottom, hz)
	elif ramp_up_dir == "+x":
		qa = Vector3(-hx, y_bottom, -iw)
		qb = Vector3(hx, y_top_surface, -iw)
		qc = Vector3(hx, y_top_surface, iw)
		qd = Vector3(-hx, y_bottom, iw)
	else:
		qa = Vector3(-hx, y_top_surface, -iw)
		qb = Vector3(hx, y_bottom, -iw)
		qc = Vector3(hx, y_bottom, iw)
		qd = Vector3(-hx, y_top_surface, iw)
	acc.col_faces.append(qa)
	acc.col_faces.append(qb)
	acc.col_faces.append(qc)
	acc.col_faces.append(qa)
	acc.col_faces.append(qc)
	acc.col_faces.append(qd)


static func add_gate_arch_structure(
	acc: BuildingMeshAccum,
	hx: float,
	hz: float,
	ground_y: float,
	_top_world_y: float,
	col_wall: Color,
	col_trim: Color,
	_seed_val: int
) -> void:
	var y_street: float = 0.22 - ground_y
	var passage_half_w: float = minf(hx * 0.56, 10.1)
	var slab_h: float = 1.15
	var deck_cy: float = y_street - slab_h * 0.5

	# Structural roadway deck bridging the sunken pit seamlessly from Bridge West (N-S travel along Z)
	acc.facade.add_box(Vector3(0.0, deck_cy, 0.0), Vector3(passage_half_w * 2.0, slab_h, hz * 2.0), col_wall * 0.85, true)
	acc.add_collision_box(Vector3(0.0, deck_cy, 0.0), Vector3(passage_half_w * 2.0, slab_h, hz * 2.0))

	# Dark wet asphalt roadway, raised concrete curbs & N-S dashed lane markings
	var curb_w: float = clampf((passage_half_w * 2.0) * 0.13, 0.65, 2.2)
	var road_w: float = maxf(passage_half_w * 2.0 - curb_w * 2.0 - 0.5, 2.0)
	var col_asphalt := Color(0.11, 0.13, 0.16, 0.45)
	var col_curb := col_trim * 0.92
	var col_mark := Color(0.76, 0.80, 0.84, 0.72)
	acc.facade.add_box(Vector3(0.0, y_street + 0.03, 0.0), Vector3(road_w, 0.06, hz * 2.0), col_asphalt)
	var curb_x: float = passage_half_w - 0.28 - curb_w * 0.5
	for sx_k in [-1.0, 1.0]:
		acc.facade.add_box(Vector3(sx_k * curb_x, y_street + 0.07, 0.0), Vector3(curb_w, 0.14, hz * 2.0), col_curb)
		# Low concrete side parapets framing the roadway approaches
		acc.facade.add_box(Vector3(sx_k * (passage_half_w - 0.20), y_street + 0.44, 0.0), Vector3(0.46, 0.88, hz * 2.0), col_wall * 0.90)
		acc.facade.add_box(Vector3(sx_k * (passage_half_w - 0.20), y_street + 0.91, 0.0), Vector3(0.54, 0.12, hz * 2.0), col_trim)
	var num_dashes: int = maxi(1, int(floor((hz * 2.0) / 4.0)))
	var dash_len: float = minf(2.1, (hz * 2.0) / float(num_dashes) * 0.55)
	for di in range(num_dashes):
		var dz_pos: float = -hz + (float(di) + 0.5) * ((hz * 2.0) / float(num_dashes))
		acc.facade.add_box(Vector3(0.0, y_street + 0.064, dz_pos), Vector3(0.24, 0.008, dash_len), col_mark)
	if road_w >= 9.0:
		var edge_x: float = road_w * 0.5 - 0.65
		for sx_e in [-1.0, 1.0]:
			acc.facade.add_box(Vector3(sx_e * edge_x, y_street + 0.064, 0.0), Vector3(0.20, 0.008, hz * 2.0), col_mark * 0.88)

	# Align gatehouse piers, barrier leaf, slot & wing walls collinearly with the north perimeter fence line
	var z_gate: float = minf(2.0, maxf(hz - 2.0, 0.0))

	# Two sturdy tall concrete gate piers with warm amber beacons (concept-city tactical-gates.jpeg)
	var pier_w: float = clampf(hx - passage_half_w, 2.0, 2.75)
	var pier_d: float = 2.30
	var pier_base_y: float = minf(0.0, y_street - 2.0)
	var pier_top_y: float = y_street + 6.50
	var pier_h: float = maxf(pier_top_y - pier_base_y, 7.0)
	var pier_cy: float = pier_base_y + pier_h * 0.5
	var col_amber := Color(1.000, 0.650, 0.180, 1.0)
	for sx_t in [-1.0, 1.0]:
		var px: float = sx_t * (passage_half_w + pier_w * 0.5)
		acc.facade.add_box(Vector3(px, pier_base_y + 0.625, z_gate), Vector3(pier_w + 0.32, 1.25, pier_d + 0.32), col_trim * 0.90, true)
		acc.facade.add_box(Vector3(px, pier_cy, z_gate), Vector3(pier_w, pier_h, pier_d), col_wall * 0.78, true)
		acc.facade.add_box(Vector3(px, pier_top_y + 0.18, z_gate), Vector3(pier_w + 0.36, 0.36, pier_d + 0.36), col_trim * 1.12, true)
		acc.facade.add_box(Vector3(px, pier_top_y + 0.45, z_gate), Vector3(0.78, 0.22, 0.78), col_trim * 0.75)
		acc.neon.add_box(Vector3(px, pier_top_y + 0.74, z_gate), Vector3(0.60, 0.38, 0.60), col_amber, true)
		acc.add_collision_box(Vector3(px, pier_cy, z_gate), Vector3(pier_w, pier_h, pier_d))

	# Concrete perimeter wing walls joining each gate pier seamlessly into the surrounding perimeter fence
	var pier_outer_x: float = passage_half_w + pier_w
	var wing_outer_x: float = hx + 1.25
	if wing_outer_x > pier_outer_x + 0.1:
		var wing_len: float = wing_outer_x - pier_outer_x
		var wing_cx: float = (pier_outer_x + wing_outer_x) * 0.5
		var y_wing0: float = y_street - 0.22
		var col_fence_steel := Color(0.18, 0.21, 0.26, 1.0)
		for sx_w in [-1.0, 1.0]:
			var wx: float = sx_w * wing_cx
			acc.facade.add_box(Vector3(wx, y_wing0 + 0.55, z_gate), Vector3(wing_len, 1.10, 0.78), col_wall * 0.78)
			acc.facade.add_box(Vector3(wx, y_wing0 + 2.85, z_gate), Vector3(wing_len, 5.70, 0.62), col_wall * 0.90)
			acc.facade.add_box(Vector3(wx, y_wing0 + 5.82, z_gate), Vector3(wing_len + 0.08, 0.24, 0.76), col_trim)
			acc.facade.add_box(Vector3(wx, y_wing0 + 6.24, z_gate), Vector3(wing_len, 0.12, 0.12), col_fence_steel)
			acc.add_collision_box(Vector3(wx, y_wing0 + 3.10, z_gate), Vector3(wing_len, 6.20, 0.80))

	# Recessed floor slot showing where the armored barrier gate retracts underground
	var col_slot := Color(0.05, 0.06, 0.08, 0.85)
	acc.facade.add_box(Vector3(0.0, y_street + 0.066, z_gate), Vector3(road_w, 0.016, 0.58), col_slot)

	# Tall armored steel barrier gate leaf spanning between the piers (non-colliding for NavMesh passability)
	var leaf_w: float = passage_half_w * 2.0
	var leaf_h: float = 4.90
	var leaf_t: float = 0.40
	var leaf_y0: float = y_street + 0.08
	var leaf_cy: float = leaf_y0 + leaf_h * 0.5
	var col_steel := Color(0.22, 0.25, 0.29, 1.0)
	var col_frame := Color(0.14, 0.16, 0.20, 1.0)
	acc.facade.add_box(Vector3(0.0, leaf_cy, z_gate), Vector3(leaf_w, leaf_h, leaf_t), col_steel)
	acc.facade.add_box(Vector3(0.0, leaf_y0 + leaf_h - 0.14, z_gate), Vector3(leaf_w + 0.08, 0.28, 0.48), col_frame)
	acc.facade.add_box(Vector3(0.0, leaf_y0 + 0.14, z_gate), Vector3(leaf_w + 0.08, 0.28, 0.48), col_frame)
	acc.facade.add_box(Vector3(0.0, leaf_y0 + 1.84, z_gate), Vector3(leaf_w + 0.06, 0.18, 0.46), col_frame)
	acc.facade.add_box(Vector3(0.0, leaf_y0 + 3.42, z_gate), Vector3(leaf_w + 0.06, 0.18, 0.46), col_frame)

	# Vertical steel structural I-beam ribs spaced evenly across the barrier leaf
	var num_ribs: int = 7
	for ri in range(num_ribs):
		var rx: float = lerpf(-passage_half_w + 0.25, passage_half_w - 0.25, float(ri) / float(num_ribs - 1))
		acc.facade.add_box(Vector3(rx, leaf_cy, z_gate), Vector3(0.22, leaf_h, 0.48), col_frame)

	# Diagonal yellow/black hazard stripe band along lower 1.52m on both +Z and -Z gate faces
	var col_hazard_y := Color(0.90, 0.68, 0.14, 1.0)
	var col_hazard_k := Color(0.08, 0.09, 0.11, 1.0)
	var stripe_y_bot: float = y_street + 0.24
	var stripe_y_top: float = y_street + 1.76
	var slant_x: float = 1.10
	var step_x: float = 1.25
	var z_front: float = z_gate + 0.215
	var z_back: float = z_gate - 0.215
	var half_span_x: float = passage_half_w - 0.15
	var x_cursor: float = -half_span_x - slant_x
	var s_idx: int = 0
	while x_cursor < half_span_x:
		var xb0: float = clampf(x_cursor, -half_span_x, half_span_x)
		var xb1: float = clampf(x_cursor + step_x, -half_span_x, half_span_x)
		var xt0: float = clampf(x_cursor + slant_x, -half_span_x, half_span_x)
		var xt1: float = clampf(x_cursor + slant_x + step_x, -half_span_x, half_span_x)
		if xb1 > xb0 + 0.04 and xt1 > xt0 + 0.04:
			var sc: Color = col_hazard_y if (s_idx % 2 == 0) else col_hazard_k
			acc.facade.add_quad(
				Vector3(xt0, stripe_y_top, z_front),
				Vector3(xt1, stripe_y_top, z_front),
				Vector3(xb1, stripe_y_bot, z_front),
				Vector3(xb0, stripe_y_bot, z_front),
				Vector3.BACK,
				sc
			)
			acc.facade.add_quad(
				Vector3(xt1, stripe_y_top, z_back),
				Vector3(xt0, stripe_y_top, z_back),
				Vector3(xb0, stripe_y_bot, z_back),
				Vector3(xb1, stripe_y_bot, z_back),
				Vector3.FORWARD,
				sc
			)
		x_cursor += step_x
		s_idx += 1


static func add_kiosk_structure(
	acc: BuildingMeshAccum,
	hx: float,
	hz: float,
	y0: float,
	y1: float,
	col_wall: Color,
	col_trim: Color,
	seed_val: int
) -> void:
	var h: float = maxf(y1 - y0, 1.8)
	var cy: float = y0 + h * 0.5
	acc.facade.add_box(Vector3(0.0, cy, 0.0), Vector3(hx * 1.75, h, hz * 1.75), col_wall)
	# Cantilevered canopy roof
	acc.facade.add_box(Vector3(0.0, y1 - 0.15, 0.0), Vector3(hx * 2.15, 0.34, hz * 2.15), col_trim)
	if seed_val % 2 == 0:
		add_neon_sign(acc, hx * 0.88, hz * 0.88, y1 - 0.52, "kiosk_or_prop", seed_val)
