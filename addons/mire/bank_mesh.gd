extends RefCounted
## The rest surface is immutable. Bake it once so depth, velocity and color passes
## can reuse vertex heights, normals and biome weights on integrated graphics.
const Soil := preload("soil.gd")
static var _meshes := {}

static func bake(source: Mesh, soil: Soil, map_rid: RID, layout: int) -> ArrayMesh:
	var flat:=soil.basin.get_size()==Vector2i.ONE
	var terrain_id:=soil.basin.get_pixel(0,0).to_rgba32() if flat else map_rid.get_id()
	var key: Array=[flat,terrain_id,soil.basin_span,soil.range_m,layout]
	var ref: WeakRef=_meshes.get(key)
	var result: ArrayMesh=ref.get_ref() as ArrayMesh if ref else null
	if result: return result
	var arrays:=source.surface_get_arrays(0)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:=PackedVector3Array()
	var masks:=PackedVector2Array()
	normals.resize(points.size())
	masks.resize(points.size())
	var e:=0.07
	var constant:=soil.basin.get_pixel(0,0)
	for i in points.size():
		var p:=Vector2(points[i].x,points[i].z)
		var sample:=constant if flat else soil._sample(soil.basin,p/soil.basin_span+Vector2.ONE*0.5)
		points[i].y=soil._decode(sample)
		masks[i]=Vector2(sample.b,sample.a)
		if flat:
			normals[i]=Vector3.UP
		else:
			normals[i]=Vector3(soil.rest_at(p-Vector2(e,0))-soil.rest_at(p+Vector2(e,0)),2.0*e,
				soil.rest_at(p-Vector2(0,e))-soil.rest_at(p+Vector2(0,e))).normalized()
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV2]=masks
	result=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if _meshes.size()>64:
		for old: Array in _meshes.keys():
			if not _meshes[old].get_ref(): _meshes.erase(old)
	_meshes[key]=weakref(result)
	return result
