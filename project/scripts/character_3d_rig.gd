extends Node3D

const Factory = preload("res://scripts/character_mesh_factory.gd")

var _role: String = "civilian"
var _facing_yaw: float = 0.0
var _is_moving: bool = false
var _is_running: bool = true
var _is_aiming: bool = false
var _is_dead: bool = false
var _target_state: String = "Idle"
var _action_timer: float = 0.0
var _equipped_weapon_id: String = ""
var hp: float = 60.0
var is_alive: bool = true

var _skeleton: Skeleton3D = null
var _mesh_instance: MeshInstance3D = null
var _right_hand_socket: Node3D = null
var _right_hand_bone_idx: int = -1
var _weapon_mesh: MeshInstance3D = null
var _anim_player: AnimationPlayer = null
var _anim_tree: AnimationTree = null
var _playback: AnimationNodeStateMachinePlayback = null


func _add_sm_transition(sm: AnimationNodeStateMachine, from_st: String, to_st: String, xfade: float = 0.12) -> void:
	var tr := AnimationNodeStateMachineTransition.new()
	tr.xfade_time = xfade
	sm.add_transition(from_st, to_st, tr)


func _build_state_machine() -> AnimationNodeStateMachine:
	var sm := AnimationNodeStateMachine.new()
	for st_name in ["Idle", "Walk", "Run", "Aim", "Shoot", "Hit", "Death"]:
		var node := AnimationNodeAnimation.new()
		node.animation = st_name
		sm.add_node(st_name, node)

	var start_tr := AnimationNodeStateMachineTransition.new()
	start_tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition("Start", "Idle", start_tr)

	var base_states: Array[String] = ["Idle", "Walk", "Run", "Aim"]
	for a in base_states:
		for b in base_states:
			if a != b:
				_add_sm_transition(sm, a, b, 0.10)
		_add_sm_transition(sm, a, "Shoot", 0.04)
		_add_sm_transition(sm, "Shoot", a, 0.08)
		_add_sm_transition(sm, a, "Hit", 0.04)
		_add_sm_transition(sm, "Hit", a, 0.10)
		_add_sm_transition(sm, a, "Death", 0.08)
	_add_sm_transition(sm, "Shoot", "Death", 0.06)
	_add_sm_transition(sm, "Hit", "Death", 0.06)
	return sm


func _enter_tree() -> void:
	_activate_anim_tree()


func _activate_anim_tree() -> void:
	if _anim_tree == null or not is_inside_tree():
		return
	if not _anim_tree.active:
		_anim_tree.active = true
	_playback = _anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _playback != null:
		_playback.start(_target_state)


func setup(role: String, initial_yaw: float = 0.0) -> void:
	_role = role if role in ["agent", "police", "enemy", "civilian"] else "civilian"
	_facing_yaw = initial_yaw
	rotation.y = _facing_yaw

	for child in get_children():
		child.queue_free()

	_skeleton = Skeleton3D.new()
	_skeleton.name = "Skeleton3D"
	Factory.configure_skeleton(_skeleton)
	add_child(_skeleton)

	if DisplayServer.get_name() != "headless":
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "CharacterMesh"
		_mesh_instance.mesh = Factory.get_role_mesh(_role)
		_mesh_instance.skin = _skeleton.create_skin_from_rest_transforms()
		_mesh_instance.material_override = Factory.get_shared_material()
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_skeleton.add_child(_mesh_instance)

	_right_hand_bone_idx = _skeleton.find_bone("RightHand")
	_right_hand_socket = Node3D.new()
	_right_hand_socket.name = "RightHandSocket"
	_right_hand_socket.set_meta("bone_name", "RightHand")
	_skeleton.add_child(_right_hand_socket)
	_sync_right_hand_socket()
	if not _skeleton.skeleton_updated.is_connected(_sync_right_hand_socket):
		_skeleton.skeleton_updated.connect(_sync_right_hand_socket)

	_anim_player = AnimationPlayer.new()
	_anim_player.name = "AnimationPlayer"
	_anim_player.add_animation_library("", Factory.get_shared_animation_library())
	add_child(_anim_player)

	_anim_tree = AnimationTree.new()
	_anim_tree.name = "AnimationTree"
	_anim_tree.tree_root = _build_state_machine()
	_anim_tree.root_node = NodePath("..")
	_anim_tree.anim_player = NodePath("../AnimationPlayer")
	add_child(_anim_tree)

	_target_state = "Idle"
	_action_timer = 0.0
	_weapon_mesh = null
	if not _equipped_weapon_id.is_empty():
		equip_weapon(_equipped_weapon_id)
	_activate_anim_tree()


