extends Node3D
## Demo dressing. The simulation scene has no dependency on this node or its scans.
const Stump := preload("art/stump.glb")
const Log := preload("art/alder_log.glb")
const Fern := preload("art/fern.glb")
const BladeShader := preload("foliage.gdshader")
var patch: MirePatch3D
var foreground_clearance := Rect2()
var stump_at := Vector2(1.64,-1.18)
var rng := RandomNumberGenerator.new()
var blade_mat := ShaderMaterial.new()
var leaf_mat := ShaderMaterial.new()
var _verts := PackedVector3Array()
var _norms := PackedVector3Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _idx := PackedInt32Array()

func dress(ground: MirePatch3D) -> void:
	patch = ground
	rng.seed = 912478
	blade_mat.shader = BladeShader
	leaf_mat.shader=preload("leaves.gdshader")
	leaf_mat.set_shader_parameter("veins",preload("art/leaf_detail.jpg"))
	var willows:=preload("willows.gd").new()
	add_child(willows)
	willows.grow(patch)
	_place_scan(Stump,stump_at,0.52,1.28,-0.105)
	_place_scan(Log,Vector2(0.52,-2.58),-0.22,0.79,-0.145)
	_place_scan(Log,Vector2(-3.35,0.42),1.43,0.47,-0.07)
	_place_scan(Stump,Vector2(-4.60,-4.95),-1.9,1.44,-0.04)
	_place_scan(Log,Vector2(4.72,-7.7),-0.74,1.04,-0.10)
	_place_scan(Stump,Vector2(4.9,5.4),-0.7,0.96,-0.02)
	_sedges()
	_ferns()
	_leaves()
	_canopy_shadows()

func _place_scan(scene: PackedScene, at: Vector2, yaw: float, scale_factor: float, offset: float) -> void:
	var item: Node3D = scene.instantiate()
	item.position = Vector3(at.x,patch.soil.rest_at(at)+offset,at.y)
	item.rotation.y = yaw
	item.scale = Vector3.ONE*scale_factor
	for mesh: MeshInstance3D in item.find_children("*","MeshInstance3D",true,false):
		mesh.layers = 2
		mesh.material_override=timber_material(scene==Stump)
	add_child(item)

var woods: Dictionary = {}
func timber_material(stump: bool) -> ShaderMaterial:
	if woods.has(stump): return woods[stump]
	var mat:=ShaderMaterial.new()
	mat.shader=preload("timber.gdshader")
	var files: Array=[preload("art/stump_tree_stump_01_diff_1k.jpg"),preload("art/stump_tree_stump_01_nor_gl_1k.jpg"),
		preload("art/stump_tree_stump_01_arm_1k.jpg")] if stump else [preload("art/alder_log_dead_tree_trunk_02_diff_1k.jpg"),
		preload("art/alder_log_dead_tree_trunk_02_nor_gl_1k.jpg"),preload("art/alder_log_dead_tree_trunk_02_arm_1k.jpg")]
	for i in 3: mat.set_shader_parameter(["bark_color","bark_normal","bark_arm"][i],files[i])
	woods[stump]=mat
	return mat

func _point(pos: Vector3, normal: Vector3, color: Color, uv: Vector2) -> void:
	_verts.append(pos)
	_norms.append(normal)
	_colors.append(color)
	_uv.append(uv)

func _mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_INDEX] = _idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,blade_mat)
	_verts = PackedVector3Array()
	_norms = PackedVector3Array()
	_colors = PackedColorArray()
	_uv = PackedVector2Array()
	_idx = PackedInt32Array()
	return mesh

func _instances(mesh: Mesh, transforms: Array[Transform3D], label: String, shadow_only := false) -> void:
	if transforms.is_empty():
		return
	var group := MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.mesh = mesh
	group.instance_count = transforms.size()
	for i in transforms.size():
		group.set_instance_transform(i,transforms[i])
	var visible_mesh := MultiMeshInstance3D.new()
	visible_mesh.name = label
	visible_mesh.multimesh = group
	visible_mesh.layers = 2
	if shadow_only:
		visible_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(visible_mesh)

func _sedge_mesh(tall: bool) -> Mesh:
	for blade in (32 if tall else 45):
		var a := rng.randf()*TAU
		var axis := Vector3(cos(a),0,sin(a))
		var lateral := Vector3(-axis.z,0,axis.x)
		var root := axis*rng.randf_range(0.015,0.115)
		var length := rng.randf_range(0.30,0.81)*(1.46 if tall else 0.86)
		var spread := rng.randf_range(0.22,0.86)
		var width := rng.randf_range(0.005,0.0125)*(1.31 if tall else 1.0)
		var green := Color(0.046,0.067,0.021).lerp(Color(0.154,0.166,0.047),rng.randf())
		var dry := rng.randf()<0.19
		if dry:
			green = Color(0.26,0.169,0.063)
		var base := _verts.size()
		for step in 7:
			var t := step/6.0
			var center := root+axis*length*spread*t*t+Vector3.UP*length*(t-0.39*spread*t*t)
			var w := width*(1.0-pow(t,1.75))+0.00015
			var color := green*lerpf(0.32,1.15,smoothstep(0.0,0.67,t))
			color = color.lerp(Color(0.43,0.31,0.12),smoothstep(0.72,1.0,t)*(0.74 if dry else 0.24))
			color.a=1.0
			for j in 3:
				var offset := (j-1)*w
				var vertex := center+lateral*offset+axis*w*(0.48 if j==1 else 0.0)
				_point(vertex,(axis*0.72+Vector3.UP*(0.45+t*0.42)+lateral*(j-1)*0.28).normalized(),color,Vector2(j*0.5,t))
			if step>0:
				var i := base+step*3
				_idx.append_array(PackedInt32Array([i-3,i,i-2,i-2,i,i+1,i-2,i+1,i-1,i-1,i+1,i+2]))
	if tall:
		for stalk in 4:
			var stem := Vector3(rng.randf_range(-0.11,0.11),0,rng.randf_range(-0.11,0.11))
			var h := rng.randf_range(0.78,1.30)
			var skew := Vector3(rng.randf_range(-0.09,0.09),0,rng.randf_range(-0.09,0.09))
			var levels := [0.0,h*0.82,h*0.83,h*0.96,h*0.967,h*1.055]
			var radii := [0.0045,0.004,0.012,0.013,0.0026,0.0008]
			var base := _verts.size()
			for row in 6:
				var color := Color(0.15,0.18,0.052) if row<2 else Color(0.105,0.049,0.021)
				for side in 6:
					var normal := Vector3(cos(side*TAU/6.0),0,sin(side*TAU/6.0))
					_point(stem+Vector3.UP*levels[row]+skew*levels[row]+normal*radii[row],normal,color,Vector2(side/6.0,levels[row]/h))
					if row>0:
						var i := base+row*6+side
						var j := base+row*6+(side+1)%6
						_idx.append_array(PackedInt32Array([i,j,j-6,i,j-6,i-6]))
	return _mesh()

