extends RefCounted


class TestState:
	var passed: int = 0
	var failed: int = 0
	var errors: Array[String] = []

	func check(cond: bool, label: String) -> void:
		if cond:
			passed += 1
		else:
			failed += 1
			errors.append(label)
			push_error("[SW][TEST] FAIL: " + label)

	func check_eq(actual: Variant, expected: Variant, label: String) -> void:
		if actual == expected:
			passed += 1
		else:
			failed += 1
			var msg := "%s (got=%s expected=%s)" % [label, str(actual), str(expected)]
			errors.append(msg)
			push_error("[SW][TEST] FAIL: " + msg)


static func run(core: SWCore, paths: Dictionary) -> Dictionary:
	var st := TestState.new()

	var map_path: String = str(paths.get("map_path", ""))
	var level_path: String = str(paths.get("level_path", ""))
	var pal_path: String = str(paths.get("pal_path", ""))
	var data_dir: String = str(paths.get("data_dir", ""))
	var primveh_path: String = str(paths.get("primveh_path", ""))
	var weapons_path: String = str(paths.get("weapons_path", ""))
	var people_path: String = str(paths.get("people_path", ""))
	var sprites_root: String = str(paths.get("sprites_root", ""))

	# 1. MAP001.MAD geometry
	var mad: Dictionary = core.parse_mad_file(map_path)
	st.check(bool(mad.get("ok", false)), "MAP001.MAD parse ok")
	var counts: Dictionary = mad.get("counts", {})
	st.check_eq(int(mad.get("format_version", 0)), 1, "MAP001 format_version")
	st.check_eq(int(counts.get("map_elements", 0)), 16384, "MAP001 map_elements")
	st.check_eq(int(counts.get("floor_textures", 0)), 2428, "MAP001 floor_textures")
	st.check_eq(int(counts.get("face_textures", 0)), 358, "MAP001 face_textures")
	st.check_eq(int(counts.get("object_points", 0)), 6708, "MAP001 object_points")
	st.check_eq(int(counts.get("object_faces3", 0)), 3822, "MAP001 object_faces3")
	st.check_eq(int(counts.get("object_faces4", 0)), 2564, "MAP001 object_faces4")
	st.check_eq(int(counts.get("objects", 0)), 215, "MAP001 objects")
	st.check_eq(int(counts.get("normals", 0)), 1152, "MAP001 normals")
	st.check_eq(int(mad.get("min_alt", 0)), -58, "MAP001 min_alt")
	st.check_eq(int(mad.get("max_alt", 0)), 48, "MAP001 max_alt")
	var hm: PackedInt32Array = mad.get("heightmap", PackedInt32Array())
	st.check_eq(hm.size(), 16384, "MAP001 heightmap size")

	# 2. MAP001.MAD lights and traffic
	var lt: Dictionary = core.parse_mad_lights_and_traffic(map_path)
	st.check(bool(lt.get("ok", false)), "MAP001 lights/traffic parse ok")
	st.check_eq(int(lt.get("quick_light_count", 0)), 21472, "MAP001 quick_light_count")
	st.check_eq(int(lt.get("max_quick_light_ref", 0)), 173, "MAP001 max_quick_light_ref")
	st.check_eq((lt.get("full_lights", []) as Array).size(), 173, "MAP001 full_lights array size")
	st.check_eq((lt.get("traffic_nodes", []) as Array).size(), 215, "MAP001 traffic_nodes array size")
	st.check_eq(int(lt.get("linked_traffic_nodes", 0)), 212, "MAP001 linked_traffic_nodes")

	# 3. C001L001.DAT spawns
	var lvl: Dictionary = core.parse_level_file(level_path)
	st.check(bool(lvl.get("ok", false)), "C001L001.DAT parse ok")
	st.check_eq(int(lvl.get("format_version", 0)), 17, "C001L001 format_version")
	st.check_eq(int(lvl.get("bytes_consumed", 0)), 66329, "C001L001 bytes_consumed")
	st.check_eq(int(lvl.get("file_size", 0)), 66329, "C001L001 file_size")
	st.check_eq((lvl.get("things", []) as Array).size(), 218, "C001L001 things size")
	st.check_eq(int(lvl.get("person_count", 0)), 205, "C001L001 person_count")
	st.check_eq(int(lvl.get("vehicle_count", 0)), 13, "C001L001 vehicle_count")
	st.check_eq(int(lvl.get("agent_count", 0)), 14, "C001L001 agent_count")
	st.check_eq(int(lvl.get("command_count", 0)), 687, "C001L001 command_count")
	st.check_eq(int(lvl.get("objective_count", 0)), 1, "C001L001 objective_count")
	st.check_eq(int(lvl.get("cam_yaw", 0)), 252948, "C001L001 cam_yaw")

	# 4. Palette
	var pal: Dictionary = core.load_palette(pal_path)
	st.check(bool(pal.get("ok", false)), "Palette load ok")
	st.check(bool(pal.get("is_6bit_source", false)), "Palette is_6bit_source")
	st.check_eq((pal.get("colors", PackedColorArray()) as PackedColorArray).size(), 256, "Palette 256 colors")

	# 5. Character sprites (4 archetypes, 8-dir coverage)
	var anim_filter := PackedStringArray(["running", "running_legs", "walk_legs", "fall"])
	for role in ["agent", "civilian", "police", "enemy"]:
		var spr: Dictionary = core.load_character_sprites(sprites_root, role, anim_filter, true)
		st.check(bool(spr.get("ok", false)), "Sprites load ok: " + role)
		var anims: Dictionary = spr.get("animations", {})
		var full8 := 0
		for anim_name in anims.keys():
			if bool((anims[anim_name] as Dictionary).get("has_full_8_dirs", false)):
				full8 += 1
		st.check(full8 >= 2, "Sprites full 8-dir animations >= 2: " + role)

	# 6. Optional host game data (~/games/syndwarsfx)
	if not data_dir.is_empty() and FileAccess.file_exists(data_dir.path_join("tex00.dat")):
		var pack: Dictionary = core.load_texture_pack(data_dir, pal_path, true, true)
		st.check(bool(pack.get("ok", false)), "Texture pack ok")
		st.check_eq(int(pack.get("loaded_count", 0)), 6, "Texture pack loaded_count")
		var pages: Array = pack.get("pages", [])
		st.check_eq(pages.size(), 6, "Texture pack pages size")
		if not pages.is_empty():
			var p0: Dictionary = pages[0]
			st.check(p0.get("albedo_texture", null) != null, "tex00 albedo_texture valid")
			st.check(p0.get("emission_texture", null) != null, "tex00 emission_texture valid")

	if not primveh_path.is_empty() and FileAccess.file_exists(primveh_path):
		var pv: Dictionary = core.parse_primveh_file(primveh_path)
		st.check(bool(pv.get("ok", false)), "primveh.obj parse ok")
		st.check_eq(int(pv.get("bytes_consumed", 0)), 105758, "primveh bytes_consumed")
		st.check_eq(int(pv.get("non_empty_objects", 0)), 39, "primveh non_empty_objects")

	if not weapons_path.is_empty() and FileAccess.file_exists(weapons_path):
		var wep: Dictionary = core.load_weapons_config(weapons_path)
		st.check(bool(wep.get("ok", false)), "weapons.ini ok")
		st.check_eq(int(wep.get("count", 0)), 33, "weapons.ini count")

	if not people_path.is_empty() and FileAccess.file_exists(people_path):
		var ppl: Dictionary = core.load_people_config(people_path)
		st.check(bool(ppl.get("ok", false)), "people.ini ok")
		st.check_eq(int(ppl.get("count", 0)), 16, "people.ini count")

	# 7. Negative error-handling check
	var missing_mad: Dictionary = core.parse_mad_file("/nonexistent.mad")
	st.check(not bool(missing_mad.get("ok", true)), "Missing MAD returns ok=false")

	return {
		"ok": st.failed == 0,
		"passed": st.passed,
		"failed": st.failed,
		"errors": st.errors,
	}