func _resolve_locomotion_state() -> String:
	if _is_dead:
		return "Death"
	if _is_moving:
		return "Run" if _is_running else "Walk"
	if _is_aiming:
		return "Aim"
	return "Idle"


func _process(delta: float) -> void:
	if _is_dead or _action_timer <= 0.0:
		return
	_action_timer -= delta
	if _action_timer <= 0.0:
		_action_timer = 0.0
		_travel_to(_resolve_locomotion_state())


func _travel_to(state_name: String) -> void:
	_target_state = state_name
	if _playback != null and _anim_tree != null and _anim_tree.active:
		_playback.travel(state_name)


func set_facing_yaw(yaw_rad: float) -> void:
	_facing_yaw = yaw_rad
	rotation.y = yaw_rad


func set_moving(moving: bool, running: bool = true) -> void:
	if _is_dead:
		return
	_is_moving = moving
	_is_running = running
	if _action_timer <= 0.0:
		_travel_to(_resolve_locomotion_state())


func set_aiming(aiming: bool) -> void:
	if _is_dead:
		return
	_is_aiming = aiming
	if _action_timer <= 0.0:
		_travel_to(_resolve_locomotion_state())


func play_shoot() -> void:
	if _is_dead:
		return
	_action_timer = 0.22
	_travel_to("Shoot")
	if _playback != null and _anim_tree != null and _anim_tree.active:
		_playback.start("Shoot")


func play_hit() -> void:
	if _is_dead:
		return
	_action_timer = 0.28
	_travel_to("Hit")
	if _playback != null and _anim_tree != null and _anim_tree.active:
		_playback.start("Hit")


func set_dead(dead: bool) -> void:
	_is_dead = dead
	is_alive = not dead
	_action_timer = 0.0
	if dead:
		_is_moving = false
		_is_aiming = false
		_travel_to("Death")
		var npc_body := get_node_or_null("NpcBody") as StaticBody3D
		if npc_body != null:
			var col := npc_body.get_node_or_null("NpcCollider") as CollisionShape3D
			if col != null:
				col.disabled = true
	else:
		_travel_to(_resolve_locomotion_state())


func apply_damage(amount: float) -> Dictionary:
	if _is_dead or amount <= 0.0:
		return {"absorbed": 0.0, "hp_lost": 0.0, "killed": false}
	var lost: float = minf(hp, amount)
	hp -= lost
	if hp <= 0.0:
		hp = 0.0
		set_dead(true)
		return {"absorbed": 0.0, "hp_lost": lost, "killed": true}
	play_hit()
	return {"absorbed": 0.0, "hp_lost": lost, "killed": false}


func equip_weapon(weapon_id: String) -> void:
	var clean_id: String = weapon_id.strip_edges().to_lower()
	_equipped_weapon_id = clean_id
	if _right_hand_socket == null:
		return
	if _weapon_mesh != null and is_instance_valid(_weapon_mesh):
		_weapon_mesh.queue_free()
		_weapon_mesh = null
	if clean_id.is_empty() or DisplayServer.get_name() == "headless":
		return
	_weapon_mesh = MeshInstance3D.new()
	_weapon_mesh.name = "WeaponMesh"
	_weapon_mesh.mesh = Factory.get_weapon_mesh(clean_id)
	_weapon_mesh.material_override = Factory.get_shared_material()
	_weapon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_right_hand_socket.add_child(_weapon_mesh)


func get_equipped_weapon_id() -> String:
	return _equipped_weapon_id


func get_weapon_muzzle_world_pos() -> Vector3:
	if _right_hand_socket != null and _right_hand_socket.is_inside_tree():
		var local_off: Vector3 = Factory.get_weapon_muzzle_local_offset(_equipped_weapon_id)
		return _right_hand_socket.to_global(local_off)
	return global_position + Vector3(0.0, 1.15, 0.0)


func get_role() -> String:
	return _role


func get_state_name() -> String:
	if _playback != null and _anim_tree != null and _anim_tree.active:
		var cur: StringName = _playback.get_current_node()
		if not cur.is_empty():
			return String(cur)
	return _target_state


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_animation_tree() -> AnimationTree:
	return _anim_tree


func _sync_right_hand_socket() -> void:
	if _skeleton == null or _right_hand_socket == null or _right_hand_bone_idx < 0:
		return
	_right_hand_socket.transform = _skeleton.get_bone_global_pose(_right_hand_bone_idx)


func _exit_tree() -> void:
	if _skeleton != null and is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_sync_right_hand_socket):
		_skeleton.skeleton_updated.disconnect(_sync_right_hand_socket)


func get_right_hand_socket() -> Node3D:
	return _right_hand_socket
