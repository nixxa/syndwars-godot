extends Node3D

const PhysicsLayers = preload("res://scripts/physics_layers.gd")

signal weapon_fired(weapon_id: String, origin: Vector3, target: Vector3)
signal explosion_triggered(world_pos: Vector3, radius_m: float, damage: float, source: Node)

var _beams: Array = []
var _sparks: Array = []
var _rockets: Array = []
var _fireballs: Array = []
var _flash_lights: Array = []

var _bullet_mat: StandardMaterial3D = null
var _laser_mat: StandardMaterial3D = null
var _muzzle_mat: StandardMaterial3D = null
var _spark_bullet_mat: StandardMaterial3D = null
var _spark_laser_mat: StandardMaterial3D = null
var _rocket_mat: StandardMaterial3D = null
var _fireball_mat: StandardMaterial3D = null
var _trail_mat: StandardMaterial3D = null


func _ready() -> void:
	_bullet_mat = _make_emissive_mat(Color(1.0, 0.85, 0.35, 0.95), Color(2.4, 1.6, 0.45))
	_laser_mat = _make_emissive_mat(Color(0.35, 0.95, 1.0, 0.95), Color(0.45, 3.2, 4.2))
	_muzzle_mat = _make_emissive_mat(Color(1.0, 0.80, 0.30, 0.95), Color(2.6, 1.7, 0.4))
	_spark_bullet_mat = _make_emissive_mat(Color(1.0, 0.72, 0.25, 1.0), Color(2.2, 1.2, 0.25))
	_spark_laser_mat = _make_emissive_mat(Color(0.40, 0.95, 1.0, 1.0), Color(0.40, 2.8, 3.6))
	_rocket_mat = _make_emissive_mat(Color(1.0, 0.55, 0.18, 1.0), Color(2.4, 0.95, 0.22))
	_fireball_mat = _make_emissive_mat(Color(1.0, 0.55, 0.15, 0.82), Color(3.2, 1.2, 0.25))
	_trail_mat = _make_emissive_mat(Color(0.75, 0.78, 0.85, 0.55), Color(0.6, 0.5, 0.4))


