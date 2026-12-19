extends Node3D

const Phase1SmokeTest = preload("res://scripts/phase1_smoke_test.gd")
const SHADER_WATER = preload("res://shaders/water.gdshader")
const SHADER_WET_ASPHALT = preload("res://shaders/wet_asphalt.gdshader")
const SHADER_CONCRETE = preload("res://shaders/concrete.gdshader")
const SHADER_FOLIAGE = preload("res://shaders/foliage_ground.gdshader")
const SHADER_BUILDING = preload("res://shaders/building_facade.gdshader")
const SHADER_VEHICLE = preload("res://shaders/vehicle_metal.gdshader")

@onready var camera_rig: Node3D = $CameraRig
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var atmosphere: Node3D = $Atmosphere
@onready var terrain_root: Node3D = $TerrainRoot
@onready var buildings_root: Node3D = $BuildingsRoot
@onready var navigation_root: Node3D = $NavigationRoot
@onready var entities_root: Node3D = $EntitiesRoot
@onready var squad_controller: Node3D = $SquadController
@onready var weapon_system: Node3D = $WeaponSystem
@onready var destruction_controller: Node3D = $DestructionController
@onready var visual_mode: Node = $VisualModeController
@onready var status_label: Label = $HUD/StatusLabel

var _base_summary: String = ""
var _is_test_mode: bool = false


