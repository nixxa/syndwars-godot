extends Control

const Phase1SmokeTest = preload("res://scripts/phase1_smoke_test.gd")

@onready var status_label: Label = $CenterContainer/VBoxContainer/StatusLabel


func _find_first_existing_file(rel_candidates: Array[String], extra_candidates: Array[String] = []) -> String:
	var exe_dir: String = OS.get_executable_path().get_base_dir()
	var candidates: Array[String] = []
	for rel in rel_candidates:
		candidates.append(exe_dir.path_join("..").path_join(rel))
		candidates.append(ProjectSettings.globalize_path("res://..").path_join(rel))
		candidates.append(rel)
	for extra in extra_candidates:
		candidates.append(extra)

	for candidate in candidates:
		var normalized := candidate.simplify_path()
		if FileAccess.file_exists(normalized):
			return normalized
	return candidates[0].simplify_path() if not candidates.is_empty() else ""


func _find_first_existing_dir(rel_candidates: Array[String], extra_candidates: Array[String] = []) -> String:
	var exe_dir: String = OS.get_executable_path().get_base_dir()
	var candidates: Array[String] = []
	for rel in rel_candidates:
		candidates.append(exe_dir.path_join("..").path_join(rel))
		candidates.append(ProjectSettings.globalize_path("res://..").path_join(rel))
		candidates.append(rel)
	for extra in extra_candidates:
		candidates.append(extra)

	for candidate in candidates:
		var normalized := candidate.simplify_path()
		if DirAccess.dir_exists_absolute(normalized):
			return normalized
	return ""


func _find_map_path() -> String:
	return _find_first_existing_file(["assets/levels/MAPS/MAP001.MAD"])


func _find_palette_path() -> String:
	var home := OS.get_environment("HOME")
	var extra: Array[String] = []
	if not home.is_empty():
		extra.append(home.path_join("games/syndwarsfx/qdata/pal0.dat"))
	return _find_first_existing_file(["assets/gfx/data/engine-std.pal"], extra)


func _find_game_data_dir() -> String:
	var home := OS.get_environment("HOME")
	var extra: Array[String] = []
	if not home.is_empty():
		extra.append(home.path_join("games/syndwarsfx/data"))
	return _find_first_existing_dir(["assets/data"], extra)


func _find_primveh_path() -> String:
	var home := OS.get_environment("HOME")
	var extra: Array[String] = []
	if not home.is_empty():
		extra.append(home.path_join("games/syndwarsfx/qdata/primveh.obj"))
	return _find_first_existing_file(["assets/qdata/primveh.obj"], extra)


func _find_level_path() -> String:
	return _find_first_existing_file(["assets/levels/LEVELS/C001L001.DAT"])


func _find_conf_file(filename: String) -> String:
	var home := OS.get_environment("HOME")
	var extra: Array[String] = []
	if not home.is_empty():
		extra.append(home.path_join("games/syndwarsfx/conf").path_join(filename))
	return _find_first_existing_file(["assets/conf".path_join(filename)], extra)


func _find_sprites_root() -> String:
	return _find_first_existing_dir(["assets/gfx/engine_sprites-32"])


