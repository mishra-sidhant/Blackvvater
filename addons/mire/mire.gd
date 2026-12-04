class_name MirePatch3D
extends Node3D
## Local XZ in metres. Set exported properties before adding the node to the tree.
## Place the node at unit scale, with Y up. Copy the entire addons/mire directory.

const Soil := preload("soil.gd")
const Water := preload("water.gd")
const Surface := preload("surface.gdshader")
const EconomySurface := preload("economy.gdshader")
const PanoramaSurface := preload("economy_panorama.gdshader")
const SkyProbe := preload("sky_probe.gd")
const BankMesh := preload("bank_mesh.gd")
static var _shared_planes: Dictionary[int, WeakRef] = {}
@export var elevation_map: Texture2D
## Optional starting water footprint in elevation-map UVs. White fills to water_level.
## Black leaves a hollow dry. Only sampled at startup. Water can subsequently cross it.
@export var initial_water_mask: Texture2D
@export_range(10.24,128.0) var landscape_span := 48.0
@export var elevation_range := Vector2(-0.5,1.1)
@export var water_level := 0.0
@export_enum("64:64","128:128") var water_resolution := 128
@export var economy_surface := false
## Use a shared HDR sky filter in outdoor environments lit by a static panorama.
## Disable when local reflection probes or real-time GI should light the patch.
@export var panorama_lighting := true
@export_range(0.0,1.0) var duckweed := 0.62
@export var draw_surroundings := false
@export var ground_collision := false
var soil := Soil.new()
var water := Water.new()
var material := ShaderMaterial.new()
var has_device := false
var _collision_tiles := {}
var _collision_parent: StaticBody3D
var _cpu_texture: ImageTexture
var _probe_users := 0
var _ring_clock := 0.0
var _rings := PackedVector4Array()
var _ring_slot := 0
var _last_ring := -10.0
var _sky_probe: SkyProbe
var _sky_source: Texture2D

func _ready() -> void:
	var base_image: Image
	if elevation_map:
		base_image = elevation_map.get_image()
		if base_image.is_compressed():
			base_image.decompress()
	else:
		base_image = Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
		var value := roundi(clampf((water_level-0.07-elevation_range.x)/(elevation_range.y-elevation_range.x),0,1)*65535)
		base_image.fill(Color8(value>>8,value&255,98,120))
		elevation_map = ImageTexture.create_from_image(base_image)
	soil.configure(base_image,landscape_span,elevation_range,water_level)
	material.shader = EconomySurface if economy_surface else Surface
	material.set_shader_parameter("basin",elevation_map)
	material.set_shader_parameter("breeze",preload("art/breeze.png"))
	material.set_shader_parameter("fronds",preload("art/duckweed.png"))
	# Load only the selected tier's scans. ResourceLoader shares them across patches.
	var scans: Dictionary={"mud_scan":"silt_economy.png","leaf_scan":"litter_economy.png"} if economy_surface else {
		"silt_color":"silt.jpg","litter_color":"litter.jpg","silt_surface":"silt_surface.png","litter_surface":"litter_surface.png"}
	for key: String in scans:
		material.set_shader_parameter(key,load("res://addons/mire/art/"+scans[key]))
	material.set_shader_parameter("basin_span",landscape_span)
	material.set_shader_parameter("elevation",elevation_range)
	material.set_shader_parameter("level",water_level)
	material.set_shader_parameter("isolated_pools",initial_water_mask!=null)
	material.set_shader_parameter("duckweed_cover",duckweed)
	_rings.resize(6)
	_rings.fill(Vector4(0,0,-10,0))
	has_device = RenderingServer.get_rendering_device()!=null
	if has_device:
		var seed: Image
		if initial_water_mask:
			seed = initial_water_mask.get_image()
			if seed.is_compressed(): seed.decompress()
		water.setup(soil,64 if water_resolution==64 else 128,water_level,elevation_map if economy_surface else null,seed)
		material.set_shader_parameter("ground_state",water.ground_tex)
		material.set_shader_parameter("water_state",water.water_tex)
		material.set_shader_parameter("dynamic_fields",true)
		if water.appearance:
			material.set_shader_parameter("land_cache",water.appearance.land)
			material.set_shader_parameter("pond_cache",water.appearance.pond)
	else:
		_cpu_texture = ImageTexture.create_from_image(soil.relief)
		material.set_shader_parameter("ground_state",_cpu_texture)
		material.set_shader_parameter("soil_only",true)
	var start_distance := 0.0
	var mesh_levels := [Vector2i(64,12),Vector2i(32,32),Vector2i(16,0)] if economy_surface else [Vector2i(384,12),Vector2i(128,32),Vector2i(40,0)]
	for spec: Vector2i in mesh_levels:
		var mesh: Mesh=_plane(spec.x)
		if economy_surface: mesh=BankMesh.bake(mesh,soil,elevation_map.get_rid(),spec.x)
		var instance := _add_mesh(mesh,"Soil %d"%spec.x)
		instance.visibility_range_begin=start_distance
		instance.visibility_range_end=spec.y
		start_distance=spec.y
	if draw_surroundings and landscape_span>Soil.SPAN+0.01:
		var apron:=_apron()
		if economy_surface: apron=BankMesh.bake(apron,soil,elevation_map.get_rid(),0)
		var banks:=_add_mesh(apron,"Banks")
		if economy_surface: banks.set_instance_shader_parameter("mire_interior",false)
	if ground_collision:
		enable_collision()
	# A never-disturbed patch has no physics callback.
	set_physics_process(water.running)
	if economy_surface and panorama_lighting and has_device:
		refresh_environment.call_deferred()

