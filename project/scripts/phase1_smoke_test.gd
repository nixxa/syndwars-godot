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


static func _free_node_recursive(n: Node) -> void:
	for c in n.get_children():
		_free_node_recursive(c)
	n.free()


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

	# 7. MapBlueprint semantic export (M1.1)
	var bp: Dictionary = core.build_map_blueprint(map_path, level_path, 4.0, 2, 1, true)
	st.check(bool(bp.get("ok", false)), "MapBlueprint build ok")
	st.check_eq((bp.get("raw_heights_m", PackedFloat32Array()) as PackedFloat32Array).size(), 16384, "MapBlueprint raw_heights_m size")
	st.check_eq((bp.get("smooth_heights_m", PackedFloat32Array()) as PackedFloat32Array).size(), 16384, "MapBlueprint smooth_heights_m size")
	st.check_eq((bp.get("splat_rgba", PackedByteArray()) as PackedByteArray).size(), 65536, "MapBlueprint splat_rgba size")
	st.check_eq(int(bp.get("building_count", 0)), 214, "MapBlueprint building_count")
	st.check_eq((bp.get("buildings", []) as Array).size(), 214, "MapBlueprint buildings array size")
	st.check_eq(int(bp.get("light_count", 0)), 173, "MapBlueprint light_count")
	st.check_eq(int(bp.get("traffic_node_count", 0)), 215, "MapBlueprint traffic_node_count")
	st.check(bool(bp.get("has_level_data", false)), "MapBlueprint has_level_data")
	st.check_eq(int(bp.get("spawn_count", 0)), 218, "MapBlueprint spawn_count")
	st.check_eq(int(bp.get("command_count", 0)), 687, "MapBlueprint command_count")
	st.check_eq(int(bp.get("objective_count", 0)), 1, "MapBlueprint objective_count")
	var splat_img: Image = bp.get("splat_image", null)
	var splat_tex: Texture2D = bp.get("splat_texture", null)
	var height_img: Image = bp.get("height_image", null)
	var height_tex: Texture2D = bp.get("height_texture", null)
	st.check(splat_img != null and splat_img.get_width() == 128 and splat_img.get_height() == 128, "MapBlueprint splat_image 128x128")
	st.check(splat_tex != null, "MapBlueprint splat_texture valid")
	st.check(height_img != null and height_img.get_width() == 128 and height_img.get_height() == 128, "MapBlueprint height_image 128x128")
	st.check(height_tex != null, "MapBlueprint height_texture valid")

	# 8. Render pipeline & profiler checks (M1.2)
	var ink_shader: Shader = ResourceLoader.load("res://shaders/ink_outline.gdshader") as Shader
	st.check(ink_shader != null, "M1.2 ink_outline.gdshader loads")

	var rp_script: Script = ResourceLoader.load("res://scripts/render_pipeline_controller.gd") as Script
	st.check(rp_script != null, "M1.2 render_pipeline_controller.gd loads")
	if rp_script != null:
		var rp_node: Node = rp_script.new()
		rp_node.setup(null)
		st.check(bool(rp_node.is_ink_outline_enabled()), "M1.2 ink outline enabled by default")
		rp_node.set_ink_outline_enabled(false)
		st.check(not bool(rp_node.is_ink_outline_enabled()), "M1.2 ink outline toggles off")
		var rp_status: Dictionary = rp_node.get_status_dict()
		st.check(bool(rp_status.get("shader_ready", false)), "M1.2 InkOutline shader material ready")
		if not bool(rp_status.get("headless", false)):
			st.check(bool(rp_status.get("quad_ready", false)), "M1.2 InkOutlineQuad created")
		rp_node.free()

	var prof_script: Script = ResourceLoader.load("res://scripts/perf_profiler.gd") as Script
	st.check(prof_script != null, "M1.2 perf_profiler.gd loads")
	if prof_script != null:
		var prof_node: Control = prof_script.new()
		var metrics: Dictionary = prof_node.get_metrics()
		st.check(
			metrics.has("fps") and metrics.has("frame_ms") and metrics.has("draw_calls") and metrics.has("primitives"),
			"M1.2 PerfProfiler metrics keys present"
		)
		prof_node.free()

	# 9. TerrainV2 checks (M1.3)
	var tv2_shader: Shader = ResourceLoader.load("res://shaders/terrain_v2.gdshader") as Shader
	st.check(tv2_shader != null, "M1.3 terrain_v2.gdshader loads")

	var tv2_res: Dictionary = core.build_terrain_v2_chunks(map_path, 16, 4.0, 2, 1)
	st.check(bool(tv2_res.get("ok", false)), "M1.3 build_terrain_v2_chunks ok")
	st.check_eq(int(tv2_res.get("chunk_count", 0)), 64, "M1.3 TerrainV2 chunk_count")
	st.check_eq(int(tv2_res.get("total_surfaces", 0)), 64, "M1.3 TerrainV2 total_surfaces")
	st.check(int(tv2_res.get("total_triangles", 0)) > 32768, "M1.3 TerrainV2 total_triangles includes vertical canal walls")
	st.check_eq(float(tv2_res.get("world_size_m", 0.0)), 512.0, "M1.3 TerrainV2 world_size_m")

	# 10. Modular 3D buildings checks (M2.1)
	var neo_b_shader: Shader = ResourceLoader.load("res://shaders/neo_building.gdshader") as Shader
	st.check(neo_b_shader != null, "M2.1 neo_building.gdshader loads")

	var gen_script: Script = ResourceLoader.load("res://scripts/modular_building_generator.gd") as Script
	st.check(gen_script != null, "M2.1 modular_building_generator.gd loads")
	if gen_script != null:
		var bp_buildings: Array = bp.get("buildings", [])
		var seen_archetypes: Dictionary = {}
		var tested_count: int = 0
		for fp_item in bp_buildings:
			var fp: Dictionary = fp_item
			var arch: String = str(fp.get("archetype", ""))
			if arch == "gate_arch_interior":
				continue
			if seen_archetypes.has(arch) and tested_count >= 6:
				continue
			seen_archetypes[arch] = true
			var gen: Dictionary = gen_script.generate_from_footprint(fp)
			st.check(bool(gen.get("ok", false)), "M2.1 generate ok: " + arch)
			var g_mesh: ArrayMesh = gen.get("mesh", null)
			st.check(g_mesh != null and g_mesh.get_surface_count() >= 1, "M2.1 mesh valid: " + arch)
			st.check(gen.get("collision_shape", null) != null, "M2.1 collision valid: " + arch)
			st.check(int(gen.get("triangle_count", 0)) > 0, "M2.1 triangles > 0: " + arch)
			tested_count += 1
		st.check(seen_archetypes.size() >= 4, "M2.1 tested >= 4 archetypes")

		var test_ped_base: Dictionary = {
			"object_index": 999,
			"archetype": "bridge_or_overpass",
			"center": Vector3(0.0, 0.0, 0.0),
			"bounds_min": Vector3(-10.0, -4.5, -4.0),
			"bounds_max": Vector3(10.0, 1.1, 4.0),
			"size": Vector3(20.0, 5.6, 8.0),
			"ground_y": -0.26,
			"bridge_axis": "z",
		}
		var test_ped_none: Dictionary = gen_script.generate_from_footprint(test_ped_base)
		var test_ped_with: Dictionary = test_ped_base.duplicate()
		test_ped_with["abutment_neg"] = true
		test_ped_with["abutment_pos"] = true
		var test_ped_on: Dictionary = gen_script.generate_from_footprint(test_ped_with)
		st.check(
			int(test_ped_on.get("triangle_count", 0)) > int(test_ped_none.get("triangle_count", 0)),
			"M4.5.2 bridge bank pedestals emit geometry when abutment flags set"
		)
		var test_ad_arch: Dictionary = {
			"object_index": 998,
			"archetype": "bridge_or_overpass",
			"center": Vector3(0.0, 0.0, 0.0),
			"bounds_min": Vector3(-8.0, 4.5, -1.0),
			"bounds_max": Vector3(8.0, 6.8, 1.0),
			"size": Vector3(16.0, 2.3, 2.0),
			"ground_y": 0.0,
			"bridge_axis": "x",
			"abutment_neg": true,
			"abutment_pos": true,
		}
		var test_ad_res: Dictionary = gen_script.generate_from_footprint(test_ad_arch)
		st.check(bool(test_ad_res.get("ok", false)) and int(test_ad_res.get("triangle_count", 0)) > 0, "Elevated Pi-shaped ad arch generates geometry")

		var br_script: Script = ResourceLoader.load("res://scripts/buildings_root.gd") as Script
		if br_script != null:
			var br_node: Node3D = br_script.new()
			var br_res: Dictionary = br_node.build_from_blueprint(bp_buildings, {}, true)
			st.check(bool(br_res.get("ok", false)), "M4.5.2 BuildingsRoot full build ok")
			for c in br_node.get_children():
				c.free()
			br_node.free()

	# 11. Street props & road lighting checks (M2.2)
	var sp_script: Script = ResourceLoader.load("res://scripts/street_props_root.gd") as Script
	st.check(sp_script != null, "M2.2 street_props_root.gd loads")
	if sp_script != null:
		var sp_node: Node3D = sp_script.new()
		var sp_res: Dictionary = sp_node.build_from_blueprint(bp, {})
		st.check(bool(sp_res.get("ok", false)), "M2.2 StreetProps build ok")
		st.check(int(sp_res.get("lamp_count", 0)) > 0, "M2.2 lamp_count > 0")
		st.check(int(sp_res.get("road_dash_count", 0)) > 0, "M2.2 road_dash_count > 0")
		st.check(int(sp_res.get("prop_count", 0)) > 0, "M2.2 prop_count > 0")
		st.check(int(sp_res.get("canal_parapet_count", 0)) > 100, "M4.5.2 canal 3D parapets emitted > 100")
		st.check_eq((bp.get("perimeter_fence_mask", PackedByteArray()) as PackedByteArray).size(), 16384, "MapBlueprint perimeter_fence_mask size 16384")
		st.check(int(sp_res.get("perimeter_fence_count", 0)) > 0, "StreetProps perimeter_fence_count > 0")
		st.check(int(sp_res.get("surface_count", 0)) <= 2 and int(sp_res.get("surface_count", 0)) > 0, "M2.2 batched into <= 2 surfaces")
		st.check(int(sp_res.get("triangle_count", 0)) > 0, "M2.2 triangle_count > 0")
		for c in sp_node.get_children():
			c.free()
		sp_node.free()

	# 12. CityLightmapBaker checks (M2.3 + M4.5.1)
	var lm_script: Script = ResourceLoader.load("res://scripts/city_lightmap_baker.gd") as Script
	st.check(lm_script != null, "M2.3 city_lightmap_baker.gd loads")
	if lm_script != null:
		var lm_res: Dictionary = lm_script.bake_from_blueprint(bp, Vector3(0.35, -0.71, 0.61).normalized())
		st.check(bool(lm_res.get("ok", false)), "M2.3 CityLightmapBaker ok")
		st.check_eq(int(lm_res.get("size", 0)), 256, "M4.5.1 lightmap size 256")
		st.check_eq(int(lm_res.get("baked_lights", 0)), 173, "M2.3 baked_lights 173")
		st.check_eq(int(lm_res.get("baked_casters", 0)), 214, "M2.3 baked_casters 214")
		var lm_img: Image = lm_res.get("lightmap_image", null)
		var lm_tex: Texture2D = lm_res.get("lightmap_texture", null)
		st.check(lm_img != null and lm_img.get_width() == 256 and lm_img.get_height() == 256, "M4.5.1 lightmap_image 256x256")
		st.check(lm_tex != null, "M2.3 lightmap_texture valid")
		if lm_img != null:
			var has_lit: bool = false
			var has_neon: bool = false
			var has_shadow: bool = false
			for y in range(0, 256, 2):
				for x in range(0, 256, 2):
					var c: Color = lm_img.get_pixel(x, y)
					if c.r > 0.1:
						has_lit = true
					if c.b > 0.1:
						has_neon = true
					if c.a < 0.8:
						has_shadow = true
					if has_lit and has_neon and has_shadow:
						break
				if has_lit and has_neon and has_shadow:
					break
			st.check(has_lit, "M2.3 lightmap has baked lights")
			st.check(has_neon, "M4.5.1 lightmap has colored neon spill")
			st.check(has_shadow, "M2.3 lightmap has baked shadows")

	# 13. Atmosphere & sketchy rain checks (M2.4)
	var rain_shader: Shader = ResourceLoader.load("res://shaders/sketchy_rain.gdshader") as Shader
	st.check(rain_shader != null, "M2.4 sketchy_rain.gdshader loads")

	var atmo_script: Script = ResourceLoader.load("res://scripts/atmosphere_controller.gd") as Script
	st.check(atmo_script != null, "M2.4 atmosphere_controller.gd loads")
	if atmo_script != null:
		var atmo_node: Node3D = atmo_script.new()
		atmo_node._ready()
		var atmo_status: Dictionary = atmo_node.get_atmosphere_status()
		st.check(bool(atmo_status.get("rain_shader_ready", false)), "M2.4 rain_shader_ready")
		st.check(bool(atmo_status.get("fog_enabled", false)), "M2.4 fog_enabled")
		st.check(float(atmo_status.get("fog_height_density", 0.0)) > 0.0, "M2.4 height fog configured")
		st.check_eq(int(atmo_status.get("max_active_lights", 0)), 16, "M2.4 max_active_lights == 16")
		for c in atmo_node.get_children():
			c.free()
		atmo_node.free()

	# 14. Character3DRig & Skeleton3D checks (M3.1)
	var char_shader: Shader = ResourceLoader.load("res://shaders/neo_character.gdshader") as Shader
	st.check(char_shader != null, "M3.1 neo_character.gdshader loads")

	var rig_script: Script = ResourceLoader.load("res://scripts/character_3d_rig.gd") as Script
	st.check(rig_script != null, "M3.1 character_3d_rig.gd loads")
	if rig_script != null:
		for role in ["agent", "police", "enemy", "civilian"]:
			var rig: Node3D = rig_script.new()
			rig.setup(role, 0.5)
			var skel: Skeleton3D = rig.get_skeleton()
			var sock: Node3D = rig.get_right_hand_socket()
			var atree: AnimationTree = rig.get_animation_tree()
			st.check(skel != null and skel.get_bone_count() == 10, "M3.1 10-bone Skeleton3D: " + role)
			st.check(sock != null and sock.name == "RightHandSocket" and String(sock.get_meta("bone_name", "")) == "RightHand", "M3.1 RightHandSocket: " + role)
			st.check(atree != null and atree.tree_root != null, "M3.1 AnimationTree state machine: " + role)
			st.check_eq(rig.get_state_name(), "Idle", "M3.1 initial state Idle: " + role)
			rig.set_moving(true, true)
			st.check_eq(rig.get_state_name(), "Run", "M3.1 transition Run: " + role)
			rig.set_dead(true)
			st.check_eq(rig.get_state_name(), "Death", "M3.1 transition Death: " + role)
			if skel != null:
				for sc in skel.get_children():
					sc.free()
			for c in rig.get_children():
				c.free()
			rig.free()

	# 15. Skeletal combat animations & 3D weapons checks (M3.2)
	var cmf_script: Script = ResourceLoader.load("res://scripts/character_mesh_factory.gd") as Script
	st.check(cmf_script != null, "M3.2 character_mesh_factory.gd loads")
	if cmf_script != null:
		var lib: AnimationLibrary = cmf_script.get_shared_animation_library()
		st.check(lib != null, "M3.2 shared AnimationLibrary created")
		if lib != null:
			for anim_name in ["Idle", "Walk", "Run", "Aim", "Shoot", "Hit", "Death"]:
				st.check(lib.has_animation(anim_name), "M3.2 animation clip present: " + anim_name)
		for wep_id in ["uzi", "minigun", "laser", "rocket"]:
			var wm: ArrayMesh = cmf_script.get_weapon_mesh(wep_id)
			st.check(wm != null and wm.get_surface_count() == 1, "M3.2 weapon mesh valid: " + wep_id)
			var m_off: Vector3 = cmf_script.get_weapon_muzzle_local_offset(wep_id)
			st.check(m_off.z > 0.2, "M3.2 weapon muzzle offset forward: " + wep_id)

	if rig_script != null:
		var rig_w: Node3D = rig_script.new()
		rig_w.setup("agent", 0.0)
		rig_w.equip_weapon("minigun")
		st.check_eq(rig_w.get_equipped_weapon_id(), "minigun", "M3.2 rig equipped minigun")
		rig_w.set_aiming(true)
		st.check_eq(rig_w.get_state_name(), "Aim", "M3.2 rig Aim state")
		rig_w.play_shoot()
		st.check_eq(rig_w.get_state_name(), "Shoot", "M3.2 rig Shoot state")
		rig_w.play_hit()
		st.check_eq(rig_w.get_state_name(), "Hit", "M3.2 rig Hit state")
		var skel_w: Skeleton3D = rig_w.get_skeleton()
		if skel_w != null:
			for sc in skel_w.get_children():
				sc.free()
		for c in rig_w.get_children():
			c.free()
		rig_w.free()

	# 16. Stylized 3D vehicles checks (M3.3)
	var vf_script: Script = ResourceLoader.load("res://scripts/vehicle_mesh_factory.gd") as Script
	var vr_script: Script = ResourceLoader.load("res://scripts/vehicle_3d_rig.gd") as Script
	var ent_script: Script = ResourceLoader.load("res://scripts/entities_root.gd") as Script
	st.check(vf_script != null and vr_script != null and ent_script != null, "M3.3 vehicle scripts load")
	if vf_script != null and vr_script != null:
		for arch in ["sedan", "police", "armored_van"]:
			var vm: ArrayMesh = vf_script.get_vehicle_mesh(arch)
			st.check(vm != null and vm.get_surface_count() == 1, "M3.3 vehicle mesh valid: " + arch)
			var gm: ArrayMesh = vr_script.get_light_glow_mesh(arch)
			st.check(gm != null and gm.get_surface_count() == 1, "M4.5.1 vehicle light glow mesh valid: " + arch)
			var vr: CharacterBody3D = vr_script.new()
			vr.setup(arch, 1.0, 0, 1)
			st.check_eq(vr.get_archetype(), arch, "M3.3 Vehicle3DRig archetype: " + arch)
			var ext: Vector3 = vr.get_collision_extents()
			st.check(ext.x > 1.0 and ext.y > 1.0 and ext.z > 3.0, "M3.3 vehicle collision extents: " + arch)
			_free_node_recursive(vr)
	if ent_script != null:
		var ent_node: Node3D = ent_script.new()
		var ent_res: Dictionary = ent_node.spawn_from_level(lvl.get("things", []), hm, 4.0)
		st.check(bool(ent_res.get("ok", false)), "M3.3 EntitiesRoot spawn_from_level ok")
		st.check_eq(int(ent_res.get("persons_spawned", 0)), 201, "M3.3 201 3D NPCs spawned")
		st.check_eq(int(ent_res.get("vehicles_spawned", 0)), 13, "M3.3 13 3D vehicles spawned")
		_free_node_recursive(ent_node)

	# 17. Physics layers, RVO avoidance & vehicle collisions checks (M4.1)
	var pl_script: Script = ResourceLoader.load("res://scripts/physics_layers.gd") as Script
	var au_script: Script = ResourceLoader.load("res://scripts/agent_unit.gd") as Script
	st.check(pl_script != null and au_script != null, "M4.1 physics_layers and agent_unit load")
	if pl_script != null:
		var layer_sum: int = (
			pl_script.LAYER_TERRAIN
			| pl_script.LAYER_BUILDINGS
			| pl_script.LAYER_AGENTS
			| pl_script.LAYER_NPC
			| pl_script.LAYER_VEHICLES
			| pl_script.LAYER_PROJECTILES
			| pl_script.LAYER_DEBRIS
		)
		st.check_eq(layer_sum, 127, "M4.1 all 7 physics layers distinct")
		st.check((pl_script.MASK_PROJECTILE_HIT & pl_script.LAYER_NPC) != 0, "M4.1 projectiles hit NPC layer")
		st.check((pl_script.MASK_PROJECTILE_HIT & pl_script.LAYER_VEHICLES) != 0, "M4.1 projectiles hit Vehicles layer")
		st.check((pl_script.MASK_DEBRIS & pl_script.LAYER_AGENTS) == 0, "M4.1 debris ignores agents")
	if au_script != null and pl_script != null:
		var au: CharacterBody3D = au_script.new()
		au.setup(0, Vector3.ZERO)
		st.check_eq(au.collision_layer, pl_script.LAYER_AGENTS, "M4.1 AgentUnit collision_layer")
		st.check_eq(au.collision_mask, pl_script.MASK_UNIT_MOVE, "M4.1 AgentUnit collision_mask")
		var nav_ag: NavigationAgent3D = au.get_node_or_null("NavAgent") as NavigationAgent3D
		st.check(nav_ag != null and nav_ag.avoidance_enabled, "M4.1 AgentUnit RVO avoidance enabled")
		_free_node_recursive(au)
	if vr_script != null and pl_script != null:
		var vr_p: CharacterBody3D = vr_script.new()
		vr_p.setup("police", 0.0, 0, 8)
		st.check_eq(vr_p.collision_layer, pl_script.LAYER_VEHICLES, "M4.1 Vehicle collision_layer")
		st.check_eq(vr_p.collision_mask, pl_script.MASK_VEHICLE_COLLIDE, "M4.1 Vehicle collision_mask")
		st.check(vr_p.get_node_or_null("VehicleCollider") != null, "M4.1 VehicleCollider present")
		st.check(vr_p.get_node_or_null("VehicleNavObstacle") != null, "M4.1 VehicleNavObstacle present")
		var dmg_res: Dictionary = vr_p.apply_damage(500.0)
		st.check(bool(dmg_res.get("killed", false)) and vr_p.is_destroyed(), "M4.1 Vehicle apply_damage destroys")
		_free_node_recursive(vr_p)

	# 18. Async chunked NavigationRegion3D rebaking checks (M4.2)
	var nav_script: Script = ResourceLoader.load("res://scripts/navigation_root.gd") as Script
	st.check(nav_script != null, "M4.2 navigation_root.gd loads")
	if nav_script != null:
		var nav_node: Node3D = nav_script.new()
		st.check(nav_node.has_method("rebake_chunk_async"), "M4.2 NavigationRoot has rebake_chunk_async")
		st.check(nav_node.has_method("rebake_world_area"), "M4.2 NavigationRoot has rebake_world_area")
		st.check(nav_node.has_method("get_async_stats"), "M4.2 NavigationRoot has get_async_stats")
		st.check(nav_node.has_signal("chunk_rebaked"), "M4.2 NavigationRoot has chunk_rebaked signal")
		var stats0: Dictionary = nav_node.get_async_stats()
		st.check_eq(int(stats0.get("inflight", -1)), 0, "M4.2 initial inflight == 0")
		st.check_eq(int(stats0.get("queued", -1)), 0, "M4.2 initial queued == 0")
		st.check_eq(int(stats0.get("started", -1)), 0, "M4.2 initial started == 0")
		st.check_eq(int(stats0.get("completed", -1)), 0, "M4.2 initial completed == 0")
		var bad_chunk: Dictionary = nav_node.rebake_chunk_async(-1, 0)
		st.check(not bool(bad_chunk.get("ok", true)), "M4.2 out-of-bounds rebake_chunk_async returns ok=false")
		nav_node.build_from_scene(null, null)
		var area_res: Dictionary = nav_node.rebake_world_area(Vector3(128.0, 0.0, 128.0), 8.0, false)
		st.check(bool(area_res.get("ok", false)), "M4.2 rebake_world_area ok=true")
		st.check(int(area_res.get("rebaked_chunks", 0)) >= 1, "M4.2 rebake_world_area touches >= 1 chunk")
		_free_node_recursive(nav_node)

	# 19. 3D destruction, RigidBody3D debris, PBR craters & vehicle explosions (M4.3)
	var dc_script: Script = ResourceLoader.load("res://scripts/destruction_controller.gd") as Script
	var tr_script: Script = ResourceLoader.load("res://scripts/terrain_root.gd") as Script
	var ws_script: Script = ResourceLoader.load("res://scripts/weapon_system.gd") as Script
	st.check(dc_script != null and tr_script != null and ws_script != null, "M4.3 destruction scripts load")
	if vr_script != null:
		var vr_s: CharacterBody3D = vr_script.new()
		vr_s.setup("sedan", 0.0, 0, 1)
		var vr_p2: CharacterBody3D = vr_script.new()
		vr_p2.setup("police", 0.0, 0, 8)
		var vr_v: CharacterBody3D = vr_script.new()
		vr_v.setup("armored_van", 0.0, 0, 5)
		st.check(vr_s.has_method("get_explosion_radius") and vr_s.has_method("get_explosion_damage"), "M4.3 Vehicle3DRig explosion specs present")
		st.check(vr_v.get_explosion_radius() > vr_p2.get_explosion_radius() and vr_p2.get_explosion_radius() > vr_s.get_explosion_radius(), "M4.3 armored_van > police > sedan explosion radius")
		st.check(vr_v.get_explosion_damage() > vr_p2.get_explosion_damage() and vr_p2.get_explosion_damage() > vr_s.get_explosion_damage(), "M4.3 armored_van > police > sedan explosion damage")
		_free_node_recursive(vr_s)
		_free_node_recursive(vr_p2)
		_free_node_recursive(vr_v)
	if ws_script != null:
		var ws_node: Node3D = ws_script.new()
		st.check(ws_node.has_method("trigger_secondary_explosion"), "M4.3 WeaponSystem has trigger_secondary_explosion")
		_free_node_recursive(ws_node)
	if dc_script != null and vr_script != null and pl_script != null:
		var dc_node: Node3D = dc_script.new()
		var test_veh: CharacterBody3D = vr_script.new()
		test_veh.setup("sedan", 0.0, 0, 1)
		st.check(dc_node.register_vehicle(test_veh), "M4.3 register_vehicle returns true")
		st.check_eq(dc_node.get_registered_vehicle_count(), 1, "M4.3 registered vehicle count == 1")
		var burst_n: int = dc_node.spawn_debris_burst(Vector3.ZERO, 6, "concrete")
		st.check_eq(burst_n, 6, "M4.3 spawn_debris_burst spawns 6")
		st.check_eq(dc_node.get_active_debris_count(), 6, "M4.3 active debris count == 6")
		var rb_ok: bool = true
		for ch in dc_node.get_children():
			if not (ch is RigidBody3D):
				rb_ok = false
				break
			var rb := ch as RigidBody3D
			if rb.collision_layer != pl_script.LAYER_DEBRIS or rb.collision_mask != pl_script.MASK_DEBRIS:
				rb_ok = false
				break
		st.check(rb_ok, "M4.3 all spawned debris are RigidBody3D on LAYER_DEBRIS/MASK_DEBRIS")
		_free_node_recursive(test_veh)
		_free_node_recursive(dc_node)
	if tr_script != null:
		var tr_node: Node3D = tr_script.new()
		var arr_mesh := ArrayMesh.new()
		var surf: Array = []
		surf.resize(Mesh.ARRAY_MAX)
		var v_arr := PackedVector3Array([
			Vector3(0.0, 0.0, 0.0), Vector3(8.0, 0.0, 0.0), Vector3(8.0, 0.0, 8.0),
			Vector3(0.0, 0.0, 0.0), Vector3(8.0, 0.0, 8.0), Vector3(0.0, 0.0, 8.0),
		])
		var n_arr := PackedVector3Array([
			Vector3.UP, Vector3.UP, Vector3.UP,
			Vector3.UP, Vector3.UP, Vector3.UP,
		])
		surf[Mesh.ARRAY_VERTEX] = v_arr
		surf[Mesh.ARRAY_NORMAL] = n_arr
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surf)
		var mesh_res: Dictionary = tr_node.deform_crater_mesh(arr_mesh, Vector3(0.0, 0.0, 0.0), 4.0, 1.0)
		st.check(bool(mesh_res.get("touched", false)), "M4.3 deform_crater_mesh touched test mesh")
		var post_mesh := mesh_res.get("mesh", null) as ArrayMesh
		var post_arrays: Array = post_mesh.surface_get_arrays(0)
		var post_verts: PackedVector3Array = post_arrays[Mesh.ARRAY_VERTEX]
		var post_colors: PackedColorArray = post_arrays[Mesh.ARRAY_COLOR]
		st.check(post_verts[0].y < -0.5, "M4.3 crater center vertex depressed")
		st.check(post_colors.size() == 6 and post_colors[0].r < 0.2, "M4.3 crater vertex color scorched")

		var chunk_node := Node3D.new()
		chunk_node.name = "Chunk_0_0"
		var body := StaticBody3D.new()
		body.name = "TerrainBody"
		var col := CollisionShape3D.new()
		col.name = "TerrainCollider"
		var concave := ConcavePolygonShape3D.new()
		concave.set_faces(v_arr)
		col.shape = concave
		body.add_child(col)
		chunk_node.add_child(body)
		tr_node.add_child(chunk_node)
		var deformed_c: int = tr_node.deform_crater(Vector3(0.0, 0.0, 0.0), 4.0, 1.0)
		st.check_eq(deformed_c, 1, "M4.3 deform_crater deformed test collider chunk")
		st.check((col.shape as ConcavePolygonShape3D).get_faces()[0].y < -0.5, "M4.3 crater collider depressed")
		_free_node_recursive(tr_node)

	# 20. Negative error-handling check
	var missing_mad: Dictionary = core.parse_mad_file("/nonexistent.mad")
	st.check(not bool(missing_mad.get("ok", true)), "Missing MAD returns ok=false")
	var missing_bp: Dictionary = core.build_map_blueprint("/nonexistent.mad")
	st.check(not bool(missing_bp.get("ok", true)), "Missing MAD in build_map_blueprint returns ok=false")

	return {
		"ok": st.failed == 0,
		"passed": st.passed,
		"failed": st.failed,
		"errors": st.errors,
	}