func _ready() -> void:
	var core := SWCore.new()
	var banner: String = core.get_banner()
	print("[SW] Banner: ", banner)

	var map_path := _find_map_path()
	var pal_path := _find_palette_path()
	var data_dir := _find_game_data_dir()
	var primveh_path := _find_primveh_path()
	var level_path := _find_level_path()
	var weapons_path := _find_conf_file("weapons.ini")
	var people_path := _find_conf_file("people.ini")
	var sprites_root := _find_sprites_root()

	if OS.get_cmdline_args().has("--test-phase1") or OS.get_cmdline_user_args().has("--test-phase1"):
		var test_res: Dictionary = Phase1SmokeTest.run(core, {
			"map_path": map_path,
			"level_path": level_path,
			"pal_path": pal_path,
			"data_dir": data_dir,
			"primveh_path": primveh_path,
			"weapons_path": weapons_path,
			"people_path": people_path,
			"sprites_root": sprites_root,
		})
		var ok: bool = bool(test_res.get("ok", false))
		var status_word := "PASS" if ok else "FAIL"
		print(
			"[SW][TEST] %s (passed=%s, failed=%s)"
			% [status_word, str(test_res.get("passed", 0)), str(test_res.get("failed", 0))]
		)
		get_tree().quit(0 if ok else 1)
		return

	var probe: Dictionary = core.inspect_mad_file(map_path)
	print("[SW] MAP001.MAD probe: ", probe)

	var mad_res: Dictionary = core.parse_mad_file(map_path)
	var mad_ok: bool = bool(mad_res.get("ok", false))
	var mad_counts: Dictionary = mad_res.get("counts", {})
	var mad_heightmap: PackedInt32Array = mad_res.get("heightmap", PackedInt32Array())
	print(
		"[SW] MAP001.MAD parsed: ok=%s ver=%s map_elements=%s floor_tex=%s face_tex=%s pts=%s faces3=%s faces4=%s objects=%s(non_empty=%s) normals=%s alt=[%s..%s] clamped_pages=%s heightmap=%d"
		% [
			str(mad_ok),
			str(mad_res.get("format_version", 0)),
			str(mad_counts.get("map_elements", 0)),
			str(mad_counts.get("floor_textures", 0)),
			str(mad_counts.get("face_textures", 0)),
			str(mad_counts.get("object_points", 0)),
			str(mad_counts.get("object_faces3", 0)),
			str(mad_counts.get("object_faces4", 0)),
			str(mad_counts.get("objects", 0)),
			str(mad_res.get("non_empty_objects", 0)),
			str(mad_counts.get("normals", 0)),
			str(mad_res.get("min_alt", 0)),
			str(mad_res.get("max_alt", 0)),
			str(mad_res.get("clamped_texture_pages", 0)),
			mad_heightmap.size(),
		]
	)
	print("[SW] MAP001.MAD sample_object: ", mad_res.get("sample_object", {}))

	var lt_res: Dictionary = core.parse_mad_lights_and_traffic(map_path)
	var full_lights: Array = lt_res.get("full_lights", [])
	var traffic_nodes: Array = lt_res.get("traffic_nodes", [])
	print(
		"[SW] MAP001.MAD lights/traffic: ok=%s quick_lights=%s max_light_ref=%s full_lights=%d(active=%s) traffic_nodes=%d(linked=%s)"
		% [
			str(lt_res.get("ok", false)),
			str(lt_res.get("quick_light_count", 0)),
			str(lt_res.get("max_quick_light_ref", 0)),
			full_lights.size(),
			str(lt_res.get("active_full_lights", 0)),
			traffic_nodes.size(),
			str(lt_res.get("linked_traffic_nodes", 0)),
		]
	)
	if not full_lights.is_empty():
		print("[SW]   sample full_light[0]: ", full_lights[0])
	if not traffic_nodes.is_empty():
		print("[SW]   sample traffic_node[0]: ", traffic_nodes[0])

	var pal_res: Dictionary = core.load_palette(pal_path)
	var pal_ok: bool = bool(pal_res.get("ok", false))
	var pal_colors: PackedColorArray = pal_res.get("colors", PackedColorArray())
	print(
		"[SW] Palette: ok=%s is_6bit=%s colors=%d path=%s"
		% [str(pal_ok), str(pal_res.get("is_6bit_source", false)), pal_colors.size(), pal_path]
	)

	var tex_summary := "skipped (data dir not found)"
	if not data_dir.is_empty() and FileAccess.file_exists(data_dir.path_join("tex00.dat")):
		var pack_res: Dictionary = core.load_texture_pack(data_dir, pal_path, true, true)
		var loaded_count: int = int(pack_res.get("loaded_count", 0))
		print("[SW] Texture pack: ok=%s loaded=%d/6 dir=%s" % [str(pack_res.get("ok", false)), loaded_count, data_dir])
		var pages: Array = pack_res.get("pages", [])
		for i in range(pages.size()):
			var page: Dictionary = pages[i]
			var albedo_tex: Variant = page.get("albedo_texture", null)
			var emission_tex: Variant = page.get("emission_texture", null)
			print(
				"[SW]   tex0%d: ok=%s %dx%d nonzero=%d emissive=%d albedo_tex=%s emission_tex=%s"
				% [
					i,
					str(page.get("ok", false)),
					int(page.get("width", 0)),
					int(page.get("height", 0)),
					int(page.get("nonzero_pixels", 0)),
					int(page.get("emissive_pixels", 0)),
					str(albedo_tex != null),
					str(emission_tex != null),
				]
			)
		tex_summary = "ok=%s (%d/6)" % [str(pack_res.get("ok", false)), loaded_count]
	else:
		print("[SW] Texture pack: skipped (no tex00..05.dat found)")

	if not primveh_path.is_empty() and FileAccess.file_exists(primveh_path):
		var pv_res: Dictionary = core.parse_primveh_file(primveh_path)
		var pv_counts: Dictionary = pv_res.get("counts", {})
		var pv_objs: Array = pv_res.get("objects", [])
		print(
			"[SW] primveh.obj parsed: ok=%s ver=%s bytes=%s/%s pts=%s faces3=%s faces4=%s objects=%s(non_empty=%s) prim4_tex=%s face_tex=%s"
			% [
				str(pv_res.get("ok", false)),
				str(pv_res.get("header_version", 0)),
				str(pv_res.get("bytes_consumed", 0)),
				str(pv_res.get("file_size", 0)),
				str(pv_counts.get("points", 0)),
				str(pv_counts.get("faces3", 0)),
				str(pv_counts.get("faces4", 0)),
				str(pv_counts.get("objects", 0)),
				str(pv_res.get("non_empty_objects", 0)),
				str(pv_counts.get("prim4_textures", 0)),
				str(pv_counts.get("face_textures", 0)),
			]
		)
		if not pv_objs.is_empty():
			print("[SW]   sample prim_object[0]: ", pv_objs[0])
	else:
		print("[SW] primveh.obj: skipped (file not found)")

	var lvl_res: Dictionary = core.parse_level_file(level_path)
	var lvl_things: Array = lvl_res.get("things", [])
	var lvl_sthings: Array = lvl_res.get("sthings", [])
	print(
		"[SW] C001L001.DAT parsed: ok=%s ver=%s bytes=%s/%s things=%d(persons=%s, vehicles=%s, agents=%s) sthings=%d cmds=%s objs=%s cam_yaw=%s"
		% [
			str(lvl_res.get("ok", false)),
			str(lvl_res.get("format_version", 0)),
			str(lvl_res.get("bytes_consumed", 0)),
			str(lvl_res.get("file_size", 0)),
			lvl_things.size(),
			str(lvl_res.get("person_count", 0)),
			str(lvl_res.get("vehicle_count", 0)),
			str(lvl_res.get("agent_count", 0)),
			lvl_sthings.size(),
			str(lvl_res.get("command_count", 0)),
			str(lvl_res.get("objective_count", 0)),
			str(lvl_res.get("cam_yaw", 0)),
		]
	)

	if not weapons_path.is_empty() and FileAccess.file_exists(weapons_path):
		var wep_res: Dictionary = core.load_weapons_config(weapons_path)
		var weapons: Array = wep_res.get("weapons", [])
		var uzi_info := ""
		if weapons.size() > 1:
			var uzi: Dictionary = weapons[1]
			uzi_info = " sample=[%s dmg=%s range=%s]" % [str(uzi.get("name", "")), str(uzi.get("hit_damage", 0)), str(uzi.get("range_blocks", 0))]
		print("[SW] weapons.ini: ok=%s count=%s%s" % [str(wep_res.get("ok", false)), str(wep_res.get("count", 0)), uzi_info])
	else:
		print("[SW] weapons.ini: skipped (file not found)")

	if not people_path.is_empty() and FileAccess.file_exists(people_path):
		var ppl_res: Dictionary = core.load_people_config(people_path)
		var people: Array = ppl_res.get("people", [])
		var agent_info := ""
		if people.size() > 1:
			var agent: Dictionary = people[1]
			agent_info = " sample=[%s hp=%s speed=%s]" % [str(agent.get("name", "")), str(agent.get("max_health", 0)), str(agent.get("speed", 0))]
		print("[SW] people.ini: ok=%s count=%s%s" % [str(ppl_res.get("ok", false)), str(ppl_res.get("count", 0)), agent_info])
	else:
		print("[SW] people.ini: skipped (file not found)")

	if not sprites_root.is_empty():
		var sets_res: Dictionary = core.list_character_sprite_sets(sprites_root)
		print("[SW] Sprite sets: ok=%s count=%s root=%s" % [str(sets_res.get("ok", false)), str(sets_res.get("count", 0)), sprites_root])
		var anim_filter := PackedStringArray(["running", "running_legs", "walk_legs", "fall"])
		for role in ["agent", "civilian", "police", "enemy"]:
			var spr_res: Dictionary = core.load_character_sprites(sprites_root, role, anim_filter, true)
			var anims: Dictionary = spr_res.get("animations", {})
			var full8 := 0
			for anim_name in anims.keys():
				var anim_data: Dictionary = anims[anim_name]
				if bool(anim_data.get("has_full_8_dirs", false)):
					full8 += 1
			print(
				"[SW]   Sprites (%s -> %s): ok=%s anims=%s frames=%s full_8dir_anims=%d"
				% [
					role,
					str(spr_res.get("folder", "")),
					str(spr_res.get("ok", false)),
					str(spr_res.get("animation_count", 0)),
					str(spr_res.get("total_loaded_frames", 0)),
					full8,
				]
			)
	else:
		print("[SW] Sprites: skipped (engine_sprites-32 not found)")

	var summary := "%s\nMAP001.MAD ok=%s size=%s parsed=%s obj=%s alt=[%s..%s]\nPalette ok=%s (%d colors)\nTextures %s" % [
		banner,
		str(probe.get("ok", false)),
		str(probe.get("size", 0)),
		str(mad_ok),
		str(mad_counts.get("objects", 0)),
		str(mad_res.get("min_alt", 0)),
		str(mad_res.get("max_alt", 0)),
		str(pal_ok),
		pal_colors.size(),
		tex_summary,
	]
	if status_label != null:
		status_label.text = summary
