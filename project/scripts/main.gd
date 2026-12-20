extends Node3D

const Phase1SmokeTest = preload("res://scripts/phase1_smoke_test.gd")
const CityLightmapBaker = preload("res://scripts/city_lightmap_baker.gd")
const CharacterMeshFactory = preload("res://scripts/character_mesh_factory.gd")
const SHADER_TERRAIN_V2 = preload("res://shaders/terrain_v2.gdshader")
const SHADER_NEO_BUILDING = preload("res://shaders/neo_building.gdshader")

@onready var camera_rig: Node3D = $CameraRig
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var atmosphere: Node3D = $Atmosphere
@onready var terrain_root: Node3D = $TerrainRoot
@onready var buildings_root: Node3D = $BuildingsRoot
@onready var street_props_root: Node3D = $StreetPropsRoot
@onready var navigation_root: Node3D = $NavigationRoot
@onready var entities_root: Node3D = $EntitiesRoot
@onready var squad_controller: Node3D = $SquadController
@onready var weapon_system: Node3D = $WeaponSystem
@onready var destruction_controller: Node3D = $DestructionController
@onready var visual_mode: Node = $VisualModeController
@onready var render_pipeline: Node = $RenderPipelineController
@onready var perf_profiler: Control = $HUD/PerfProfiler
@onready var status_label: Label = $HUD/StatusLabel

