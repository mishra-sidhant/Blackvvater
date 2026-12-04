extends RefCounted
## The tyre follows the reproducible contact path. The gauge float is a rigid body.

static func material(tint: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = rough
	mat.metallic = metal
	return mat

static func mesh(parent: Node3D, shape: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = mat
	part.position = at
	part.layers = 2
	parent.add_child(part)
	return part

static func cylinder(parent: Node3D, top: float, base: float, height: float, mat: Material, at: Vector3) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = base
	shape.height = height
	shape.radial_segments = 40
	shape.rings = 1
	return mesh(parent,shape,mat,at)

static func wheel() -> Node3D:
	var wheel := Node3D.new()
	var rubber := ShaderMaterial.new()
	rubber.shader=preload("tyre.gdshader")
	rubber.set_shader_parameter("clay",preload("res://addons/mire/art/silt_economy.png"))
	var tread := material(Color(0.295,0.251,0.200),0.72)
	var steel := material(Color(0.49,0.401,0.242),0.55,0.46)
	var lugs := material(Color(0.57,0.52,0.41),0.41,0.60)
	var inset := material(Color(0.13,0.119,0.096),0.62)
	# Revolve a rounded sidewall and a broad, nearly flat contact band around the axle.
	var profile: Array[Vector2] = [Vector2(-0.265,0.165),Vector2(-0.308,0.198),Vector2(-0.323,0.29),
		Vector2(-0.318,0.315),Vector2(-0.322,0.318),Vector2(-0.317,0.322),Vector2(-0.309,0.36),
		Vector2(-0.263,0.404),Vector2(-0.20,0.419),Vector2(0.20,0.419),
		Vector2(0.263,0.404),Vector2(0.309,0.36),Vector2(0.317,0.322),Vector2(0.322,0.318),
		Vector2(0.318,0.315),Vector2(0.323,0.29),Vector2(0.308,0.198),Vector2(0.265,0.165)]
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in profile.size()-1:
		for i in 64:
			for corner: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1)]:
				var section := profile[j+corner.x]
				var angle := TAU*(i+corner.y)/64.0
				surf.add_vertex(Vector3(section.x,section.y*cos(angle),section.y*sin(angle)))
	surf.generate_normals()
	mesh(wheel,surf.commit(),rubber)
	var treads := MultiMesh.new()
	treads.transform_format=MultiMesh.TRANSFORM_3D
	treads.mesh=_tread_block()
	treads.instance_count=48
	for row in 2:
		var side := -1.0 if row==0 else 1.0
		for i in 24:
			var angle := TAU*(i+row*0.31)/24.0
			var radial := Basis(Vector3.RIGHT,angle)
			var at := radial*Vector3(side*0.143,0.416,0.0)
			treads.set_instance_transform(row*24+i,Transform3D(radial*Basis(Vector3.UP,side*0.39),at))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh=treads
	batch.material_override=tread
	batch.layers=2
	wheel.add_child(batch)
	for sign_x: float in [-1.0,1.0]:
		cylinder(wheel,0.188,0.182,0.032,steel,Vector3(sign_x*0.258,0,0)).rotation.z=PI*0.5
		cylinder(wheel,0.174,0.154,0.013,lugs,Vector3(sign_x*0.278,0,0)).rotation.z=-sign_x*PI*0.5
		cylinder(wheel,0.152,0.151,0.014,steel,Vector3(sign_x*0.281,0,0)).rotation.z=PI*0.5
		cylinder(wheel,0.063,0.087,0.064,steel,Vector3(sign_x*0.306,0,0)).rotation.z=-sign_x*PI*0.5
		for i in 7:
			var angle:=TAU*i/7.0
			var at:=Vector3(sign_x*0.290,0.111*cos(angle),0.111*sin(angle))
			cylinder(wheel,0.012,0.014,0.028,lugs,at).rotation.z=PI*0.5
			at=Vector3(sign_x*0.291,0.135*cos(angle+0.29),0.135*sin(angle+0.29))
			cylinder(wheel,0.017,0.018,0.003,inset,at).rotation.z=PI*0.5
	return wheel

static func _tread_block() -> Mesh:
	var corners: Array[Vector2]=[Vector2(-0.145,-0.014),Vector2(-0.125,-0.034),Vector2(0.121,-0.034),
		Vector2(0.15,-0.014),Vector2(0.15,0.011),Vector2(0.125,0.033),Vector2(-0.121,0.033),Vector2(-0.145,0.015)]
	var rings: Array[Vector2]=[Vector2(-0.013,1.02),Vector2(0.018,0.98),Vector2(0.029,0.85)]
	var surf:=SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in corners.size():
		for j in 2:
			for uv: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1)]:
				var ring:=rings[j+uv.y]
				var p:=corners[(i+uv.x)%corners.size()]*ring.y
				surf.add_vertex(Vector3(p.x,ring.x,p.y))
		for p: Vector2 in [Vector2.ZERO,corners[i]*rings[2].y,corners[(i+1)%corners.size()]*rings[2].y]:
			surf.add_vertex(Vector3(p.x,rings[2].x,p.y))
	surf.generate_normals()
	return surf.commit()

static func gauge(patch: MirePatch3D, at: Vector2, parent: Node3D) -> RigidBody3D:
	var floor_y := patch.soil.height_at(at)
	var paint := material(Color(0.85,0.31,0.074),0.52)
	var ivory := material(Color(0.92,0.86,0.66),0.62)
	var rod := material(Color(0.24,0.19,0.115),0.58,0.44)
	var axis := Vector3(at.x,floor_y,at.y)
	cylinder(parent,0.018,0.020,0.34,rod,axis+Vector3.UP*0.15)
	for i in 6:
		cylinder(parent,0.020,0.020,0.016,ivory,axis+Vector3.UP*(0.07+i*0.04))
	var body := RigidBody3D.new()
	body.name="GaugeFloat"
	body.mass=0.13
	body.can_sleep=false
	body.lock_rotation=true
	body.axis_lock_linear_x=true
	body.axis_lock_linear_z=true
	body.position=axis+Vector3.UP*0.036
	var hull := CylinderShape3D.new()
	hull.radius=0.115
	hull.height=0.052
	var collision := CollisionShape3D.new()
	collision.shape=hull
	body.add_child(collision)
	cylinder(body,0.115,0.096,0.036,paint,Vector3.DOWN*0.008)
	cylinder(body,0.113,0.115,0.010,ivory,Vector3.UP*0.015)
	cylinder(body,0.097,0.113,0.006,paint,Vector3.UP*0.023)
	var buoyancy := MireBuoyancy3D.new()
	buoyancy.patch=patch
	buoyancy.points=PackedVector3Array([Vector3.ZERO])
	buoyancy.displacement_m3=0.00083
	buoyancy.draft_m=0.052
	buoyancy.drag=8.0
	buoyancy.entry_splash=false
	body.add_child(buoyancy)
	parent.add_child(body)
	return body
