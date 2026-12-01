class_name CharacterMeshBuilder
extends RefCounted

## Procedural sculpted low-poly mesh generator for CharacterVisual.
##
## Builds anatomical torso, head, hair, face, tapered limb, hand, shoe, and
## weapon meshes using SurfaceTool and caches ArrayMesh instances statically so
## all ten scene actors share geometry without external asset dependencies.

static var _mesh_cache: Dictionary = {}


static func get_torso_mesh() -> ArrayMesh:
	return _cached_mesh("torso", func() -> ArrayMesh:
		var rings: Array[Dictionary] = [
			{"y": -0.025, "rx": 0.146, "rz": 0.096, "z_offset": 0.000},
			{"y": 0.060, "rx": 0.152, "rz": 0.102, "z_offset": -0.003},
			{"y": 0.175, "rx": 0.178, "rz": 0.118, "z_offset": -0.010},
			{"y": 0.295, "rx": 0.204, "rz": 0.114, "z_offset": -0.008},
			{"y": 0.365, "rx": 0.172, "rz": 0.096, "z_offset": 0.000},
			{"y": 0.405, "rx": 0.072, "rz": 0.068, "z_offset": 0.006},
		]
		return build_lofted_mesh(rings, 14, true, true, true)
	)


static func get_pelvis_mesh() -> ArrayMesh:
	return _cached_mesh("pelvis", func() -> ArrayMesh:
		var rings: Array[Dictionary] = [
			{"y": -0.075, "rx": 0.140, "rz": 0.094, "z_offset": 0.004},
			{"y": -0.010, "rx": 0.166, "rz": 0.110, "z_offset": 0.002},
			{"y": 0.065, "rx": 0.162, "rz": 0.106, "z_offset": 0.000},
			{"y": 0.125, "rx": 0.148, "rz": 0.098, "z_offset": 0.000},
		]
		return build_lofted_mesh(rings, 14, true, true, true)
	)


static func get_neck_mesh() -> ArrayMesh:
	return _cached_mesh("neck", func() -> ArrayMesh:
		var rings: Array[Dictionary] = [
			{"y": -0.010, "rx": 0.060, "rz": 0.058, "z_offset": 0.000},
			{"y": 0.045, "rx": 0.053, "rz": 0.053, "z_offset": -0.002},
			{"y": 0.095, "rx": 0.050, "rz": 0.051, "z_offset": -0.004},
		]
		return build_lofted_mesh(rings, 10, true, true, true)
	)


static func get_head_mesh() -> ArrayMesh:
	return _cached_mesh("head", func() -> ArrayMesh:
		var rings: Array[Dictionary] = [
			{"y": -0.102, "rx": 0.044, "rz": 0.052, "z_offset": -0.024},
			{"y": -0.074, "rx": 0.068, "rz": 0.080, "z_offset": -0.014},
			{"y": -0.032, "rx": 0.080, "rz": 0.094, "z_offset": -0.008},
			{"y": 0.014, "rx": 0.085, "rz": 0.100, "z_offset": -0.006},
			{"y": 0.054, "rx": 0.084, "rz": 0.099, "z_offset": -0.002},
			{"y": 0.086, "rx": 0.070, "rz": 0.084, "z_offset": 0.004},
			{"y": 0.108, "rx": 0.042, "rz": 0.050, "z_offset": 0.006},
		]
		return build_lofted_mesh(rings, 14, true, true, true)
	)