var _base_summary: String = ""
var _is_test_mode: bool = false
var _screenshot_path: String = ""
var _screenshot_frames: int = 0
var _screenshot_saved: bool = false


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

	var cmd_args: PackedStringArray = OS.get_cmdline_args()
	cmd_args.append_array(OS.get_cmdline_user_args())
	var cam_override_arg: String = ""
	var focus_bridge_flag: bool = false
	for a in cmd_args:
		if a.begins_with("--screenshot="):
			_screenshot_path = a.substr("--screenshot=".length())
		elif a.begins_with("--cam="):
			cam_override_arg = a.substr("--cam=".length())
		elif a == "--focus-bridge":
			focus_bridge_flag = true
	if not _screenshot_path.is_empty():
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		if status_label != null:
			status_label.visible = false
		if perf_profiler != null:
			perf_profiler.visible = false

	if cmd_args.has("--test-phase1"):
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

	var tex_summary := "3D Neo Cyberpunk"

	var bp_res: Dictionary = core.build_map_blueprint(map_path, level_path, 4.0, 2, 1, true)
	print(
		"[SW] MapBlueprint ready: ok=%s buildings=%s lights=%s traffic=%s spawns=%s cmds=%s objs=%s"
		% [
			str(bp_res.get("ok", false)),
			str(bp_res.get("building_count", 0)),
			str(bp_res.get("light_count", 0)),
			str(bp_res.get("traffic_node_count", 0)),
			str(bp_res.get("spawn_count", 0)),
			str(bp_res.get("command_count", 0)),
			str(bp_res.get("objective_count", 0)),
		]
	)

	var world_size_m: float = float(bp_res.get("world_size_m", 512.0))
	var sun_dir := Vector3(0.35, -0.71, 0.61).normalized()
	if sun_light != null:
		sun_dir = (-sun_light.global_transform.basis.z).normalized()
	var lm_res: Dictionary = CityLightmapBaker.bake_from_blueprint(bp_res, sun_dir)
	var lm_tex: Texture2D = lm_res.get("lightmap_texture", null) as Texture2D
	print(
		"[SW] CityLightmap baked: ok=%s size=%s lights=%s casters=%s bake_ms=%.1f"
		% [
			str(lm_res.get("ok", false)),
			str(lm_res.get("size", 0)),
			str(lm_res.get("baked_lights", 0)),
			str(lm_res.get("baked_casters", 0)),
			float(lm_res.get("bake_ms", 0.0)),
		]
	)

	var splat_tex: Texture2D = bp_res.get("splat_texture", null) as Texture2D
	var asphalt_tex: Texture2D = ResourceLoader.load("res://assets_3d/textures/asphalt_wet_ink.png") as Texture2D
	var concrete_tex: Texture2D = ResourceLoader.load("res://assets_3d/textures/concrete_sidewalk_ink.png") as Texture2D
	var facade_tex: Texture2D = ResourceLoader.load("res://assets_3d/textures/facade_brutalist_ink.png") as Texture2D
	var roof_tex: Texture2D = ResourceLoader.load("res://assets_3d/textures/roof_concrete_ink.png") as Texture2D

	var terrain_v2_mat := ShaderMaterial.new()
	terrain_v2_mat.shader = SHADER_TERRAIN_V2
	terrain_v2_mat.set_shader_parameter("world_size_m", world_size_m)
	if splat_tex != null:
		terrain_v2_mat.set_shader_parameter("splat_tex", splat_tex)
	if lm_tex != null:
		terrain_v2_mat.set_shader_parameter("city_lightmap_tex", lm_tex)
		terrain_v2_mat.set_shader_parameter("has_city_lightmap", true)
	if asphalt_tex != null and concrete_tex != null:
		terrain_v2_mat.set_shader_parameter("asphalt_tex", asphalt_tex)
		terrain_v2_mat.set_shader_parameter("concrete_tex", concrete_tex)
		terrain_v2_mat.set_shader_parameter("has_surface_textures", true)

	var terrain_summary := "skipped"
	if terrain_root != null:
		var t_res: Dictionary = terrain_root.build_terrain_v2(core, map_path, splat_tex, terrain_v2_mat, 4.0)
		var cat_counts: Dictionary = t_res.get("category_counts", {})
		print(
			"[SW] TerrainV2 built: ok=%s chunks=%s meshes=%s static_bodies=%s tris=%s surfaces=%s world_size=%.1fm"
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
		terrain_summary = "ok=%s chunks=%s surfaces=%s tris=%s" % [
			str(t_res.get("ok", false)),
			str(t_res.get("chunk_count", 0)),
			str(t_res.get("total_surfaces", 0)),
			str(t_res.get("total_triangles", 0)),
		]

	var building_role_mats: Dictionary = {}
	for mode_idx in range(3):
		var b_mat := ShaderMaterial.new()
		b_mat.shader = SHADER_NEO_BUILDING
		b_mat.set_shader_parameter("material_mode", mode_idx)
		b_mat.set_shader_parameter("world_size_m", world_size_m)
		if mode_idx == 0 and lm_tex != null:
			b_mat.set_shader_parameter("city_lightmap_tex", lm_tex)
			b_mat.set_shader_parameter("has_city_lightmap", true)
		if mode_idx == 0 and facade_tex != null and roof_tex != null:
			b_mat.set_shader_parameter("facade_tex", facade_tex)
			b_mat.set_shader_parameter("roof_tex", roof_tex)
			b_mat.set_shader_parameter("has_building_textures", true)
		building_role_mats[mode_idx] = b_mat

	var buildings_summary := "skipped"
	if buildings_root != null:
		var b_res: Dictionary = buildings_root.build_from_blueprint(bp_res.get("buildings", []), building_role_mats, lm_tex != null)
		print(
			"[SW] ModularBuildings built: ok=%s objects=%s meshes=%s static_bodies=%s tris=%s surfaces=%s"
			% [
				str(b_res.get("ok", false)),
				str(b_res.get("object_count", 0)),
				str(b_res.get("mesh_instances", 0)),
				str(b_res.get("static_bodies", 0)),
				str(b_res.get("total_triangles", 0)),
				str(b_res.get("total_surfaces", 0)),
			]
		)
		buildings_summary = "ok=%s obj=%s tris=%s" % [
			str(b_res.get("ok", false)),
			str(b_res.get("object_count", 0)),
			str(b_res.get("total_triangles", 0)),
		]

	if street_props_root != null:
		var sp_res: Dictionary = street_props_root.build_from_blueprint(bp_res, building_role_mats)
		print(
			"[SW] StreetProps built: ok=%s lamps=%s road_dashes=%s props=%s canal_parapets=%s tris=%s surfaces=%s"
			% [
				str(sp_res.get("ok", false)),
				str(sp_res.get("lamp_count", 0)),
				str(sp_res.get("road_dash_count", 0)),
				str(sp_res.get("prop_count", 0)),
				str(sp_res.get("canal_parapet_count", 0)),
				str(sp_res.get("triangle_count", 0)),
				str(sp_res.get("surface_count", 0)),
			]
		)

	var nav_summary := "skipped"
	if navigation_root != null:
		var nav_res: Dictionary = navigation_root.build_from_scene(terrain_root, buildings_root)
		var rebake_res: Dictionary = navigation_root.rebake_chunk_async(4, 5)
		print(
			"[SW] Navigation built: ok=%s chunks=%s/%s verts=%s polys=%s bake_ms=%.1f async_rebake_collect_ms=%.2f"
			% [
				str(nav_res.get("ok", false)),
				str(nav_res.get("active_chunks", 0)),
				str(nav_res.get("total_chunks", 0)),
				str(nav_res.get("total_vertices", 0)),
				str(nav_res.get("total_polygons", 0)),
				float(nav_res.get("bake_ms", 0.0)),
				float(rebake_res.get("collect_ms", 0.0)),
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
		var cam_focus: Vector3 = initial_focus
		var cam_yaw: float = 45.0
		var cam_pitch: float = 46.0
		var cam_zoom: float = 44.0
		if focus_bridge_flag:
			var found_bridge: bool = false
			var cats_bp: PackedByteArray = bp_res.get("surface_categories", PackedByteArray())
			var sh_bp: PackedFloat32Array = bp_res.get("smooth_heights_m", PackedFloat32Array())
			var fallback_bridge_pos: Vector3 = Vector3.ZERO
			var has_fallback_bridge: bool = false
			# First prefer an inner-city bridge_or_overpass whose footprint touches water
			for b_item in bp_res.get("buildings", []):
				var b_d: Dictionary = b_item
				if str(b_d.get("archetype", "")) != "bridge_or_overpass":
					continue
				var bc: Vector3 = b_d.get("center", initial_focus)
				var btx: int = clampi(int(floor(bc.x / 4.0)), 2, 125)
				var btz: int = clampi(int(floor(bc.z / 4.0)), 2, 125)
				var near_water: bool = false
				if cats_bp.size() >= 16384:
					for dz in range(-2, 3):
						for dx in range(-2, 3):
							if int(cats_bp[(btz + dz) * 128 + (btx + dx)]) == 0:
								near_water = true
								break
						if near_water:
							break
				if near_water:
					var is_inner: bool = bc.x > 80.0 and bc.x < 432.0 and bc.z > 80.0 and bc.z < 432.0
					if is_inner:
						cam_focus = bc
						cam_pitch = 42.0
						cam_zoom = 34.0
						found_bridge = true
						break
					elif not has_fallback_bridge:
						fallback_bridge_pos = bc
						has_fallback_bridge = true
			if not found_bridge and has_fallback_bridge:
				cam_focus = fallback_bridge_pos
				cam_pitch = 42.0
				cam_zoom = 34.0
				found_bridge = true
			# Fallback: frame a clean straight inner-city canal bank with parapet + water
			if not found_bridge and cats_bp.size() >= 16384:
				for tz in range(20, 108):
					for tx in range(20, 108):
						if int(cats_bp[tz * 128 + tx]) != 0 and int(cats_bp[tz * 128 + tx + 1]) == 0:
							var gy_c: float = sh_bp[tz * 128 + tx] if sh_bp.size() >= 16384 else 0.0
							cam_focus = Vector3((float(tx) + 0.5) * 4.0, gy_c, (float(tz) + 0.5) * 4.0)
							cam_pitch = 42.0
							cam_zoom = 34.0
							found_bridge = true
							break
					if found_bridge:
						break
		if not cam_override_arg.is_empty():
			var c_parts: PackedStringArray = cam_override_arg.split(",")
			if c_parts.size() >= 6:
				cam_focus = Vector3(float(c_parts[0]), float(c_parts[1]), float(c_parts[2]))
				cam_yaw = float(c_parts[3])
				cam_pitch = float(c_parts[4])
				cam_zoom = float(c_parts[5])
		camera_rig.focus_on(cam_focus, cam_yaw, cam_pitch, cam_zoom)
		if (focus_bridge_flag or not cam_override_arg.is_empty()) and atmosphere != null and atmosphere.has_method("set_follow_target"):
			atmosphere.set_follow_target(camera_rig)
		print("[SW] CameraRig ready: focus=%s yaw=%.1f pitch=%.1f zoom=%.1f" % [str(cam_focus), cam_yaw, cam_pitch, cam_zoom])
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

	var entities_summary := "skipped"
	if entities_root != null:
		var ent_res: Dictionary = entities_root.spawn_from_level(
			lvl_things,
			mad_heightmap,
			4.0
		)
		print(
			"[SW] Entities spawned: ok=%s persons=%s(3D) vehicles=%s(3D %s)"
			% [
				str(ent_res.get("ok", false)),
				str(ent_res.get("persons_spawned", 0)),
				str(ent_res.get("vehicles_spawned", 0)),
				str(ent_res.get("vehicle_counts", {})),
			]
		)
		entities_summary = "persons=%s vehicles=%s" % [
			str(ent_res.get("persons_spawned", 0)),
			str(ent_res.get("vehicles_spawned", 0)),
		]
		if destruction_controller != null:
			var reg_v: int = destruction_controller.register_vehicles(entities_root.get_vehicle_rigs())
			print("[SW] DestructionController vehicles registered=%d" % reg_v)

	var squad_summary := "skipped"
	if squad_controller != null:
		var sq_res: Dictionary = squad_controller.spawn_squad(
			initial_focus,
			mad_heightmap,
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

	if render_pipeline != null:
		var cam_node: Camera3D = camera_rig.camera if camera_rig != null else null
		render_pipeline.setup(cam_node)
		var rp_status: Dictionary = render_pipeline.get_status_dict()
		print(
			"[SW] RenderPipeline ready: ink_outline=%s aa=%s"
			% [str(rp_status.get("ink_outline_enabled", false)), str(rp_status.get("aa", "FXAA"))]
		)

	if visual_mode != null:
		visual_mode.setup(atmosphere, sun_light, navigation_root, render_pipeline)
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
	if not _screenshot_path.is_empty() and not _screenshot_saved:
		_screenshot_frames += 1
		if _screenshot_frames >= 20:
			_screenshot_saved = true
			var tex := get_viewport().get_texture()
			var err: int = ERR_UNAVAILABLE
			if tex != null:
				var img: Image = tex.get_image()
				if img != null:
					err = img.save_png(_screenshot_path)
			print("[SW] Screenshot saved: %s (ok=%s)" % [_screenshot_path, str(err == OK)])
			get_tree().quit(0 if err == OK else 1)
			return
	if _is_test_mode or status_label == null or camera_rig == null:
		return
	var mode_line: String = str(visual_mode.get_hud_line()) if visual_mode != null else ""
	var squad_line: String = str(squad_controller.get_squad_hud_line()) if squad_controller != null else ""
	status_label.text = ("FPS: %d\n" % Engine.get_frames_per_second()) + _base_summary + "\n" + camera_rig.get_camera_status() + "\n" + mode_line + "\n" + squad_line