## Call after replacing/rotating the world sky or changing its illumination.
## Pass an environment for a camera override. A null argument selects the world.
func refresh_environment(environment: Environment = null) -> void:
	if not is_inside_tree() or not economy_surface or not has_device: return
	if not environment:
		var camera:=get_viewport().get_camera_3d()
		if camera: environment=camera.environment
	if not environment: environment=get_world_3d().environment
	if not environment: environment=get_world_3d().fallback_environment
	var source: Texture2D
	var sky_energy:=0.0
	if panorama_lighting and environment and environment.sky and environment.sky.sky_material is PanoramaSkyMaterial:
		var ambient_sky:=environment.ambient_light_source==Environment.AMBIENT_SOURCE_SKY or (environment.ambient_light_source==Environment.AMBIENT_SOURCE_BG and environment.background_mode==Environment.BG_SKY)
		var reflected_sky:=environment.reflected_light_source==Environment.REFLECTION_SOURCE_SKY or (environment.reflected_light_source==Environment.REFLECTION_SOURCE_BG and environment.background_mode==Environment.BG_SKY)
		if ambient_sky and reflected_sky and environment.ambient_light_sky_contribution>=0.999 and not environment.sdfgi_enabled and not environment.ssil_enabled and not environment.ssr_enabled and not ProjectSettings.get_setting("rendering/lights_and_shadows/use_physical_light_units",false):
			var sky_mat:=environment.sky.sky_material as PanoramaSkyMaterial
			source=sky_mat.panorama
			sky_energy=sky_mat.energy_multiplier*environment.background_energy_multiplier
	if source!=_sky_source:
		if _sky_probe:
			material.set_shader_parameter("mire_sky",null)
			_sky_probe.release()
			_sky_probe=null
		_sky_source=source
		var values: Dictionary={}
		for prop in material.shader.get_shader_uniform_list():
			var value=material.get_shader_parameter(prop.name)
			if value!=null: values[prop.name]=value
		material.shader=PanoramaSurface if source else EconomySurface
		for key in values: material.set_shader_parameter(key,values[key])
		if source:
			_sky_probe=SkyProbe.acquire(source) as SkyProbe
			material.set_shader_parameter("mire_sky",_sky_probe.texture)
	if _sky_probe:
		material.set_shader_parameter("mire_sky_orientation",Basis.from_euler(environment.sky_rotation).inverse())
		material.set_shader_parameter("mire_sky_energy",Vector2(sky_energy*environment.ambient_light_energy,sky_energy))