static func get_hair_mesh(style: String) -> ArrayMesh:
	return _cached_mesh("hair_%s" % style, func() -> ArrayMesh:
		match style:
			"cropped":
				var rings: Array[Dictionary] = [
					{"y": 0.022, "rx": 0.087, "rz": 0.098, "z_offset": 0.006},
					{"y": 0.056, "rx": 0.088, "rz": 0.102, "z_offset": 0.002},
					{"y": 0.088, "rx": 0.076, "rz": 0.090, "z_offset": 0.004},
					{"y": 0.114, "rx": 0.044, "rz": 0.054, "z_offset": 0.006},
				]
				return build_lofted_mesh(rings, 14, true, true, true)
			"swept":
				var rings: Array[Dictionary] = [
					{"y": 0.014, "rx": 0.089, "rz": 0.102, "z_offset": 0.008},
					{"y": 0.052, "rx": 0.091, "rz": 0.106, "z_offset": 0.001},
					{"y": 0.088, "rx": 0.082, "rz": 0.096, "z_offset": -0.004},
					{"y": 0.120, "rx": 0.048, "rz": 0.060, "z_offset": 0.002},
				]
				return build_lofted_mesh(rings, 14, true, true, true)
			_:
				var rings: Array[Dictionary] = [
					{"y": 0.018, "rx": 0.088, "rz": 0.100, "z_offset": 0.007},
					{"y": 0.054, "rx": 0.089, "rz": 0.104, "z_offset": 0.000},
					{"y": 0.090, "rx": 0.078, "rz": 0.092, "z_offset": 0.002},
					{"y": 0.116, "rx": 0.045, "rz": 0.056, "z_offset": 0.005},
				]
				return build_lofted_mesh(rings, 14, true, true, true)
	)


static func get_nose_mesh() -> ArrayMesh:
	return _cached_mesh("nose", func() -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var top_bridge: Vector3 = Vector3(0.0, 0.022, 0.010)
		var tip: Vector3 = Vector3(0.0, -0.012, -0.022)
		var base_left: Vector3 = Vector3(-0.014, -0.018, 0.006)
		var base_right: Vector3 = Vector3(0.014, -0.018, 0.006)
		var bridge_left: Vector3 = Vector3(-0.009, 0.018, 0.004)
		var bridge_right: Vector3 = Vector3(0.009, 0.018, 0.004)
		_add_quad(st, bridge_left, base_left, tip, top_bridge)
		_add_quad(st, top_bridge, tip, base_right, bridge_right)
		_add_tri(st, base_left, base_right, tip)
		_add_tri(st, bridge_left, bridge_right, top_bridge)
		_add_quad(st, bridge_right, base_right, base_left, bridge_left)
		st.generate_normals()
		return st.commit()
	)


static func get_shirt_v_mesh() -> ArrayMesh:
	return _cached_mesh("shirt_v", func() -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var top_left: Vector3 = Vector3(-0.062, 0.398, -0.064)
		var top_right: Vector3 = Vector3(0.062, 0.398, -0.064)
		var mid_left: Vector3 = Vector3(-0.050, 0.310, -0.120)
		var mid_right: Vector3 = Vector3(0.050, 0.310, -0.120)
		var bottom_tip: Vector3 = Vector3(0.0, 0.175, -0.132)
		_add_quad(st, top_left, mid_left, mid_right, top_right)
		_add_tri(st, mid_left, bottom_tip, mid_right)
		st.generate_normals()
		return st.commit()
	)


static func get_tie_mesh() -> ArrayMesh:
	return _cached_mesh("tie", func() -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var knot_l: Vector3 = Vector3(-0.016, 0.375, -0.097)
		var knot_r: Vector3 = Vector3(0.016, 0.375, -0.097)
		var blade_l: Vector3 = Vector3(-0.022, 0.210, -0.135)
		var blade_r: Vector3 = Vector3(0.022, 0.210, -0.135)
		var tip: Vector3 = Vector3(0.0, 0.165, -0.136)
		_add_quad(st, knot_l, blade_l, blade_r, knot_r)
		_add_tri(st, blade_l, tip, blade_r)
		st.generate_normals()
		return st.commit()
	)


