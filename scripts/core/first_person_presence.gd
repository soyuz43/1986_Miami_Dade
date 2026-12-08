class_name FirstPersonPresence
extends Node3D

## First-person presence for the selected actor.
##
## Presentation only, and structurally so: this node holds no reference to
## any simulation value and writes nothing an Actor, TacticalShowcase, or the
## timeline can read. It is a child of the CAMERA, so everything it renders is
## a function of the camera transform the first-person controller already
## owns.
##
## What it does:
##
##   1. Hides the selected actor's third-person body while the first-person
##      camera is live, and restores it when first person ends (including the
##      third-person replay and the overview camera). The actor's
##      `VisualPivot/AgentCollider` is deliberately left alone: hiding the
##      meshes must never remove the collision capsule, or the actor would
##      stop being a physical participant.
##   2. Builds a procedural first-person viewmodel from the SAME graybox
##      meshes the third-person body uses. No new assets.
##   3. Presents an explicit empty-handed state for an unarmed role, so the
##      player sees that they hold nothing rather than seeing no hands at all.
##   4. Carries the recoverable visual recoil kick.
##
## ## Why the recoil lives here and not on the aim basis
##
## `TacticalShowcase.fire(camera)` derives its shot ray from
## `camera.global_position` and `-camera.global_transform.basis.z`. A recoil
## that rotated or moved the camera node itself would therefore change the
## next shot's origin and direction, which is a simulation change. This node
## is a CHILD of the camera and only ever writes its OWN local transform, so
## the camera's global transform -- the thing the shot ray is read from -- is
## bit-identical with recoil enabled and disabled.
##
## The kick is therefore a viewmodel offset plus an additive camera-attached
## overlay node, never a write to the camera transform. The screen-space
## illusion of the camera kicking comes from the viewmodel visibly snapping
## back, not from moving the aim.

const MeshBuilder = preload("res://scripts/actors/character_mesh_builder.gd")

## Weapon classes whose two-handed geometry gets a support hand.
const LONG_GUN_CLASSES: Array[int] = [
	WeaponData.WeaponClass.RIFLE,
	WeaponData.WeaponClass.SHOTGUN,
]

## Where the viewmodel sits in the camera's local frame: forward is -Z.
const VIEWMODEL_BASE_OFFSET: Vector3 = Vector3(0.165, -0.150, -0.340)
## Rotation of the viewmodel in the camera's local frame, radians.
const VIEWMODEL_BASE_EULER: Vector3 = Vector3(0.035, 0.105, 0.0)

## Per-weapon-class visual recoil, as fractions of a single base kick.
## Presentation only: these scale the VIEWMODEL and overlay offsets, never the
## shot ray.
const RECOIL_SCALE_BY_CLASS: Dictionary = {
	WeaponData.WeaponClass.RIFLE: 1.00,
	WeaponData.WeaponClass.SHOTGUN: 1.45,
	WeaponData.WeaponClass.PISTOL: 0.62,
	WeaponData.WeaponClass.REVOLVER: 0.80,
}
## Fallback for a weapon resource whose class is not in the table above.
const RECOIL_SCALE_FALLBACK: float = 0.75

## Base kick magnitude. The pitch is the upward camera-space rotation of the
## overlay, the pushback is how far the viewmodel slides toward the eye.
const RECOIL_BASE_PITCH: float = 0.052
const RECOIL_BASE_PUSHBACK: float = 0.038
## Seconds for the kick to fully recover. Recoverable, not accumulating: the
## kick is clamped at `RECOIL_MAX_IMPULSE` so a rapid-fire burst cannot stack
## into an unrecoverable offset.
const RECOIL_RECOVER_SECONDS: float = 0.16
const RECOIL_MAX_IMPULSE: float = 1.6

## Collider configuration for the viewmodel.
##
## The viewmodel is built from MeshInstance3D nodes only and never creates a
## CollisionObject3D, so its collision mask is 0 by construction. The
## `VIEWMODEL_COLLISION_MASK` constant states the contract explicitly and the
## verifier asserts it against every node under this root.
const VIEWMODEL_COLLISION_MASK: int = 0

## Node name of the viewmodel root. Stable so verifiers can find it.
const VIEWMODEL_NODE_NAME: StringName = &"FirstPersonViewmodel"

var _viewmodel: Node3D = null
var _weapon_mesh: MeshInstance3D = null
var _right_hand: MeshInstance3D = null
var _left_hand: MeshInstance3D = null
var _right_forearm: MeshInstance3D = null
var _left_forearm: MeshInstance3D = null
var _muzzle_flash: MeshInstance3D = null
var _empty_handed_marker: Node3D = null