func _make_shader_material(
	shader: Shader,
	albedo_tex: Variant,
	emission_tex: Variant,
	fallback_col: Color,
	emission_strength: float = 1.6
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("fallback_color", fallback_col)
	mat.set_shader_parameter("emission_strength", emission_strength)
	if albedo_tex is Texture2D:
		var tex := albedo_tex as Texture2D
		mat.set_shader_parameter("albedo_tex_nearest", tex)
		mat.set_shader_parameter("albedo_tex_linear", tex)
		mat.set_shader_parameter("use_texture", true)
	else:
		mat.set_shader_parameter("use_texture", false)
	if emission_tex is Texture2D:
		mat.set_shader_parameter("emission_tex", emission_tex as Texture2D)
		mat.set_shader_parameter("has_emission", true)
	else:
		mat.set_shader_parameter("has_emission", false)
	return mat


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
		_is_test_mode = true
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

	if atmosphere != null:
		var spawned_lights: int = atmosphere.spawn_map_lights(full_lights, 4.0)
		atmosphere.set_follow_target(camera_rig)
		print("[SW] Atmosphere ready: lights=%d glow=true fog=true rain=true" % spawned_lights)

	var pal_res: Dictionary = core.load_palette(pal_path)
	var pal_ok: bool = bool(pal_res.get("ok", false))
	var pal_colors: PackedColorArray = pal_res.get("colors", PackedColorArray())
	print(
		"[SW] Palette: ok=%s is_6bit=%s colors=%d path=%s"
		% [str(pal_ok), str(pal_res.get("is_6bit_source", false)), pal_colors.size(), pal_path]
	)

	var tex_summary := "skipped (data dir not found)"
	var water_mats: Array = []
	var asphalt_mats: Array = []
	var concrete_mats: Array = []
	var foliage_mats: Array = []
	var building_materials: Array = []
	var vehicle_materials: Array = []
	var terrain_materials_flat: Array = []
	for _i in range(6):
		water_mats.append(null)
		asphalt_mats.append(null)
		concrete_mats.append(null)
		foliage_mats.append(null)
		building_materials.append(null)
		vehicle_materials.append(null)

	if not data_dir.is_empty() and FileAccess.file_exists(data_dir.path_join("tex00.dat")):
		var pack_res: Dictionary = core.load_texture_pack(data_dir, pal_path, true, true)
		var loaded_count: int = int(pack_res.get("loaded_count", 0))
		print("[SW] Texture pack: ok=%s loaded=%d/6 dir=%s" % [str(pack_res.get("ok", false)), loaded_count, data_dir])
		var pages: Array = pack_res.get("pages", [])
		for i in range(pages.size()):
			var page: Dictionary = pages[i]
			var albedo_tex: Variant = page.get("albedo_texture", null)
			var emission_tex: Variant = page.get("emission_texture", null)
			if i < 6 and albedo_tex is Texture2D:
				var wm := _make_shader_material(SHADER_WATER, albedo_tex, emission_tex, Color(0.10, 0.14, 0.19, 1.0), 1.4)
				var am := _make_shader_material(SHADER_WET_ASPHALT, albedo_tex, emission_tex, Color(0.16, 0.17, 0.19, 1.0), 1.6)
				var cm := _make_shader_material(SHADER_CONCRETE, albedo_tex, emission_tex, Color(0.24, 0.25, 0.27, 1.0), 1.6)
				var fm := _make_shader_material(SHADER_FOLIAGE, albedo_tex, emission_tex, Color(0.18, 0.24, 0.16, 1.0), 1.4)
				water_mats[i] = wm
				asphalt_mats[i] = am
				concrete_mats[i] = cm
				foliage_mats[i] = fm
				terrain_materials_flat.append_array([wm, am, cm, fm])
				building_materials[i] = _make_shader_material(SHADER_BUILDING, albedo_tex, emission_tex, Color(0.22, 0.25, 0.30, 1.0), 2.1)
				vehicle_materials[i] = _make_shader_material(SHADER_VEHICLE, albedo_tex, emission_tex, Color(0.28, 0.31, 0.36, 1.0), 1.7)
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

	var terrain_category_materials: Dictionary = {
		0: water_mats,
		1: asphalt_mats,
		2: concrete_mats,
		3: foliage_mats,
	}
	var fallback_mat := _make_shader_material(SHADER_CONCRETE, null, null, Color(0.16, 0.18, 0.21, 1.0), 1.4)
	terrain_materials_flat.append(fallback_mat)
	var terrain_summary := "skipped"
	if terrain_root != null:
		var t_res: Dictionary = terrain_root.build_from_mad(core, map_path, terrain_category_materials, fallback_mat)
		var cat_counts: Dictionary = t_res.get("category_counts", {})
		print(
			"[SW] Terrain built: ok=%s chunks=%s meshes=%s static_bodies=%s tris=%s surfaces=%s world_size=%.1fm"
			% [
				str(t_res.get("ok", false)),
				str(t_res.get("chunk_count", 0)),
				str(t_res.get("mesh_instances", 0)),
				str(t_res.get("static_bodies", 0)),
				str(t_res.get("total_triangles", 0)),
				str(t_res.get("total_surfaces", 0)),
				float(t_res.get("world_size_m", 0.0)),
			]
		)
		print(
			"[SW] Terrain surfaces: water=%d asphalt=%d concrete=%d foliage=%d"
			% [
				int(cat_counts.get("water", 0)),
				int(cat_counts.get("asphalt", 0)),
				int(cat_counts.get("concrete", 0)),
				int(cat_counts.get("foliage", 0)),
			]
		)
		terrain_summary = "ok=%s chunks=%s tris=%s" % [
			str(t_res.get("ok", false)),
			str(t_res.get("chunk_count", 0)),
			str(t_res.get("total_triangles", 0)),
		]

	var building_fallback_mat := _make_shader_material(SHADER_BUILDING, null, null, Color(0.22, 0.25, 0.30, 1.0), 2.1)
	var vehicle_fallback_mat := _make_shader_material(SHADER_VEHICLE, null, null, Color(0.28, 0.31, 0.36, 1.0), 1.7)
	var buildings_summary := "skipped"
	if buildings_root != null:
		var b_res: Dictionary = buildings_root.build_from_mad(core, map_path, building_materials, building_fallback_mat)
		print(
			"[SW] Buildings built: ok=%s objects=%s meshes=%s static_bodies=%s tris=%s surfaces=%s skipped_faces=%s"
			% [
				str(b_res.get("ok", false)),
				str(b_res.get("object_count", 0)),
				str(b_res.get("mesh_instances", 0)),
				str(b_res.get("static_bodies", 0)),
				str(b_res.get("total_triangles", 0)),
				str(b_res.get("total_surfaces", 0)),
				str(b_res.get("skipped_faces", 0)),
			]
		)
		buildings_summary = "ok=%s obj=%s tris=%s" % [
			str(b_res.get("ok", false)),
			str(b_res.get("object_count", 0)),
			str(b_res.get("total_triangles", 0)),
		]

	var nav_summary := "skipped"
	if navigation_root != null:
		var nav_res: Dictionary = navigation_root.build_from_scene(terrain_root, buildings_root)
		var rebake_res: Dictionary = navigation_root.rebake_chunk(4, 5)
		print(
			"[SW] Navigation built: ok=%s chunks=%s/%s verts=%s polys=%s bake_ms=%.1f rebake_ms=%.1f"
			% [
				str(nav_res.get("ok", false)),
				str(nav_res.get("active_chunks", 0)),
				str(nav_res.get("total_chunks", 0)),
				str(nav_res.get("total_vertices", 0)),
				str(nav_res.get("total_polygons", 0)),
				float(nav_res.get("bake_ms", 0.0)),
				float(rebake_res.get("bake_ms", 0.0)),
			]
		)
		nav_summary = "chunks=%s/%s polys=%s" % [
			str(nav_res.get("active_chunks", 0)),
			str(nav_res.get("total_chunks", 0)),
			str(nav_res.get("total_polygons", 0)),
		]

	if destruction_controller != null:
		destruction_controller.setup(weapon_system, terrain_root, buildings_root, navigation_root)
		var dest_count: int = int(buildings_root.get_destructible_count()) if buildings_root != null else 0
		print("[SW] DestructionController ready: destructible_buildings=%d" % dest_count)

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
	var initial_focus := Vector3(256.0, 0.0, 256.0)
	for thing in lvl_things:
		var t_dict: Dictionary = thing
		var t_type: int = int(t_dict.get("type", 0))
		var t_sub: int = int(t_dict.get("sub_type", 0))
		if t_type == 3 and (t_sub == 1 or t_sub == 2):
			var mp: Vector3i = t_dict.get("map_pos", Vector3i(16384, 0, 16384))
			initial_focus = Vector3(float(mp.x), float(mp.y), float(mp.z)) * (4.0 / 256.0)
			break
	if camera_rig != null:
		camera_rig.focus_on(initial_focus, 45.0, 48.0, 72.0)
		print("[SW] CameraRig ready: focus=%s yaw=45.0 pitch=48.0 zoom=72.0" % str(initial_focus))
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

	var sprite_packs: Dictionary = {}
	if not sprites_root.is_empty():
		var sets_res: Dictionary = core.list_character_sprite_sets(sprites_root)
		print("[SW] Sprite sets: ok=%s count=%s root=%s" % [str(sets_res.get("ok", false)), str(sets_res.get("count", 0)), sprites_root])
		var anim_filter := PackedStringArray(["running", "running_legs", "walk_legs", "fall"])
		for role in ["agent", "civilian", "police", "enemy"]:
			var spr_res: Dictionary = core.load_character_sprites(sprites_root, role, anim_filter, true)
			if bool(spr_res.get("ok", false)):
				sprite_packs[role] = spr_res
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

	var primveh_meshes: Dictionary = {}
	if not primveh_path.is_empty() and FileAccess.file_exists(primveh_path):
		primveh_meshes = core.build_primveh_meshes(primveh_path, 4.0)

	var entities_summary := "skipped"
	if entities_root != null:
		var cam_node: Camera3D = camera_rig.camera if camera_rig != null else null
		var ent_res: Dictionary = entities_root.spawn_from_level(
			lvl_things,
			mad_heightmap,
			sprite_packs,
			primveh_meshes,
			vehicle_materials,
			vehicle_fallback_mat,
			cam_node,
			4.0
		)
		print(
			"[SW] Entities spawned: ok=%s persons=%s vehicles=%s primveh_models=%s"
			% [
				str(ent_res.get("ok", false)),
				str(ent_res.get("persons_spawned", 0)),
				str(ent_res.get("vehicles_spawned", 0)),
				str(ent_res.get("primveh_models", 0)),
			]
		)
		entities_summary = "persons=%s vehicles=%s" % [
			str(ent_res.get("persons_spawned", 0)),
			str(ent_res.get("vehicles_spawned", 0)),
		]

	var squad_summary := "skipped"
	if squad_controller != null:
		var sq_res: Dictionary = squad_controller.spawn_squad(
			initial_focus,
			mad_heightmap,
			sprite_packs.get("agent", {}),
			camera_rig,
			navigation_root,
			weapon_system
		)
		print("[SW] WeaponSystem ready: weapons=4 (Uzi, Minigun, Laser, Rocket)")
		print(
			"[SW] Squad ready: ok=%s agents=%s selected=%s weapon=%s"
			% [
				str(sq_res.get("ok", false)),
				str(sq_res.get("agents", 0)),
				str(sq_res.get("selected", 0)),
				str(sq_res.get("weapon", "")),
			]
		)
		squad_summary = "%s/%s agents" % [str(sq_res.get("selected", 0)), str(sq_res.get("agents", 0))]

	if visual_mode != null:
		visual_mode.setup(
			atmosphere,
			sun_light,
			entities_root,
			terrain_materials_flat,
			building_materials + [building_fallback_mat],
			vehicle_materials + [vehicle_fallback_mat],
			navigation_root,
			squad_controller
		)
		print("[SW] VisualMode ready: %s" % visual_mode.get_hud_line())

	_base_summary = "%s\nMAP001.MAD ok=%s size=%s parsed=%s obj=%s alt=[%s..%s]\nTerrain %s\nBuildings %s | Nav %s\nEntities %s | Squad %s\nPalette ok=%s (%d colors)\nTextures %s" % [
		banner,
		str(probe.get("ok", false)),
		str(probe.get("size", 0)),
		str(mad_ok),
		str(mad_counts.get("objects", 0)),
		str(mad_res.get("min_alt", 0)),
		str(mad_res.get("max_alt", 0)),
		terrain_summary,
		buildings_summary,
		nav_summary,
		entities_summary,
		squad_summary,
		str(pal_ok),
		pal_colors.size(),
		tex_summary,
	]
	if status_label != null:
		status_label.text = _base_summary


func _process(_delta: float) -> void:
	if _is_test_mode or status_label == null or camera_rig == null:
		return
	var mode_line: String = str(visual_mode.get_hud_line()) if visual_mode != null else ""
	var squad_line: String = str(squad_controller.get_squad_hud_line()) if squad_controller != null else ""
	status_label.text = ("FPS: %d\n" % Engine.get_frames_per_second()) + _base_summary + "\n" + camera_rig.get_camera_status() + "\n" + mode_line + "\n" + squad_line