static func _plane(divisions: int) -> PlaneMesh:
	var cached: WeakRef = _shared_planes.get(divisions)
	var plane: PlaneMesh = cached.get_ref() as PlaneMesh if cached else null
	if not plane:
		plane=PlaneMesh.new()
		plane.size=Vector2.ONE*Soil.SPAN
		plane.subdivide_width=divisions-1
		plane.subdivide_depth=divisions-1
		_shared_planes[divisions]=weakref(plane)
	return plane

func _add_mesh(mesh: Mesh, label: String) -> MeshInstance3D:
	var surface := MeshInstance3D.new()
	surface.name = label
	surface.mesh = mesh
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bounds := mesh.get_aabb()
	bounds.position.y = minf(elevation_range.x,water_level)-0.5
	bounds.size.y = maxf(elevation_range.y,water_level)-bounds.position.y+0.5
	surface.custom_aabb = bounds
	surface.layers = 1
	add_child(surface)
	return surface

func _apron() -> ArrayMesh:
	var segments := 64 if economy_surface else 256
	var rings := 12 if economy_surface else 25
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var corners := [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]
	for ring in rings+1:
		var t := ring/float(rings)
		var distance := lerpf(Soil.SPAN,landscape_span,t*(0.12+0.88*t))*0.5
		for side in 4:
			for k in segments:
				var p: Vector2 = corners[side].lerp(corners[(side+1)%4],k/float(segments))*distance
				vertices.append(Vector3(p.x,0,p.y))
				if ring>0:
					var a := ring*4*segments+side*segments+k
					var b := ring*4*segments+(side*segments+k+1)%(4*segments)
					indices.append_array(PackedInt32Array([a,b,b-4*segments,a,b-4*segments,a-4*segments]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

## Heading zero points toward local -Z. Load is normal force in newtons.
func press_contact(p: Vector2, heading: float, size_m: Vector2, load_n: float, shape := Soil.Shape.PAD, slip := 0.0, disturb_water := true) -> bool:
	if not soil.press(p,heading,size_m,load_n,shape,slip):
		return false
	if has_device:
		water.wake()
		if disturb_water and soil.height_at(p)<water_level+0.016:
			water.impulse(p,maxf(size_m.x,size_m.y)*0.77,clampf(soil.last_cut_m3*520.0+absf(slip)*0.25,0.08,1.3))
			_ring(p,0.65)
	set_physics_process(true)
	return true

func footprint(p: Vector2, heading := 0.0, left := true, load_n := 790.0) -> bool:
	return press_contact(p,heading,Vector2(0.135,0.30),load_n,Soil.Shape.BOOT_LEFT if left else Soil.Shape.BOOT_RIGHT)

func splash(p: Vector2, radius_m := 0.23, speed_m_s := 1.0) -> bool:
	if not has_device or not soil.contains(p) or not is_finite(radius_m) or not is_finite(speed_m_s) or radius_m<=0.0 or speed_m_s<=0.0:
		return false
	water.impulse(p,clampf(radius_m,0.05,1.6),speed_m_s)
	_ring(p,clampf(speed_m_s,0.18,1.5))
	set_physics_process(true)
	return true

func request_water_probes(enable: bool) -> void:
	_probe_users = maxi(0,_probe_users+(1 if enable else -1))
	water.probes_enabled = _probe_users>0

func _ring(p: Vector2, strength: float) -> void:
	_rings[_ring_slot]=Vector4(p.x,p.y,_ring_clock,strength)
	_ring_slot=(_ring_slot+1)%_rings.size()
	_last_ring=_ring_clock
	material.set_shader_parameter("micro_rings",_rings)
	material.set_shader_parameter("rings_active",true)

func sample_surface(p: Vector2) -> Dictionary:
	if not soil.contains(p):
		return {}
	var state := soil.state_at(p)
	var bed := soil.rest_at(p)+state.r
	var surface := water_level
	if water.probe_image:
		var sampled := soil._sample(water.probe_image,p/Soil.SPAN+Vector2.ONE*0.5)
		surface = water_level+sampled.r/maxf(sampled.a,0.0001) if sampled.a>0.0001 else minf(bed,water_level)
	var wet := 1.0-smoothstep(water_level,water_level+0.18,bed)
	var depth:=maxf(0,surface-bed)
	if initial_water_mask:
		wet*=lerpf(0.27,1.0,maxf(smoothstep(0.0005,0.012,depth),state.g*0.78))
	return {"height":bed,"normal":soil.normal_at(p),"water_height":surface,"depth":depth,"wetness":wet,
		"compaction":state.g,"traction":lerpf(0.78,0.23,wet)+0.10*state.g,"water_revision":water.probe_revision}

func _physics_process(dt: float) -> void:
	advance(dt)
	if not water.running and soil.dirty.is_empty() and _ring_clock-_last_ring>=2.2:
		set_physics_process(false)

func advance(dt: float) -> void:
	if _ring_clock-_last_ring<2.2:
		_ring_clock+=clampf(dt,0.0,0.1)
		material.set_shader_parameter("ring_clock",_ring_clock)
		if _ring_clock-_last_ring>=2.2:
			material.set_shader_parameter("rings_active",false)
	if _collision_parent and not soil.dirty.is_empty():
		var changed := {}
		for tile: Vector2i in soil.dirty:
			# A physics tile spans four upload tiles. Include touching neighbours for shared vertices.
			var low := (tile*Soil.TILE-Vector2i.ONE).max(Vector2i.ZERO)/128
			var high := ((tile+Vector2i.ONE)*Soil.TILE/128).min(Vector2i(3,3))
			for z in range(low.y,high.y+1):
				for x in range(low.x,high.x+1):
					changed[Vector2i(x,z)] = true
		for tile: Vector2i in changed:
			_refresh_collision(tile)
	if has_device:
		water.advance(dt,soil,_rings,_ring_clock,_ring_clock-_last_ring<2.2)
	elif not soil.dirty.is_empty():
		_cpu_texture.update(soil.relief)
		soil.dirty.clear()

func enable_collision() -> void:
	if _collision_parent:
		return
	_collision_parent = StaticBody3D.new()
	_collision_parent.name = "Mud collision"
	add_child(_collision_parent)
	for z in 4:
		for x in 4:
			var tile := Vector2i(x,z)
			var shape := HeightMapShape3D.new()
			shape.map_width = 33
			shape.map_depth = 33
			var collider := CollisionShape3D.new()
			collider.shape = shape
			collider.scale = Vector3.ONE*(Soil.SPAN/128.0)
			collider.position = Vector3((x-1.5)*Soil.SPAN/4.0,0,(z-1.5)*Soil.SPAN/4.0)
			_collision_parent.add_child(collider)
			_collision_tiles[tile] = shape
			_refresh_collision(tile)

func _refresh_collision(tile: Vector2i) -> void:
	var heights := PackedFloat32Array()
	heights.resize(33*33)
	var cell := Soil.SPAN/128.0
	for z in 33:
		for x in 33:
			var p := Vector2(tile*32+Vector2i(x,z))*cell-Vector2.ONE*Soil.SPAN*0.5
			heights[z*33+x] = soil.height_at(p)/cell
	_collision_tiles[tile].map_data = heights

func _exit_tree() -> void:
	if has_device:
		if _sky_probe:
			material.set_shader_parameter("mire_sky",null)
			_sky_probe.release()
			_sky_probe=null
		material.set_shader_parameter("dynamic_fields",false)
		material.set_shader_parameter("ground_state",null)
		material.set_shader_parameter("water_state",null)
		if water.appearance:
			material.set_shader_parameter("land_cache",null)
			material.set_shader_parameter("pond_cache",null)
		RenderingServer.call_on_render_thread(water.release_rt)
		RenderingServer.force_sync()