var _weapon_class: int = -1
var _armed: bool = false
var _recoil_impulse: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _sway_time: float = 0.0

var _hidden_actor: Node3D = null
var _hidden_visual_pivot: Node3D = null
var _hidden_pivot_was_visible: bool = false
## Exact pre-hide visibility of every child that was hidden, keyed by instance
## id.
##
## A blanket "make everything visible again" would be wrong: the third-person
## body legitimately hides several children (the seat belt when not seated, the
## muzzle flash when not firing, the weapon mesh for an unarmed role). Restoring
## those would corrupt the third-person presentation, so the exact prior state
## is recorded and replayed.
var _hidden_child_visibility: Dictionary = {}
var _body_hidden: bool = false

var _wood_material: StandardMaterial3D = null
var _metal_material: StandardMaterial3D = null
var _sleeve_material: StandardMaterial3D = null
var _skin_material: StandardMaterial3D = null


func _ready() -> void:
	_build_materials()
	_build_viewmodel()
	_apply_viewmodel_transform()


func _process(delta: float) -> void:
	_advance_recoil(delta)
	_sway_time += delta
	_apply_viewmodel_transform()


## Advances only the recoil and muzzle-flash timers.
##
## Split out from `_process` so recovery can be measured on its own: `_process`
## also advances the idle sway, which is a continuous ambient motion and would
## otherwise mask whether the kick itself had recovered.
func _advance_recoil(delta: float) -> void:
	if _recoil_impulse > 0.0:
		_recoil_impulse = maxf(_recoil_impulse - delta / RECOIL_RECOVER_SECONDS, 0.0)
	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer = maxf(_muzzle_flash_timer - delta, 0.0)


## ---------------------------------------------------------------------------
## Third-person body visibility
## ---------------------------------------------------------------------------

## Hides the selected actor's third-person body for first person.
##
## Only the visual meshes are hidden. `VisualPivot/AgentCollider` is a
## CollisionObject3D that happens to live under the same pivot, and this
## hides the pivot's MESH children individually rather than the pivot itself,
## precisely so the collision capsule keeps participating in shot resolution
## and movement queries while first person is live.
func hide_actor_body(actor: Node3D) -> void:
	restore_actor_body()
	if actor == null:
		return
	var pivot: Node3D = actor.get_node_or_null("VisualPivot") as Node3D
	if pivot == null:
		return
	_hidden_actor = actor
	_hidden_visual_pivot = pivot
	_hidden_pivot_was_visible = pivot.visible
	_hidden_child_visibility.clear()
	_body_hidden = true
	for child: Node in pivot.get_children():
		if child is CollisionObject3D:
			continue
		if not (child is Node3D):
			continue
		_hidden_child_visibility[child.get_instance_id()] = (child as Node3D).visible
		(child as Node3D).visible = false


## Restores the third-person body. Safe to call when nothing was hidden.
func restore_actor_body() -> void:
	if not _body_hidden or _hidden_visual_pivot == null:
		_body_hidden = false
		_hidden_actor = null
		_hidden_visual_pivot = null
		_hidden_child_visibility.clear()
		return
	if is_instance_valid(_hidden_visual_pivot):
		for child: Node in _hidden_visual_pivot.get_children():
			if child is CollisionObject3D:
				continue
			if not (child is Node3D):
				continue
			var child_id: int = child.get_instance_id()
			# Only nodes this slice hid are restored, and each is restored to
			# exactly what it was, so a hidden seat belt or muzzle flash stays
			# hidden in third person.
			if _hidden_child_visibility.has(child_id):
				(child as Node3D).visible = bool(_hidden_child_visibility[child_id])
		_hidden_visual_pivot.visible = _hidden_pivot_was_visible
	_body_hidden = false
	_hidden_actor = null
	_hidden_visual_pivot = null
	_hidden_child_visibility.clear()


func is_actor_body_hidden() -> bool:
	return _body_hidden


## True when the hidden actor's collision capsule is still present and
## enabled. The body hide must never remove it.
func actor_collider_survives_hide(actor: Node3D) -> bool:
	if actor == null:
		return false
	var collider: CollisionObject3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	if collider == null:
		return false
	for child: Node in collider.get_children():
		if child is CollisionShape3D and not (child as CollisionShape3D).disabled:
			return true
	return false


## ---------------------------------------------------------------------------
## Viewmodel state
## ---------------------------------------------------------------------------