func _make_emissive_mat(albedo: Color, emission: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = emission
	return mat


func _find_damage_target(collider: Object) -> Node:
	var node := collider as Node
	while node != null:
		if node.has_method("apply_damage"):
			return node
		node = node.get_parent()
	return null


func _apply_spread(dir: Vector3, spread: float) -> Vector3:
	if spread <= 0.0:
		return dir.normalized()
	var d: Vector3 = dir.normalized()
	var right: Vector3 = d.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var up: Vector3 = right.cross(d).normalized()
	return (d + right * randf_range(-spread, spread) + up * randf_range(-spread * 0.45, spread * 0.45)).normalized()


func _raycast_shot(shooter: Node3D, origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var end_pos: Vector3 = origin + dir * max_range
	if not is_inside_tree() or get_world_3d() == null:
		return {"hit": false, "position": end_pos, "normal": Vector3.UP, "collider": null}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {"hit": false, "position": end_pos, "normal": Vector3.UP, "collider": null}
	var query := PhysicsRayQueryParameters3D.create(origin, end_pos)
	query.collision_mask = PhysicsLayers.MASK_PROJECTILE_HIT
	if shooter is CollisionObject3D:
		query.exclude = [(shooter as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return {"hit": false, "position": end_pos, "normal": Vector3.UP, "collider": null}
	return {
		"hit": true,
		"position": hit.get("position", end_pos),
		"normal": hit.get("normal", Vector3.UP),
		"collider": hit.get("collider", null),
	}


func _spawn_beam(origin: Vector3, end_pos: Vector3, thickness: float, mat: Material, lifetime: float) -> void:
	var delta_v: Vector3 = end_pos - origin
	var dist: float = delta_v.length()
	if dist <= 0.05:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(thickness, thickness, dist)
	mi.mesh = box
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = (origin + end_pos) * 0.5
	var up_ref := Vector3.UP if absf(delta_v.normalized().y) < 0.95 else Vector3.FORWARD
	mi.look_at(end_pos, up_ref)
	_beams.append({"node": mi, "age": 0.0, "lifetime": lifetime})


func _spawn_flash_light(pos: Vector3, col: Color, energy: float, range_m: float, lifetime: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = energy
	light.omni_range = range_m
	light.shadow_enabled = false
	add_child(light)
	light.global_position = pos
	_flash_lights.append({"node": light, "age": 0.0, "lifetime": lifetime, "base_energy": energy})


func _spawn_sparks(pos: Vector3, normal: Vector3, count: int, mat: Material, speed_range: Vector2) -> void:
	var n: Vector3 = normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	for _i in range(count):
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.11, 0.11, 0.11)
		mi.mesh = box
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_position = pos + n * 0.08
		var jitter := Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.4), randf_range(-1.0, 1.0))
		var vel := (n * 0.7 + jitter).normalized() * randf_range(speed_range.x, speed_range.y)
		_sparks.append({
			"node": mi,
			"vel": vel,
			"age": 0.0,
			"lifetime": randf_range(0.18, 0.38),
		})


func trigger_secondary_explosion(pos: Vector3, radius_m: float, damage: float, source: Node = null) -> void:
	_detonate_explosion(pos, radius_m, damage, source)


func _detonate_explosion(pos: Vector3, radius_m: float, damage: float, source: Node) -> void:
	if DisplayServer.get_name() != "headless":
		var fb := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.75
		sph.height = 1.5
		sph.radial_segments = 12
		sph.rings = 6
		fb.mesh = sph
		fb.material_override = _fireball_mat
		fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fb)
		fb.global_position = pos
		_fireballs.append({"node": fb, "age": 0.0, "lifetime": 0.38, "max_scale": radius_m * 0.95})

		_spawn_flash_light(pos + Vector3(0.0, 0.9, 0.0), Color(1.0, 0.62, 0.20), 5.0, 22.0, 0.32)
		_spawn_sparks(pos, Vector3.UP, 14, _spark_bullet_mat, Vector2(6.0, 18.0))

	if is_inside_tree():
		var r_sq: float = radius_m * radius_m
		for target in get_tree().get_nodes_in_group("damageable"):
			if not is_instance_valid(target) or target == source or not (target is Node3D):
				continue
			var t3d := target as Node3D
			var dist_sq: float = t3d.global_position.distance_squared_to(pos)
			if dist_sq <= r_sq and target.has_method("apply_damage"):
				var falloff: float = clampf(1.0 - sqrt(dist_sq) / maxf(radius_m, 0.1) * 0.65, 0.35, 1.0)
				target.apply_damage(damage * falloff)

	explosion_triggered.emit(pos, radius_m, damage, source)


func fire_weapon(shooter: Node3D, weapon: Dictionary, origin: Vector3, aim_pos: Vector3) -> Dictionary:
	var wep_id: String = str(weapon.get("id", "uzi"))
	var wep_type: String = str(weapon.get("type", "bullet"))
	var damage: float = float(weapon.get("damage", 18.0))
	var max_range: float = float(weapon.get("range", 26.0))
	var spread: float = float(weapon.get("spread", 0.02))
	var splash_radius: float = float(weapon.get("splash_radius", 6.5))

	var aim_target: Vector3 = aim_pos
	if absf(aim_target.y - origin.y) < 1.2:
		aim_target.y = origin.y
	var raw_dir: Vector3 = aim_target - origin
	if raw_dir.length_squared() < 0.01:
		raw_dir = Vector3.FORWARD
	var shot_dir: Vector3 = _apply_spread(raw_dir, spread)

	if wep_type == "explosive":
		var proj := MeshInstance3D.new()
		var capsule := BoxMesh.new()
		capsule.size = Vector3(0.16, 0.16, 0.55)
		proj.mesh = capsule
		proj.material_override = _rocket_mat
		proj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(proj)
		proj.global_position = origin
		var up_ref := Vector3.UP if absf(shot_dir.y) < 0.95 else Vector3.FORWARD
		proj.look_at(origin + shot_dir * 4.0, up_ref)
		_spawn_flash_light(origin, Color(1.0, 0.65, 0.25), 2.2, 7.0, 0.10)
		_rockets.append({
			"node": proj,
			"shooter": shooter,
			"pos": origin,
			"dir": shot_dir,
			"speed": 34.0,
			"traveled": 0.0,
			"max_range": max_range,
			"damage": damage,
			"radius": splash_radius,
			"trail_timer": 0.0,
		})
		weapon_fired.emit(wep_id, origin, origin + shot_dir * max_range)
		return {"ok": true, "type": wep_type, "projectile": true, "hit": false}

	var hit: Dictionary = _raycast_shot(shooter, origin, shot_dir, max_range)
	var end_pos: Vector3 = hit["position"]

	if wep_type == "energy":
		_spawn_beam(origin, end_pos, 0.09, _laser_mat, 0.13)
		_spawn_flash_light(origin, Color(0.30, 0.92, 1.0), 2.4, 9.0, 0.10)
		_spawn_flash_light(end_pos, Color(0.30, 0.92, 1.0), 3.2, 12.0, 0.16)
		_spawn_sparks(end_pos, hit["normal"], 8, _spark_laser_mat, Vector2(4.0, 12.0))
	else:
		_spawn_beam(origin, end_pos, 0.045, _bullet_mat, 0.065)
		_spawn_flash_light(origin, Color(1.0, 0.78, 0.30), 1.8, 7.5, 0.06)
		if bool(hit["hit"]):
			_spawn_sparks(end_pos, hit["normal"], 6, _spark_bullet_mat, Vector2(4.0, 11.0))

	if bool(hit["hit"]) and hit["collider"] != null:
		var dmg_node: Node = _find_damage_target(hit["collider"])
		if dmg_node != null:
			dmg_node.apply_damage(damage)

	weapon_fired.emit(wep_id, origin, end_pos)
	return {"ok": true, "type": wep_type, "projectile": false, "hit": bool(hit["hit"]), "end_pos": end_pos}


func _process(delta: float) -> void:
	for i in range(_beams.size() - 1, -1, -1):
		var b: Dictionary = _beams[i]
		b["age"] = float(b["age"]) + delta
		var mi := b["node"] as MeshInstance3D
		if float(b["age"]) >= float(b["lifetime"]) or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			_beams.remove_at(i)
		else:
			var t: float = clampf(1.0 - float(b["age"]) / float(b["lifetime"]), 0.0, 1.0)
			mi.scale.x = t
			mi.scale.y = t

	for i in range(_flash_lights.size() - 1, -1, -1):
		var fl: Dictionary = _flash_lights[i]
		fl["age"] = float(fl["age"]) + delta
		var light := fl["node"] as OmniLight3D
		if float(fl["age"]) >= float(fl["lifetime"]) or not is_instance_valid(light):
			if is_instance_valid(light):
				light.queue_free()
			_flash_lights.remove_at(i)
		else:
			var t: float = clampf(1.0 - float(fl["age"]) / float(fl["lifetime"]), 0.0, 1.0)
			light.light_energy = float(fl["base_energy"]) * t

	for i in range(_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _sparks[i]
		sp["age"] = float(sp["age"]) + delta
		var mi := sp["node"] as MeshInstance3D
		if float(sp["age"]) >= float(sp["lifetime"]) or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			_sparks.remove_at(i)
		else:
			var vel: Vector3 = sp["vel"]
			vel.y -= 26.0 * delta
			sp["vel"] = vel
			mi.global_position += vel * delta
			var s: float = clampf(1.0 - float(sp["age"]) / float(sp["lifetime"]), 0.0, 1.0)
			mi.scale = Vector3.ONE * s

	for i in range(_fireballs.size() - 1, -1, -1):
		var fb: Dictionary = _fireballs[i]
		fb["age"] = float(fb["age"]) + delta
		var mi := fb["node"] as MeshInstance3D
		if float(fb["age"]) >= float(fb["lifetime"]) or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			_fireballs.remove_at(i)
		else:
			var prog: float = clampf(float(fb["age"]) / float(fb["lifetime"]), 0.0, 1.0)
			var s: float = lerpf(0.5, float(fb["max_scale"]), sqrt(prog))
			mi.scale = Vector3.ONE * s

	for i in range(_rockets.size() - 1, -1, -1):
		var rk: Dictionary = _rockets[i]
		var proj := rk["node"] as MeshInstance3D
		if not is_instance_valid(proj):
			_rockets.remove_at(i)
			continue
		var cur_pos: Vector3 = rk["pos"]
		var dir: Vector3 = rk["dir"]
		var step_dist: float = float(rk["speed"]) * delta
		var next_pos: Vector3 = cur_pos + dir * step_dist
		var shooter_ref := rk["shooter"] as Node3D
		var hit: Dictionary = _raycast_shot(shooter_ref, cur_pos, dir, step_dist + 0.15)
		if bool(hit["hit"]):
			var hit_pos: Vector3 = hit["position"]
			_detonate_explosion(hit_pos, float(rk["radius"]), float(rk["damage"]), shooter_ref)
			proj.queue_free()
			_rockets.remove_at(i)
			continue

		rk["traveled"] = float(rk["traveled"]) + step_dist
		if float(rk["traveled"]) >= float(rk["max_range"]):
			_detonate_explosion(next_pos, float(rk["radius"]), float(rk["damage"]), shooter_ref)
			proj.queue_free()
			_rockets.remove_at(i)
			continue

		rk["pos"] = next_pos
		proj.global_position = next_pos
		rk["trail_timer"] = float(rk["trail_timer"]) + delta
		if float(rk["trail_timer"]) >= 0.035:
			rk["trail_timer"] = 0.0
			_spawn_beam(cur_pos, next_pos, 0.14, _trail_mat, 0.22)
