extends RefCounted

const MAP_SIZE: int = 256


static func bake_from_blueprint(
	bp: Dictionary,
	sun_light_dir: Vector3 = Vector3(0.35, -0.71, 0.61)
) -> Dictionary:
	var t0_usec: int = Time.get_ticks_usec()
	if not bool(bp.get("ok", false)):
		return {
			"ok": false,
			"error": "Invalid MapBlueprint dictionary",
			"size": 0,
			"lightmap_image": null,
			"lightmap_texture": null,
			"baked_lights": 0,
			"baked_casters": 0,
			"bake_ms": 0.0,
		}

	var world_size_m: float = maxf(float(bp.get("world_size_m", 512.0)), 1.0)
	var texel_m: float = world_size_m / float(MAP_SIZE)
	var total_texels: int = MAP_SIZE * MAP_SIZE

	var r_buf := PackedFloat32Array()
	var g_buf := PackedFloat32Array()
	var b_buf := PackedFloat32Array()
	var shadow_buf := PackedFloat32Array()
	r_buf.resize(total_texels)
	g_buf.resize(total_texels)
	b_buf.resize(total_texels)
	shadow_buf.resize(total_texels)
	r_buf.fill(0.0)
	g_buf.fill(0.0)
	b_buf.fill(0.0)
	shadow_buf.fill(1.0)

	# 1. Bake static city lights into RGB
	var lights: Array = bp.get("lights", [])
	var baked_lights: int = 0
	for l_item in lights:
		var fl: Dictionary = l_item
		var wp: Vector3 = fl.get("world_pos", Vector3.ZERO)
		var radius_m: float = clampf(float(fl.get("radius_m", 12.0)), 6.0, 36.0)
		var lkind: String = str(fl.get("light_kind", "street_lamp"))

		var col := Color(1.000, 0.660, 0.240, 1.0)
		var strength: float = 1.0
		if lkind == "neon_accent":
			col = Color(0.157, 0.878, 1.000, 1.0) if (baked_lights % 2 == 0) else Color(1.000, 0.240, 0.620, 1.0)
			strength = 1.20
		elif lkind == "ambient_fill":
			strength = 0.72

		var x0: int = clampi(int(floor((wp.x - radius_m) / texel_m)), 0, MAP_SIZE - 1)
		var x1: int = clampi(int(ceil((wp.x + radius_m) / texel_m)), 0, MAP_SIZE - 1)
		var z0: int = clampi(int(floor((wp.z - radius_m) / texel_m)), 0, MAP_SIZE - 1)
		var z1: int = clampi(int(ceil((wp.z + radius_m) / texel_m)), 0, MAP_SIZE - 1)

		for tz in range(z0, z1 + 1):
			var wz: float = (float(tz) + 0.5) * texel_m
			var dz: float = wz - wp.z
			var row_off: int = tz * MAP_SIZE
			for tx in range(x0, x1 + 1):
				var wx: float = (float(tx) + 0.5) * texel_m
				var dx: float = wx - wp.x
				var dist: float = sqrt(dx * dx + dz * dz)
				if dist >= radius_m:
					continue
				var atten: float = 1.0 - (dist / radius_m)
				var w: float = (pow(atten, 2.35) * 1.10 + atten * atten * 0.35) * strength if lkind == "street_lamp" else (atten * atten * strength)
				var idx: int = row_off + tx
				r_buf[idx] = r_buf[idx] + col.r * w
				g_buf[idx] = g_buf[idx] + col.g * w
				b_buf[idx] = b_buf[idx] + col.b * w
		baked_lights += 1

	# 2. Bake directional building shadows & alley contact AO into A
	var step_xz := Vector2(sun_light_dir.x, sun_light_dir.z) / maxf(absf(sun_light_dir.y), 0.35)
	if step_xz.length() > 1.6:
		step_xz = step_xz.normalized() * 1.6

	var buildings: Array = bp.get("buildings", [])
	var cats: PackedByteArray = bp.get("surface_categories", PackedByteArray())
	var has_cats: bool = cats.size() >= 16384
	var tile_size_m: float = maxf(float(bp.get("tile_size_m", 4.0)), 0.1)
	var baked_casters: int = 0
	for b_item in buildings:
		var b: Dictionary = b_item
		var bmin: Vector3 = b.get("bounds_min", Vector3.ZERO)
		var bmax: Vector3 = b.get("bounds_max", Vector3.ZERO)
		var size: Vector3 = b.get("size", Vector3.ZERO)
		var arch: String = str(b.get("archetype", ""))

		# Contact AO ring around building footprint
		var ao_x0: int = clampi(int(floor(bmin.x / texel_m)) - 1, 0, MAP_SIZE - 1)
		var ao_x1: int = clampi(int(floor(bmax.x / texel_m)) + 1, 0, MAP_SIZE - 1)
		var ao_z0: int = clampi(int(floor(bmin.z / texel_m)) - 1, 0, MAP_SIZE - 1)
		var ao_z1: int = clampi(int(floor(bmax.z / texel_m)) + 1, 0, MAP_SIZE - 1)
		for tz in range(ao_z0, ao_z1 + 1):
			var row_off: int = tz * MAP_SIZE
			for tx in range(ao_x0, ao_x1 + 1):
				var idx: int = row_off + tx
				shadow_buf[idx] = minf(shadow_buf[idx], 0.76)

		var cast_h: float = minf(maxf(size.y, 2.0), 22.0)
		var shadow_val: float = 0.62 if arch == "bridge_or_overpass" else 0.42
		for t_step in [0.25, 0.50, 0.75, 1.00]:
			var off_m: Vector2 = step_xz * cast_h * t_step
			var sx0: int = clampi(int(floor((bmin.x + off_m.x) / texel_m)), 0, MAP_SIZE - 1)
			var sx1: int = clampi(int(floor((bmax.x + off_m.x) / texel_m)), 0, MAP_SIZE - 1)
			var sz0: int = clampi(int(floor((bmin.z + off_m.y) / texel_m)), 0, MAP_SIZE - 1)
			var sz1: int = clampi(int(floor((bmax.z + off_m.y) / texel_m)), 0, MAP_SIZE - 1)
			for tz in range(sz0, sz1 + 1):
				var row_off: int = tz * MAP_SIZE
				for tx in range(sx0, sx1 + 1):
					var idx: int = row_off + tx
					shadow_buf[idx] = minf(shadow_buf[idx], shadow_val)

		if arch == "plaza_block" or arch == "commercial" or (baked_casters % 3 == 0):
			var b_center_x: float = (bmin.x + bmax.x) * 0.5
			var b_center_z: float = (bmin.z + bmax.z) * 0.5
			var neon_r: float = maxf(size.x, size.z) * 0.5 + 7.5
			var n_col := Color(0.157, 0.878, 1.000, 1.0) if (baked_casters % 2 == 0) else Color(1.000, 0.240, 0.620, 1.0)
			var nx0: int = clampi(int(floor((b_center_x - neon_r) / texel_m)), 0, MAP_SIZE - 1)
			var nx1: int = clampi(int(ceil((b_center_x + neon_r) / texel_m)), 0, MAP_SIZE - 1)
			var nz0: int = clampi(int(floor((b_center_z - neon_r) / texel_m)), 0, MAP_SIZE - 1)
			var nz1: int = clampi(int(ceil((b_center_z + neon_r) / texel_m)), 0, MAP_SIZE - 1)
			for tz in range(nz0, nz1 + 1):
				var wz: float = (float(tz) + 0.5) * texel_m
				var dz: float = wz - b_center_z
				var row_off: int = tz * MAP_SIZE
				for tx in range(nx0, nx1 + 1):
					var wx: float = (float(tx) + 0.5) * texel_m
					var dx: float = wx - b_center_x
					var dist: float = sqrt(dx * dx + dz * dz)
					if dist >= neon_r:
						continue
					var atten: float = 1.0 - (dist / neon_r)
					var w: float = atten * atten * 0.45
					if has_cats:
						var cx_tile: int = clampi(int(floor(wx / tile_size_m)), 0, 127)
						var cz_tile: int = clampi(int(floor(wz / tile_size_m)), 0, 127)
						if int(cats[cz_tile * 128 + cx_tile]) == 0:
							w *= 0.30
					var idx: int = row_off + tx
					r_buf[idx] = r_buf[idx] + n_col.r * w
					g_buf[idx] = g_buf[idx] + n_col.g * w
					b_buf[idx] = b_buf[idx] + n_col.b * w
		baked_casters += 1

	# 3. 1-pass 3x3 penumbra blur on shadow buffer
	var blurred_shadow := PackedFloat32Array()
	blurred_shadow.resize(total_texels)
	for tz in range(MAP_SIZE):
		var tz_u: int = maxi(tz - 1, 0)
		var tz_d: int = mini(tz + 1, MAP_SIZE - 1)
		for tx in range(MAP_SIZE):
			var tx_l: int = maxi(tx - 1, 0)
			var tx_r: int = mini(tx + 1, MAP_SIZE - 1)
			var s_sum: float = (
				shadow_buf[tz_u * MAP_SIZE + tx_l] * 1.0
				+ shadow_buf[tz_u * MAP_SIZE + tx] * 2.0
				+ shadow_buf[tz_u * MAP_SIZE + tx_r] * 1.0
				+ shadow_buf[tz * MAP_SIZE + tx_l] * 2.0
				+ shadow_buf[tz * MAP_SIZE + tx] * 4.0
				+ shadow_buf[tz * MAP_SIZE + tx_r] * 2.0
				+ shadow_buf[tz_d * MAP_SIZE + tx_l] * 1.0
				+ shadow_buf[tz_d * MAP_SIZE + tx] * 2.0
				+ shadow_buf[tz_d * MAP_SIZE + tx_r] * 1.0
			)
			blurred_shadow[tz * MAP_SIZE + tx] = s_sum / 16.0

	# 4. Pack into RGBA8 Image & ImageTexture
	var rgba := PackedByteArray()
	rgba.resize(total_texels * 4)
	for i in range(total_texels):
		var off: int = i * 4
		rgba[off] = clampi(int(round(clampf(r_buf[i], 0.0, 1.0) * 255.0)), 0, 255)
		rgba[off + 1] = clampi(int(round(clampf(g_buf[i], 0.0, 1.0) * 255.0)), 0, 255)
		rgba[off + 2] = clampi(int(round(clampf(b_buf[i], 0.0, 1.0) * 255.0)), 0, 255)
		rgba[off + 3] = clampi(int(round(clampf(blurred_shadow[i], 0.0, 1.0) * 255.0)), 0, 255)

	var img := Image.create_from_data(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_RGBA8, rgba)
	var tex := ImageTexture.create_from_image(img)
	var bake_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0

	return {
		"ok": true,
		"error": "",
		"size": MAP_SIZE,
		"lightmap_image": img,
		"lightmap_texture": tex,
		"baked_lights": baked_lights,
		"baked_casters": baked_casters,
		"bake_ms": bake_ms,
	}