## Sets the weapon the viewmodel presents. `null` selects the explicit
## empty-handed presentation.
func set_weapon(weapon: WeaponData) -> void:
	ensure_built()
	_armed = weapon != null
	if _armed:
		_weapon_class = weapon.weapon_class
		_weapon_mesh.mesh = MeshBuilder.get_weapon_mesh(
			_weapon_class, _wood_material, _metal_material
		)
	_weapon_mesh.visible = _armed
	_apply_grip_geometry()
	_apply_viewmodel_transform()


func is_armed() -> bool:
	return _armed


## Whether the empty-handed presentation is currently shown.
func is_empty_handed_presentation_visible() -> bool:
	return not _armed and _empty_handed_marker != null and _empty_handed_marker.visible


## The viewmodel's collision mask, read back from the built nodes rather than
## from the constant, so the verifier measures the tree instead of restating
## the contract.
##
## The search covers this whole node, not just the viewmodel child, so a
## collider attached anywhere on the first-person presentation is caught. A
## narrower search would report 0 while a collider still existed, which is
## exactly the vacuity the verifier's control exists to prevent.
func get_viewmodel_collision_mask() -> int:
	if _viewmodel == null:
		return VIEWMODEL_COLLISION_MASK
	var worst: int = 0
	for node: Node in find_children("*", "CollisionObject3D", true, false):
		worst = maxi(worst, (node as CollisionObject3D).collision_mask)
	return worst


## The viewmodel's collision LAYER, read back the same way and over the same
## scope. A viewmodel on any collision layer could still be struck by a ray
## query that masks that layer, so both must be zero.
func get_viewmodel_collision_layer() -> int:
	if _viewmodel == null:
		return 0
	var worst: int = 0
	for node: Node in find_children("*", "CollisionObject3D", true, false):
		worst = maxi(worst, (node as CollisionObject3D).collision_layer)
	return worst


func get_recoil_impulse() -> float:
	return _recoil_impulse


## Kicks the visual recoil. Presentation only: this writes only this node's
## own local transform, and the parent camera's global transform is untouched.
func trigger_recoil(weapon: WeaponData = null) -> void:
	ensure_built()
	var scale: float = RECOIL_SCALE_BY_CLASS.get(
		weapon.weapon_class if weapon != null else _weapon_class,
		RECOIL_SCALE_FALLBACK
	)
	_recoil_impulse = minf(_recoil_impulse + scale, RECOIL_MAX_IMPULSE)
	if _armed:
		_muzzle_flash_timer = 0.045
	_apply_viewmodel_transform()


## Clears any pending kick. Used when first person ends so a replay does not
## inherit a kick from the previous run.
func reset_presentation() -> void:
	_recoil_impulse = 0.0
	_muzzle_flash_timer = 0.0
	_apply_viewmodel_transform()


func ensure_built() -> void:
	if _viewmodel == null:
		_build_materials()
		_build_viewmodel()


## ---------------------------------------------------------------------------
## Construction
## ---------------------------------------------------------------------------

func _build_materials() -> void:
	if _wood_material != null:
		return
	_wood_material = _make_material(Color(0.32, 0.18, 0.09), 0.58, 0.0)
	_metal_material = _make_material(Color(0.11, 0.12, 0.14), 0.34, 0.78)
	_sleeve_material = _make_material(Color(0.13, 0.17, 0.26), 0.88, 0.0)
	_skin_material = _make_material(Color(0.75, 0.55, 0.41), 0.72, 0.0)