static func get_jacket_lapel_mesh() -> ArrayMesh:
	return _cached_mesh("jacket_lapel", func() -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var left_top_outer: Vector3 = Vector3(-0.165, 0.386, -0.070)
		var left_top_inner: Vector3 = Vector3(-0.065, 0.398, -0.078)
		var left_mid_inner: Vector3 = Vector3(-0.046, 0.310, -0.129)
		var left_mid_outer: Vector3 = Vector3(-0.176, 0.292, -0.120)
		var left_lower_inner: Vector3 = Vector3(-0.074, 0.178, -0.139)
		var left_lower_outer: Vector3 = Vector3(-0.166, 0.230, -0.129)

		var right_top_outer: Vector3 = Vector3(0.165, 0.386, -0.070)
		var right_top_inner: Vector3 = Vector3(0.065, 0.398, -0.078)
		var right_mid_inner: Vector3 = Vector3(0.046, 0.310, -0.129)
		var right_mid_outer: Vector3 = Vector3(0.176, 0.292, -0.120)
		var right_lower_inner: Vector3 = Vector3(0.074, 0.178, -0.139)
		var right_lower_outer: Vector3 = Vector3(0.166, 0.230, -0.129)

		_add_quad(st, left_top_outer, left_mid_outer, left_mid_inner, left_top_inner)
		_add_quad(st, left_mid_outer, left_lower_outer, left_lower_inner, left_mid_inner)
		_add_quad(st, right_top_inner, right_mid_inner, right_mid_outer, right_top_outer)
		_add_quad(st, right_mid_inner, right_lower_inner, right_lower_outer, right_mid_outer)

		var lower_seam_left: Vector3 = Vector3(-0.012, 0.176, -0.142)
		var lower_seam_right: Vector3 = Vector3(0.012, 0.176, -0.142)
		var lower_seam_bottom: Vector3 = Vector3(0.0, 0.038, -0.115)
		_add_tri(st, lower_seam_left, lower_seam_right, lower_seam_bottom)
		st.generate_normals()
		return st.commit()
	)


static func get_limb_mesh(
		key: String,
		length: float,
		top_rx: float,
		top_rz: float,
		bottom_rx: float,
		bottom_rz: float
) -> ArrayMesh:
	return _cached_mesh("limb_%s" % key, func() -> ArrayMesh:
		var mid_rx: float = lerpf(top_rx, bottom_rx, 0.42) * 1.04
		var mid_rz: float = lerpf(top_rz, bottom_rz, 0.42) * 1.04
		var rings: Array[Dictionary] = [
			{"y": -length, "rx": bottom_rx, "rz": bottom_rz, "z_offset": 0.0},
			{"y": -length * 0.45, "rx": mid_rx, "rz": mid_rz, "z_offset": 0.0},
			{"y": 0.0, "rx": top_rx, "rz": top_rz, "z_offset": 0.0},
		]
		return build_lofted_mesh(rings, 10, true, true, true)
	)


static func get_hand_mesh(side: int = 1) -> ArrayMesh:
	return _cached_mesh("hand_%s" % ("left" if side < 0 else "right"), func() -> ArrayMesh:
		var rings: Array[Dictionary] = [
			{"y": -0.084, "rx": 0.015, "rz": 0.021, "z_offset": -0.005},
			{"y": -0.050, "rx": 0.019, "rz": 0.032, "z_offset": -0.003},
			{"y": -0.018, "rx": 0.021, "rz": 0.034, "z_offset": 0.000},
			{"y": 0.005, "rx": 0.020, "rz": 0.026, "z_offset": 0.000},
		]
		var palm_mesh: ArrayMesh = build_lofted_mesh(rings, 8, true, true, true)
		var palm_arrays: Array = palm_mesh.surface_get_arrays(0)
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var vertices: PackedVector3Array = palm_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for vertex: Vector3 in vertices:
			st.add_vertex(vertex)

		var finger_x: Array[float] = [-0.017, -0.006, 0.005, 0.016]
		var finger_length: Array[float] = [0.047, 0.052, 0.047, 0.038]
		var finger_spread: Array[float] = [-0.055, -0.015, 0.025, 0.060]
		for finger_index: int in range(4):
			var local_x: float = finger_x[finger_index] * float(side)
			var length: float = finger_length[finger_index]
			var center_y: float = -0.078 - length * 0.5
			var rotation_z: float = finger_spread[finger_index] * float(side)
			_add_box_to_st(
				st,
				Vector3(0.0095, length, 0.0145),
				Vector3(local_x, center_y, -0.001),
				Basis.from_euler(Vector3(0.0, 0.0, rotation_z))
			)

		var thumb_x: float = side * 0.028
		_add_box_to_st(
			st,
			Vector3(0.013, 0.043, 0.018),
			Vector3(thumb_x, -0.060, -0.003),
			Basis.from_euler(Vector3(0.0, 0.0, side * 0.62))
		)
		st.generate_normals()
		return st.commit()
	)


