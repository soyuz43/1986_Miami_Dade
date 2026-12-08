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

## Additive accumulator shared by every layer. A layer writes only the channels
## it owns and never reads another layer's output, which is what makes the
## stack order-independent per channel and the layers mutually independent.
class PoseDelta:
	## Pelvis translation and Euler rotation, in the visual's local frame.
	var pelvis_position: Vector3 = Vector3.ZERO
	var pelvis_euler: Vector3 = Vector3.ZERO
	## Spine Euler rotation, relative to the pelvis.
	var spine_euler: Vector3 = Vector3.ZERO
	## Head Euler rotation, relative to the body.
	var head_euler: Vector3 = Vector3.ZERO
	## Per-leg and per-arm joint Euler rotations. Index 0 is left, 1 is right.
	var thigh_euler: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var knee_euler: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var foot_euler: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var arm_euler: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var forearm_euler: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var hand_euler: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	## Per-foot ankle target offset from the planted ground point, local frame.
	var foot_target_offset: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	## Weapon offset and Euler, relative to the body.
	var weapon_offset: Vector3 = Vector3.ZERO
	var weapon_euler: Vector3 = Vector3.ZERO
	## How strongly the weapon is held in the aimed configuration, 0..1.
	var weapon_aim_weight: float = 0.0
	## How strongly the left hand joins the weapon grip, 0..1.
	var support_grip_weight: float = 0.0
	## Blend toward a steering-wheel grip for a seated driver, 0..1.
	var wheel_grip_weight: float = 0.0
	## Blend toward an unsupported relaxed arm for the left side, 0..1.
	var left_relaxed_weight: float = 0.0
	## How strongly the legs are solved by planted-foot IK rather than by the
	## accumulated joint angles. Base is 1.0 (planted); seated, climbing, crawl,
	## incapacitated and dead postures each pull it toward 0.0.
	var leg_ik_weight: float = 1.0
	## How strongly the arms are posed from the accumulated joint angles rather
	## than from weapon IK. Climb, incapacitated and dead postures raise it.
	var arm_fk_weight: float = 0.0

	## Adds another delta, scaled by `weight`. Channels absent from `other`
	## are untouched, so a layer that does not drive a channel cannot disturb it.
	##
	## The blend channels are accumulated WITHOUT clamping. Clamping them here
	## would make one layer's contribution depend on the running total from the
	## layers before it, which is exactly the coupling the stack exists to
	## remove. The final value is clamped once, at apply time.
	func accumulate(other: PoseDelta, weight: float) -> void:
		if weight <= 0.0:
			return
		pelvis_position += other.pelvis_position * weight
		pelvis_euler += other.pelvis_euler * weight
		spine_euler += other.spine_euler * weight
		head_euler += other.head_euler * weight
		weapon_offset += other.weapon_offset * weight
		weapon_euler += other.weapon_euler * weight
		weapon_aim_weight += other.weapon_aim_weight * weight
		support_grip_weight += other.support_grip_weight * weight
		wheel_grip_weight += other.wheel_grip_weight * weight
		left_relaxed_weight += other.left_relaxed_weight * weight
		leg_ik_weight += other.leg_ik_weight * weight
		arm_fk_weight += other.arm_fk_weight * weight
		for side: int in [0, 1]:
			thigh_euler[side] += other.thigh_euler[side] * weight
			knee_euler[side] += other.knee_euler[side] * weight
			foot_euler[side] += other.foot_euler[side] * weight
			arm_euler[side] += other.arm_euler[side] * weight
			forearm_euler[side] += other.forearm_euler[side] * weight
			hand_euler[side] += other.hand_euler[side] * weight
			foot_target_offset[side] += other.foot_target_offset[side] * weight

	## Subtracts another delta. Used only by the verifier to measure a layer's
	## contribution as (total with it) minus (total without it). Unlike
	## `accumulate` this does not clamp the blend channels, because a difference
	## of two clamped values is legitimately negative.
	func subtract(other: PoseDelta) -> void:
		pelvis_position -= other.pelvis_position
		pelvis_euler -= other.pelvis_euler
		spine_euler -= other.spine_euler
		head_euler -= other.head_euler
		weapon_offset -= other.weapon_offset
		weapon_euler -= other.weapon_euler
		weapon_aim_weight -= other.weapon_aim_weight
		support_grip_weight -= other.support_grip_weight
		wheel_grip_weight -= other.wheel_grip_weight
		left_relaxed_weight -= other.left_relaxed_weight
		leg_ik_weight -= other.leg_ik_weight
		arm_fk_weight -= other.arm_fk_weight
		for side: int in [0, 1]:
			thigh_euler[side] -= other.thigh_euler[side]
			knee_euler[side] -= other.knee_euler[side]
			foot_euler[side] -= other.foot_euler[side]
			arm_euler[side] -= other.arm_euler[side]
			forearm_euler[side] -= other.forearm_euler[side]
			hand_euler[side] -= other.hand_euler[side]
			foot_target_offset[side] -= other.foot_target_offset[side]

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

## --- Layered pose composition ----------------------------------------------
##
## The pose is an ordered additive stack, not a sequence of overwrites. Each
## layer contributes a weighted delta to a shared accumulator, in the order
## named by LAYER_ORDER, and the accumulated result is applied once. See
## docs/RESEARCH_animation_layers.md for why this order.
##
## Every layer is a pure function of simulation state plus presentation time,
## writes no simulation state, and consumes no simulation RNG.
const LAYER_BASE: String = "base"
const LAYER_LOCOMOTION: String = "locomotion"
const LAYER_POSTURE: String = "posture"
const LAYER_AIM: String = "aim"
const LAYER_WOUND: String = "wound"
const LAYER_BREATH: String = "breath"
const LAYER_RECOIL: String = "recoil"
const LAYER_IMPACT: String = "impact"

## The documented evaluation order. Later layers are corrections applied on top
## of a coherent body; no layer replaces another.
const LAYER_ORDER: Array[String] = [
	LAYER_BASE,
	LAYER_LOCOMOTION,
	LAYER_POSTURE,
	LAYER_AIM,
	LAYER_WOUND,
	LAYER_BREATH,
	LAYER_RECOIL,
	LAYER_IMPACT,
]

## Blend time for every presentation-side posture transition. No posture
## change snaps; the blend eases toward its target.
const POSTURE_BLEND_SECONDS: float = 0.30

## Distance one full gait cycle covers, in metres. Cadence is derived from
## measured speed divided by this, so foot travel matches ground covered.
const STRIDE_LENGTH: float = 1.40

