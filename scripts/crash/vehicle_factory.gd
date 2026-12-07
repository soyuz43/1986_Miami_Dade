class_name CrashVehicleFactory
extends RefCounted

## Builds the box-shaped placeholder vehicles used by the crash blockout.
##
## These are deliberately primitive. Milestone 1 exists to test staging,
## scale and sequence, not to reproduce the shape of any real vehicle.

const DEFAULT_LENGTH: float = 4.9
const DEFAULT_WIDTH: float = 1.9
const DEFAULT_WHEEL_RADIUS: float = 0.35

# Modeled barrier units are gameplay approximations, not sourced material data.
const MODELED_VEHICLE_SHELL_DENSITY: float = 18.0
const MODELED_VEHICLE_SHELL_MATERIAL: String = "modeled sheet-metal/glass vehicle shell composite"

## MODELED glazing density, anchored to the sourced penetration outcome.
##
## The FBI primary states that Matix's "#6 shot" blast "penetrated the window of
## the Bureau car and struck SA Manauzzi", so the glazing band must be
## defeatable by birdshot while the steel band is not. Glass is not steel, so
## the glazing carries a lower modeled density than the body shell.
##
## The value is a gameplay approximation, not a sourced material measurement.
## It is chosen so that #6 birdshot (penetration_power 14.0) passes the glazing
## with reduced energy while a round weaker than birdshot still stops there.
const MODELED_VEHICLE_GLAZING_DENSITY: float = 11.0

const CABIN_COLOR: Color = Color(0.10, 0.11, 0.12)
const SEAT_COLOR: Color = Color(0.16, 0.17, 0.18)
const SEAT_BOLSTER_COLOR: Color = Color(0.22, 0.23, 0.25)
const DOOR_CARD_COLOR: Color = Color(0.13, 0.14, 0.16)
const DASHBOARD_COLOR: Color = Color(0.08, 0.09, 0.10)
const CONSOLE_COLOR: Color = Color(0.16, 0.17, 0.19)
const WINDOW_COLOR: Color = Color(0.32, 0.39, 0.42, 0.24)
const TYRE_COLOR: Color = Color(0.04, 0.04, 0.05)
const HEADLIGHT_COLOR: Color = Color(0.85, 0.85, 0.75)
const TAILLIGHT_COLOR: Color = Color(0.55, 0.07, 0.06)


