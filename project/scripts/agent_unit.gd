extends CharacterBody3D

signal died(agent: Node)

const Character3DRigScript = preload("res://scripts/character_3d_rig.gd")
const PhysicsLayers = preload("res://scripts/physics_layers.gd")

const WEAPONS: Array = [
	{"slot": 1, "id": "uzi", "name": "Uzi", "type": "bullet", "damage": 18.0, "range": 26.0, "cooldown": 0.15, "spread": 0.025, "max_ammo": 120, "splash_radius": 0.0},
	{"slot": 2, "id": "minigun", "name": "Minigun", "type": "bullet", "damage": 14.0, "range": 32.0, "cooldown": 0.075, "spread": 0.045, "max_ammo": 240, "splash_radius": 0.0},
	{"slot": 3, "id": "laser", "name": "Laser", "type": "energy", "damage": 42.0, "range": 36.0, "cooldown": 0.36, "spread": 0.005, "max_ammo": 40, "splash_radius": 0.0},
	{"slot": 4, "id": "rocket", "name": "Rocket", "type": "explosive", "damage": 90.0, "range": 34.0, "cooldown": 0.90, "spread": 0.01, "max_ammo": 8, "splash_radius": 6.5},
]

var agent_index: int = 0
var callsign: String = "A1"
var max_hp: float = 100.0
var hp: float = 100.0
var max_shield: float = 50.0
var shield: float = 50.0
var shield_regen_rate: float = 6.0
var shield_regen_delay: float = 3.0
var move_speed: float = 9.5
var is_alive: bool = true
var is_selected: bool = false
var active_weapon_slot: int = 0

var _weapon_states: Array = []
var _fire_cooldown: float = 0.0
var _time_since_damage: float = 99.0
var _has_move_target: bool = false
var _nav_agent: NavigationAgent3D = null
var _visual_rig: Node3D = null
var _selection_ring: MeshInstance3D = null
var _collider: CollisionShape3D = null
var _safe_velocity: Vector3 = Vector3.ZERO
var _has_safe_velocity: bool = false


func setup(
	idx: int,
	spawn_pos: Vector3
) -> void:
	agent_index = idx
	callsign = "A%d" % (idx + 1)
	name = "Agent_%s" % callsign
	position = spawn_pos
	collision_layer = PhysicsLayers.LAYER_AGENTS
	collision_mask = PhysicsLayers.MASK_UNIT_MOVE
	add_to_group("damageable")

	_weapon_states.clear()
	for w in WEAPONS:
		var wd: Dictionary = (w as Dictionary).duplicate(true)
		wd["ammo"] = int(wd.get("max_ammo", 30))
		_weapon_states.append(wd)

	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.6

	_collider = CollisionShape3D.new()
	_collider.name = "AgentCollider"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.65
	_collider.shape = cap
	_collider.position = Vector3(0.0, 0.85, 0.0)
	add_child(_collider)

	_nav_agent = NavigationAgent3D.new()
	_nav_agent.name = "NavAgent"
	_nav_agent.path_desired_distance = 0.65
	_nav_agent.target_desired_distance = 0.75
	_nav_agent.radius = 0.55
	_nav_agent.height = 1.75
	_nav_agent.max_speed = move_speed
	_nav_agent.avoidance_enabled = true
	_nav_agent.neighbor_distance = 6.0
	_nav_agent.max_neighbors = 10
	_nav_agent.time_horizon_agents = 0.7
	_nav_agent.time_horizon_obstacles = 0.5
	_nav_agent.avoidance_layers = 1
	_nav_agent.avoidance_mask = 1
	_nav_agent.velocity_computed.connect(_on_safe_velocity_computed)
	add_child(_nav_agent)

	_visual_rig = Node3D.new()
	_visual_rig.set_script(Character3DRigScript)
	_visual_rig.name = "Character3DRig"
	add_child(_visual_rig)
	_visual_rig.setup("agent", 0.0)
	_visual_rig.equip_weapon("uzi")
	_visual_rig.set_moving(false)

	if DisplayServer.get_name() != "headless":
		_selection_ring = MeshInstance3D.new()
		_selection_ring.name = "SelectionRing"
		var ring := TorusMesh.new()
		ring.inner_radius = 0.48
		ring.outer_radius = 0.62
		ring.rings = 18
		ring.ring_segments = 6
		_selection_ring.mesh = ring
		_selection_ring.scale = Vector3(1.0, 0.15, 1.0)
		_selection_ring.position = Vector3(0.0, 0.08, 0.0)
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(0.15, 0.95, 0.45, 0.92)
		_selection_ring.material_override = rmat
		_selection_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_selection_ring.visible = false
		add_child(_selection_ring)


func set_selected(selected: bool) -> void:
	is_selected = selected and is_alive
	if _selection_ring != null:
		_selection_ring.visible = is_selected


func command_move_to(target_pos: Vector3) -> void:
	if not is_alive or _nav_agent == null:
		return
	_nav_agent.target_position = target_pos
	_has_move_target = true
	if _visual_rig != null:
		_visual_rig.set_moving(true)