## Raycast foot-planting probe. Presentation only: it reads the world through
## the visual's own World3D and never alters the actor's collision or movement.
const FOOT_PROBE_UP: float = 0.60
const FOOT_PROBE_DOWN: float = 0.80
const FOOT_PROBE_COLLISION_MASK: int = 1

## Back-crawl cycle. Mireles's account describes the motion; every period and
## angle here is MODELED. See docs/RESEARCH_animation_layers.md.
const CRAWL_CYCLE_HZ: float = 0.55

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

## --- Layer weights and presentation-only inputs ---------------------------
##
## Each weight is in [0, 1] and multiplies that layer's own delta. Zeroing one
## weight leaves every other layer's contribution bit-identical.
var _layer_weights: Dictionary = {}

## Presentation-side posture blend, eased toward its target so no posture snaps.
var _seated_blend: float = 0.0
var _crouch_blend: float = 0.0
var _crawl_blend: float = 0.0
var _incap_blend: float = 0.0

## The presentation movement style pushed in by Actor.set_movement_style.
var _movement_style: String = "walk"

## Impulse direction at the moment of death, in the visual's local frame.
var _death_impulse_local: Vector3 = Vector3.ZERO
var _has_death_impulse: bool = false

## Flinch decay, driven only by presentation time.
var _impact_flinch: float = 0.0
var _impact_flinch_local: Vector3 = Vector3.BACK

## Ground height under each foot from the last probe, and whether it resolved.
var _foot_ground_y: Array[float] = [GROUND_LOCAL_Y, GROUND_LOCAL_Y]
var _foot_ground_found: Array[bool] = [false, false]

## Measured horizontal speed, used for cadence and stride length.
var _measured_speed: float = 0.0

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


## Sets the presentation movement style. Presentation only: it selects the
## back-crawl layer and never touches speed, duration, or any simulation value.
func set_movement_style(style: String) -> void:
	ensure_built()
	_movement_style = style if not style.is_empty() else "walk"
	_apply_pose()


func get_movement_style() -> String:
	return _movement_style


## Records the impulse direction that caused death, in WORLD space, so the fall
## can lean away from it. Presentation only: no simulation value is read back.
func set_death_impulse(world_direction: Vector3) -> void:
	ensure_built()
	var horizontal: Vector3 = Vector3(world_direction.x, 0.0, world_direction.z)
	if horizontal.length_squared() <= 0.0001:
		_has_death_impulse = false
		_death_impulse_local = Vector3.ZERO
		_apply_pose()
		return
	var local_direction: Vector3 = horizontal.normalized()
	if is_inside_tree():
		local_direction = (global_transform.basis.inverse() * horizontal).normalized()
	_has_death_impulse = true
	_death_impulse_local = local_direction
	_apply_pose()


func has_death_impulse() -> bool:
	return _has_death_impulse


## Triggers a presentation-only flinch. The direction is WORLD space and is
## converted to the visual's local frame.
func trigger_impact_flinch(world_direction: Vector3 = Vector3.ZERO, strength: float = 1.0) -> void:
	ensure_built()
	var horizontal: Vector3 = Vector3(world_direction.x, 0.0, world_direction.z)
	if horizontal.length_squared() <= 0.0001:
		_impact_flinch_local = Vector3.BACK
	elif is_inside_tree():
		_impact_flinch_local = (global_transform.basis.inverse() * horizontal).normalized()
	else:
		_impact_flinch_local = horizontal.normalized()
	_impact_flinch = clampf(strength, 0.0, 1.0)
	_apply_pose()


## Sets one layer's weight. Zeroing a layer leaves every other layer's
## contribution bit-identical, which the verifier asserts.
func set_layer_weight(layer_name: String, weight: float) -> void:
	ensure_built()
	if not LAYER_ORDER.has(layer_name):
		push_error("Unknown animation layer '%s'." % layer_name)
		return
	_layer_weights[layer_name] = clampf(weight, 0.0, 1.0)
	_apply_pose()


func get_layer_weight(layer_name: String) -> float:
	return float(_layer_weights.get(layer_name, 0.0))


## Evaluates the stack and returns each layer's own delta and weight, without
## applying anything. Used by the verifier to prove layer independence.
func debug_evaluate_layers() -> Dictionary:
	ensure_built()
	var layers: Dictionary = {}
	for layer_name: String in LAYER_ORDER:
		var delta: PoseDelta = PoseDelta.new()
		layers[layer_name] = {
			"delta": delta,
			"weight": _weight_for_layer(layer_name),
		}
	_populate_layers(layers)
	return layers


## Evaluates and accumulates the whole stack, omitting the named layers.
##
## Layer independence is a statement about CONTRIBUTIONS, not about raw deltas:
## a layer's contribution is the difference the layer makes to the accumulated
## pose. Comparing raw deltas cannot detect coupling, because every delta is
## recomputed from state regardless of weights. The verifier therefore measures
## each layer's contribution with and without a second layer present.
func debug_evaluate_total_excluding(excluded: Array[String]) -> PoseDelta:
	ensure_built()
	_init_default_weights()
	var layers: Dictionary = {}
	for layer_name: String in LAYER_ORDER:
		layers[layer_name] = {
			"delta": PoseDelta.new(),
			"weight": 0.0 if excluded.has(layer_name) else _weight_for_layer(layer_name),
			"present": not excluded.has(layer_name),
		}
	_populate_layers(layers)
	var total: PoseDelta = PoseDelta.new()
	for layer_name: String in LAYER_ORDER:
		var entry: Dictionary = layers[layer_name] as Dictionary
		if not bool(entry["present"]):
			continue
		total.accumulate(entry["delta"] as PoseDelta, float(entry["weight"]))
	return total


## The ground height the last foot probe resolved under a foot, in the visual's
## local frame. Returns GROUND_LOCAL_Y when no ground was found.
func get_foot_ground_y(side_index: int) -> float:
	return _foot_ground_y[clampi(side_index, 0, 1)]