static func get_shoe_mesh() -> ArrayMesh:
	return _cached_mesh("shoe", func() -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sole_y: float = -0.082
		var top_heel_y: float = 0.005
		var top_mid_y: float = -0.026
		var top_toe_y: float = -0.052
		var z_back: float = 0.068
		var z_mid: float = -0.050
		var z_toe: float = -0.175
		var w_heel: float = 0.044
		var w_mid: float = 0.049
		var w_toe: float = 0.037

		var bh_l: Vector3 = Vector3(-w_heel, sole_y, z_back)
		var bh_r: Vector3 = Vector3(w_heel, sole_y, z_back)
		var bm_l: Vector3 = Vector3(-w_mid, sole_y, z_mid)
		var bm_r: Vector3 = Vector3(w_mid, sole_y, z_mid)
		var bt_l: Vector3 = Vector3(-w_toe, sole_y, z_toe)
		var bt_r: Vector3 = Vector3(w_toe, sole_y, z_toe)

		var th_l: Vector3 = Vector3(-w_heel * 0.92, top_heel_y, z_back - 0.010)
		var th_r: Vector3 = Vector3(w_heel * 0.92, top_heel_y, z_back - 0.010)
		var tm_l: Vector3 = Vector3(-w_mid * 0.90, top_mid_y, z_mid)
		var tm_r: Vector3 = Vector3(w_mid * 0.90, top_mid_y, z_mid)
		var tt_l: Vector3 = Vector3(-w_toe * 0.85, top_toe_y, z_toe + 0.014)
		var tt_r: Vector3 = Vector3(w_toe * 0.85, top_toe_y, z_toe + 0.014)

		_add_quad(st, th_l, tm_l, tm_r, th_r)
		_add_quad(st, tm_l, tt_l, tt_r, tm_r)
		_add_quad(st, tt_l, bt_l, bt_r, tt_r)
		_add_quad(st, th_r, bh_r, bh_l, th_l)
		_add_quad(st, th_l, bh_l, bm_l, tm_l)
		_add_quad(st, tm_l, bm_l, bt_l, tt_l)
		_add_quad(st, tm_r, bm_r, bh_r, th_r)
		_add_quad(st, tt_r, bt_r, bm_r, tm_r)
		_add_quad(st, bm_l, bh_l, bh_r, bm_r)
		_add_quad(st, bt_l, bm_l, bm_r, bt_r)
		st.generate_normals()
		return st.commit()
	)


static func get_shoe_sole_mesh() -> ArrayMesh:
	return _cached_mesh("shoe_sole", func() -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sections: Array[Dictionary] = [
			{"z": 0.078, "w": 0.044},
			{"z": -0.020, "w": 0.052},
			{"z": -0.135, "w": 0.042},
			{"z": -0.184, "w": 0.023},
		]
		var bottom_y: float = -0.096
		var top_y: float = -0.079
		for section_index: int in range(sections.size() - 1):
			var current: Dictionary = sections[section_index]
			var following: Dictionary = sections[section_index + 1]
			var current_z: float = float(current["z"])
			var following_z: float = float(following["z"])
			var current_w: float = float(current["w"])
			var following_w: float = float(following["w"])
			var current_bl: Vector3 = Vector3(-current_w, bottom_y, current_z)
			var current_br: Vector3 = Vector3(current_w, bottom_y, current_z)
			var current_tl: Vector3 = Vector3(-current_w, top_y, current_z)
			var current_tr: Vector3 = Vector3(current_w, top_y, current_z)
			var following_bl: Vector3 = Vector3(-following_w, bottom_y, following_z)
			var following_br: Vector3 = Vector3(following_w, bottom_y, following_z)
			var following_tl: Vector3 = Vector3(-following_w, top_y, following_z)
			var following_tr: Vector3 = Vector3(following_w, top_y, following_z)
			_add_quad(st, current_tl, following_tl, following_tr, current_tr)
			_add_quad(st, current_br, following_br, following_bl, current_bl)
			_add_quad(st, current_bl, following_bl, following_tl, current_tl)
			_add_quad(st, current_tr, following_tr, following_br, current_br)

		var first: Dictionary = sections[0]
		var last: Dictionary = sections[sections.size() - 1]
		var first_w: float = float(first["w"])
		var first_z: float = float(first["z"])
		var last_w: float = float(last["w"])
		var last_z: float = float(last["z"])
		_add_quad(
			st,
			Vector3(-first_w, top_y, first_z),
			Vector3(-first_w, bottom_y, first_z),
			Vector3(first_w, bottom_y, first_z),
			Vector3(first_w, top_y, first_z)
		)
		_add_quad(
			st,
			Vector3(last_w, top_y, last_z),
			Vector3(last_w, bottom_y, last_z),
			Vector3(-last_w, bottom_y, last_z),
			Vector3(-last_w, top_y, last_z)
		)
		st.generate_normals()
		return st.commit()
	)


