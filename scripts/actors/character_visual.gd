class_name CharacterVisual
extends Node3D

## Articulated low-poly character presentation and procedural animation rig.
##
## The parent Actor owns authoritative gameplay transforms, state, and physics
## colliders. This node renders anatomical clothing/limb geometry and solves a
## continuous procedural pose across idle, locomotion, crouch, seated driving/
## passenger, weapon aim/recoil, reload, wounded limp, climb/vault, and
## collapse states while preserving every verifier node-path contract.

const MeshBuilder = preload("res://scripts/actors/character_mesh_builder.gd")

const STANDING_BODY_HEIGHT: float = 1.70
const SEATED_BODY_HEIGHT: float = 0.86
const CROUCHED_BODY_HEIGHT: float = 1.18
const VISUAL_PIVOT_HEIGHT: float = 0.30

const HIP_SIDE_OFFSET: float = 0.095
const SHOULDER_SIDE_OFFSET: float = 0.195
const THIGH_LENGTH: float = 0.41
const SHIN_LENGTH: float = 0.40
const UPPER_ARM_LENGTH: float = 0.27
const FOREARM_LENGTH: float = 0.25
const SPINE_OFFSET_Y: float = 0.11
const TORSO_TO_SHOULDER_Y: float = 0.315
const TORSO_TO_NECK_Y: float = 0.395
const NECK_TO_HEAD_Y: float = 0.155
const HEAD_TOP_EXTENT: float = 0.115
const GROUND_LOCAL_Y: float = -VISUAL_PIVOT_HEIGHT
const ANKLE_GROUND_Y: float = GROUND_LOCAL_Y + 0.082

const HAIR_COLOR_DARK: Color = Color(0.08, 0.06, 0.05)
const HAIR_COLOR_BROWN: Color = Color(0.18, 0.12, 0.08)
const HAIR_COLOR_SANDY: Color = Color(0.32, 0.24, 0.15)
const HAIR_COLOR_GRAY: Color = Color(0.28, 0.27, 0.26)

const APPEARANCE_PRESETS: Dictionary = {
	"michael_platt": {
		"jacket": Color(0.30, 0.33, 0.21),
		"shirt": Color(0.19, 0.20, 0.18),
		"tie": Color(0.0, 0.0, 0.0),
		"has_tie": false,
		"trousers": Color(0.17, 0.16, 0.14),
		"skin": Color(0.76, 0.56, 0.42),
		"hair": HAIR_COLOR_BROWN,
		"hair_style": "swept",
	},
	"william_matix": {
		"jacket": Color(0.44, 0.34, 0.21),
		"shirt": Color(0.78, 0.75, 0.68),
		"tie": Color(0.0, 0.0, 0.0),
		"has_tie": false,
		"trousers": Color(0.14, 0.16, 0.21),
		"skin": Color(0.74, 0.54, 0.40),
		"hair": HAIR_COLOR_BROWN,
		"hair_style": "parted",
	},
	"benjamin_grogan": {
		"jacket": Color(0.10, 0.15, 0.26),
		"shirt": Color(0.86, 0.87, 0.89),
		"tie": Color(0.32, 0.11, 0.12),
		"has_tie": true,
		"trousers": Color(0.09, 0.12, 0.19),
		"skin": Color(0.76, 0.57, 0.43),
		"hair": HAIR_COLOR_GRAY,
		"hair_style": "cropped",
	},
	"jerry_dove": {
		"jacket": Color(0.13, 0.18, 0.30),
		"shirt": Color(0.72, 0.80, 0.90),
		"tie": Color(0.14, 0.19, 0.34),
		"has_tie": true,
		"trousers": Color(0.11, 0.14, 0.21),
		"skin": Color(0.78, 0.59, 0.45),
		"hair": HAIR_COLOR_BROWN,
		"hair_style": "parted",
	},
	"richard_manauzzi": {
		"jacket": Color(0.14, 0.19, 0.29),
		"shirt": Color(0.84, 0.86, 0.88),
		"tie": Color(0.24, 0.15, 0.18),
		"has_tie": true,
		"trousers": Color(0.11, 0.13, 0.18),
		"skin": Color(0.75, 0.55, 0.41),
		"hair": HAIR_COLOR_DARK,
		"hair_style": "cropped",
	},
	"john_hanlon": {
		"jacket": Color(0.15, 0.17, 0.23),
		"shirt": Color(0.85, 0.86, 0.88),
		"tie": Color(0.15, 0.24, 0.33),
		"has_tie": true,
		"trousers": Color(0.12, 0.13, 0.17),
		"skin": Color(0.77, 0.57, 0.43),
		"hair": HAIR_COLOR_BROWN,
		"hair_style": "parted",
	},
	"edmundo_mireles": {
		"jacket": Color(0.11, 0.18, 0.31),
		"shirt": Color(0.74, 0.80, 0.87),
		"tie": Color(0.0, 0.0, 0.0),
		"has_tie": false,
		"trousers": Color(0.10, 0.13, 0.18),
		"skin": Color(0.68, 0.48, 0.34),
		"hair": HAIR_COLOR_DARK,
		"hair_style": "cropped",
	},
	"gordon_mcneill": {
		"jacket": Color(0.17, 0.21, 0.28),
		"shirt": Color(0.86, 0.87, 0.89),
		"tie": Color(0.28, 0.16, 0.14),
		"has_tie": true,
		"trousers": Color(0.12, 0.14, 0.19),
		"skin": Color(0.78, 0.59, 0.45),
		"hair": HAIR_COLOR_SANDY,
		"hair_style": "parted",
	},
	"gilbert_orrantia": {
		"jacket": Color(0.10, 0.16, 0.27),
		"shirt": Color(0.75, 0.81, 0.89),
		"tie": Color(0.16, 0.20, 0.30),
		"has_tie": true,
		"trousers": Color(0.09, 0.12, 0.18),
		"skin": Color(0.69, 0.49, 0.35),
		"hair": HAIR_COLOR_DARK,
		"hair_style": "cropped",
	},
	"ronald_risner": {
		"jacket": Color(0.15, 0.17, 0.22),
		"shirt": Color(0.85, 0.86, 0.88),
		"tie": Color(0.22, 0.14, 0.19),
		"has_tie": true,
		"trousers": Color(0.11, 0.12, 0.16),
		"skin": Color(0.76, 0.56, 0.42),
		"hair": HAIR_COLOR_BROWN,
		"hair_style": "parted",
	},
}

var _actor_id: String = ""
var _actor_phase_offset: float = 0.0
var _body_height: float = STANDING_BODY_HEIGHT
var _posture_mode: int = 1 # 0=SEATED, 1=STANDING, 2=CROUCHED
var _is_seated: bool = false
var _is_driver: bool = false
var _actor_state: int = 0 # Mirrors Actor.ActorState
var _motor_degradation: float = 0.0
var _climb_progress: float = 0.0
var _climb_style: String = "climb"
var _death_progress: float = 0.0

var _walk_speed: float = 0.0
var _walk_blend: float = 0.0
var _walk_phase: float = 0.0
var _idle_time: float = 0.0
var _aim_timer: float = 0.0
var _aim_blend: float = 0.0
var _aim_active: bool = false
var _aim_world_position: Vector3 = Vector3.ZERO
var _has_aim_target: bool = false
var _recoil_impulse: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _reloading: bool = false
var _reload_phase: float = 0.0

var _weapon_visible: bool = false
var _weapon_class: int = WeaponData.WeaponClass.RIFLE

var _jacket_color: Color = Color(0.14, 0.19, 0.29)
var _shirt_color: Color = Color(0.84, 0.86, 0.88)
var _tie_color: Color = Color(0.24, 0.14, 0.16)
var _has_tie: bool = true
var _trouser_color: Color = Color(0.11, 0.13, 0.18)
var _skin_color: Color = Color(0.75, 0.55, 0.41)
var _hair_color: Color = HAIR_COLOR_BROWN
var _hair_style: String = "parted"

var _jacket_mat: StandardMaterial3D
var _jacket_detail_mat: StandardMaterial3D
var _sleeve_mat: StandardMaterial3D
var _shirt_mat: StandardMaterial3D
var _tie_mat: StandardMaterial3D
var _trouser_mat: StandardMaterial3D
var _skin_mat: StandardMaterial3D
var _hair_mat: StandardMaterial3D
var _shoe_mat: StandardMaterial3D
var _leather_mat: StandardMaterial3D
var _buckle_mat: StandardMaterial3D
var _weapon_wood_mat: StandardMaterial3D
var _weapon_metal_mat: StandardMaterial3D

var _pelvis: MeshInstance3D
var _body: MeshInstance3D
var _shirt_v: MeshInstance3D
var _tie: MeshInstance3D
var _neck: MeshInstance3D
var _head: MeshInstance3D
var _face: Node3D
var _hair: MeshInstance3D
var _weapon: MeshInstance3D
var _muzzle_flash: MeshInstance3D
var _seat_belt: Node3D
var _shoulder_belt: MeshInstance3D
var _lap_belt: MeshInstance3D

var _left_arm_pivot: Node3D
var _right_arm_pivot: Node3D
var _left_forearm_pivot: Node3D
var _right_forearm_pivot: Node3D
var _left_hand_pivot: Node3D
var _right_hand_pivot: Node3D

var _left_leg_pivot: Node3D
var _right_leg_pivot: Node3D
var _left_knee_pivot: Node3D
var _right_knee_pivot: Node3D
var _left_foot_pivot: Node3D
var _right_foot_pivot: Node3D


func _ready() -> void:
	ensure_built()


func ensure_built() -> void:
	if _body != null:
		return
	_build_materials()
	_build_character()
	_apply_pose()


func configure(actor_profile: ActorProfile) -> void:
	ensure_built()
	if actor_profile == null:
		return
	_actor_id = actor_profile.actor_id
	_actor_phase_offset = float(abs(_actor_id.hash()) % 1000) * 0.00628
	_idle_time = _actor_phase_offset

	var preset: Dictionary = APPEARANCE_PRESETS.get(_actor_id, {}) as Dictionary
	if preset.is_empty():
		var is_fbi: bool = actor_profile.faction == ActorProfile.Faction.FBI
		_jacket_color = Color(0.11, 0.18, 0.30) if is_fbi else Color(0.36, 0.30, 0.19)
		_shirt_color = Color(0.84, 0.86, 0.88) if is_fbi else Color(0.72, 0.70, 0.64)
		_tie_color = Color(0.24, 0.14, 0.16)
		_has_tie = is_fbi
		_trouser_color = Color(0.10, 0.13, 0.18) if is_fbi else Color(0.16, 0.16, 0.18)
		_skin_color = Color(0.75, 0.55, 0.41)
		_hair_color = HAIR_COLOR_BROWN
		_hair_style = "parted"
	else:
		_jacket_color = preset["jacket"] as Color
		_shirt_color = preset["shirt"] as Color
		_tie_color = preset["tie"] as Color
		_has_tie = bool(preset["has_tie"])
		_trouser_color = preset["trousers"] as Color
		_skin_color = preset["skin"] as Color
		_hair_color = preset["hair"] as Color
		_hair_style = str(preset["hair_style"])

	_is_driver = _actor_id in [
		"william_matix",
		"richard_manauzzi",
		"john_hanlon",
		"benjamin_grogan",
		"gordon_mcneill",
		"gilbert_orrantia",
	]
	_update_materials()
	if _hair != null:
		_hair.mesh = MeshBuilder.get_hair_mesh(_hair_style)
	if _tie != null:
		_tie.visible = _has_tie

	var existing_label: Label3D = get_node_or_null("Name") as Label3D
	if existing_label != null:
		existing_label.text = actor_profile.display_name
	else:
		var label: Label3D = Label3D.new()
		label.name = "Name"
		label.text = actor_profile.display_name
		label.font_size = 20
		label.pixel_size = 0.0030
		label.outline_size = 6
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(label)

	if actor_profile.starting_weapon != null:
		set_weapon_data(actor_profile.starting_weapon)
	_apply_pose()


func set_weapon_visible(value: bool) -> void:
	ensure_built()
	_weapon_visible = value
	if _weapon != null:
		_weapon.visible = value
	_apply_pose()


func set_weapon_data(weapon_data: WeaponData) -> void:
	ensure_built()
	if weapon_data == null:
		set_weapon_visible(false)
		return
	_weapon_class = weapon_data.weapon_class
	_weapon_visible = true
	if _weapon != null:
		_weapon.mesh = MeshBuilder.get_weapon_mesh(
			_weapon_class, _weapon_wood_mat, _weapon_metal_mat
		)
		_weapon.visible = true
	_apply_pose()


func sync_posture(is_seated: bool, body_height: float, posture_mode: int = -1) -> void:
	ensure_built()
	_is_seated = is_seated
	_body_height = maxf(body_height, 0.1)
	if posture_mode >= 0:
		_posture_mode = posture_mode
	elif is_seated:
		_posture_mode = 0
	elif _body_height < (STANDING_BODY_HEIGHT + CROUCHED_BODY_HEIGHT) * 0.5:
		_posture_mode = 2
	else:
		_posture_mode = 1
	_apply_pose()


func set_actor_state(state: int, degradation: float = 0.0) -> void:
	ensure_built()
	_actor_state = state
	_motor_degradation = clampf(degradation, 0.0, 1.0)
	if state == 3: # RELOADING
		_reloading = true
	elif _reloading and state != 3:
		_reloading = false
	if state == 2: # FIRING
		_aim_timer = maxf(_aim_timer, 0.45)
	_apply_pose()


func set_climb_progress(value: float) -> void:
	ensure_built()
	_climb_progress = clampf(value, 0.0, 1.0)
	_apply_pose()


func get_climb_progress() -> float:
	return _climb_progress


func set_climb_style(style: String) -> void:
	_climb_style = style if not style.is_empty() else "climb"
	if _climb_progress > 0.0:
		_apply_pose()


func set_death_progress(value: float) -> void:
	ensure_built()
	_death_progress = clampf(value, 0.0, 1.0)
	_apply_pose()


func set_reloading(active: bool) -> void:
	ensure_built()
	if _reloading != active:
		_reloading = active
		if active:
			_reload_phase = 0.0
		_apply_pose()


func set_aiming(active: bool, target_world_position: Vector3 = Vector3.ZERO) -> void:
	ensure_built()
	_aim_active = active
	if active:
		_aim_timer = maxf(_aim_timer, 0.35)
		if target_world_position != Vector3.ZERO:
			_aim_world_position = target_world_position
			_has_aim_target = true
		_aim_blend = maxf(_aim_blend, 0.55)
	elif not active and _aim_timer <= 0.0:
		_has_aim_target = false
	_apply_pose()


func trigger_fire_pose(target_world_position: Vector3 = Vector3.ZERO) -> void:
	ensure_built()
	_aim_timer = 1.05
	_aim_blend = 1.0
	_recoil_impulse = 1.0
	_muzzle_flash_timer = 0.045
	if target_world_position != Vector3.ZERO:
		_aim_world_position = target_world_position
		_has_aim_target = true
	_apply_pose()


func advance_animation(
		delta: float,
		world_velocity: Vector3,
		advance_phase: bool = true
) -> void:
	ensure_built()
	var dt: float = maxf(delta, 0.0)
	if dt <= 0.0:
		_apply_pose()
		return

	var horizontal_speed: float = Vector2(world_velocity.x, world_velocity.z).length()
	var moving_flag: bool = _actor_state == 1 and horizontal_speed < 0.05
	var effective_speed: float = 2.4 if moving_flag else horizontal_speed

	if advance_phase:
		_idle_time += dt
		var target_walk_blend: float = clampf(effective_speed / 0.65, 0.0, 1.0)
		if _is_seated or _climb_progress > 0.05 or _actor_state in [5, 6]:
			target_walk_blend = 0.0
		_walk_speed = lerpf(_walk_speed, effective_speed, minf(dt * 12.0, 1.0))
		_walk_blend = lerpf(_walk_blend, target_walk_blend, minf(dt * 10.0, 1.0))
		if _walk_blend > 0.02:
			var stride_hz: float = clampf(_walk_speed * 0.62, 0.85, 2.25)
			if _actor_state == 4: # WOUNDED limp cadence
				stride_hz *= 0.78
			_walk_phase = wrapf(_walk_phase + dt * TAU * stride_hz, 0.0, TAU)

	if _aim_timer > 0.0:
		_aim_timer = maxf(_aim_timer - dt, 0.0)
	var target_aim: float = 1.0 if (_aim_active or _aim_timer > 0.0 or _actor_state == 2) else 0.0
	if _actor_state in [5, 6] or _reloading:
		target_aim = 0.0
	_aim_blend = lerpf(_aim_blend, target_aim, minf(dt * 11.0, 1.0))
	_recoil_impulse = maxf(_recoil_impulse - dt / 0.14, 0.0)
	_muzzle_flash_timer = maxf(_muzzle_flash_timer - dt, 0.0)

	if _reloading or _actor_state == 3:
		_reload_phase = wrapf(_reload_phase + dt * 1.1, 0.0, 1.0)
	else:
		_reload_phase = 0.0

	_apply_pose()


func is_seat_belt_visible() -> bool:
	return _seat_belt != null and _seat_belt.visible


func _build_materials() -> void:
	_jacket_mat = _make_material(_jacket_color, 0.86)
	_jacket_detail_mat = _make_material(_jacket_color.darkened(0.16), 0.90)
	_sleeve_mat = _make_material(_jacket_color.darkened(0.06), 0.88)
	_shirt_mat = _make_material(_shirt_color, 0.92)
	_tie_mat = _make_material(_tie_color, 0.80)
	_trouser_mat = _make_material(_trouser_color, 0.90)
	_skin_mat = _make_material(_skin_color, 0.72)
	_hair_mat = _make_material(_hair_color, 0.82)
	_shoe_mat = _make_material(Color(0.06, 0.055, 0.05), 0.50)
	_leather_mat = _make_material(Color(0.08, 0.06, 0.05), 0.56)
	_buckle_mat = _make_material(Color(0.62, 0.55, 0.36), 0.34, 0.75)
	_weapon_wood_mat = _make_material(Color(0.32, 0.18, 0.09), 0.58)
	_weapon_metal_mat = _make_material(Color(0.11, 0.12, 0.14), 0.34, 0.78)


func _update_materials() -> void:
	if _jacket_mat == null:
		return
	_jacket_mat.albedo_color = _jacket_color
	_jacket_detail_mat.albedo_color = _jacket_color.darkened(0.16)
	_sleeve_mat.albedo_color = _jacket_color.darkened(0.06)
	_shirt_mat.albedo_color = _shirt_color
	_tie_mat.albedo_color = _tie_color
	_trouser_mat.albedo_color = _trouser_color
	_skin_mat.albedo_color = _skin_color
	_hair_mat.albedo_color = _hair_color


func _build_character() -> void:
	_pelvis = MeshInstance3D.new()
	_pelvis.name = "Pelvis"
	_pelvis.mesh = MeshBuilder.get_pelvis_mesh()
	_pelvis.material_override = _trouser_mat
	add_child(_pelvis)

	var belt: MeshInstance3D = _make_cylinder_mesh("Belt", 0.152, 0.154, 0.044, 14, _leather_mat)
	belt.position = Vector3(0.0, 0.105, 0.0)
	belt.scale = Vector3(1.0, 1.0, 0.68)
	_pelvis.add_child(belt)

	var buckle: MeshInstance3D = _make_box("Buckle", Vector3(0.046, 0.048, 0.022), Vector3(0.0, 0.105, -0.106), _buckle_mat)
	_pelvis.add_child(buckle)

	var holster: MeshInstance3D = _make_box("Holster", Vector3(0.042, 0.13, 0.075), Vector3(0.165, 0.03, 0.01), _leather_mat)
	holster.rotation.z = -0.08
	_pelvis.add_child(holster)

	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = MeshBuilder.get_torso_mesh()
	_body.material_override = _jacket_mat
	add_child(_body)

	_shirt_v = MeshInstance3D.new()
	_shirt_v.name = "ShirtV"
	_shirt_v.mesh = MeshBuilder.get_shirt_v_mesh()
	_shirt_v.material_override = _shirt_mat
	_body.add_child(_shirt_v)

	_tie = MeshInstance3D.new()
	_tie.name = "Tie"
	_tie.mesh = MeshBuilder.get_tie_mesh()
	_tie.material_override = _tie_mat
	_tie.visible = _has_tie
	_body.add_child(_tie)

	var lapels: MeshInstance3D = MeshInstance3D.new()
	lapels.name = "JacketLapels"
	lapels.mesh = MeshBuilder.get_jacket_lapel_mesh()
	lapels.material_override = _jacket_detail_mat
	_body.add_child(lapels)

	_neck = MeshInstance3D.new()
	_neck.name = "Neck"
	_neck.mesh = MeshBuilder.get_neck_mesh()
	_neck.position = Vector3(0.0, TORSO_TO_NECK_Y, 0.006)
	_neck.material_override = _skin_mat
	_body.add_child(_neck)

	_head = MeshInstance3D.new()
	_head.name = "Head"
	_head.mesh = MeshBuilder.get_head_mesh()
	_head.material_override = _skin_mat
	add_child(_head)

	_build_face()
	_build_limbs()
	_build_seat_belt()
	_build_weapon()


func _build_face() -> void:
	_face = Node3D.new()
	_face.name = "Face"
	add_child(_face)

	var nose: MeshInstance3D = MeshInstance3D.new()
	nose.name = "Nose"
	nose.mesh = MeshBuilder.get_nose_mesh()
	nose.position = Vector3(0.0, -0.004, -0.098)
	nose.material_override = _skin_mat
	_face.add_child(nose)

	var eye_mat: StandardMaterial3D = _make_material(Color(0.05, 0.04, 0.035), 0.35)
	var brow_mat: StandardMaterial3D = _hair_mat
	var mouth_mat: StandardMaterial3D = _make_material(_skin_color.darkened(0.48), 0.82)
	var socket_mat: StandardMaterial3D = _make_material(_skin_color.darkened(0.12), 0.84)
	for side: int in [-1, 1]:
		var side_name: String = "Left" if side < 0 else "Right"
		var socket: MeshInstance3D = _make_sphere_mesh("EyeSocket%s" % side_name, 0.020, 10, 5, socket_mat)
		socket.scale = Vector3(1.15, 0.72, 0.34)
		socket.position = Vector3(side * 0.032, 0.019, -0.090)
		_face.add_child(socket)

		var eye: MeshInstance3D = _make_sphere_mesh("Eye%s" % side_name, 0.013, 8, 4, eye_mat)
		eye.scale = Vector3(1.15, 0.72, 0.65)
		eye.position = Vector3(side * 0.032, 0.019, -0.101)
		_face.add_child(eye)

		var upper_lid: MeshInstance3D = _make_box(
			"UpperLid%s" % side_name,
			Vector3(0.027, 0.006, 0.012),
			Vector3(side * 0.032, 0.027, -0.102),
			_skin_mat
		)
		upper_lid.rotation.z = side * -0.04
		_face.add_child(upper_lid)

		var brow: MeshInstance3D = _make_box(
			"Brow%s" % side_name,
			Vector3(0.030, 0.008, 0.014),
			Vector3(side * 0.033, 0.036, -0.095),
			brow_mat
		)
		brow.rotation.z = side * -0.06
		_face.add_child(brow)

		var ear: MeshInstance3D = _make_sphere_mesh("Ear%s" % side_name, 0.022, 8, 4, _skin_mat)
		ear.scale = Vector3(0.42, 1.10, 0.72)
		ear.position = Vector3(side * 0.084, 0.002, 0.002)
		_face.add_child(ear)

	var mouth: MeshInstance3D = _make_box(
		"Mouth",
		Vector3(0.038, 0.006, 0.009),
		Vector3(0.0, -0.044, -0.096),
		mouth_mat
	)
	mouth.rotation.z = 0.02
	_face.add_child(mouth)

	var lower_lip: MeshInstance3D = _make_box(
		"LowerLip",
		Vector3(0.034, 0.006, 0.012),
		Vector3(0.0, -0.051, -0.091),
		_skin_mat
	)
	_face.add_child(lower_lip)

	_hair = MeshInstance3D.new()
	_hair.name = "Hair"
	_hair.mesh = MeshBuilder.get_hair_mesh(_hair_style)
	_hair.material_override = _hair_mat
	_face.add_child(_hair)


func _build_limbs() -> void:
	_left_arm_pivot = _build_arm_chain("Left", -1)
	_right_arm_pivot = _build_arm_chain("Right", 1)
	_left_forearm_pivot = _left_arm_pivot.get_node("LeftForearmPivot") as Node3D
	_right_forearm_pivot = _right_arm_pivot.get_node("RightForearmPivot") as Node3D
	_left_hand_pivot = _left_forearm_pivot.get_node("LeftHandPivot") as Node3D
	_right_hand_pivot = _right_forearm_pivot.get_node("RightHandPivot") as Node3D

	_left_leg_pivot = _build_leg_chain("Left")
	_right_leg_pivot = _build_leg_chain("Right")
	_left_knee_pivot = _left_leg_pivot.get_node("LeftKneePivot") as Node3D
	_right_knee_pivot = _right_leg_pivot.get_node("RightKneePivot") as Node3D
	_left_foot_pivot = _left_knee_pivot.get_node("LeftFootPivot") as Node3D
	_right_foot_pivot = _right_knee_pivot.get_node("RightFootPivot") as Node3D


func _build_arm_chain(side_name: String, _side: int) -> Node3D:
	var arm_pivot: Node3D = Node3D.new()
	arm_pivot.name = "%sArmPivot" % side_name
	add_child(arm_pivot)

	var shoulder_cap: MeshInstance3D = _make_sphere_mesh("%sShoulderCap" % side_name, 0.056, 10, 5, _sleeve_mat)
	arm_pivot.add_child(shoulder_cap)

	var upper_arm: MeshInstance3D = MeshInstance3D.new()
	upper_arm.name = "%sUpperArm" % side_name
	upper_arm.mesh = MeshBuilder.get_limb_mesh("upper_arm", UPPER_ARM_LENGTH, 0.056, 0.056, 0.044, 0.044)
	upper_arm.material_override = _sleeve_mat
	arm_pivot.add_child(upper_arm)

	var forearm_pivot: Node3D = Node3D.new()
	forearm_pivot.name = "%sForearmPivot" % side_name
	forearm_pivot.position = Vector3(0.0, -UPPER_ARM_LENGTH, 0.0)
	arm_pivot.add_child(forearm_pivot)

	var elbow_cap: MeshInstance3D = _make_sphere_mesh("%sElbowCap" % side_name, 0.044, 8, 4, _sleeve_mat)
	forearm_pivot.add_child(elbow_cap)

	var forearm: MeshInstance3D = MeshInstance3D.new()
	forearm.name = "%sForearm" % side_name
	forearm.mesh = MeshBuilder.get_limb_mesh("forearm", FOREARM_LENGTH, 0.044, 0.044, 0.033, 0.032)
	forearm.material_override = _sleeve_mat
	forearm_pivot.add_child(forearm)

	var cuff: MeshInstance3D = _make_cylinder_mesh("%sCuff" % side_name, 0.035, 0.034, 0.025, 10, _shirt_mat)
	cuff.position = Vector3(0.0, -FOREARM_LENGTH + 0.020, 0.0)
	forearm_pivot.add_child(cuff)

	var hand_pivot: Node3D = Node3D.new()
	hand_pivot.name = "%sHandPivot" % side_name
	hand_pivot.position = Vector3(0.0, -FOREARM_LENGTH, 0.0)
	forearm_pivot.add_child(hand_pivot)

	var hand: MeshInstance3D = MeshInstance3D.new()
	hand.name = "%sHand" % side_name
	hand.mesh = MeshBuilder.get_hand_mesh(_side)
	hand.material_override = _skin_mat
	hand_pivot.add_child(hand)

	return arm_pivot


func _build_leg_chain(side_name: String) -> Node3D:
	var leg_pivot: Node3D = Node3D.new()
	leg_pivot.name = "%sLegPivot" % side_name
	add_child(leg_pivot)

	var hip_cap: MeshInstance3D = _make_sphere_mesh("%sHipCap" % side_name, 0.078, 10, 5, _trouser_mat)
	leg_pivot.add_child(hip_cap)

	var thigh: MeshInstance3D = MeshInstance3D.new()
	thigh.name = "%sThigh" % side_name
	thigh.mesh = MeshBuilder.get_limb_mesh("thigh", THIGH_LENGTH, 0.080, 0.084, 0.058, 0.060)
	thigh.material_override = _trouser_mat
	leg_pivot.add_child(thigh)

	var knee_pivot: Node3D = Node3D.new()
	knee_pivot.name = "%sKneePivot" % side_name
	knee_pivot.position = Vector3(0.0, -THIGH_LENGTH, 0.0)
	leg_pivot.add_child(knee_pivot)

	var knee_cap: MeshInstance3D = _make_sphere_mesh("%sKneeCap" % side_name, 0.058, 8, 4, _trouser_mat)
	knee_pivot.add_child(knee_cap)

	var shin: MeshInstance3D = MeshInstance3D.new()
	shin.name = "%sShin" % side_name
	shin.mesh = MeshBuilder.get_limb_mesh("shin", SHIN_LENGTH, 0.058, 0.060, 0.042, 0.044)
	shin.material_override = _trouser_mat
	knee_pivot.add_child(shin)

	var foot_pivot: Node3D = Node3D.new()
	foot_pivot.name = "%sFootPivot" % side_name
	foot_pivot.position = Vector3(0.0, -SHIN_LENGTH, 0.0)
	knee_pivot.add_child(foot_pivot)

	var shoe: MeshInstance3D = MeshInstance3D.new()
	shoe.name = "%sShoe" % side_name
	shoe.mesh = MeshBuilder.get_shoe_mesh()
	shoe.material_override = _shoe_mat
	foot_pivot.add_child(shoe)

	var sole: MeshInstance3D = MeshInstance3D.new()
	sole.name = "%sSole" % side_name
	sole.mesh = MeshBuilder.get_shoe_sole_mesh()
	sole.material_override = _leather_mat
	foot_pivot.add_child(sole)

	return leg_pivot


func _build_seat_belt() -> void:
	_seat_belt = Node3D.new()
	_seat_belt.name = "SeatBelt"
	add_child(_seat_belt)

	var belt_mat: StandardMaterial3D = _make_material(Color(0.055, 0.055, 0.062), 0.72)
	_shoulder_belt = _make_box("ShoulderBelt", Vector3(0.048, 0.44, 0.018), Vector3(0.0, 0.215, -0.135), belt_mat)
	_shoulder_belt.rotation.x = -0.04
	_shoulder_belt.rotation.z = -0.52
	_seat_belt.add_child(_shoulder_belt)

	_lap_belt = _make_box("LapBelt", Vector3(0.32, 0.046, 0.022), Vector3(0.0, 0.04, -0.122), belt_mat)
	_seat_belt.add_child(_lap_belt)
	_seat_belt.visible = false


func _build_weapon() -> void:
	_weapon = MeshInstance3D.new()
	_weapon.name = "Weapon"
	_weapon.mesh = MeshBuilder.get_weapon_mesh(_weapon_class, _weapon_wood_mat, _weapon_metal_mat)
	_weapon.visible = _weapon_visible
	add_child(_weapon)

	_muzzle_flash = _make_sphere_mesh("MuzzleFlash", 0.055, 8, 4, _make_unshaded_material(Color(1.0, 0.78, 0.28)))
	_muzzle_flash.scale = Vector3(1.0, 1.0, 1.8)
	_muzzle_flash.visible = false
	_weapon.add_child(_muzzle_flash)


func _apply_pose() -> void:
	if _body == null:
		return

	var climb: float = _climb_progress
	var seated_w: float = (1.0 if (_is_seated or _posture_mode == 0) else 0.0) * (1.0 - climb)
	var crouch_w: float = clampf(
		inverse_lerp(STANDING_BODY_HEIGHT, CROUCHED_BODY_HEIGHT, _body_height), 0.0, 1.0
	) * (1.0 - seated_w) * (1.0 - climb)
	if _posture_mode == 2:
		crouch_w = maxf(crouch_w, 0.0)
	var is_wounded: bool = _actor_state == 4 or _motor_degradation > 0.15
	var is_incap: bool = _actor_state == 5
	var is_dead: bool = _actor_state == 6
	var dead_w: float = _death_progress if is_dead else 0.0
	var stand_w: float = clampf(1.0 - seated_w - crouch_w, 0.0, 1.0)
	var walk_w: float = _walk_blend * (1.0 - seated_w) * (1.0 - climb) * (1.0 - dead_w) * (0.0 if is_incap else 1.0)
	var aim_w: float = _aim_blend * (1.0 - climb) * (1.0 - dead_w) * (0.0 if is_incap else 1.0)

	# --- 1. Pelvis & Spine Kinematics ---
	var hip_y_stand: float = 0.59 # 0.89m above ground (-0.30)
	var hip_y_crouch: float = 0.20 # 0.50m above ground
	var hip_y_seat: float = -0.23 # 0.07m above seat cushion
	var pelvis_y: float = hip_y_stand * stand_w + hip_y_crouch * crouch_w + hip_y_seat * seated_w
	var pelvis_z: float = 0.06 * seated_w + 0.04 * crouch_w
	var pelvis_x: float = 0.0

	var breath: float = sin(_idle_time * 1.9) * (1.0 - dead_w) * (0.35 if is_incap else 1.0)
	var walk_sin: float = sin(_walk_phase)
	var walk_cos: float = cos(_walk_phase)
	var stride_scale: float = clampf(_walk_speed / 2.6, 0.55, 1.35) if walk_w > 0.0 else 0.0
	if is_wounded:
		stride_scale *= 0.72

	if walk_w > 0.01:
		var bob: float = -absf(walk_sin) * 0.030 * stride_scale + 0.014 * stride_scale
		if is_wounded:
			bob -= maxf(walk_sin, 0.0) * 0.042
		pelvis_y += (bob - 0.025 * crouch_w) * walk_w

	if is_incap and not _is_seated:
		pelvis_y = lerpf(pelvis_y, -0.02, 1.0)
		pelvis_z += 0.05

	if climb > 0.0:
		pelvis_y += 0.07 * sin(climb * PI)

	if dead_w > 0.0:
		pelvis_x -= 0.13 * dead_w
		pelvis_y -= 0.10 * dead_w

	var pelvis_euler: Vector3 = Vector3.ZERO
	pelvis_euler.x = 0.14 * seated_w - 0.12 * crouch_w
	pelvis_euler.y = (0.14 if (_weapon_visible and stand_w > 0.5 and walk_w < 0.3) else 0.0)
	pelvis_euler.y += walk_cos * 0.08 * stride_scale * walk_w
	pelvis_euler.z = walk_sin * 0.045 * stride_scale * walk_w
	if is_wounded and not _is_seated:
		pelvis_euler.z += 0.07

	var spine_euler: Vector3 = Vector3(
		0.10 * seated_w - 0.24 * crouch_w - (0.06 + 0.11 * clampf(_walk_speed / 4.5, 0.0, 1.0)) * walk_w,
		-walk_cos * 0.10 * stride_scale * walk_w,
		0.0
	)
	if _weapon_visible and aim_w > 0.05:
		if seated_w > 0.4:
			# Seated firing (e.g., Platt leaning across Matix toward driver-side window)
			var lean_sign: float = _seated_aim_side_sign()
			spine_euler.x = lerpf(spine_euler.x, -0.22, aim_w)
			spine_euler.y += lean_sign * 0.34 * aim_w
			spine_euler.z += lean_sign * -0.20 * aim_w
		else:
			spine_euler.x = lerpf(spine_euler.x, -0.10 - 0.14 * crouch_w, aim_w)
			spine_euler.y += -0.12 * aim_w
	elif is_wounded:
		spine_euler.x -= 0.22
		spine_euler.z -= 0.08

	if is_incap:
		spine_euler.x = -0.46 if _is_seated else -0.58
		spine_euler.z = 0.14 if _is_seated else 0.18
	elif climb > 0.0:
		if _climb_style == "hood_vault":
			spine_euler.x = -0.50 * climb
			spine_euler.y = 0.24 * climb
			spine_euler.z = -0.22 * climb
		else:
			spine_euler.x = -0.56 * climb
			spine_euler.y = 0.20 * sin(climb * PI)
			spine_euler.z = 0.08 * sin(climb * PI)

	if dead_w > 0.0:
		spine_euler.x = lerpf(spine_euler.x, -0.10, dead_w)

	var chest_breath_pitch: float = breath * 0.015 - _recoil_impulse * 0.055 * aim_w
	var pelvis_xf: Transform3D = Transform3D(Basis.from_euler(pelvis_euler), Vector3(pelvis_x, pelvis_y, pelvis_z))
	var spine_basis: Basis = pelvis_xf.basis * Basis.from_euler(spine_euler + Vector3(chest_breath_pitch, 0.0, 0.0))
	var body_origin: Vector3 = pelvis_xf * Vector3(0.0, SPINE_OFFSET_Y, 0.0)
	var body_xf: Transform3D = Transform3D(spine_basis, body_origin)

	_pelvis.transform = pelvis_xf
	_body.transform = body_xf

	# --- 2. Neck & Head ---
	var head_euler: Vector3 = Vector3(
		-0.16 * seated_w + 0.20 * crouch_w + breath * 0.015,
		0.0,
		0.0
	)
	if is_incap:
		head_euler = Vector3(-0.55, 0.12, 0.18)
	elif climb > 0.0:
		head_euler.x = 0.34 * climb
	elif dead_w > 0.0:
		head_euler = Vector3(-0.22 * dead_w, 0.15 * dead_w, -0.24 * dead_w)
	elif aim_w > 0.1:
		head_euler.x += 0.06 * aim_w - _recoil_impulse * 0.04
		head_euler.y -= 0.06 * aim_w

	var head_pos: Vector3 = body_xf * Vector3(0.0, TORSO_TO_NECK_Y + NECK_TO_HEAD_Y, -0.004)
	var head_xf: Transform3D = Transform3D(body_xf.basis * Basis.from_euler(head_euler), head_pos)
	_head.transform = head_xf
	_face.transform = head_xf

	var label: Label3D = get_node_or_null("Name") as Label3D
	if label != null:
		label.position = head_pos + Vector3(0.0, HEAD_TOP_EXTENT + 0.24, 0.0)

	# --- 3. Seat Belt ---
	if _seat_belt != null:
		_seat_belt.visible = _is_seated and climb < 0.15 and not is_dead
		if _seat_belt.visible:
			_seat_belt.transform = body_xf
			_shoulder_belt.rotation.z = -0.52 if _is_driver else 0.52
			_lap_belt.transform = Transform3D(Basis.IDENTITY, body_xf.affine_inverse() * (pelvis_xf * Vector3(0.0, 0.08, -0.122)))

	# --- 4. Legs ---
	_apply_leg_poses(pelvis_xf, seated_w, crouch_w, walk_w, stride_scale, is_wounded, is_incap, climb, dead_w)

	# --- 5. Weapon & Arms ---
	_apply_weapon_and_arm_poses(body_xf, seated_w, crouch_w, walk_w, stride_scale, is_wounded, is_incap, aim_w, climb, dead_w)


func _apply_leg_poses(
		pelvis_xf: Transform3D,
		seated_w: float,
		crouch_w: float,
		walk_w: float,
		stride_scale: float,
		is_wounded: bool,
		is_incap: bool,
		climb: float,
		dead_w: float
) -> void:
	# If crouched (and not seated/climbing/dead/incap), use exact 2-bone leg IK to keep shoes on ground.
	if crouch_w > 0.25 and seated_w < 0.2 and climb < 0.1 and not is_incap and dead_w < 0.2:
		for side: int in [-1, 1]:
			var leg_pivot: Node3D = _left_leg_pivot if side < 0 else _right_leg_pivot
			var knee_pivot: Node3D = _left_knee_pivot if side < 0 else _right_knee_pivot
			var foot_pivot: Node3D = _left_foot_pivot if side < 0 else _right_foot_pivot
			var hip_pos: Vector3 = pelvis_xf * Vector3(side * HIP_SIDE_OFFSET, 0.0, 0.0)
			var step_z: float = -0.19 if side < 0 else 0.16
			var walk_foot_offset: float = 0.0
			if walk_w > 0.01:
				var phase_s: float = _walk_phase + (0.0 if side < 0 else PI)
				step_z += sin(phase_s) * 0.14 * walk_w
				walk_foot_offset = maxf(0.0, cos(phase_s)) * 0.07 * walk_w
			var foot_target: Vector3 = Vector3(side * 0.125, ANKLE_GROUND_Y + walk_foot_offset, step_z)
			var pole_hint: Vector3 = Vector3(side * 0.25, 0.15, -1.0)
			_solve_two_bone_limb(
				leg_pivot, knee_pivot, hip_pos, foot_target,
				THIGH_LENGTH, SHIN_LENGTH, pole_hint, true
			)
			# Keep shoe sole parallel to ground
			var shin_world_basis: Basis = leg_pivot.basis * knee_pivot.basis
			var desired_foot_basis: Basis = Basis.IDENTITY
			foot_pivot.basis = shin_world_basis.inverse() * desired_foot_basis
		return

	var l_thigh_x: float = 0.0
	var r_thigh_x: float = 0.0
	var l_knee_x: float = -0.04
	var r_knee_x: float = -0.065
	var l_foot_x: float = 0.045
	var r_foot_x: float = 0.055
	var hip_splay_z: float = 0.03

	if walk_w > 0.01:
		var l_sin: float = sin(_walk_phase)
		var l_cos: float = cos(_walk_phase)
		var r_sin: float = sin(_walk_phase + PI)
		var r_cos: float = cos(_walk_phase + PI)
		var l_amp: float = stride_scale * (0.62 if is_wounded else 1.0)
		var r_amp: float = stride_scale
		l_thigh_x = lerpf(l_thigh_x, (0.48 if l_sin > 0.0 else 0.38) * l_sin * l_amp, walk_w)
		r_thigh_x = lerpf(r_thigh_x, (0.48 if r_sin > 0.0 else 0.38) * r_sin * r_amp, walk_w)
		l_knee_x = lerpf(l_knee_x, -(maxf(0.0, l_cos) * 0.85 + 0.10) * l_amp, walk_w)
		r_knee_x = lerpf(r_knee_x, -(maxf(0.0, r_cos) * 0.85 + 0.10) * r_amp, walk_w)
		l_foot_x = -(l_thigh_x + l_knee_x) * 0.72 + l_cos * 0.16 * walk_w
		r_foot_x = -(r_thigh_x + r_knee_x) * 0.72 + r_cos * 0.16 * walk_w

	if seated_w > 0.01:
		l_thigh_x = lerpf(l_thigh_x, 1.44, seated_w)
		r_thigh_x = lerpf(r_thigh_x, 1.44, seated_w)
		l_knee_x = lerpf(l_knee_x, -1.42, seated_w)
		r_knee_x = lerpf(r_knee_x, -1.42, seated_w)
		l_foot_x = lerpf(l_foot_x, 0.12, seated_w)
		r_foot_x = lerpf(r_foot_x, 0.12, seated_w)
		hip_splay_z = lerpf(hip_splay_z, 0.07, seated_w)

	if is_incap and not _is_seated:
		l_thigh_x = 0.95
		r_thigh_x = 0.72
		l_knee_x = -1.95
		r_knee_x = -1.85
		l_foot_x = 0.85
		r_foot_x = 0.85

	if climb > 0.0:
		if _climb_style == "hood_vault":
			l_thigh_x = lerpf(l_thigh_x, 0.72, climb)
			r_thigh_x = lerpf(r_thigh_x, 1.05, climb)
			l_knee_x = lerpf(l_knee_x, -1.35, climb)
			r_knee_x = lerpf(r_knee_x, -1.45, climb)
		else:
			l_thigh_x = lerpf(l_thigh_x, 0.45, climb)
			r_thigh_x = lerpf(r_thigh_x, 0.92, climb)
			l_knee_x = lerpf(l_knee_x, -1.05, climb)
			r_knee_x = lerpf(r_knee_x, -1.35, climb)
		l_foot_x = -0.35 * climb
		r_foot_x = -0.35 * climb

	if dead_w > 0.0:
		l_thigh_x = lerpf(l_thigh_x, 0.35, dead_w)
		r_thigh_x = lerpf(r_thigh_x, 0.10, dead_w)
		l_knee_x = lerpf(l_knee_x, -0.58, dead_w)
		r_knee_x = lerpf(r_knee_x, -0.26, dead_w)
		hip_splay_z = lerpf(hip_splay_z, 0.12, dead_w)

	for side: int in [-1, 1]:
		var leg_pivot: Node3D = _left_leg_pivot if side < 0 else _right_leg_pivot
		var knee_pivot: Node3D = _left_knee_pivot if side < 0 else _right_knee_pivot
		var foot_pivot: Node3D = _left_foot_pivot if side < 0 else _right_foot_pivot
		var thigh_x: float = l_thigh_x if side < 0 else r_thigh_x
		var knee_x: float = l_knee_x if side < 0 else r_knee_x
		var foot_x: float = l_foot_x if side < 0 else r_foot_x
		var hip_pos: Vector3 = pelvis_xf * Vector3(side * HIP_SIDE_OFFSET, 0.0, 0.0)
		var leg_basis: Basis = Basis.from_euler(Vector3(thigh_x, 0.0, side * hip_splay_z))
		leg_pivot.transform = Transform3D(leg_basis, hip_pos)
		knee_pivot.rotation = Vector3(knee_x, 0.0, 0.0)
		foot_pivot.rotation = Vector3(foot_x, 0.0, 0.0)


func _apply_weapon_and_arm_poses(
		body_xf: Transform3D,
		seated_w: float,
		crouch_w: float,
		walk_w: float,
		stride_scale: float,
		is_wounded: bool,
		is_incap: bool,
		aim_w: float,
		climb: float,
		dead_w: float
) -> void:
	var left_shoulder: Vector3 = body_xf * Vector3(-SHOULDER_SIDE_OFFSET, TORSO_TO_SHOULDER_Y, 0.0)
	var right_shoulder: Vector3 = body_xf * Vector3(SHOULDER_SIDE_OFFSET, TORSO_TO_SHOULDER_Y, 0.0)
	var left_pole: Vector3 = body_xf.basis * Vector3(-0.65, -0.35, 0.72)
	var right_pole: Vector3 = body_xf.basis * Vector3(0.65, -0.35, 0.72)

	if _muzzle_flash != null:
		_muzzle_flash.visible = _muzzle_flash_timer > 0.0 and _weapon_visible
		if _muzzle_flash.visible:
			_muzzle_flash.position = Vector3(0.0, 0.048, -0.68 if _is_long_gun() else -0.22)

	# 1) Special states without weapon aiming (climbing, incapacitated, dead, seated driving)
	if climb > 0.0:
		_apply_climb_arm_poses(body_xf, left_shoulder, right_shoulder, climb)
		return
	if is_incap or dead_w > 0.0:
		_apply_collapsed_arm_poses(body_xf, left_shoulder, right_shoulder, is_incap, dead_w)
		return

	# 2) Active armed pose with 2-bone IK holding the weapon
	if _weapon_visible and _weapon != null:
		var weapon_xf: Transform3D = _compute_weapon_transform(
			body_xf, seated_w, crouch_w, walk_w, stride_scale, aim_w
		)
		_weapon.transform = weapon_xf
		var right_hand_target: Vector3 = weapon_xf.origin
		_solve_two_bone_limb(
			_right_arm_pivot, _right_forearm_pivot,
			right_shoulder, right_hand_target,
			UPPER_ARM_LENGTH, FOREARM_LENGTH, right_pole, false
		)
		_align_hand_to_weapon(_right_arm_pivot, _right_forearm_pivot, _right_hand_pivot, weapon_xf)

		if _is_long_gun() or aim_w > 0.35 or _reloading:
			var support_local: Vector3 = _compute_support_hand_local_offset()
			var left_hand_target: Vector3 = weapon_xf * support_local
			_solve_two_bone_limb(
				_left_arm_pivot, _left_forearm_pivot,
				left_shoulder, left_hand_target,
				UPPER_ARM_LENGTH, FOREARM_LENGTH, left_pole, false
			)
			_align_hand_to_weapon(_left_arm_pivot, _left_forearm_pivot, _left_hand_pivot, weapon_xf)
		elif _is_driver and seated_w > 0.5:
			var wheel_left: Vector3 = Vector3(-0.17, 0.19, -0.40)
			_solve_two_bone_limb(
				_left_arm_pivot, _left_forearm_pivot,
				left_shoulder, wheel_left,
				UPPER_ARM_LENGTH, FOREARM_LENGTH, left_pole, false
			)
			_left_hand_pivot.rotation = Vector3.ZERO
		else:
			_apply_single_relaxed_arm(_left_arm_pivot, _left_forearm_pivot, _left_hand_pivot, body_xf, left_shoulder, -1, walk_w, stride_scale, seated_w, is_wounded)
		return

	# 3) Unarmed driver gripping the steering wheel
	if _is_driver and seated_w > 0.5:
		var wheel_left: Vector3 = Vector3(-0.17, 0.19, -0.40)
		var wheel_right: Vector3 = Vector3(0.17, 0.19, -0.40)
		_solve_two_bone_limb(
			_left_arm_pivot, _left_forearm_pivot, left_shoulder, wheel_left,
			UPPER_ARM_LENGTH, FOREARM_LENGTH, left_pole, false
		)
		_solve_two_bone_limb(
			_right_arm_pivot, _right_forearm_pivot, right_shoulder, wheel_right,
			UPPER_ARM_LENGTH, FOREARM_LENGTH, right_pole, false
		)
		_left_hand_pivot.rotation = Vector3.ZERO
		_right_hand_pivot.rotation = Vector3.ZERO
		return

	# 4) Unarmed standing / walking / seated passenger / wounded
	_apply_single_relaxed_arm(_left_arm_pivot, _left_forearm_pivot, _left_hand_pivot, body_xf, left_shoulder, -1, walk_w, stride_scale, seated_w, is_wounded)
	_apply_single_relaxed_arm(_right_arm_pivot, _right_forearm_pivot, _right_hand_pivot, body_xf, right_shoulder, 1, walk_w, stride_scale, seated_w, is_wounded)


func _apply_climb_arm_poses(
		body_xf: Transform3D,
		left_shoulder: Vector3,
		right_shoulder: Vector3,
		climb: float
) -> void:
	# Explicit positive X upper-arm pitch (> 0.5 rad) to brace forward onto sill/hood.
	var l_arm_x: float = lerpf(0.25, 1.32 if _climb_style != "hood_vault" else 1.15, climb)
	var r_arm_x: float = lerpf(0.25, 1.18 if _climb_style != "hood_vault" else 0.85, climb)
	var l_elbow_x: float = lerpf(0.20, 0.82 if _climb_style != "hood_vault" else 0.45, climb)
	var r_elbow_x: float = lerpf(0.20, 0.90 if _climb_style != "hood_vault" else 1.05, climb)

	_left_arm_pivot.transform = Transform3D(Basis.from_euler(Vector3(l_arm_x, 0.0, -0.22 * climb)), left_shoulder)
	_left_forearm_pivot.rotation = Vector3(l_elbow_x, 0.0, 0.0)
	_left_hand_pivot.rotation = Vector3.ZERO

	_right_arm_pivot.transform = Transform3D(Basis.from_euler(Vector3(r_arm_x, 0.0, 0.22 * climb)), right_shoulder)
	_right_forearm_pivot.rotation = Vector3(r_elbow_x, 0.0, 0.0)
	_right_hand_pivot.rotation = Vector3.ZERO

	if _weapon_visible and _weapon != null:
		var right_hand_pos: Vector3 = _right_arm_pivot.transform * (_right_forearm_pivot.transform * _right_hand_pivot.position)
		_weapon.transform = Transform3D(body_xf.basis * Basis.from_euler(Vector3(-0.35, 0.45, 0.15)), right_hand_pos)


func _apply_collapsed_arm_poses(
		body_xf: Transform3D,
		left_shoulder: Vector3,
		right_shoulder: Vector3,
		is_incap: bool,
		dead_w: float
) -> void:
	var l_euler: Vector3 = Vector3(0.45, 0.0, 0.14) if is_incap else Vector3(0.55 * dead_w, 0.0, -0.45 * dead_w)
	var r_euler: Vector3 = Vector3(0.38, 0.0, -0.14) if is_incap else Vector3(0.22 * dead_w, 0.0, 0.38 * dead_w)
	var l_elbow: float = 0.55 if is_incap else 0.42 * dead_w
	var r_elbow: float = 0.65 if is_incap else 0.35 * dead_w

	_left_arm_pivot.transform = Transform3D(body_xf.basis * Basis.from_euler(l_euler), left_shoulder)
	_left_forearm_pivot.rotation = Vector3(l_elbow, 0.0, 0.0)
	_left_hand_pivot.rotation = Vector3.ZERO

	_right_arm_pivot.transform = Transform3D(body_xf.basis * Basis.from_euler(r_euler), right_shoulder)
	_right_forearm_pivot.rotation = Vector3(r_elbow, 0.0, 0.0)
	_right_hand_pivot.rotation = Vector3.ZERO

	if _weapon_visible and _weapon != null:
		var hand_local: Vector3 = _right_arm_pivot.transform * (_right_forearm_pivot.transform * _right_hand_pivot.position)
		_weapon.transform = Transform3D(body_xf.basis * Basis.from_euler(Vector3(-0.55, 0.35, 0.25)), hand_local)


func _apply_single_relaxed_arm(
		arm_pivot: Node3D,
		forearm_pivot: Node3D,
		hand_pivot: Node3D,
		body_xf: Transform3D,
		shoulder_pos: Vector3,
		side: int,
		walk_w: float,
		stride_scale: float,
		seated_w: float,
		is_wounded: bool
) -> void:
	var arm_x: float = 0.04
	var arm_z: float = side * 0.09
	var elbow_x: float = 0.22
	if walk_w > 0.01:
		var phase_offset: float = 0.0 if side < 0 else PI
		# Arms counter-swing opposite the legs
		var swing: float = -sin(_walk_phase + phase_offset)
		arm_x = lerpf(arm_x, swing * 0.46 * stride_scale, walk_w)
		elbow_x = lerpf(elbow_x, 0.24 + maxf(0.0, swing) * 0.42 * stride_scale, walk_w)
	if seated_w > 0.01:
		arm_x = lerpf(arm_x, 0.56, seated_w)
		arm_z = lerpf(arm_z, side * -0.06, seated_w)
		elbow_x = lerpf(elbow_x, 0.92, seated_w)
	if is_wounded and side < 0 and seated_w < 0.3:
		arm_x = 0.42
		arm_z = 0.34
		elbow_x = 1.25

	arm_pivot.transform = Transform3D(body_xf.basis * Basis.from_euler(Vector3(arm_x, 0.0, arm_z)), shoulder_pos)
	forearm_pivot.rotation = Vector3(elbow_x, 0.0, 0.0)
	hand_pivot.rotation = Vector3.ZERO