func _ferns() -> void:
	var source := Fern.instantiate()
	for fern: MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
		var fronds: Array[Transform3D] = []
		for i in 78:
			var p := Vector2(rng.randf_range(-10,10),rng.randf_range(-12,7))
			var bed := patch.soil.rest_at(p)
			if bed<0.12 or p.distance_to(Vector2(-1.1,1.1))<1.5:
				continue
			var scale_m := rng.randf_range(0.48,1.5)
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale_m)
			fronds.append(Transform3D(basis,Vector3(p.x,bed-0.026,p.y)))
		_instances(fern.mesh,fronds,"Bank ferns "+fern.name)
	source.free()

func _sedges() -> void:
	for variant in 4:
		var tall := variant==3
		var plants: Array[Transform3D] = []
		for i in (152 if tall else 410):
			var p := Vector2(rng.randf_range(-12,12),rng.randf_range(-13,8))
			var bed := patch.soil.rest_at(p)
			var cluster := sin(p.x*1.47+p.y*0.65)+sin(p.y*1.37-p.x*0.84)+0.4*sin(p.x*2.7)
			if bed<(-0.09 if tall else 0.01) or (tall and bed>0.13) or cluster<(0.40 if tall else -0.50):
				continue
			if p.distance_to(Vector2(-0.95,1.1))<1.32 or p.distance_to(Vector2(1.6,-1.18))<0.75:
				continue
			var scale_factor := rng.randf_range(0.28,0.91)
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale_factor)
			if foreground_clearance.has_point(p): continue
			plants.append(Transform3D(basis,Vector3(p.x,bed-0.025,p.y)))
		_instances(_sedge_mesh(tall),plants,"Bulrush %d"%variant)

func _leaf_mesh(variant: int) -> Mesh:
	var length := 0.067 if variant==0 else 0.087
	var width := length*0.32
	var color: Color = [Color(0.19,0.075,0.022),Color(0.30,0.18,0.035),Color(0.115,0.115,0.031)][variant]
	for i in 15:
		var t := i/14.0
		var w := width*pow(maxf(sin(PI*t),0.0001),0.73)*(1.0-0.32*t)*(0.91 if i%2 else 1.0)
		for j in 3:
			var ridge := 0.0017 if j==1 else -0.0015
			_point(Vector3((t-0.5)*length,ridge+0.0038*sin(PI*t)+0.006*(j-1)*sin(t*5+variant),w*(j-1)+0.003*t*t),Vector3.UP,
				color* (1.28 if j==1 else (0.83+0.1*(i%3))),Vector2(j*0.5,t))
		if i>0:
			var a := i*3
			_idx.append_array(PackedInt32Array([a-3,a,a-2,a-2,a,a+1,a-2,a+1,a-1,a-1,a+1,a+2]))
	var mesh:=_mesh()
	mesh.surface_set_material(0,leaf_mat)
	return mesh

func _leaves() -> void:
	for variant in 3:
		var scattered: Array[Transform3D] = []
		for i in 225:
			var p := Vector2(rng.randf_range(-5.6,6.2),rng.randf_range(-5.2,4.7))
			var h := patch.soil.rest_at(p)
			if h>0.07 or h < -0.09 or sin(1.4*p.x+0.76*p.y)+cos(1.6*p.y)<0.02:
				continue
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.45,1.08))
			scattered.append(Transform3D(basis,Vector3(p.x,maxf(h,patch.water_level)+0.003,p.y)))
		_instances(_leaf_mesh(variant),scattered,"Alder litter %d"%variant)

func _canopy_shadows() -> void:
	var shade := _leaf_mesh(1)
	var canopy: Array[Transform3D] = []
	for cluster in 64:
		var center := Vector3(rng.randf_range(-10,10),rng.randf_range(3.5,5.3),rng.randf_range(-11,8))
		for twig in 17:
			var at := center+Vector3(rng.randfn(0,0.53),rng.randfn(0,0.12),rng.randfn(0,0.42))
			var scale_m := rng.randf_range(1.4,3.8)
			var basis := Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(Vector3(scale_m,1,scale_m))
			canopy.append(Transform3D(basis,at))
	_instances(shade,canopy,"Canopy shadows",true)