func did_foot_probe_resolve(side_index: int) -> bool:
	return _foot_ground_found[clampi(side_index, 0, 1)]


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
	# Measured speed only. The previous code substituted a fabricated 2.4 m/s
	# whenever the state was MOVING and the measured speed was near zero, so a
	# blocked or tween-held actor played a full walk cycle without moving.
	var effective_speed: float = horizontal_speed
	_measured_speed = horizontal_speed

	if advance_phase:
		_idle_time += dt
		var target_walk_blend: float = clampf(effective_speed / 0.65, 0.0, 1.0)
		if _is_seated or _climb_progress > 0.05 or _actor_state in [5, 6]:
			target_walk_blend = 0.0
		_walk_speed = lerpf(_walk_speed, effective_speed, minf(dt * 12.0, 1.0))
		_walk_blend = lerpf(_walk_blend, target_walk_blend, minf(dt * 10.0, 1.0))
		if _walk_blend > 0.02:
			# Cadence is derived from measured speed and a fixed stride length, so
			# the foot travel per cycle matches the ground actually covered and
			# the feet do not slide. The previous version clamped cadence to a
			# 0.85 Hz floor, which made every speed below ~1.37 m/s identical.
			var stride_hz: float = maxf(_walk_speed / STRIDE_LENGTH, 0.0)
			_walk_phase = wrapf(_walk_phase + dt * TAU * stride_hz, 0.0, TAU)
		_advance_posture_blends(dt)
		_probe_foot_ground()

	if _aim_timer > 0.0:
		_aim_timer = maxf(_aim_timer - dt, 0.0)
	var target_aim: float = 1.0 if (_aim_active or _aim_timer > 0.0 or _actor_state == 2) else 0.0
	if _actor_state in [5, 6] or _reloading:
		target_aim = 0.0
	_aim_blend = lerpf(_aim_blend, target_aim, minf(dt * 11.0, 1.0))
	_recoil_impulse = maxf(_recoil_impulse - dt / 0.14, 0.0)
	_muzzle_flash_timer = maxf(_muzzle_flash_timer - dt, 0.0)
	_impact_flinch = maxf(_impact_flinch - dt / 0.22, 0.0)

	if _reloading or _actor_state == 3:
		_reload_phase = wrapf(_reload_phase + dt * 1.1, 0.0, 1.0)
	else:
		_reload_phase = 0.0

	_apply_pose()


## Eases each posture blend toward its target. Every posture transition is
## smoothed with an explicit blend time; none snaps.
func _advance_posture_blends(dt: float) -> void:
	var blend_rate: float = dt / POSTURE_BLEND_SECONDS
	_seated_blend = move_toward(_seated_blend, _seated_target(), blend_rate)
	_crouch_blend = move_toward(_crouch_blend, _crouch_target(), blend_rate)
	_crawl_blend = move_toward(_crawl_blend, _crawl_target(), blend_rate)
	_incap_blend = move_toward(_incap_blend, _incap_target(), blend_rate)


func _seated_target() -> float:
	if _is_seated or _posture_mode == 0:
		return 1.0
	return 0.0


func _crouch_target() -> float:
	if _seated_target() > 0.5:
		return 0.0
	return clampf(
		inverse_lerp(STANDING_BODY_HEIGHT, CROUCHED_BODY_HEIGHT, _body_height), 0.0, 1.0
	)


func _crawl_target() -> float:
	if _movement_style == "crawl" and _actor_state not in [5, 6]:
		return 1.0
	return 0.0


func _incap_target() -> float:
	return 1.0 if _actor_state == 5 else 0.0


## Probes the ground under each foot with a downward raycast so feet neither
## float nor sink. Presentation only: it reads the world and never alters the
## actor's collision, capsule, or movement.
func _probe_foot_ground() -> void:
	for side_index: int in [0, 1]:
		_foot_ground_found[side_index] = false
		_foot_ground_y[side_index] = GROUND_LOCAL_Y
		if not is_inside_tree():
			continue
		var world: World3D = get_world_3d()
		if world == null or world.direct_space_state == null:
			continue
		var side_sign: float = -1.0 if side_index == 0 else 1.0
		var local_origin: Vector3 = Vector3(side_sign * HIP_SIDE_OFFSET, FOOT_PROBE_UP, 0.0)
		var from_world: Vector3 = global_transform * local_origin
		var to_world: Vector3 = global_transform * (local_origin + Vector3(0.0, -(FOOT_PROBE_UP + FOOT_PROBE_DOWN), 0.0))
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			from_world, to_world, FOOT_PROBE_COLLISION_MASK
		)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var exclusions: Array[RID] = []
		var own_collider: CollisionObject3D = get_node_or_null("AgentCollider") as CollisionObject3D
		if own_collider != null:
			exclusions.append(own_collider.get_rid())
		query.exclude = exclusions
		var hit: Dictionary = world.direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var hit_position: Vector3 = hit["position"] as Vector3
		_foot_ground_y[side_index] = to_local(hit_position).y
		_foot_ground_found[side_index] = true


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
	_init_default_weights()
	var layers: Dictionary = {}
	for layer_name: String in LAYER_ORDER:
		layers[layer_name] = {
			"delta": PoseDelta.new(),
			"weight": _weight_for_layer(layer_name),
		}
	_populate_layers(layers)
	var total: PoseDelta = PoseDelta.new()
	for layer_name: String in LAYER_ORDER:
		var entry: Dictionary = layers[layer_name] as Dictionary
		total.accumulate(entry["delta"] as PoseDelta, float(entry["weight"]))
	_apply_accumulated_pose(total)


func _init_default_weights() -> void:
	for layer_name: String in LAYER_ORDER:
		if not _layer_weights.has(layer_name):
			_layer_weights[layer_name] = 1.0


## The weight each layer is evaluated at. The computed weight is multiplied by
## the layer's explicit override, so `set_layer_weight` genuinely disables a
## layer; without this the override was stored and ignored, which made the
## independence and no-simulation-effect checks vacuous.
func _weight_for_layer(layer_name: String) -> float:
	var override: float = float(_layer_weights.get(layer_name, 1.0))
	if override <= 0.0:
		return 0.0
	match layer_name:
		LAYER_BASE:
			return override
		LAYER_LOCOMOTION:
			return override * _walk_blend * (1.0 - _seated_blend) * (1.0 - _climb_progress) \
					* (1.0 - _crawl_blend) * (1.0 - _incap_blend) * (1.0 - _death_progress)
		LAYER_POSTURE:
			return override
		LAYER_AIM:
			return override * _aim_blend * (1.0 - _climb_progress) * (1.0 - _death_progress) \
					* (1.0 - _incap_blend)
		LAYER_WOUND:
			return override * clampf(_motor_degradation, 0.0, 1.0) * (1.0 - _death_progress)
		LAYER_BREATH:
			return override * (1.0 - _death_progress)
		LAYER_RECOIL:
			return override * _recoil_impulse
		LAYER_IMPACT:
			return override * _impact_flinch
	return 0.0