static func create_vehicle(
	length: float = DEFAULT_LENGTH,
	width: float = DEFAULT_WIDTH,
	body_color: Color = Color(0.12, 0.12, 0.14),
	roof_color: Color = Color(0.10, 0.10, 0.12),
	wheel_radius: float = DEFAULT_WHEEL_RADIUS,
	seat_anchors: Array[SeatAnchor] = []
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Vehicle"
	_add_collision_body(root, width, length)

	var lower_body: MeshInstance3D = MeshInstance3D.new()
	lower_body.name = "LowerBody"
	var body_mesh: BoxMesh = BoxMesh.new()
	body_mesh.size = Vector3(width, 0.32, length)
	lower_body.mesh = body_mesh
	lower_body.position.y = 0.51
	lower_body.material_override = _make_material(body_color, 0.45)
	root.add_child(lower_body)

	var cabin: Node3D = Node3D.new()
	cabin.name = "Cabin"
	root.add_child(cabin)
	_build_cabin(cabin, length, width, seat_anchors)

	for side: int in [-1, 1]:
		var door: MeshInstance3D = MeshInstance3D.new()
		door.name = "DoorPanelLeft" if side < 0 else "DoorPanelRight"
		var door_mesh: BoxMesh = BoxMesh.new()
		door_mesh.size = Vector3(0.12, 0.42, length * 0.70)
		door.mesh = door_mesh
		door.position = Vector3(side * (width * 0.5 - 0.04), 0.80, 0.0)
		door.material_override = _make_material(body_color, 0.48)
		root.add_child(door)

	var roof: MeshInstance3D = MeshInstance3D.new()
	roof.name = "Roof"
	var roof_mesh: BoxMesh = BoxMesh.new()
	roof_mesh.size = Vector3(width * 0.87, 0.12, length * 0.40)
	roof.mesh = roof_mesh
	roof.position = Vector3(0.0, 1.55, 0.05)
	roof.material_override = _make_material(roof_color, 0.55)
	root.add_child(roof)

	var headlight_material: StandardMaterial3D = _make_material(HEADLIGHT_COLOR, 0.25)
	headlight_material.emission_enabled = true
	headlight_material.emission = HEADLIGHT_COLOR
	headlight_material.emission_energy_multiplier = 0.6
	var taillight_material: StandardMaterial3D = _make_material(TAILLIGHT_COLOR, 0.25)
	taillight_material.emission_enabled = true
	taillight_material.emission = TAILLIGHT_COLOR
	taillight_material.emission_energy_multiplier = 0.6

	var half_track: float = width * 0.5 - 0.02
	var half_wheelbase: float = length * 0.5 - 0.95
	for side: int in [-1, 1]:
		var headlight: MeshInstance3D = MeshInstance3D.new()
		headlight.name = "HeadlightLeft" if side < 0 else "HeadlightRight"
		var headlight_mesh: BoxMesh = BoxMesh.new()
		headlight_mesh.size = Vector3(0.28, 0.16, 0.08)
		headlight.mesh = headlight_mesh
		headlight.position = Vector3(side * (half_track - 0.22), 0.74, -length * 0.5 + 0.03)
		headlight.material_override = headlight_material
		root.add_child(headlight)

		var taillight: MeshInstance3D = MeshInstance3D.new()
		taillight.name = "TaillightLeft" if side < 0 else "TaillightRight"
		var taillight_mesh: BoxMesh = BoxMesh.new()
		taillight_mesh.size = Vector3(0.28, 0.16, 0.08)
		taillight.mesh = taillight_mesh
		taillight.position = Vector3(side * (half_track - 0.22), 0.74, length * 0.5 - 0.03)
		taillight.material_override = taillight_material
		root.add_child(taillight)

	for side: int in [-1, 1]:
		for axle: int in [-1, 1]:
			var wheel: MeshInstance3D = MeshInstance3D.new()
			wheel.name = "Wheel%s%s" % ["L" if side < 0 else "R", "Front" if axle < 0 else "Rear"]
			var wheel_mesh: CylinderMesh = CylinderMesh.new()
			wheel_mesh.top_radius = wheel_radius
			wheel_mesh.bottom_radius = wheel_radius
			wheel_mesh.height = 0.24
			wheel_mesh.radial_segments = 12
			wheel.mesh = wheel_mesh
			wheel.position = Vector3(side * half_track, wheel_radius, axle * half_wheelbase)
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			wheel.material_override = _make_material(TYRE_COLOR, 0.9)
			root.add_child(wheel)

	return root


static func _add_collision_body(parent: Node3D, width: float, length: float) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "VehicleCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("barrier_density", MODELED_VEHICLE_SHELL_DENSITY)
	body.set_meta("barrier_material", MODELED_VEHICLE_SHELL_MATERIAL)
	parent.add_child(body)

	var lower_shape: CollisionShape3D = CollisionShape3D.new()
	lower_shape.name = "LowerBodyCollision"
	var lower_box: BoxShape3D = BoxShape3D.new()
	lower_box.size = Vector3(width, 0.72, length)
	lower_shape.shape = lower_box
	lower_shape.position.y = 0.46
	body.add_child(lower_shape)

	var cabin_shape: CollisionShape3D = CollisionShape3D.new()
	cabin_shape.name = "CabinCollision"
	var cabin_box: BoxShape3D = BoxShape3D.new()
	cabin_box.size = Vector3(width * 0.87, 0.62, length * 0.40)
	cabin_shape.shape = cabin_box
	cabin_shape.position.y = 1.28
	# Per-SHAPE density so the glazing band and the steel body band resolve
	# differently without adding, removing, or moving any collider. The body
	# keeps its composite density as the default for shapes that declare none.
	cabin_shape.set_meta("barrier_density", MODELED_VEHICLE_GLAZING_DENSITY)
	body.add_child(cabin_shape)


static func _build_cabin(
		parent: Node3D,
		length: float,
		width: float,
		seat_anchors: Array[SeatAnchor]
) -> void:
	var window_material: StandardMaterial3D = _make_material(WINDOW_COLOR, 0.18)
	window_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	window_material.albedo_color = WINDOW_COLOR
	var window_specs: Array[Dictionary] = [
		{"name": "Windshield", "size": Vector3(width * 0.78, 0.48, 0.025), "position": Vector3(0.0, 1.23, -length * 0.28)},
		{"name": "RearWindow", "size": Vector3(width * 0.78, 0.44, 0.025), "position": Vector3(0.0, 1.23, length * 0.27)},
	]
	for side: int in [-1, 1]:
		for window_index: int in range(2):
			var window_z: float = -0.55 if window_index == 0 else 0.78
			window_specs.append({
				"name": "SideWindow%s%d" % ["Left" if side < 0 else "Right", window_index + 1],
				"size": Vector3(0.025, 0.42, 0.78),
				"position": Vector3(side * width * 0.43, 1.23, window_z),
			})
	for window_spec: Dictionary in window_specs:
		var window_mesh: MeshInstance3D = MeshInstance3D.new()
		window_mesh.name = str(window_spec["name"])
		var window_box: BoxMesh = BoxMesh.new()
		window_box.size = window_spec["size"]
		window_mesh.mesh = window_box
		window_mesh.position = window_spec["position"]
		window_mesh.material_override = window_material
		parent.add_child(window_mesh)

	_build_dashboard(parent, length, width)
	_build_door_cards(parent, length, width)
	_build_rear_cabin(parent, length, width)

	var steering_wheel: MeshInstance3D = MeshInstance3D.new()
	steering_wheel.name = "SteeringWheel"
	var steering_mesh: TorusMesh = TorusMesh.new()
	steering_mesh.inner_radius = 0.16
	steering_mesh.outer_radius = 0.21
	steering_wheel.mesh = steering_mesh
	steering_wheel.position = Vector3(-width * 0.22, 1.08, -length * 0.16)
	steering_wheel.rotation.x = PI * 0.5
	steering_wheel.material_override = _make_material(CABIN_COLOR, 0.55)
	parent.add_child(steering_wheel)

	for seat: SeatAnchor in seat_anchors:
		if seat == null:
			continue
		var seat_root: Node3D = Node3D.new()
		seat_root.name = "InteriorSeat_%d" % int(seat.seat_id)
		seat_root.position = seat.local_position
		seat_root.rotation.y = deg_to_rad(seat.local_yaw_degrees)
		parent.add_child(seat_root)
		_add_cabin_box(
			seat_root,
			"Cushion",
			Vector3(0.54, 0.15, 0.52),
			Vector3(0.0, -0.075, 0.05),
			_make_material(SEAT_COLOR, 0.95)
		)
		_add_cabin_box(
			seat_root,
			"SeatBase",
			Vector3(0.48, 0.10, 0.44),
			Vector3(0.0, -0.20, 0.05),
			_make_material(Color(0.09, 0.10, 0.11), 0.92)
		)
		_add_cabin_box(
			seat_root,
			"SeatRailLeft",
			Vector3(0.045, 0.08, 0.46),
			Vector3(-0.19, -0.25, 0.05),
			_make_material(Color(0.18, 0.19, 0.20), 0.72)
		)
		_add_cabin_box(
			seat_root,
			"SeatRailRight",
			Vector3(0.045, 0.08, 0.46),
			Vector3(0.19, -0.25, 0.05),
			_make_material(Color(0.18, 0.19, 0.20), 0.72)
		)
		_add_cabin_box(
			seat_root,
			"Backrest",
			Vector3(0.54, 0.62, 0.14),
			Vector3(0.0, 0.27, 0.29),
			_make_material(SEAT_COLOR, 0.95)
		)
		_add_cabin_box(
			seat_root,
			"Headrest",
			Vector3(0.38, 0.19, 0.14),
			Vector3(0.0, 0.66, 0.32),
			_make_material(SEAT_COLOR, 0.95)
		)
		_add_cabin_box(
			seat_root,
			"LeftBolster",
			Vector3(0.10, 0.18, 0.54),
			Vector3(-0.27, 0.00, 0.05),
			_make_material(SEAT_BOLSTER_COLOR, 0.92)
		)
		_add_cabin_box(
			seat_root,
			"RightBolster",
			Vector3(0.10, 0.18, 0.54),
			Vector3(0.27, 0.00, 0.05),
			_make_material(SEAT_BOLSTER_COLOR, 0.92)
		)
		_add_cabin_box(
			seat_root,
			"BackrestBolsterLeft",
			Vector3(0.09, 0.58, 0.16),
			Vector3(-0.25, 0.28, 0.21),
			_make_material(SEAT_BOLSTER_COLOR, 0.92)
		)
		_add_cabin_box(
			seat_root,
			"BackrestBolsterRight",
			Vector3(0.09, 0.58, 0.16),
			Vector3(0.25, 0.28, 0.21),
			_make_material(SEAT_BOLSTER_COLOR, 0.92)
		)


static func _build_dashboard(parent: Node3D, length: float, width: float) -> void:
	var dashboard_root: Node3D = Node3D.new()
	dashboard_root.name = "Dashboard"
	parent.add_child(dashboard_root)

	_add_cabin_box(
		dashboard_root,
		"DashboardBody",
		Vector3(width * 0.82, 0.22, 0.34),
		Vector3(0.0, 0.92, -length * 0.30),
		_make_material(DASHBOARD_COLOR, 0.78)
	)
	_add_cabin_box(
		dashboard_root,
		"InstrumentCluster",
		Vector3(0.44, 0.18, 0.10),
		Vector3(-width * 0.20, 1.02, -length * 0.26),
		_make_material(Color(0.04, 0.10, 0.08), 0.55)
	)
	_add_cabin_box(
		dashboard_root,
		"CenterConsole",
		Vector3(0.24, 0.24, 0.62),
		Vector3(0.0, 0.84, -length * 0.08),
		_make_material(CONSOLE_COLOR, 0.86)
	)
	_add_cabin_box(
		dashboard_root,
		"Radio",
		Vector3(0.20, 0.10, 0.05),
		Vector3(0.0, 1.02, -length * 0.18),
		_make_material(Color(0.03, 0.035, 0.04), 0.62)
	)


static func _build_door_cards(parent: Node3D, length: float, width: float) -> void:
	for side: int in [-1, 1]:
		var door_card: MeshInstance3D = _make_cabin_box_mesh(
			"DoorCard%s" % ["Left" if side < 0 else "Right"],
			Vector3(0.10, 0.34, length * 0.67),
			Vector3(side * (width * 0.42), 0.82, 0.02),
			_make_material(DOOR_CARD_COLOR, 0.92)
		)
		parent.add_child(door_card)
		var armrest: MeshInstance3D = _make_cabin_box_mesh(
			"Armrest%s" % ["Left" if side < 0 else "Right"],
			Vector3(0.16, 0.10, length * 0.44),
			Vector3(side * (width * 0.36), 0.96, 0.06),
			_make_material(SEAT_BOLSTER_COLOR, 0.90)
		)
		parent.add_child(armrest)


static func _build_rear_cabin(parent: Node3D, length: float, width: float) -> void:
	_add_cabin_box(
		parent,
		"RearBulkhead",
		Vector3(width * 0.78, 0.34, 0.10),
		Vector3(0.0, 1.08, length * 0.16),
		_make_material(DOOR_CARD_COLOR, 0.92)
	)
	_add_cabin_box(
		parent,
		"FrontSeatBacks",
		Vector3(width * 0.76, 0.38, 0.10),
		Vector3(0.0, 1.02, -length * 0.03),
		_make_material(DOOR_CARD_COLOR, 0.92)
	)


static func _add_cabin_box(
		parent: Node3D,
		box_name: String,
		size: Vector3,
		position: Vector3,
		material: Material
) -> void:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = box_name
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.position = position
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)


static func _make_cabin_box_mesh(
		box_name: String,
		size: Vector3,
		position: Vector3,
		material: Material
) -> MeshInstance3D:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = box_name
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.position = position
	mesh_instance.material_override = material
	return mesh_instance


static func add_label(parent: Node3D, text: String, height: float = 2.1) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = "Label"
	label.text = text
	label.font_size = 26
	label.pixel_size = 0.0045
	label.position.y = height
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = Color(0.97, 0.97, 0.92)
	label.outline_size = 10
	label.outline_modulate = Color(0.05, 0.06, 0.08)
	parent.add_child(label)
	return label


static func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = 0.15
	return material