func _compute_weapon_transform(
		body_xf: Transform3D,
		seated_w: float,
		_crouch_w: float,
		walk_w: float,
		stride_scale: float,
		aim_w: float
) -> Transform3D:
	var long_gun: bool = _is_long_gun()
	var walk_bob_y: float = sin(_walk_phase * 2.0) * 0.014 * stride_scale * walk_w
	var walk_sway_x: float = cos(_walk_phase) * 0.016 * stride_scale * walk_w

	# Ready pose (chest carry for long gun, low-ready right hand for handgun)
	var ready_offset: Vector3 = Vector3(0.09 + walk_sway_x, 0.14 + walk_bob_y, -0.23) if long_gun \
		else Vector3(0.18 + walk_sway_x, 0.10 + walk_bob_y, -0.23)
	var ready_euler: Vector3 = Vector3(-0.34, 0.58, 0.08) if long_gun else Vector3(-0.55, 0.08, 0.0)

	if seated_w > 0.4:
		ready_offset = Vector3(0.07, 0.14, -0.24) if long_gun else Vector3(0.14, 0.10, -0.24)
		ready_euler = Vector3(0.35, 0.25, 0.0) if long_gun else Vector3(-0.20, 0.12, 0.0)

	# Aim pose
	var aim_offset: Vector3 = Vector3(0.115, 0.285, -0.275) if long_gun else Vector3(0.045, 0.275, -0.44)
	var aim_euler: Vector3 = Vector3(_recoil_impulse * 0.14, 0.02, 0.0) if long_gun \
		else Vector3(_recoil_impulse * 0.22, 0.0, 0.0)
	aim_offset.z += _recoil_impulse * 0.035

	if seated_w > 0.4 and aim_w > 0.05:
		var lean_sign: float = _seated_aim_side_sign()
		aim_offset = Vector3(0.08 + lean_sign * 0.06, 0.27, -0.32)
		aim_euler = Vector3(_recoil_impulse * 0.14, lean_sign * 0.48, 0.0)

	if _reloading or _actor_state == 3:
		var reload_cycle: float = sin(_reload_phase * TAU)
		ready_offset = Vector3(0.05, 0.17, -0.26)
		ready_euler = Vector3(-0.22, 0.72, -0.35 + reload_cycle * 0.08)
		aim_w = 0.0

	var local_offset: Vector3 = ready_offset.lerp(aim_offset, aim_w)
	var local_euler: Vector3 = ready_euler.lerp(aim_euler, aim_w)

	var weapon_pos: Vector3 = body_xf * local_offset
	var weapon_basis: Basis = body_xf.basis * Basis.from_euler(local_euler)
	if aim_w > 0.25 and _has_aim_target and seated_w < 0.4 and is_inside_tree():
		var target_local: Vector3 = to_local(_aim_world_position)
		var aim_vec: Vector3 = target_local - weapon_pos
		if aim_vec.length_squared() > 0.04:
			var horiz: float = Vector2(aim_vec.x, aim_vec.z).length()
			var pitch: float = clampf(atan2(aim_vec.y, horiz), -0.65, 0.65)
			weapon_basis = body_xf.basis * Basis.from_euler(Vector3(pitch + _recoil_impulse * 0.14, 0.02, 0.0))

	return Transform3D(weapon_basis, weapon_pos)


func _compute_support_hand_local_offset() -> Vector3:
	if _reloading or _actor_state == 3:
		var insert_lift: float = 0.5 - 0.5 * cos(_reload_phase * TAU)
		return Vector3(-0.04, lerpf(-0.20, -0.02, insert_lift), lerpf(-0.04, -0.10, insert_lift))
	if _is_long_gun():
		return Vector3(0.0, 0.01, -0.27)
	return Vector3(-0.018, -0.024, 0.015)


func _seated_aim_side_sign() -> float:
	# Front passenger (+X in car) leans toward driver side (+1 yaw turns toward -X)
	if _actor_id == "michael_platt" or not _is_driver:
		return 1.0
	return -1.0


func _is_long_gun() -> bool:
	return _weapon_class == WeaponData.WeaponClass.RIFLE \
		or _weapon_class == WeaponData.WeaponClass.SHOTGUN


## Solves analytical 2-bone IK where both segments extend along local -Y and
## bend toward positive local +X rotation (elbow forward / knee backward).
func _solve_two_bone_limb(
		upper_pivot: Node3D,
		lower_pivot: Node3D,
		origin: Vector3,
		target: Vector3,
		l1: float,
		l2: float,
		pole_hint: Vector3,
		invert_bend_for_knee: bool
) -> void:
	var to_target: Vector3 = target - origin
	var dist: float = clampf(to_target.length(), 0.06, l1 + l2 - 0.004)
	var dir: Vector3 = to_target.normalized() if to_target.length_squared() > 0.00001 else Vector3.DOWN

	var cos_alpha: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var alpha: float = acos(cos_alpha)
	var cos_gamma: float = clampf((l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2), -1.0, 1.0)
	var flex: float = PI - acos(cos_gamma)

	var pole: Vector3 = pole_hint - dir * pole_hint.dot(dir)
	if pole.length_squared() < 0.00001:
		pole = Vector3.BACK - dir * Vector3.BACK.dot(dir)
	if pole.length_squared() < 0.00001:
		pole = Vector3.RIGHT
	pole = pole.normalized()

	var upper_dir: Vector3 = (dir * cos(alpha) + pole * sin(alpha)).normalized()
	var y_axis: Vector3 = -upper_dir
	# For arm (+X bends forearm toward -Z away from +Z pole); for knee (-X bends shin toward +Z away from -Z pole)
	var z_axis_raw: Vector3 = (-pole if invert_bend_for_knee else pole)
	var z_axis: Vector3 = (z_axis_raw - y_axis * z_axis_raw.dot(y_axis)).normalized()
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	z_axis = x_axis.cross(y_axis).normalized()

	var upper_basis: Basis = Basis(x_axis, y_axis, z_axis).orthonormalized()
	upper_pivot.transform = Transform3D(upper_basis, origin)
	lower_pivot.rotation = Vector3(-flex if invert_bend_for_knee else flex, 0.0, 0.0)


func _align_hand_to_weapon(
		arm_pivot: Node3D,
		forearm_pivot: Node3D,
		hand_pivot: Node3D,
		weapon_xf: Transform3D
) -> void:
	var forearm_world_basis: Basis = arm_pivot.basis * forearm_pivot.basis
	hand_pivot.basis = forearm_world_basis.inverse() * weapon_xf.basis


func _make_box(
		box_name: String,
		size: Vector3,
		pos: Vector3,
		material: Material
) -> MeshInstance3D:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = box_name
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.position = pos
	mesh_instance.material_override = material
	return mesh_instance


func _make_sphere_mesh(
		mesh_name: String,
		radius: float,
		radial_segments: int,
		rings: int,
		material: Material
) -> MeshInstance3D:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = mesh_name
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = radial_segments
	sphere.rings = rings
	mesh_instance.mesh = sphere
	mesh_instance.material_override = material
	return mesh_instance


func _make_cylinder_mesh(
		mesh_name: String,
		top_radius: float,
		bottom_radius: float,
		height: float,
		radial_segments: int,
		material: Material
) -> MeshInstance3D:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = mesh_name
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = top_radius
	cyl.bottom_radius = bottom_radius
	cyl.height = height
	cyl.radial_segments = radial_segments
	mesh_instance.mesh = cyl
	mesh_instance.material_override = material
	return mesh_instance


func _make_material(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _make_unshaded_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.4
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