## Populates each layer's own delta. A layer reads only presentation state and
## writes only its own PoseDelta, so no layer can clobber another.
func _populate_layers(layers: Dictionary) -> void:
	_layer_base(layers[LAYER_BASE]["delta"] as PoseDelta)
	_layer_locomotion(layers[LAYER_LOCOMOTION]["delta"] as PoseDelta)
	_layer_posture(layers[LAYER_POSTURE]["delta"] as PoseDelta)
	_layer_aim(layers[LAYER_AIM]["delta"] as PoseDelta)
	_layer_wound(layers[LAYER_WOUND]["delta"] as PoseDelta)
	_layer_breath(layers[LAYER_BREATH]["delta"] as PoseDelta)
	_layer_recoil(layers[LAYER_RECOIL]["delta"] as PoseDelta)
	_layer_impact(layers[LAYER_IMPACT]["delta"] as PoseDelta)


## Layer 1: the neutral anatomical rest pose every other layer adds to.
func _layer_base(delta: PoseDelta) -> void:
	delta.pelvis_position = Vector3(0.0, 0.59, 0.0)
	delta.thigh_euler[0] = Vector3(0.0, 0.0, -0.03)
	delta.thigh_euler[1] = Vector3(0.0, 0.0, 0.03)
	delta.knee_euler[0] = Vector3(-0.04, 0.0, 0.0)
	delta.knee_euler[1] = Vector3(-0.065, 0.0, 0.0)
	delta.foot_euler[0] = Vector3(0.045, 0.0, 0.0)
	delta.foot_euler[1] = Vector3(0.055, 0.0, 0.0)
	delta.arm_euler[0] = Vector3(0.04, 0.0, -0.09)
	delta.arm_euler[1] = Vector3(0.04, 0.0, 0.09)
	delta.forearm_euler[0] = Vector3(0.22, 0.0, 0.0)
	delta.forearm_euler[1] = Vector3(0.22, 0.0, 0.0)
	delta.left_relaxed_weight = 1.0
	# A standing actor's feet are planted on the probed ground, so the legs are
	# solved by IK at full strength here.
	delta.leg_ik_weight = 1.0


## Layer 2: the gait cycle, driven by measured speed.
func _layer_locomotion(delta: PoseDelta) -> void:
	var walk_sin: float = sin(_walk_phase)
	var walk_cos: float = cos(_walk_phase)
	var stride_scale: float = clampf(_walk_speed / 2.6, 0.55, 1.35)
	# Pelvis bob and lean. The previous version added the bob to pelvis_y
	# without moving the feet, so the feet sank into the ground on every step.
	delta.pelvis_position = Vector3(
		0.0,
		-absf(walk_sin) * 0.030 * stride_scale + 0.014 * stride_scale,
		0.0
	)
	delta.pelvis_euler = Vector3(
		0.0,
		walk_cos * 0.08 * stride_scale,
		walk_sin * 0.045 * stride_scale
	)
	delta.spine_euler = Vector3(
		-(0.06 + 0.11 * clampf(_walk_speed / 4.5, 0.0, 1.0)),
		-walk_cos * 0.10 * stride_scale,
		0.0
	)
	for side_index: int in [0, 1]:
		var phase: float = _walk_phase + (0.0 if side_index == 0 else PI)
		var leg_sin: float = sin(phase)
		var leg_cos: float = cos(phase)
		delta.thigh_euler[side_index] = Vector3(
			(0.48 if leg_sin > 0.0 else 0.38) * leg_sin * stride_scale, 0.0, 0.0
		)
		delta.knee_euler[side_index] = Vector3(
			-(maxf(0.0, leg_cos) * 0.85 + 0.10) * stride_scale, 0.0, 0.0
		)
		delta.foot_euler[side_index] = Vector3(leg_cos * 0.16, 0.0, 0.0)
		# Foot travel per cycle is tied to the measured stride, so the planted
		# foot target sweeps the same distance the body covers.
		delta.foot_target_offset[side_index] = Vector3(
			0.0, maxf(0.0, leg_cos) * 0.07 * stride_scale, leg_sin * 0.19 * stride_scale
		)
		# Arms counter-swing opposite the legs.
		var arm_swing: float = -leg_sin
		delta.arm_euler[side_index] = Vector3(arm_swing * 0.46 * stride_scale, 0.0, 0.0)
		delta.forearm_euler[side_index] = Vector3(
			0.02 + maxf(0.0, arm_swing) * 0.42 * stride_scale, 0.0, 0.0
		)
	delta.weapon_offset = Vector3(
		cos(_walk_phase) * 0.016 * stride_scale,
		sin(_walk_phase * 2.0) * 0.014 * stride_scale,
		0.0
	)