## Builds a multi-surface ArrayMesh for the equipped weapon class.
## Surface 0 uses wood/grip material; surface 1 uses gunmetal steel material.
static func get_weapon_mesh(
		weapon_class: int,
		wood_material: Material,
		metal_material: Material
) -> ArrayMesh:
	var key: String = "weapon_%d" % weapon_class
	var mesh: ArrayMesh = _cached_mesh(key, func() -> ArrayMesh:
		var wood_st: SurfaceTool = SurfaceTool.new()
		wood_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var metal_st: SurfaceTool = SurfaceTool.new()
		metal_st.begin(Mesh.PRIMITIVE_TRIANGLES)

		match weapon_class:
			WeaponData.WeaponClass.RIFLE:
				# Stock, wrist, and wooden handguard (origin at trigger hand)
				_add_box_to_st(wood_st, Vector3(0.042, 0.115, 0.25), Vector3(0.0, -0.022, 0.20))
				_add_box_to_st(wood_st, Vector3(0.044, 0.068, 0.34), Vector3(0.0, 0.015, -0.10))
				# Receiver, barrel, front sight, and curved magazine
				_add_box_to_st(metal_st, Vector3(0.046, 0.064, 0.22), Vector3(0.0, 0.048, -0.06))
				_add_box_to_st(metal_st, Vector3(0.024, 0.024, 0.48), Vector3(0.0, 0.056, -0.40))
				_add_box_to_st(metal_st, Vector3(0.016, 0.028, 0.022), Vector3(0.0, 0.078, -0.60))
				_add_box_to_st(metal_st, Vector3(0.032, 0.145, 0.062), Vector3(0.0, -0.062, -0.10))
			WeaponData.WeaponClass.SHOTGUN:
				# Stock and ribbed pump forend
				_add_box_to_st(wood_st, Vector3(0.044, 0.118, 0.27), Vector3(0.0, -0.025, 0.21))
				_add_box_to_st(wood_st, Vector3(0.052, 0.054, 0.20), Vector3(0.0, 0.012, -0.28))
				# Receiver, long barrel, and under-barrel magazine tube
				_add_box_to_st(metal_st, Vector3(0.048, 0.068, 0.22), Vector3(0.0, 0.045, -0.05))
				_add_box_to_st(metal_st, Vector3(0.028, 0.028, 0.56), Vector3(0.0, 0.058, -0.42))
				_add_box_to_st(metal_st, Vector3(0.024, 0.024, 0.44), Vector3(0.0, 0.024, -0.36))
			WeaponData.WeaponClass.REVOLVER:
				# Swept grip
				_add_box_to_st(wood_st, Vector3(0.032, 0.092, 0.046), Vector3(0.0, -0.035, 0.018))
				# Frame, fluted cylinder, and ribbed barrel
				_add_box_to_st(metal_st, Vector3(0.030, 0.046, 0.105), Vector3(0.0, 0.034, -0.032))
				_add_box_to_st(metal_st, Vector3(0.042, 0.042, 0.048), Vector3(0.0, 0.038, -0.045))
				_add_box_to_st(metal_st, Vector3(0.022, 0.028, 0.145), Vector3(0.0, 0.044, -0.145))
			_:
				# Semi-auto pistol (S&W Model 459)
				_add_box_to_st(wood_st, Vector3(0.032, 0.095, 0.046), Vector3(0.0, -0.034, 0.014))
				_add_box_to_st(metal_st, Vector3(0.030, 0.040, 0.195), Vector3(0.0, 0.036, -0.060))
				_add_box_to_st(metal_st, Vector3(0.024, 0.024, 0.048), Vector3(0.0, 0.008, -0.032))

		wood_st.generate_normals()
		metal_st.generate_normals()
		var array_mesh: ArrayMesh = ArrayMesh.new()
		array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, wood_st.commit_to_arrays())
		array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, metal_st.commit_to_arrays())
		return array_mesh
	)
	if mesh.get_surface_count() >= 2:
		mesh.surface_set_material(0, wood_material)
		mesh.surface_set_material(1, metal_material)
	return mesh


