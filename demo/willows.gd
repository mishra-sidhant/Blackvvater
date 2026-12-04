extends Node3D
## Irregular buttressed trunks, forks and shallow exposed roots share a bark scan.
var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var idx := PackedInt32Array()
var rng := RandomNumberGenerator.new()

func grow(patch: MirePatch3D) -> void:
	rng.seed=41703
	var sites: Array[Vector2]=[Vector2(2.85,-2.65),Vector2(-3.18,-3.40),Vector2(4.00,0.92),Vector2(-4.95,1.3)]
	for i in 98:
		var at:=Vector2(rng.randf_range(-17,17),rng.randf_range(-17,10))
		if at.length()>5.1 and patch.soil.rest_at(at)>0.075:
			sites.append(at)
	for site in sites:
		var base:=Vector3(site.x,patch.soil.rest_at(site)-0.10,site.y)
		var r:=rng.randf_range(0.085,0.22)
		var tall:=rng.randf_range(4.2,8.2)
		var lean:=Vector3(rng.randfn(0,0.36),0,rng.randfn(0,0.36))
		var trunk:=PackedVector3Array([base,base+Vector3.UP*0.23,base+Vector3.UP*0.67+lean*0.08,
			base+Vector3.UP*tall*0.45+lean*0.70,base+Vector3.UP*tall*0.76+lean,base+Vector3.UP*tall+lean*1.5])
		_tube(trunk,PackedFloat32Array([r*1.8,r*1.20,r,r*0.78,r*0.49,r*0.19]),14)
		for k in 4:
			var angle:=rng.randf()*TAU
			var lateral:=Vector3(cos(angle),0,sin(angle))
			var length:=r*rng.randf_range(2.8,5.0)
			var tip:=base+lateral*length
			tip.y=patch.soil.rest_at(Vector2(tip.x,tip.z))-0.028
			_tube(PackedVector3Array([base+Vector3.UP*0.25,base+Vector3.UP*0.14+lateral*length*.44,tip]),
				PackedFloat32Array([r*.65,r*.32,0.008]),8)
		for k in 3:
			var at:=trunk[3 if k<2 else 4]
			var angle:=rng.randf()*TAU
			var arm:=Vector3(cos(angle),0,sin(angle))*rng.randf_range(0.8,2.1)
			_tube(PackedVector3Array([at,at+arm*0.72+Vector3.UP*0.85,at+arm*1.22+Vector3.UP*2.5]),
				PackedFloat32Array([r*.53,r*.34,0.011]),8)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=n
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=idx
	var st:=SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_tangents()
	var bark:=StandardMaterial3D.new()
	bark.albedo_texture=preload("art/willow.jpg")
	bark.albedo_color=Color(0.70,0.72,0.66)
	bark.normal_enabled=true
	bark.normal_texture=preload("art/willow_normal.jpg")
	bark.normal_scale=0.82
	bark.roughness=0.82
	bark.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mesh:=MeshInstance3D.new()
	mesh.mesh=st.commit()
	mesh.material_override=bark
	mesh.layers=2
	add_child(mesh)

func _tube(path: PackedVector3Array, radii: PackedFloat32Array, sides: int) -> void:
	var base:=v.size()
	var height:=0.0
	var seed_angle:=rng.randf()*TAU
	var tex_start:=rng.randf()
	for j in path.size():
		if j>0: height+=path[j].distance_to(path[j-1])
		var direction:=(path[mini(j+1,path.size()-1)]-path[maxi(0,j-1)]).normalized()
		var first:=direction.cross(Vector3.FORWARD if absf(direction.z)<0.9 else Vector3.RIGHT).normalized()
		var second:=direction.cross(first)
		for k in sides+1:
			var a:=TAU*k/sides
			var normal:=first*cos(a)+second*sin(a)
			var ribs:=1.0+(0.12 if j<2 else 0.046)*cos(a*5.0+seed_angle)+0.047*sin(3*a+seed_angle)
			v.append(path[j]+normal*radii[j]*ribs)
			n.append(normal)
			uv.append(Vector2(tex_start+float(k)/sides*maxf(0.45,radii[0]*TAU/0.68),-height/0.94))
			if j>0 and k<sides:
				var a0:=base+(j-1)*(sides+1)+k
				var b0:=a0+sides+1
				idx.append_array(PackedInt32Array([a0,b0,a0+1,a0+1,b0,b0+1]))