## Layer 3: body configuration for seated, crouch, crawl, incapacitated and
## dead postures. Each is a weighted contribution, so they blend rather than
## overwrite.
func _layer_posture(delta: PoseDelta) -> void:
	var seated_w: float = _seated_blend * (1.0 - _climb_progress)
	var crouch_w: float = _crouch_blend * (1.0 - seated_w) * (1.0 - _climb_progress)
	var crawl_w: float = _crawl_blend * (1.0 - seated_w)
	var incap_w: float = _incap_blend * (1.0 - seated_w)
	var dead_w: float = _death_progress
	var climb: float = _climb_progress

	# Pelvis placement per posture, relative to the standing base (0.59).
	delta.pelvis_position = Vector3(
		-0.13 * dead_w,
		(0.20 - 0.59) * crouch_w + (-0.23 - 0.59) * seated_w
			+ (-0.24 - 0.59) * crawl_w + (-0.61) * incap_w - 0.10 * dead_w,
		0.06 * seated_w + 0.04 * crouch_w + 0.05 * incap_w
	)
	delta.pelvis_euler = Vector3(
		0.14 * seated_w - 0.12 * crouch_w,
		0.14 * seated_w * (1.0 if _weapon_visible else 0.0),
		0.07 * incap_w
	)
	delta.spine_euler = Vector3(
		0.10 * seated_w - 0.24 * crouch_w - 0.58 * incap_w - 0.10 * dead_w,
		0.0,
		0.18 * incap_w
	)
	delta.head_euler = Vector3(
		-0.16 * seated_w + 0.20 * crouch_w - 0.55 * incap_w - 0.22 * dead_w,
		0.12 * incap_w + 0.15 * dead_w,
		0.18 * incap_w - 0.24 * dead_w
	)

	for side_index: int in [0, 1]:
		var side_sign: float = -1.0 if side_index == 0 else 1.0
		# Seated: thighs forward, knees bent, feet off the ground plane.
		delta.thigh_euler[side_index] += Vector3(1.44 * seated_w, 0.0, side_sign * 0.04 * seated_w)
		delta.knee_euler[side_index] += Vector3(-1.42 * seated_w, 0.0, 0.0)
		delta.foot_euler[side_index] += Vector3(0.12 * seated_w, 0.0, 0.0)
		# Incapacitated: the collapsed leg configuration.
		var incap_thigh: float = 0.95 if side_index == 0 else 0.72
		var incap_knee: float = -1.95 if side_index == 0 else -1.85
		delta.thigh_euler[side_index] += Vector3(incap_thigh * incap_w, 0.0, 0.0)
		delta.knee_euler[side_index] += Vector3(incap_knee * incap_w, 0.0, 0.0)
		delta.foot_euler[side_index] += Vector3(0.85 * incap_w, 0.0, 0.0)
		# Dead: one canned splay, replaced by the direction-aware response in
		# _layer_death_direction below.
		delta.thigh_euler[side_index] += Vector3(
			(0.35 if side_index == 0 else 0.10) * dead_w, 0.0, side_sign * 0.09 * dead_w
		)
		delta.knee_euler[side_index] += Vector3(
			(-0.58 if side_index == 0 else -0.26) * dead_w, 0.0, 0.0
		)
		delta.foot_euler[side_index] += Vector3(-0.55 * incap_w, 0.0, 0.0)
		# Relaxed arms fold forward when seated.
		delta.arm_euler[side_index] += Vector3(0.52 * seated_w, 0.0, side_sign * -0.15 * seated_w)
		delta.forearm_euler[side_index] += Vector3(0.70 * seated_w, 0.0, 0.0)

	# Climb: brace onto the sill/hood.
	if climb > 0.0:
		delta.pelvis_position += Vector3(0.0, 0.07 * sin(climb * PI), 0.0)
		if _climb_style == "hood_vault":
			delta.spine_euler += Vector3(-0.50, 0.24, -0.22) * climb
			delta.thigh_euler[0] += Vector3(0.72, 0.0, 0.0) * climb
			delta.thigh_euler[1] += Vector3(1.05, 0.0, 0.0) * climb
			delta.knee_euler[0] += Vector3(-1.35, 0.0, 0.0) * climb
			delta.knee_euler[1] += Vector3(-1.45, 0.0, 0.0) * climb
			delta.arm_euler[0] += Vector3(0.90, 0.0, -0.22) * climb
			delta.arm_euler[1] += Vector3(0.60, 0.0, 0.22) * climb
			delta.forearm_euler[0] += Vector3(0.25, 0.0, 0.0) * climb
			delta.forearm_euler[1] += Vector3(0.85, 0.0, 0.0) * climb
		else:
			delta.spine_euler += Vector3(-0.56, 0.20 * sin(climb * PI), 0.08 * sin(climb * PI)) * climb
			delta.thigh_euler[0] += Vector3(0.45, 0.0, 0.0) * climb
			delta.thigh_euler[1] += Vector3(0.92, 0.0, 0.0) * climb
			delta.knee_euler[0] += Vector3(-1.05, 0.0, 0.0) * climb
			delta.knee_euler[1] += Vector3(-1.35, 0.0, 0.0) * climb
			delta.arm_euler[0] += Vector3(1.07, 0.0, -0.22) * climb
			delta.arm_euler[1] += Vector3(0.93, 0.0, 0.22) * climb
			delta.forearm_euler[0] += Vector3(0.62, 0.0, 0.0) * climb
			delta.forearm_euler[1] += Vector3(0.70, 0.0, 0.0) * climb
		delta.foot_euler[0] += Vector3(-0.35, 0.0, 0.0) * climb
		delta.foot_euler[1] += Vector3(-0.35, 0.0, 0.0) * climb
		delta.head_euler += Vector3(0.34, 0.0, 0.0) * climb
		delta.arm_fk_weight = climb

	# The posture layer pulls the legs off planted IK and the arms off weapon IK.
	# These are deltas from the base's 1.0 / 0.0, so they accumulate rather than
	# assign.
	delta.leg_ik_weight = -(seated_w + crawl_w + incap_w + dead_w + climb)
	delta.left_relaxed_weight = -(seated_w * (1.0 - climb))
	delta.wheel_grip_weight = seated_w * (1.0 - climb) * (1.0 if _is_driver else 0.0)
	# Additive, not maxf: reading back a value this layer already wrote makes its
	# output depend on the order of its own internal branches, which the
	# independence check correctly rejected.
	delta.arm_fk_weight += incap_w + dead_w

	_layer_crawl(delta, crawl_w)
	_layer_death_direction(delta, dead_w)


## Mireles's documented back-crawl. SOURCED: the motion. MODELED: every joint
## angle, the alternation period, and the travel per cycle.
##
## The account describes alternating shoulders and heels while lying on his
## back, dragging the shattered left arm. This drives exactly that: the pelvis
## and spine rotate onto the back, the shoulders alternate, the heels push, and
## the left arm trails behind the body on the ground.
func _layer_crawl(delta: PoseDelta, crawl_w: float) -> void:
	if crawl_w <= 0.0:
		return
	var crawl_phase: float = _idle_time * TAU * CRAWL_CYCLE_HZ
	# Alternating shoulders: "I would stretch one shoulder up and then the other."
	var shoulder_alternation: float = sin(crawl_phase)
	# Heel push: "I also used my heels to push myself up in the direction that I
	# wanted to move."
	var heel_push: float = maxf(0.0, sin(crawl_phase + PI * 0.5))
	delta.pelvis_euler += Vector3(-1.25, 0.0, shoulder_alternation * 0.12) * crawl_w
	delta.spine_euler += Vector3(0.22, shoulder_alternation * 0.26, -shoulder_alternation * 0.10) * crawl_w
	delta.head_euler += Vector3(0.30, 0.0, 0.0) * crawl_w
	# Both knees drawn up so the heels can reach the ground.
	delta.thigh_euler[0] += Vector3(0.55 + heel_push * 0.42, 0.0, -0.10) * crawl_w
	delta.thigh_euler[1] += Vector3(0.55 + (1.0 - heel_push) * 0.42, 0.0, 0.10) * crawl_w
	delta.knee_euler[0] += Vector3(-1.15 - heel_push * 0.30, 0.0, 0.0) * crawl_w
	delta.knee_euler[1] += Vector3(-1.15 - (1.0 - heel_push) * 0.30, 0.0, 0.0) * crawl_w
	# The shattered LEFT arm is dragged: it trails on the ground behind the body
	# rather than assisting. The right arm is free.
	delta.arm_euler[0] += Vector3(-0.35, 0.0, -0.72) * crawl_w
	delta.forearm_euler[0] += Vector3(0.18, 0.0, 0.0) * crawl_w
	delta.arm_euler[1] += Vector3(0.30, 0.0, 0.20) * crawl_w
	delta.forearm_euler[1] += Vector3(0.55, 0.0, 0.0) * crawl_w
	delta.arm_fk_weight += crawl_w


