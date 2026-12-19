extends Node3D

const LIGHT_MERGE_RADIUS_M: float = 15.0
const LIGHT_ACTIVE_RADIUS_M: float = 95.0
const MAX_ACTIVE_MAP_LIGHTS: int = 24

var _world_env: WorldEnvironment = null
var _env: Environment = null
var _lights_root: Node3D = null
var _rain_particles: GPUParticles3D = null
var _follow_target: Node3D = null
var _modern_enabled: bool = true
var _rain_enabled: bool = true
var _lights_enabled: bool = true
var _glow_enabled: bool = true
var _map_lights: Array = []
var _last_light_cull_pos: Vector3 = Vector3(1e9, 1e9, 1e9)


func _ready() -> void:
	_setup_environment()
	_lights_root = Node3D.new()
	_lights_root.name = "MapLights"
	add_child(_lights_root)
	_setup_rain()


func _setup_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.012, 0.018, 0.032, 1.0)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.08, 0.12, 0.20, 1.0)
	_env.ambient_light_energy = 0.09

	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.98

	_env.glow_enabled = true
	_env.glow_intensity = 0.40
	_env.glow_strength = 0.80
	_env.glow_bloom = 0.14
	_env.glow_hdr_threshold = 1.05
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env.set_glow_level(0, 0.0)
	_env.set_glow_level(1, 1.0)
	_env.set_glow_level(2, 0.55)
	_env.set_glow_level(3, 0.0)
	_env.set_glow_level(4, 0.0)
	_env.set_glow_level(5, 0.0)
	_env.set_glow_level(6, 0.0)

	_env.fog_enabled = true
	_env.fog_light_color = Color(0.025, 0.04, 0.075, 1.0)
	_env.fog_density = 0.0022

	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnv"
	_world_env.environment = _env
	add_child(_world_env)


func _setup_rain() -> void:
	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "RainParticles"
	_rain_particles.amount = 1400
	_rain_particles.lifetime = 1.2
	_rain_particles.preprocess = 0.8
	_rain_particles.visibility_aabb = AABB(Vector3(-110.0, -90.0, -110.0), Vector3(220.0, 140.0, 220.0))

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(80.0, 8.0, 80.0)
	proc.direction = Vector3(0.06, -1.0, 0.04).normalized()
	proc.spread = 3.0
	proc.initial_velocity_min = 44.0
	proc.initial_velocity_max = 56.0
	proc.gravity = Vector3(0.0, -14.0, 0.0)
	_rain_particles.process_material = proc

	var streak := QuadMesh.new()
	streak.size = Vector2(0.02, 0.70)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.68, 0.84, 0.98, 0.28)
	streak.material = mat
	_rain_particles.draw_pass_1 = streak

	_rain_particles.emitting = _modern_enabled and _rain_enabled and (DisplayServer.get_name() != "headless")
	add_child(_rain_particles)