func select_weapon(slot_idx: int) -> bool:
	if not is_alive:
		return false
	if slot_idx < 0 or slot_idx >= WEAPONS.size():
		return false
	active_weapon_slot = slot_idx
	if _visual_rig != null:
		var wep: Dictionary = get_active_weapon()
		_visual_rig.equip_weapon(str(wep.get("id", "uzi")))
	return true


func get_active_weapon() -> Dictionary:
	if _weapon_states.is_empty():
		return WEAPONS[clampi(active_weapon_slot, 0, WEAPONS.size() - 1)]
	return _weapon_states[clampi(active_weapon_slot, 0, _weapon_states.size() - 1)]


func can_fire() -> bool:
	if not is_alive or _fire_cooldown > 0.0:
		return false
	var wep: Dictionary = get_active_weapon()
	return int(wep.get("ammo", 0)) > 0


func get_muzzle_position() -> Vector3:
	if _visual_rig != null and is_inside_tree():
		return _visual_rig.get_weapon_muzzle_world_pos()
	return global_position + Vector3(0.0, 1.15, 0.0)


func reload_active_weapon() -> void:
	if not is_alive or _weapon_states.is_empty():
		return
	var idx: int = clampi(active_weapon_slot, 0, _weapon_states.size() - 1)
	var wep: Dictionary = _weapon_states[idx]
	wep["ammo"] = int(wep.get("max_ammo", 30))


func consume_shot(aim_pos: Vector3) -> Dictionary:
	if not can_fire():
		return {}
	var idx: int = clampi(active_weapon_slot, 0, _weapon_states.size() - 1)
	var wep: Dictionary = _weapon_states[idx]
	wep["ammo"] = maxi(int(wep.get("ammo", 0)) - 1, 0)
	_fire_cooldown = float(wep.get("cooldown", 0.2))

	var aim_flat := Vector3(aim_pos.x - global_position.x, 0.0, aim_pos.z - global_position.z)
	if _visual_rig != null:
		if aim_flat.length_squared() > 0.01:
			_visual_rig.set_facing_yaw(atan2(aim_flat.x, aim_flat.z))
		_visual_rig.play_shoot()

	return wep


func apply_damage(amount: float) -> Dictionary:
	if not is_alive or amount <= 0.0:
		return {"absorbed": 0.0, "hp_lost": 0.0, "killed": false}
	_time_since_damage = 0.0
	var absorbed: float = minf(shield, amount)
	shield -= absorbed
	var rem: float = amount - absorbed
	var hp_lost: float = minf(hp, rem)
	hp -= hp_lost

	var killed: bool = false
	if hp <= 0.0:
		hp = 0.0
		is_alive = false
		_has_move_target = false
		velocity = Vector3.ZERO
		set_selected(false)
		if _collider != null:
			_collider.disabled = true
		if _nav_agent != null:
			_nav_agent.avoidance_enabled = false
		if _visual_rig != null:
			_visual_rig.set_dead(true)
		killed = true
		died.emit(self)
	elif _visual_rig != null:
		_visual_rig.play_hit()

	return {"absorbed": absorbed, "hp_lost": hp_lost, "killed": killed}


func get_character_rig() -> Node3D:
	return _visual_rig


func get_status_token() -> String:
	var sel_prefix: String = "*" if is_selected else ""
	if not is_alive:
		return "%s[DEAD]" % callsign
	var wep: Dictionary = get_active_weapon()
	return "%s%s[%d/%d %s:%d]" % [
		sel_prefix,
		callsign,
		int(ceil(hp)),
		int(ceil(shield)),
		str(wep.get("name", "")),
		int(wep.get("ammo", 0)),
	]


func _on_safe_velocity_computed(safe_vel: Vector3) -> void:
	_safe_velocity = safe_vel
	_has_safe_velocity = true


func _physics_process(delta: float) -> void:
	if not is_alive:
		return

	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)
	_time_since_damage += delta
	if _time_since_damage >= shield_regen_delay and shield < max_shield:
		shield = minf(max_shield, shield + shield_regen_rate * delta)

	var desired_vel := Vector3.ZERO
	if _has_move_target and _nav_agent != null:
		if _nav_agent.is_navigation_finished():
			_has_move_target = false
			if _visual_rig != null:
				_visual_rig.set_moving(false)
		else:
			var next_pos: Vector3 = _nav_agent.get_next_path_position()
			var to_next := Vector3(next_pos.x - global_position.x, 0.0, next_pos.z - global_position.z)
			if to_next.length_squared() > 0.0025:
				desired_vel = to_next.normalized() * move_speed

	if _nav_agent != null and _nav_agent.avoidance_enabled and is_inside_tree():
		_nav_agent.set_velocity(desired_vel)
		var move_vel: Vector3 = _safe_velocity if _has_safe_velocity else desired_vel
		velocity.x = move_vel.x
		velocity.z = move_vel.z
	else:
		velocity.x = desired_vel.x
		velocity.z = desired_vel.z

	var horiz_sq: float = velocity.x * velocity.x + velocity.z * velocity.z
	if horiz_sq > 0.12 and _visual_rig != null:
		_visual_rig.set_facing_yaw(atan2(velocity.x, velocity.z))

	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y = maxf(velocity.y - 24.0 * delta, -30.0)

	move_and_slide()