## Death fall that responds to the recorded impulse direction. The body leans
## away from the impulse and the limbs splay along it. An actor with no
## recorded impulse keeps the neutral fall.
func _layer_death_direction(delta: PoseDelta, dead_w: float) -> void:
	if dead_w <= 0.0 or not _has_death_impulse:
		return
	var impulse: Vector3 = _death_impulse_local
	var lateral: float = clampf(impulse.x, -1.0, 1.0)
	var forward: float = clampf(-impulse.z, -1.0, 1.0)
	# Lean away from the impulse: a round from the front drives the torso back,
	# a round from the left drives it right.
	delta.pelvis_euler += Vector3(-forward * 0.34, 0.0, -lateral * 0.42) * dead_w
	delta.spine_euler += Vector3(-forward * 0.28, 0.0, -lateral * 0.30) * dead_w
	delta.head_euler += Vector3(-forward * 0.24, 0.0, -lateral * 0.32) * dead_w
	# Limbs splay along the impulse direction.
	delta.arm_euler[0] += Vector3(-0.30 * forward, 0.0, -0.50 * absf(lateral) - 0.18) * dead_w
	delta.arm_euler[1] += Vector3(-0.30 * forward, 0.0, 0.50 * absf(lateral) + 0.18) * dead_w
	delta.thigh_euler[0] += Vector3(-0.20 * forward, 0.0, -0.16 * lateral) * dead_w
	delta.thigh_euler[1] += Vector3(-0.20 * forward, 0.0, -0.16 * lateral) * dead_w


## Layer 4: weapon aim. Adds to the postured spine rather than replacing it, so
## aiming no longer damps the locomotion lean.
func _layer_aim(delta: PoseDelta) -> void:
	var long_gun: bool = _is_long_gun()
	var seated_w: float = _seated_blend * (1.0 - _climb_progress)
	var crouch_w: float = _crouch_blend
	if not _weapon_visible or _reloading or _actor_state == 3:
		return
	if seated_w > 0.4:
		var lean_sign: float = _seated_aim_side_sign()
		delta.spine_euler += Vector3(-0.22, lean_sign * 0.34, lean_sign * -0.20)
		delta.weapon_offset = Vector3(0.08 + lean_sign * 0.06, 0.27, -0.32) \
				- (Vector3(0.07, 0.14, -0.24) if long_gun else Vector3(0.14, 0.10, -0.24))
		delta.weapon_euler = Vector3(0.0, lean_sign * 0.48, 0.0) \
				- (Vector3(0.35, 0.25, 0.0) if long_gun else Vector3(-0.20, 0.12, 0.0))
	else:
		delta.spine_euler += Vector3(-0.10 - 0.14 * crouch_w, -0.12, 0.0)
		var aim_offset: Vector3 = Vector3(0.115, 0.285, -0.275) if long_gun else Vector3(0.045, 0.275, -0.44)
		var ready_offset: Vector3 = Vector3(0.09, 0.14, -0.23) if long_gun else Vector3(0.18, 0.10, -0.23)
		delta.weapon_offset = aim_offset - ready_offset
		var aim_euler: Vector3 = Vector3(0.0, 0.02, 0.0) if long_gun else Vector3(0.0, 0.0, 0.0)
		var ready_euler: Vector3 = Vector3(-0.34, 0.58, 0.08) if long_gun else Vector3(-0.55, 0.08, 0.0)
		delta.weapon_euler = aim_euler - ready_euler
	delta.head_euler += Vector3(0.06, -0.06, 0.0)
	delta.weapon_aim_weight = 1.0
	delta.support_grip_weight = 1.0
	delta.left_relaxed_weight = -1.0


## Layer 5: wound expression. Presentation only. `motor_degradation` drives
## visible asymmetry: limp, arm drop, weapon sway, reduced stride symmetry.
## It does NOT affect accuracy, movement speed, reload, or any simulation value.
func _layer_wound(delta: PoseDelta) -> void:
	var wound: float = clampf(_motor_degradation, 0.0, 1.0)
	if wound <= 0.0:
		return
	# Limp: the LEFT leg's swing is shortened and the pelvis drops on that side,
	# so the gait is visibly asymmetric rather than merely shorter.
	delta.thigh_euler[0] += Vector3(-0.38 * wound, 0.0, 0.0)
	delta.knee_euler[0] += Vector3(-0.22 * wound, 0.0, 0.0)
	delta.pelvis_euler += Vector3(0.0, 0.0, 0.07 * wound)
	delta.pelvis_position += Vector3(0.0, -0.035 * wound, 0.0)
	# Reduced stride symmetry: the left foot plants closer to the body.
	delta.foot_target_offset[0] += Vector3(0.0, 0.0, 0.11 * wound)
	# Arm drop: the left arm hangs and does not counter-swing.
	delta.arm_euler[0] += Vector3(0.38 * wound, 0.0, -0.25 * wound)
	delta.forearm_euler[0] += Vector3(1.03 * wound, 0.0, 0.0)
	# Guarded posture: the spine curls toward the wound.
	delta.spine_euler += Vector3(-0.22 * wound, 0.0, -0.08 * wound)
	# Weapon sway: a slow tremor on the aimed weapon, driven by presentation
	# time. This is why wound sits above aim in the stack.
	var sway_phase: float = _idle_time * TAU * 1.35
	delta.weapon_euler += Vector3(
		sin(sway_phase) * 0.055 * wound,
		cos(sway_phase * 0.83) * 0.045 * wound,
		sin(sway_phase * 1.21) * 0.040 * wound
	)
	delta.weapon_offset += Vector3(
		cos(sway_phase * 0.67) * 0.014 * wound,
		sin(sway_phase * 1.13) * 0.012 * wound,
		0.0
	)


## Layer 6: breathing, driven by presentation time. Ambient, so it sits below
## recoil and impact and remains visible on a wounded body.
func _layer_breath(delta: PoseDelta) -> void:
	var breath: float = sin(_idle_time * 1.9)
	delta.spine_euler += Vector3(breath * 0.015, 0.0, 0.0)
	delta.head_euler += Vector3(breath * 0.015, 0.0, 0.0)


## Layer 7: recoil. Applied to the weapon, chest and head, and NOT gated on
## aim: the previous code gated the chest kick on aim_w but left the weapon
## kick ungated, so the two disagreed.
func _layer_recoil(delta: PoseDelta) -> void:
	if _recoil_impulse <= 0.0:
		return
	var long_gun: bool = _is_long_gun()
	delta.weapon_euler += Vector3(0.14 if long_gun else 0.22, 0.0, 0.0) * _recoil_impulse
	delta.weapon_offset += Vector3(0.0, 0.0, 0.035) * _recoil_impulse
	delta.spine_euler += Vector3(-0.055, 0.0, 0.0) * _recoil_impulse
	delta.head_euler += Vector3(-0.04, 0.0, 0.0) * _recoil_impulse


## Layer 8: impact flinch. The last word on the frame: the body recoils away
## from the direction it was struck from, regardless of what it was doing.
func _layer_impact(delta: PoseDelta) -> void:
	if _impact_flinch <= 0.0:
		return
	var direction: Vector3 = _impact_flinch_local
	var lateral: float = clampf(direction.x, -1.0, 1.0)
	var forward: float = clampf(-direction.z, -1.0, 1.0)
	delta.spine_euler += Vector3(-forward * 0.30, 0.0, -lateral * 0.26)
	delta.head_euler += Vector3(-forward * 0.22, 0.0, -lateral * 0.20)
	delta.pelvis_position += Vector3(lateral * 0.035, -0.02, -forward * 0.035)
	delta.arm_euler[0] += Vector3(-0.18 * forward, 0.0, -0.14 * lateral)
	delta.arm_euler[1] += Vector3(-0.18 * forward, 0.0, -0.14 * lateral)


## Applies the accumulated pose to the node tree. This is the only place that
## writes a pivot transform, so the layer order is honoured by construction.
func _apply_accumulated_pose(total: PoseDelta) -> void:
	var pelvis_xf: Transform3D = Transform3D(
		Basis.from_euler(total.pelvis_euler), total.pelvis_position
	)
	var spine_basis: Basis = pelvis_xf.basis * Basis.from_euler(total.spine_euler)
	var body_origin: Vector3 = pelvis_xf * Vector3(0.0, SPINE_OFFSET_Y, 0.0)
	var body_xf: Transform3D = Transform3D(spine_basis, body_origin)
	_pelvis.transform = pelvis_xf
	_body.transform = body_xf

	var head_pos: Vector3 = body_xf * Vector3(0.0, TORSO_TO_NECK_Y + NECK_TO_HEAD_Y, -0.004)
	var head_xf: Transform3D = Transform3D(
		body_xf.basis * Basis.from_euler(total.head_euler), head_pos
	)
	_head.transform = head_xf
	_face.transform = head_xf

	var label: Label3D = get_node_or_null("Name") as Label3D
	if label != null:
		label.position = head_pos + Vector3(0.0, HEAD_TOP_EXTENT + 0.24, 0.0)

	var climb: float = _climb_progress
	if _seat_belt != null:
		_seat_belt.visible = _is_seated and climb < 0.15 and not (_actor_state == 6)
		if _seat_belt.visible:
			_seat_belt.transform = body_xf
			_shoulder_belt.rotation.z = -0.52 if _is_driver else 0.52
			_lap_belt.transform = Transform3D(
				Basis.IDENTITY,
				body_xf.affine_inverse() * (pelvis_xf * Vector3(0.0, 0.08, -0.122))
			)

	_apply_accumulated_legs(total, pelvis_xf)
	_apply_accumulated_arms(total, body_xf)


## Writes the leg pivots. The planted-foot IK solution is blended with the
## accumulated joint angles by `leg_ik_weight`, so seated, crawl, incapacitated,
## dead and climbing postures are not dragged back to the ground.
func _apply_accumulated_legs(total: PoseDelta, pelvis_xf: Transform3D) -> void:
	var ik_weight: float = clampf(total.leg_ik_weight, 0.0, 1.0)
	for side_index: int in [0, 1]:
		var side_sign: float = -1.0 if side_index == 0 else 1.0
		var leg_pivot: Node3D = _left_leg_pivot if side_index == 0 else _right_leg_pivot
		var knee_pivot: Node3D = _left_knee_pivot if side_index == 0 else _right_knee_pivot
		var foot_pivot: Node3D = _left_foot_pivot if side_index == 0 else _right_foot_pivot
		var hip_pos: Vector3 = pelvis_xf * Vector3(side_sign * HIP_SIDE_OFFSET, 0.0, 0.0)

		# Forward-kinematic solution from the accumulated joint angles.
		var fk_leg_basis: Basis = Basis.from_euler(total.thigh_euler[side_index])
		var fk_knee: Vector3 = total.knee_euler[side_index]
		var fk_foot: Vector3 = total.foot_euler[side_index]

		if ik_weight <= 0.001:
			leg_pivot.transform = Transform3D(fk_leg_basis, hip_pos)
			knee_pivot.rotation = fk_knee
			foot_pivot.rotation = fk_foot
			continue

		# Planted-foot IK against the probed ground height.
		var ground_y: float = _foot_ground_y[side_index]
		var ankle_target: Vector3 = Vector3(
			side_sign * 0.125,
			ground_y + 0.082,
			total.foot_target_offset[side_index].z
		) + Vector3(0.0, total.foot_target_offset[side_index].y, 0.0)
		var pole_hint: Vector3 = Vector3(side_sign * 0.25, 0.15, -1.0)
		_solve_two_bone_limb(
			leg_pivot, knee_pivot, hip_pos, ankle_target,
			THIGH_LENGTH, SHIN_LENGTH, pole_hint, true
		)
		var ik_leg_basis: Basis = leg_pivot.basis
		var ik_knee: Vector3 = knee_pivot.rotation
		# Keep the shoe sole parallel to the ground.
		var shin_world_basis: Basis = leg_pivot.basis * knee_pivot.basis
		var ik_foot_basis: Basis = shin_world_basis.inverse() * Basis.IDENTITY
		var ik_foot: Vector3 = ik_foot_basis.get_euler()

		if ik_weight >= 0.999:
			continue

		# Blend the IK solution with the FK solution by weight.
		var blended_leg_basis: Basis = fk_leg_basis.slerp(ik_leg_basis, ik_weight)
		var blended_knee: Vector3 = fk_knee.lerp(ik_knee, ik_weight)
		var blended_foot: Vector3 = fk_foot.lerp(ik_foot, ik_weight)
		leg_pivot.transform = Transform3D(blended_leg_basis, hip_pos)
		knee_pivot.rotation = blended_knee
		foot_pivot.rotation = blended_foot


