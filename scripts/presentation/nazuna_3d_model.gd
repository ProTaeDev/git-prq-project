class_name Nazuna3DModel
extends Node3D
## Stylized Semi-Chibi 3D Model of Nazuna (Party Re:Quest — Wildflowers)
## Built directly from official reference sheets:
## - ~3.2-head Semi-Chibi proportion with Godot 4 Toon Shading
## - Real cropped anime face texture mapped on front face plate
## - Silver-white bob, 2 green hairpins (left), right-side ponytail + big emerald bow
## - Forest-green/cream cropped varsity hoodie jacket, hood on back, pleated skirt + spats, combat boots
## - Magitech Arming Sword [Shepherd's Arc] attached to articulated right hand
## - Articulated pivots (Head, Left/Right Arm, Left/Right Leg, Ponytail, Weapon) for UnitAnimator

var body_pivot: Node3D
var head_pivot: Node3D
var ponytail_pivot: Node3D
var left_arm_pivot: Node3D
var right_arm_pivot: Node3D
var left_leg_pivot: Node3D
var right_leg_pivot: Node3D
var weapon_pivot: Node3D
var flash_materials: Array[StandardMaterial3D] = []

func build(visual_scale: float = 1.0) -> Dictionary:
	scale = Vector3.ONE * visual_scale

	# Official Nazuna Color Palette
	var col_hair := Color("#ECEFF4")
	var col_hair_shade := Color("#D8DFEA")
	var col_skin := Color("#FDEFE2")
	var col_green := Color("#2B6E4E")
	var col_green_dark := Color("#1E4F38")
	var col_green_bright := Color("#39A875")
	var col_cream := Color("#F4EFE6")
	var col_belt := Color("#5C3D2E")
	var col_spats := Color("#352B29")
	var col_glove := Color("#4A352C")
	var col_sole := Color("#5E4B3E")
	var col_gold := Color("#C9AE6C")
	var col_silver := Color("#DCE4EC")

	var mat_hair := _toon_mat(col_hair, 0.55)
	var mat_hair_shade := _toon_mat(col_hair_shade, 0.60)
	var mat_skin := _toon_mat(col_skin, 0.65)
	var mat_green := _toon_mat(col_green, 0.55)
	var mat_green_dark := _toon_mat(col_green_dark, 0.55)
	var mat_green_bright := _toon_mat(col_green_bright, 0.35)
	var mat_cream := _toon_mat(col_cream, 0.60)
	var mat_belt := _toon_mat(col_belt, 0.50)
	var mat_spats := _toon_mat(col_spats, 0.70)
	var mat_glove := _toon_mat(col_glove, 0.60)
	var mat_sole := _toon_mat(col_sole, 0.75)
	var mat_gold := _toon_mat(col_gold, 0.28, 0.45)
	var mat_silver := _toon_mat(col_silver, 0.22, 0.55)
	var mat_gem := _toon_mat(Color("#25C685"), 0.15, 0.2)
	mat_gem.emission_enabled = true
	mat_gem.emission = Color("#25C685")
	mat_gem.emission_energy_multiplier = 1.4

	flash_materials = [mat_green, mat_cream, mat_hair]

	body_pivot = Node3D.new()
	body_pivot.name = "BodyPivot"
	add_child(body_pivot)

	# ==================== LEGS & COMBAT BOOTS (y = 0.0 .. 0.72) ====================
	left_leg_pivot = _build_leg(Vector3(0.135, 0.70, 0.0), mat_skin, mat_spats, mat_cream, mat_green, mat_sole)
	left_leg_pivot.name = "LeftLegPivot"
	body_pivot.add_child(left_leg_pivot)

	right_leg_pivot = _build_leg(Vector3(-0.135, 0.70, 0.0), mat_skin, mat_spats, mat_cream, mat_green, mat_sole)
	right_leg_pivot.name = "RightLegPivot"
	body_pivot.add_child(right_leg_pivot)

	# ==================== PLEATED MINI-SKIRT & BELT (y = 0.64 .. 1.02) ====================
	var skirt := _add_cyl(body_pivot, 0.21, 0.35, 0.36, Vector3(0.0, 0.81, 0.0), mat_green)
	skirt.name = "PleatedSkirt"
	# Twin crisp white hem stripes
	_add_cyl(body_pivot, 0.330, 0.338, 0.018, Vector3(0.0, 0.68, 0.0), mat_cream)
	_add_cyl(body_pivot, 0.344, 0.352, 0.018, Vector3(0.0, 0.645, 0.0), mat_cream)
	# Cream front-side accent pleats
	for sx in [-1.0, 1.0]:
		var pleat := _add_box(body_pivot, Vector3(0.08, 0.31, 0.04), Vector3(sx * 0.16, 0.80, 0.23), mat_cream)
		pleat.rotation_degrees = Vector3(-16.0, sx * 24.0, 0.0)
	# Brown waist belt + gold/silver buckle
	_add_cyl(body_pivot, 0.215, 0.220, 0.065, Vector3(0.0, 0.99, 0.0), mat_belt)
	_add_box(body_pivot, Vector3(0.09, 0.075, 0.05), Vector3(0.0, 0.99, 0.215), mat_gold)

	# ==================== TORSO, CROP TOP & VARSITY HOODIE JACKET (y = 1.00 .. 1.40) ====================
	# Bare midriff peek + cream inner crop top
	_add_cyl(body_pivot, 0.185, 0.195, 0.09, Vector3(0.0, 1.05, 0.0), mat_skin)
	_add_cyl(body_pivot, 0.205, 0.195, 0.28, Vector3(0.0, 1.22, 0.01), mat_cream)
	# Small gold pendant on chest
	_add_sphere(body_pivot, 0.025, Vector3(0.0, 1.27, 0.21), mat_gold)

	# Forest-green open cropped hoodie jacket (left & right front panels + full back)
	_add_box(body_pivot, Vector3(0.42, 0.31, 0.19), Vector3(0.0, 1.22, -0.07), mat_green)
	for sx in [-1.0, 1.0]:
		_add_box(body_pivot, Vector3(0.135, 0.31, 0.18), Vector3(sx * 0.155, 1.22, 0.075), mat_green)
		# White diagonal pocket slash accent
		var pkt := _add_box(body_pivot, Vector3(0.06, 0.016, 0.02), Vector3(sx * 0.16, 1.13, 0.168), mat_cream)
		pkt.rotation_degrees.z = -sx * 32.0
		# White hoodie drawstring
		_add_cyl(body_pivot, 0.008, 0.008, 0.16, Vector3(sx * 0.095, 1.27, 0.175), mat_cream)
	# Ribbed bottom jacket trim
	_add_box(body_pivot, Vector3(0.43, 0.045, 0.18), Vector3(0.0, 1.07, -0.07), mat_green_dark)
	# Sculpted green hood resting neatly on upper back
	var hood := _add_sphere(body_pivot, 0.19, Vector3(0.0, 1.32, -0.17), mat_green)
	hood.scale = Vector3(1.18, 0.72, 0.82)
	var hood_inner := _add_sphere(body_pivot, 0.14, Vector3(0.0, 1.36, -0.12), mat_cream)
	hood_inner.scale = Vector3(1.1, 0.5, 0.6)
	# Neck
	_add_cyl(body_pivot, 0.08, 0.09, 0.12, Vector3(0.0, 1.39, 0.0), mat_skin)

	# ==================== ARMS & SHEPHERD'S ARC SWORD ====================
	left_arm_pivot = _build_arm(Vector3(0.26, 1.32, 0.0), 1.0, mat_green, mat_cream, mat_green_dark, mat_glove, mat_skin)
	left_arm_pivot.name = "LeftArmPivot"
	body_pivot.add_child(left_arm_pivot)

	right_arm_pivot = _build_arm(Vector3(-0.26, 1.32, 0.0), -1.0, mat_green, mat_cream, mat_green_dark, mat_glove, mat_skin)
	right_arm_pivot.name = "RightArmPivot"
	body_pivot.add_child(right_arm_pivot)

	# WeaponPivot attached to Right Hand
	weapon_pivot = Node3D.new()
	weapon_pivot.name = "WeaponPivot"
	weapon_pivot.position = Vector3(-0.08, -0.44, 0.08)
	right_arm_pivot.add_child(weapon_pivot)
	_build_shepherds_arc_sword(weapon_pivot, mat_silver, mat_gold, mat_green_dark, mat_gem)

	# ==================== HEAD, ANIME FACE, BOB HAIR, HAIRPINS & SIDE PONYTAIL ====================
	head_pivot = Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 1.44, 0.0)
	body_pivot.add_child(head_pivot)

	# Stylized anime head sphere
	var head := _add_sphere(head_pivot, 0.30, Vector3(0.0, 0.25, 0.0), mat_skin)
	head.scale = Vector3(1.04, 0.96, 0.96)

	# Real Nazuna anime face plate mapped from assets/textures/nazuna_face.png
	_build_face_plate(head_pivot)

	# Silver-white bob hair crown & back
	var crown := _add_sphere(head_pivot, 0.325, Vector3(0.0, 0.285, -0.03), mat_hair)
	crown.scale = Vector3(1.05, 0.98, 1.02)
	# Back bob curtain
	var back_bob := _add_cyl(head_pivot, 0.30, 0.35, 0.32, Vector3(0.0, 0.16, -0.07), mat_hair)
	back_bob.scale = Vector3(1.02, 1.0, 0.84)
	# Side framing bob locks (left & right cheeks)
	for sx in [-1.0, 1.0]:
		var side_lock := _add_capsule(head_pivot, 0.085, 0.34, Vector3(sx * 0.265, 0.16, 0.10), mat_hair)
		side_lock.rotation_degrees = Vector3(6.0, 0.0, -sx * 14.0)
		var outer_lock := _add_capsule(head_pivot, 0.095, 0.36, Vector3(sx * 0.30, 0.16, -0.02), mat_hair_shade)
		outer_lock.rotation_degrees = Vector3(0.0, 0.0, -sx * 10.0)

	# Front bangs framing forehead (leaves green eyes 100% clear!)
	for bx in [-0.15, -0.05, 0.05, 0.15]:
		var bang := _add_capsule(head_pivot, 0.058, 0.19, Vector3(bx, 0.42, 0.245 - absf(bx) * 0.25), mat_hair)
		bang.rotation_degrees = Vector3(24.0, 0.0, -bx * 60.0)

	# 2 parallel green hairpins on her LEFT bangs (+X side, matching official sheet!)
	for i in range(2):
		var pin := _add_box(head_pivot, Vector3(0.095, 0.018, 0.018), Vector3(0.16, 0.42 - float(i) * 0.038, 0.265), mat_green_bright)
		pin.rotation_degrees = Vector3(12.0, 26.0, 22.0)

	# Articulated Right-Side Ponytail + Big Emerald Bow (-X side, matching official sheet!)
	ponytail_pivot = Node3D.new()
	ponytail_pivot.name = "PonytailPivot"
	ponytail_pivot.position = Vector3(-0.27, 0.41, -0.06)
	head_pivot.add_child(ponytail_pivot)

	# Big Dark Emerald Bow (2 flared loops + center knot + 2 trailing ribbons)
	var knot := _add_sphere(ponytail_pivot, 0.055, Vector3(-0.02, 0.03, 0.02), mat_green_dark)
	knot.scale = Vector3(1.0, 0.9, 0.8)
	var bow_top := _add_box(ponytail_pivot, Vector3(0.16, 0.11, 0.05), Vector3(0.02, 0.12, 0.02), mat_green)
	bow_top.rotation_degrees = Vector3(0.0, 15.0, -52.0)
	var bow_side := _add_box(ponytail_pivot, Vector3(0.16, 0.11, 0.05), Vector3(-0.11, 0.04, 0.02), mat_green)
	bow_side.rotation_degrees = Vector3(0.0, 15.0, 22.0)
	var rib1 := _add_box(ponytail_pivot, Vector3(0.045, 0.24, 0.02), Vector3(-0.13, -0.10, 0.01), mat_green_dark)
	rib1.rotation_degrees = Vector3(8.0, 10.0, -34.0)
	var rib2 := _add_box(ponytail_pivot, Vector3(0.04, 0.20, 0.02), Vector3(-0.06, -0.12, -0.02), mat_green)
	rib2.rotation_degrees = Vector3(-8.0, 10.0, -18.0)

	# Fluffy curved silver-white side ponytail
	var pt1 := _add_capsule(ponytail_pivot, 0.105, 0.34, Vector3(-0.10, -0.12, -0.03), mat_hair)
	pt1.rotation_degrees = Vector3(-10.0, 0.0, -28.0)
	var pt2 := _add_capsule(ponytail_pivot, 0.075, 0.26, Vector3(-0.17, -0.26, -0.04), mat_hair_shade)
	pt2.rotation_degrees = Vector3(-6.0, 0.0, -14.0)

	return {
		"body_pivot": body_pivot,
		"weapon_pivot": weapon_pivot,
		"head": head_pivot,
		"ponytail": ponytail_pivot,
		"left_arm": left_arm_pivot,
		"right_arm": right_arm_pivot,
		"left_leg": left_leg_pivot,
		"right_leg": right_leg_pivot,
		"flash_materials": flash_materials,
	}