static func build_lofted_mesh(
		rings: Array[Dictionary],
		radial_segments: int,
		cap_bottom: bool,
		cap_top: bool,
		smooth: bool
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if smooth:
		st.set_smooth_group(0)

	var ring_vertices: Array[PackedVector3Array] = []
	for ring: Dictionary in rings:
		var y: float = float(ring.get("y", 0.0))
		var rx: float = float(ring.get("rx", 0.1))
		var rz: float = float(ring.get("rz", 0.1))
		var x_offset: float = float(ring.get("x_offset", 0.0))
		var z_offset: float = float(ring.get("z_offset", 0.0))
		var verts: PackedVector3Array = PackedVector3Array()
		for seg: int in range(radial_segments):
			var angle: float = TAU * float(seg) / float(radial_segments)
			verts.append(Vector3(
				x_offset + cos(angle) * rx,
				y,
				z_offset + sin(angle) * rz
			))
		ring_vertices.append(verts)

	for r_idx: int in range(ring_vertices.size() - 1):
		var lower: PackedVector3Array = ring_vertices[r_idx]
		var upper: PackedVector3Array = ring_vertices[r_idx + 1]
		for seg: int in range(radial_segments):
			var next_seg: int = (seg + 1) % radial_segments
			_add_quad(st, upper[seg], lower[seg], lower[next_seg], upper[next_seg])

	if cap_bottom and ring_vertices.size() > 0:
		var bottom_ring: PackedVector3Array = ring_vertices[0]
		var bottom_spec: Dictionary = rings[0]
		var center: Vector3 = Vector3(
			float(bottom_spec.get("x_offset", 0.0)),
			float(bottom_spec.get("y", 0.0)),
			float(bottom_spec.get("z_offset", 0.0))
		)
		for seg: int in range(radial_segments):
			var next_seg: int = (seg + 1) % radial_segments
			_add_tri(st, center, bottom_ring[next_seg], bottom_ring[seg])

	if cap_top and ring_vertices.size() > 0:
		var top_ring: PackedVector3Array = ring_vertices[ring_vertices.size() - 1]
		var top_spec: Dictionary = rings[rings.size() - 1]
		var center: Vector3 = Vector3(
			float(top_spec.get("x_offset", 0.0)),
			float(top_spec.get("y", 0.0)),
			float(top_spec.get("z_offset", 0.0))
		)
		for seg: int in range(radial_segments):
			var next_seg: int = (seg + 1) % radial_segments
			_add_tri(st, center, top_ring[seg], top_ring[next_seg])

	st.generate_normals()
	return st.commit()


static func _add_box_to_st(
		st: SurfaceTool,
		size: Vector3,
		offset: Vector3,
		basis: Basis = Basis.IDENTITY
) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var p000: Vector3 = offset + basis * Vector3(-hx, -hy, -hz)
	var p100: Vector3 = offset + basis * Vector3(hx, -hy, -hz)
	var p110: Vector3 = offset + basis * Vector3(hx, hy, -hz)
	var p010: Vector3 = offset + basis * Vector3(-hx, hy, -hz)
	var p001: Vector3 = offset + basis * Vector3(-hx, -hy, hz)
	var p101: Vector3 = offset + basis * Vector3(hx, -hy, hz)
	var p111: Vector3 = offset + basis * Vector3(hx, hy, hz)
	var p011: Vector3 = offset + basis * Vector3(-hx, hy, hz)

	_add_quad(st, p010, p000, p100, p110) # -Z front
	_add_quad(st, p111, p101, p001, p011) # +Z back
	_add_quad(st, p011, p001, p000, p010) # -X left
	_add_quad(st, p110, p100, p101, p111) # +X right
	_add_quad(st, p011, p010, p110, p111) # +Y top
	_add_quad(st, p000, p001, p101, p100) # -Y bottom


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_add_tri(st, a, b, c)
	_add_tri(st, a, c, d)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var mesh: ArrayMesh = builder.call() as ArrayMesh
	_mesh_cache[key] = mesh
	return mesh