func _build_viewmodel() -> void:
	if _viewmodel != null:
		return
	_viewmodel = Node3D.new()
	_viewmodel.name = String(VIEWMODEL_NODE_NAME)
	add_child(_viewmodel)

	# Right hand and forearm, built from the same graybox limb meshes the
	# third-person body uses.
	_right_forearm = MeshInstance3D.new()
	_right_forearm.name = "RightForearm"
	_right_forearm.mesh = MeshBuilder.get_limb_mesh("forearm", 0.25, 0.044, 0.044, 0.033, 0.032)
	_right_forearm.material_override = _sleeve_material
	_viewmodel.add_child(_right_forearm)

	_right_hand = MeshInstance3D.new()
	_right_hand.name = "RightHand"
	_right_hand.mesh = MeshBuilder.get_hand_mesh(1)
	_right_hand.material_override = _skin_material
	_viewmodel.add_child(_right_hand)

	_left_forearm = MeshInstance3D.new()
	_left_forearm.name = "LeftForearm"
	_left_forearm.mesh = MeshBuilder.get_limb_mesh("forearm", 0.25, 0.044, 0.044, 0.033, 0.032)
	_left_forearm.material_override = _sleeve_material
	_viewmodel.add_child(_left_forearm)

	_left_hand = MeshInstance3D.new()
	_left_hand.name = "LeftHand"
	_left_hand.mesh = MeshBuilder.get_hand_mesh(-1)
	_left_hand.material_override = _skin_material
	_viewmodel.add_child(_left_hand)

	_weapon_mesh = MeshInstance3D.new()
	_weapon_mesh.name = "Weapon"
	_weapon_mesh.visible = false
	_viewmodel.add_child(_weapon_mesh)

	_muzzle_flash = MeshInstance3D.new()
	_muzzle_flash.name = "MuzzleFlash"
	var flash_mesh: SphereMesh = SphereMesh.new()
	flash_mesh.radius = 0.030
	flash_mesh.height = 0.060
	flash_mesh.radial_segments = 8
	flash_mesh.rings = 4
	_muzzle_flash.mesh = flash_mesh
	var flash_material: StandardMaterial3D = StandardMaterial3D.new()
	flash_material.albedo_color = Color(1.0, 0.78, 0.28)
	flash_material.emission_enabled = true
	flash_material.emission = Color(1.0, 0.78, 0.28)
	flash_material.emission_energy_multiplier = 2.4
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash.material_override = flash_material
	_muzzle_flash.visible = false
	_viewmodel.add_child(_muzzle_flash)

	# The explicit empty-handed presentation: both hands visible, held low and
	# open, with no weapon mesh. Without this the player would see nothing at
	# all and could not distinguish "unarmed" from "viewmodel missing".
	_empty_handed_marker = Node3D.new()
	_empty_handed_marker.name = "EmptyHanded"
	_empty_handed_marker.visible = false
	_viewmodel.add_child(_empty_handed_marker)

	_apply_grip_geometry()


## Places the hands relative to the weapon, or in the empty-handed pose.
##
## The weapon mesh's origin is the trigger hand (see
## `CharacterMeshBuilder.get_weapon_mesh`), so the right hand sits at the
## viewmodel origin and the left hand joins the forend on a long gun.
func _apply_grip_geometry() -> void:
	if _viewmodel == null:
		return
	var long_gun: bool = _armed and LONG_GUN_CLASSES.has(_weapon_class)
	var weapon_front: float = -0.30 if long_gun else -0.06

	_weapon_mesh.position = Vector3.ZERO
	_weapon_mesh.rotation = Vector3.ZERO

	# Right forearm reaches in from the lower right; the hand grips at origin.
	_right_forearm.position = Vector3(0.055, -0.105, 0.190)
	_right_forearm.rotation = Vector3(1.16, -0.26, 0.0)
	_right_hand.position = Vector3(0.0, -0.020, 0.018)
	_right_hand.rotation = Vector3(1.34, 0.0, 0.0)

	if long_gun:
		_left_forearm.position = Vector3(-0.115, -0.130, 0.165)
		_left_forearm.rotation = Vector3(1.22, 0.46, 0.0)
		_left_hand.position = Vector3(-0.012, 0.006, weapon_front)
		_left_hand.rotation = Vector3(1.40, 0.0, 0.0)
	else:
		# One-handed carry for a handgun: the left hand supports the right wrist
		# rather than the weapon's forend, because a pistol has no forend.
		_left_forearm.position = Vector3(-0.105, -0.140, 0.175)
		_left_forearm.rotation = Vector3(1.18, 0.52, 0.0)
		_left_hand.position = Vector3(-0.030, -0.040, 0.030)
		_left_hand.rotation = Vector3(1.30, 0.0, 0.0)

	if _armed:
		_muzzle_flash.position = Vector3(0.0, 0.058, weapon_front - (0.30 if long_gun else 0.11))
		_muzzle_flash.visible = _muzzle_flash_timer > 0.0
	_empty_handed_marker.visible = not _armed


## Writes this node's own local transform. It NEVER writes the parent
## camera's transform, which is what keeps the shot ray untouched.
func _apply_viewmodel_transform() -> void:
	if _viewmodel == null:
		return
	var kick: float = _recoil_impulse
	var sway: float = sin(_sway_time * 1.7) * 0.0025
	var offset: Vector3 = VIEWMODEL_BASE_OFFSET + Vector3(0.0, sway, kick * RECOIL_BASE_PUSHBACK)
	var euler: Vector3 = VIEWMODEL_BASE_EULER + Vector3(kick * RECOIL_BASE_PITCH, 0.0, 0.0)
	_viewmodel.position = offset
	_viewmodel.rotation = euler
	if _muzzle_flash != null:
		_muzzle_flash.visible = _armed and _muzzle_flash_timer > 0.0


func _make_material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