func _build_face_plate(parent: Node3D) -> void:
	var face_tex: Texture2D = null
	if ResourceLoader.exists("res://assets/textures/nazuna_face.png"):
		face_tex = load("res://assets/textures/nazuna_face.png") as Texture2D

	# Slightly curved spherical patch sitting cleanly on the front +Z of the head
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "AnimeFacePlate"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.46, 0.44)
	mesh_inst.mesh = quad
	mesh_inst.position = Vector3(0.0, 0.225, 0.286)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE
	if face_tex != null:
		mat.albedo_texture = face_tex
	mesh_inst.material_override = mat
	parent.add_child(mesh_inst)

func _build_leg(origin: Vector3, mat_skin: Material, mat_spats: Material, mat_cream: Material, mat_green: Material, mat_sole: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = origin
	# Dark cycling shorts cuff at upper thigh
	_add_cyl(pivot, 0.095, 0.088, 0.14, Vector3(0.0, -0.05, 0.0), mat_spats)
	# Thigh & knee
	_add_cyl(pivot, 0.082, 0.072, 0.26, Vector3(0.0, -0.24, 0.0), mat_skin)
	# Cream folded sock cuff
	_add_cyl(pivot, 0.096, 0.092, 0.09, Vector3(0.0, -0.40, 0.0), mat_cream)
	# Forest-green lace-up combat boot shaft
	_add_cyl(pivot, 0.084, 0.088, 0.20, Vector3(0.0, -0.53, 0.0), mat_green)
	# Cream front tongue/laces highlight strip
	_add_box(pivot, Vector3(0.045, 0.17, 0.03), Vector3(0.0, -0.53, 0.082), mat_cream)
	# Boot foot (cream toe cap + green mid + brown sole)
	var foot := _add_box(pivot, Vector3(0.15, 0.09, 0.24), Vector3(0.0, -0.63, 0.045), mat_cream)
	foot.name = "BootFoot"
	_add_box(pivot, Vector3(0.16, 0.045, 0.26), Vector3(0.0, -0.678, 0.045), mat_sole)
	return pivot

func _build_arm(origin: Vector3, side_sign: float, mat_green: Material, mat_cream: Material, mat_green_dark: Material, mat_glove: Material, mat_skin: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = origin
	# Natural slight A-pose rest angle
	pivot.rotation_degrees = Vector3(0.0, 0.0, side_sign * 22.0)
	# Green varsity shoulder cap
	_add_sphere(pivot, 0.095, Vector3(0.0, -0.02, 0.0), mat_green)
	# Puffy cream sleeve + green outer stripe
	_add_capsule(pivot, 0.075, 0.30, Vector3(side_sign * 0.02, -0.17, 0.0), mat_cream)
	_add_box(pivot, Vector3(0.022, 0.24, 0.035), Vector3(side_sign * 0.092, -0.17, 0.0), mat_green)
	# Green ribbed cuff
	_add_cyl(pivot, 0.062, 0.058, 0.06, Vector3(side_sign * 0.03, -0.32, 0.0), mat_green_dark)
	# Fingerless glove + chibi hand
	_add_sphere(pivot, 0.056, Vector3(side_sign * 0.04, -0.39, 0.01), mat_glove)
	_add_sphere(pivot, 0.042, Vector3(side_sign * 0.045, -0.44, 0.02), mat_skin)
	return pivot

func _build_shepherds_arc_sword(parent: Node3D, mat_silver: Material, mat_gold: Material, mat_grip: Material, mat_gem: Material) -> void:
	# Orient sword pointing forward (+Z) and slightly upward in ready fighter stance
	var sword_root := Node3D.new()
	sword_root.name = "ShepherdsArcSword"
	sword_root.rotation_degrees = Vector3(72.0, 0.0, 0.0)
	parent.add_child(sword_root)

	# Grip + Gold Pommel
	_add_cyl(sword_root, 0.026, 0.028, 0.28, Vector3(0.0, -0.10, 0.0), mat_grip)
	_add_sphere(sword_root, 0.038, Vector3(0.0, -0.25, 0.0), mat_gold)

	# Gold-bronze stylized crossguard with flared wings + glowing emerald center diamond
	_add_box(sword_root, Vector3(0.32, 0.055, 0.06), Vector3(0.0, 0.055, 0.0), mat_gold)
	for sx in [-1.0, 1.0]:
		var wing := _add_box(sword_root, Vector3(0.11, 0.042, 0.05), Vector3(sx * 0.16, 0.085, 0.0), mat_gold)
		wing.rotation_degrees.z = sx * 28.0
	var gem := _add_box(sword_root, Vector3(0.075, 0.075, 0.072), Vector3(0.0, 0.06, 0.0), mat_gem)
	gem.rotation_degrees.z = 45.0

	# Magitech Silver Arming Blade + Emerald Energy Fuller + Pointed Tip
	_add_box(sword_root, Vector3(0.125, 0.92, 0.032), Vector3(0.0, 0.54, 0.0), mat_silver)
	_add_box(sword_root, Vector3(0.042, 0.68, 0.040), Vector3(0.0, 0.44, 0.0), mat_gem)
	# Tapered tip
	var tip := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.125, 0.24, 0.032)
	tip.mesh = prism
	tip.position = Vector3(0.0, 1.12, 0.0)
	tip.material_override = mat_silver
	sword_root.add_child(tip)

func _toon_mat(col: Color, rough: float = 0.55, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return m

func _add_sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	mi.mesh = sm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_capsule(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = r
	cap.height = h
	mi.mesh = cap
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi
