extends RefCounted

const Lib = preload("res://scripts/modular_building_library.gd")


static func generate_from_footprint(fp: Dictionary) -> Dictionary:
	var center: Vector3 = fp.get("center", Vector3.ZERO)
	var bmin: Vector3 = fp.get("bounds_min", Vector3.ZERO)
	var bmax: Vector3 = fp.get("bounds_max", Vector3(4.0, 6.0, 4.0))
	var size: Vector3 = fp.get("size", Vector3(4.0, 6.0, 4.0))
	var ground_y: float = float(fp.get("ground_y", 0.0))
	var archetype: String = str(fp.get("archetype", "low_building"))
	var obj_idx: int = int(fp.get("object_index", 0))

	var sx: float = maxf(size.x, 1.8)
	var sz: float = maxf(size.z, 1.8)
	var hx: float = sx * 0.5
	var hz: float = sz * 0.5

	var world_pos := Vector3(center.x, ground_y, center.z)
	var seed_val: int = absi(obj_idx * 73856093 ^ int(round(center.x * 19.0)) ^ int(round(center.z * 83.0)))

	# Neo Cyberpunk brutalist palette variations (cool slate & concrete)
	var wall_palette: Array[Color] = [
		Color(0.35, 0.39, 0.45, 1.0),
		Color(0.40, 0.44, 0.50, 1.0),
		Color(0.45, 0.49, 0.55, 1.0),
		Color(0.31, 0.35, 0.41, 1.0),
	]
	var col_wall: Color = wall_palette[seed_val % wall_palette.size()]
	var col_trim: Color = col_wall * 1.20
	var col_plinth: Color = col_wall * 0.78
	var col_roof: Color = col_wall * 0.94

	var acc := Lib.BuildingMeshAccum.new()

	if archetype == "bridge_or_overpass":
		var is_canal_road_bridge: bool = (bmax.y <= 3.0)
		var is_level_ped: bool = bool(fp.get("level_ped_bridge", false))
		var deck_y0: float
		var deck_y1: float
		var pier_bottom: float
		var is_road_bridge: bool
		if is_canal_road_bridge or is_level_ped:
			var deck_top_world: float = 0.22
			deck_y1 = deck_top_world - ground_y
			deck_y0 = deck_y1 - 1.15
			pier_bottom = 0.0
			is_road_bridge = is_canal_road_bridge
			Lib.add_bridge_structure(
				acc,
				hx,
				hz,
				deck_y0,
				deck_y1,
				pier_bottom,
				col_wall,
				col_trim,
				str(fp.get("bridge_axis", "")),
				is_road_bridge,
				bool(fp.get("abutment_neg", false)),
				bool(fp.get("abutment_pos", false)),
				bool(fp.get("shore_neg", false)),
				bool(fp.get("shore_pos", false))
			)
		else:
			deck_y0 = maxf(bmin.y - ground_y, 1.5)
			deck_y1 = maxf(bmax.y - ground_y, deck_y0 + 1.4)
			Lib.add_ad_arch_structure(
				acc,
				hx,
				hz,
				deck_y0,
				deck_y1,
				0.0,
				col_wall,
				col_trim,
				str(fp.get("bridge_axis", "")),
				bool(fp.get("abutment_neg", true)),
				bool(fp.get("abutment_pos", true)),
				seed_val
			)
	elif archetype == "gate_arch":
		Lib.add_gate_arch_structure(
			acc,
			hx,
			hz,
			ground_y,
			bmax.y,
			col_wall,
			col_trim,
			seed_val
		)
	elif archetype == "gate_arch_interior":
		return {"ok": false}
	elif archetype == "bridge_ramp":
		if bool(fp.get("level_ped_bridge", false)):
			var deck_top_world: float = 0.22
			var deck_y1: float = deck_top_world - ground_y
			var deck_y0: float = deck_y1 - 1.15
			Lib.add_bridge_structure(
				acc,
				hx,
				hz,
				deck_y0,
				deck_y1,
				0.0,
				col_wall,
				col_trim,
				str(fp.get("bridge_axis", "")),
				false,
				bool(fp.get("abutment_neg", false)),
				bool(fp.get("abutment_pos", false)),
				bool(fp.get("shore_neg", false)),
				bool(fp.get("shore_pos", false))
			)
		else:
			var ramp_y_top: float = maxf(float(fp.get("ramp_top_world", bmax.y)) - ground_y, 1.5)
			Lib.add_bridge_ramp_structure(
				acc,
				hx,
				hz,
				0.0,
				ramp_y_top,
				col_wall,
				col_trim,
				str(fp.get("ramp_up_dir", "+z"))
			)
	else:
		# Embed foundation slightly into sloped terrain so corners never float
		var y_base: float = clampf(bmin.y - ground_y, -1.6, 0.0)
		var y_top: float = maxf(bmax.y - ground_y, maxf(size.y, 2.4))

		if archetype == "kiosk_or_prop":
			Lib.add_kiosk_structure(acc, hx, hz, y_base, y_top, col_wall, col_trim, seed_val)
			acc.add_collision_box(Vector3(0.0, (y_base + y_top) * 0.5, 0.0), Vector3(sx, y_top - y_base, sz))
		elif archetype == "tower" and y_top >= 18.0:
			var plinth_h: float = clampf((y_top - y_base) * 0.12, 1.2, 2.8)
			var mid_top: float = lerpf(y_base + plinth_h, y_top, 0.65)
			Lib.add_plinth(acc, hx, hz, y_base, plinth_h, col_plinth)
			Lib.add_podium_steps(acc, hx, hz, y_base, 0.55, col_trim)
			Lib.add_windowed_tier(acc, hx, hz, y_base + plinth_h, mid_top, 3.4, col_wall, col_trim, seed_val)
			Lib.add_corner_columns(acc, hx, hz, y_base + plinth_h, mid_top, clampf(minf(hx, hz) * 0.16, 0.35, 0.85), col_trim)
			Lib.add_cornice(acc, hx, hz, mid_top - 0.35, 0.42, 0.32, col_trim)

			# Upper setback tier
			var u_hx: float = maxf(hx * 0.82, 1.2)
			var u_hz: float = maxf(hz * 0.82, 1.2)
			Lib.add_windowed_tier(acc, u_hx, u_hz, mid_top, y_top, 3.4, col_wall * 1.05, col_trim, seed_val + 17)
			Lib.add_corner_columns(acc, u_hx, u_hz, mid_top, y_top, clampf(minf(u_hx, u_hz) * 0.16, 0.3, 0.7), col_trim)
			Lib.add_cornice(acc, u_hx, u_hz, y_top - 0.45, 0.48, 0.36, col_trim)
			Lib.add_roof_details(acc, u_hx, u_hz, y_top, archetype, col_roof, col_trim, seed_val)
			Lib.add_neon_sign(acc, hx, hz, y_top * 0.55, archetype, seed_val)

			acc.add_collision_box(Vector3(0.0, (y_base + y_top) * 0.5, 0.0), Vector3(sx, y_top - y_base, sz))
		else:
			var plinth_h: float = clampf((y_top - y_base) * 0.16, 0.7, 2.2)
			var tier_y0: float = y_base + plinth_h
			Lib.add_plinth(acc, hx, hz, y_base, plinth_h, col_plinth)
			if hx >= 2.8 and hz >= 2.8:
				Lib.add_podium_steps(acc, hx, hz, y_base, 0.45, col_trim)

			if y_top - tier_y0 >= 2.4:
				Lib.add_windowed_tier(acc, hx, hz, tier_y0, y_top, 3.3, col_wall, col_trim, seed_val)
			else:
				acc.facade.add_box(Vector3(0.0, (tier_y0 + y_top) * 0.5, 0.0), Vector3(sx, maxf(y_top - tier_y0, 0.8), sz), col_wall)

			Lib.add_corner_columns(acc, hx, hz, tier_y0, y_top, clampf(minf(hx, hz) * 0.15, 0.28, 0.75), col_trim)
			Lib.add_cornice(acc, hx, hz, y_top - 0.38, 0.40, 0.28, col_trim)
			Lib.add_roof_details(acc, hx, hz, y_top, archetype, col_roof, col_trim, seed_val)
			if archetype == "plaza_block" or archetype == "commercial" or (seed_val % 3 == 0):
				Lib.add_neon_sign(acc, hx, hz, minf(y_base + plinth_h + 0.65, y_top - 0.6), archetype, seed_val)

			acc.add_collision_box(Vector3(0.0, (y_base + y_top) * 0.5, 0.0), Vector3(sx, y_top - y_base, sz))

	var mesh_res: Dictionary = acc.to_array_mesh()
	var col_shape: ConcavePolygonShape3D = acc.to_collision_shape()

	return {
		"ok": true,
		"object_index": obj_idx,
		"world_pos": world_pos,
		"mesh": mesh_res["mesh"],
		"surface_roles": mesh_res["surface_roles"],
		"triangle_count": int(mesh_res["triangle_count"]),
		"collision_shape": col_shape,
		"archetype": archetype,
	}