func spawn_map_lights(full_lights: Array, tile_size_m: float = 4.0) -> int:
	if _lights_root == null:
		return 0
	for child in _lights_root.get_children():
		child.queue_free()
	_map_lights.clear()
	_last_light_cull_pos = Vector3(1e9, 1e9, 1e9)

	var unit_scale: float = tile_size_m / 256.0
	var candidates: Array = []
	for item in full_lights:
		var fl: Dictionary = item
		var intensity: int = int(fl.get("intensity", 0))
		var true_intensity: int = int(fl.get("true_intensity", 0))
		if intensity == 0 and true_intensity == 0:
			continue

		var pos: Vector3i = fl.get("pos", Vector3i.ZERO)
		var mag: float = clampf(float(maxi(abs(intensity), abs(true_intensity))), 4.0, 64.0)
		var world_pos := Vector3(float(pos.x), float(pos.y), float(pos.z)) * unit_scale + Vector3(0.0, 1.5, 0.0)
		candidates.append({
			"index": int(fl.get("index", candidates.size())),
			"mag": mag,
			"world_pos": world_pos,
		})

	# Keep brighter lights when deduplicating close neighbors
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["mag"]) > float(b["mag"])
	)

	var merge_dist_sq: float = LIGHT_MERGE_RADIUS_M * LIGHT_MERGE_RADIUS_M
	var accepted_positions: Array[Vector3] = []
	var spawned: int = 0

	for entry in candidates:
		var cand: Dictionary = entry
		var wp: Vector3 = cand["world_pos"]
		var too_close: bool = false
		for prev in accepted_positions:
			var dx: float = wp.x - prev.x
			var dz: float = wp.z - prev.z
			if (dx * dx + dz * dz) < merge_dist_sq:
				too_close = true
				break
		if too_close:
			continue

		accepted_positions.append(wp)
		var mag: float = float(cand["mag"])
		var light := OmniLight3D.new()
		light.name = "MapLight_%d" % int(cand["index"])
		light.position = wp
		light.omni_range = clampf(9.0 + mag * 0.30, 11.0, 20.0)
		light.light_energy = clampf(0.70 + mag * 0.045, 0.75, 1.85)
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 65.0
		light.distance_fade_length = 25.0

		if (spawned % 3) == 0:
			light.light_color = Color(0.45, 0.82, 1.0, 1.0)
		else:
			light.light_color = Color(1.0, 0.72, 0.42, 1.0)

		_lights_root.add_child(light)
		_map_lights.append(light)
		spawned += 1

	_lights_root.visible = _modern_enabled and _lights_enabled
	_update_active_lights(true)
	return spawned


func _update_active_lights(force: bool = false) -> void:
	if _map_lights.is_empty() or _follow_target == null:
		return
	var p: Vector3 = _follow_target.global_position
	if not force and p.distance_squared_to(_last_light_cull_pos) < 16.0:
		return
	_last_light_cull_pos = p

	var max_dist_sq: float = LIGHT_ACTIVE_RADIUS_M * LIGHT_ACTIVE_RADIUS_M
	var nearby: Array = []
	for item in _map_lights:
		var light := item as OmniLight3D
		if light == null:
			continue
		light.visible = false
		var lp: Vector3 = light.position
		var dx: float = lp.x - p.x
		var dz: float = lp.z - p.z
		var dist_sq: float = dx * dx + dz * dz
		if dist_sq <= max_dist_sq:
			nearby.append({
				"light": light,
				"dist_sq": dist_sq,
			})

	nearby.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	var limit: int = mini(nearby.size(), MAX_ACTIVE_MAP_LIGHTS)
	for i in range(limit):
		var entry: Dictionary = nearby[i]
		var l_node := entry["light"] as OmniLight3D
		if l_node != null:
			l_node.visible = true


func set_follow_target(target: Node3D) -> void:
	_follow_target = target
	_update_active_lights(true)


func _apply_atmosphere_state() -> void:
	if _env != null:
		_env.glow_enabled = _modern_enabled and _glow_enabled
		_env.fog_enabled = _modern_enabled
		_env.ambient_light_energy = 0.09 if _modern_enabled else 0.95
	if _lights_root != null:
		_lights_root.visible = _modern_enabled and _lights_enabled
	if _rain_particles != null:
		_rain_particles.emitting = _modern_enabled and _rain_enabled and (DisplayServer.get_name() != "headless")


func set_modern_atmosphere(enabled: bool) -> void:
	_modern_enabled = enabled
	_apply_atmosphere_state()


func set_rain_enabled(enabled: bool) -> void:
	_rain_enabled = enabled
	_apply_atmosphere_state()


func is_rain_enabled() -> bool:
	return _rain_enabled


func set_lights_enabled(enabled: bool) -> void:
	_lights_enabled = enabled
	_apply_atmosphere_state()


func is_lights_enabled() -> bool:
	return _lights_enabled


func set_glow_enabled(enabled: bool) -> void:
	_glow_enabled = enabled
	_apply_atmosphere_state()


func is_glow_enabled() -> bool:
	return _glow_enabled


func _process(_delta: float) -> void:
	if _rain_particles != null and _follow_target != null:
		var p: Vector3 = _follow_target.global_position
		_rain_particles.global_position = Vector3(p.x, p.y + 48.0, p.z)
	_update_active_lights(false)