## Writes the arm pivots and the weapon. Weapon IK is blended with the
## accumulated joint angles by `arm_fk_weight`.
func _apply_accumulated_arms(total: PoseDelta, body_xf: Transform3D) -> void:
	var left_shoulder: Vector3 = body_xf * Vector3(-SHOULDER_SIDE_OFFSET, TORSO_TO_SHOULDER_Y, 0.0)
	var right_shoulder: Vector3 = body_xf * Vector3(SHOULDER_SIDE_OFFSET, TORSO_TO_SHOULDER_Y, 0.0)
	var left_pole: Vector3 = body_xf.basis * Vector3(-0.65, -0.35, 0.72)
	var right_pole: Vector3 = body_xf.basis * Vector3(0.65, -0.35, 0.72)

	if _muzzle_flash != null:
		_muzzle_flash.visible = _muzzle_flash_timer > 0.0 and _weapon_visible
		if _muzzle_flash.visible:
			_muzzle_flash.position = Vector3(0.0, 0.048, -0.68 if _is_long_gun() else -0.22)

	var fk_weight: float = clampf(total.arm_fk_weight, 0.0, 1.0)
	var long_gun: bool = _is_long_gun()

	# The ready (non-aimed) weapon placement, which the aim layer's delta is
	# added to.
	var ready_offset: Vector3 = Vector3(0.09, 0.14, -0.23) if long_gun else Vector3(0.18, 0.10, -0.23)
	var ready_euler: Vector3 = Vector3(-0.34, 0.58, 0.08) if long_gun else Vector3(-0.55, 0.08, 0.0)
	if _seated_blend > 0.4:
		ready_offset = Vector3(0.07, 0.14, -0.24) if long_gun else Vector3(0.14, 0.10, -0.24)
		ready_euler = Vector3(0.35, 0.25, 0.0) if long_gun else Vector3(-0.20, 0.12, 0.0)
	if _reloading or _actor_state == 3:
		var reload_cycle: float = sin(_reload_phase * TAU)
		ready_offset = Vector3(0.05, 0.17, -0.26)
		ready_euler = Vector3(-0.22, 0.72, -0.35 + reload_cycle * 0.08)

	var local_offset: Vector3 = ready_offset + total.weapon_offset
	var local_euler: Vector3 = ready_euler + total.weapon_euler
	var weapon_pos: Vector3 = body_xf * local_offset
	var weapon_basis: Basis = body_xf.basis * Basis.from_euler(local_euler)

	# Aim pitch toward the recorded target. Only the pitch is solved; the yaw is
	# owned by the actor's root, which is reported as a measurement.
	if total.weapon_aim_weight > 0.25 and _has_aim_target and _seated_blend < 0.4 and is_inside_tree():
		var target_local: Vector3 = to_local(_aim_world_position)
		var aim_vec: Vector3 = target_local - weapon_pos
		if aim_vec.length_squared() > 0.04:
			var horiz: float = Vector2(aim_vec.x, aim_vec.z).length()
			var pitch: float = clampf(atan2(aim_vec.y, horiz), -0.65, 0.65)
			weapon_basis = body_xf.basis * Basis.from_euler(
				Vector3(pitch, 0.02, 0.0) + Vector3(total.weapon_euler.x, 0.0, 0.0)
			)

	var weapon_xf: Transform3D = Transform3D(weapon_basis, weapon_pos)

	# --- Right arm ---
	var right_ik_active: bool = _weapon_visible and _weapon != null and fk_weight < 0.999
	if right_ik_active:
		_solve_two_bone_limb(
			_right_arm_pivot, _right_forearm_pivot,
			right_shoulder, weapon_xf.origin,
			UPPER_ARM_LENGTH, FOREARM_LENGTH, right_pole, false
		)
		_align_hand_to_weapon(_right_arm_pivot, _right_forearm_pivot, _right_hand_pivot, weapon_xf)
	else:
		_right_arm_pivot.transform = Transform3D(
			body_xf.basis * Basis.from_euler(total.arm_euler[1]), right_shoulder
		)
		_right_forearm_pivot.rotation = total.forearm_euler[1]
		_right_hand_pivot.rotation = total.hand_euler[1]

	# --- Left arm ---
	var support_weight: float = clampf(total.support_grip_weight, 0.0, 1.0)
	var wheel_weight: float = clampf(total.wheel_grip_weight, 0.0, 1.0)
	var relaxed_weight: float = clampf(total.left_relaxed_weight, 0.0, 1.0)

	var left_target: Vector3 = left_shoulder + body_xf.basis * Vector3(-0.05, -0.45, -0.08)
	var use_ik: bool = false
	if _weapon_visible and _weapon != null and (long_gun or support_weight > 0.35):
		left_target = weapon_xf * _compute_support_hand_local_offset()
		use_ik = true
	elif wheel_weight > 0.5:
		left_target = Vector3(-0.17, 0.19, -0.40)
		use_ik = true

	if use_ik and fk_weight < 0.999:
		_solve_two_bone_limb(
			_left_arm_pivot, _left_forearm_pivot,
			left_shoulder, left_target,
			UPPER_ARM_LENGTH, FOREARM_LENGTH, left_pole, false
		)
		if _weapon_visible and _weapon != null and (long_gun or support_weight > 0.35):
			_align_hand_to_weapon(_left_arm_pivot, _left_forearm_pivot, _left_hand_pivot, weapon_xf)
		else:
			_left_hand_pivot.rotation = Vector3.ZERO
	else:
		_left_arm_pivot.transform = Transform3D(
			body_xf.basis * Basis.from_euler(total.arm_euler[0]), left_shoulder
		)
		_left_forearm_pivot.rotation = total.forearm_euler[0]
		_left_hand_pivot.rotation = total.hand_euler[0]

	# --- Weapon ---
	if _weapon != null and _weapon_visible:
		if fk_weight > 0.5:
			# Collapsed/climbing: the weapon follows the right hand rather than
			# driving it.
			var hand_local: Vector3 = _right_arm_pivot.transform * (
				_right_forearm_pivot.transform * _right_hand_pivot.position
			)
			_weapon.transform = Transform3D(
				body_xf.basis * Basis.from_euler(Vector3(-0.55, 0.35, 0.25)), hand_local
			)
		else:
			_weapon.transform = weapon_xf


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
