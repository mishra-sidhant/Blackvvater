extends RefCounted
## All RenderingDevice operations are ordered on the render thread. Gameplay reads
## the original mud Image immediately and optionally subscribes to delayed water probes.

const Soil := preload("soil.gd")
const Flow := preload("shaders/flow.res")
const Appearance := preload("appearance.gd")
const STEP := 1.0/60.0
var side: int
var dx: float
var datum: float
var bed := PackedFloat32Array()
var _rest_bed := PackedFloat32Array()
var ground_tex := Texture2DRD.new()
var water_tex := Texture2DRD.new()
var running := false
var probes_enabled := false
var probe_image: Image
var probe_revision := 0
var uploads := 0
var ticks := 0
var diagnostics := false
var appearance: Appearance
var _last_rings_active := false
var _clock := 0.0
var _revision := 0
var _quiet := 0
var _impacts := PackedVector4Array()
var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _set: RID
var _atlas: RID
var _staging: RID
var _bath: RID
var _state: RID
var _flux: RID
var _transport: RID
var _momentum: RID
var _surface: RID
var _peak: RID
var _closed := false
var _probing := false

func setup(soil: Soil, n: int, level: float, appearance_source: Texture2D = null, seed: Image = null) -> void:
	side = n
	dx = Soil.SPAN/side
	datum = level
	bed.resize(side*side)
	if soil.basin.get_size()==Vector2i.ONE:
		bed.fill(soil.rest_at(Vector2.ZERO))
	else:
		for y in side:
			for x in side:
				bed[y*side+x] = _mean_bed(soil,x,y)
	_rest_bed=bed.duplicate()
	var seeded_depth := PackedFloat32Array()
	if seed:
		seeded_depth.resize(side*side)
		probe_image = Image.create_empty(side,side,false,Image.FORMAT_RGBAH)
		for z in side:
			for x in side:
				var i := z*side+x
				var point := Vector2(x+0.5,z+0.5)*dx-Vector2.ONE*Soil.SPAN*0.5
				var wet := soil._sample(seed,point/soil.basin_span+Vector2.ONE*0.5).r >= 0.5
				var h := maxf(0.0,datum-bed[i]) if wet else 0.0
				seeded_depth[i] = h
				probe_image.set_pixel(x,z,Color(0,h,0,smoothstep(0.0003,0.003,h)))
		# Non-equilibrium masks may expose water to a dry neighbour at startup.
		wake()
	if appearance_source: appearance=Appearance.new()
	var settings:=Vector4(soil.basin_span,soil.range_m.x,soil.range_m.y,level)
	RenderingServer.call_on_render_thread(_setup_rt.bind(bed.to_byte_array(),appearance_source,settings,seeded_depth))

func _mean_bed(soil: Soil, x: int, y: int) -> float:
	var p := (Vector2(x+0.5,y+0.5)*dx)-Vector2.ONE*Soil.SPAN*0.5
	var d := dx*0.25
	return 0.25*(soil.rest_at(p+Vector2(d,d))+soil.rest_at(p+Vector2(-d,d))
		+soil.rest_at(p+Vector2(d,-d))+soil.rest_at(p-Vector2(d,d)))

func wake() -> void:
	running = true
	_quiet = 0
	_revision += 1

func impulse(p: Vector2, radius: float, speed: float) -> void:
	if _impacts.size()>=64:
		return
	var center := (p+Vector2.ONE*Soil.SPAN*0.5)/dx-Vector2.ONE*0.5
	_impacts.append(Vector4(center.x,center.y,maxf(radius,dx*1.5),clampf(speed,0.0,3.0)))
	wake()

func advance(dt: float, soil: Soil, rings: PackedVector4Array, clock: float, rings_active: bool) -> void:
	var tiles := {}
	var levels := PackedByteArray()
	if not soil.dirty.is_empty():
		for tile: Vector2i in soil.dirty:
			var rect := Rect2i(tile*Soil.TILE,Vector2i.ONE*Soil.TILE)
			var block := soil.relief.get_region(rect)
			tiles[tile] = block.get_data()
			var a := rect.position*side/Soil.SIDE
			var b := rect.end*side/Soil.SIDE
			# Native box-filtered mip levels average 4x4 (or 8x8) soil texels per water column.
			block.generate_mipmaps()
			var level := 2 if side==128 else 3
			var delta := block.get_data().slice(block.get_mipmap_offset(level),block.get_mipmap_offset(level+1)).to_float32_array()
			var k := 0
			for z in range(a.y,b.y):
				for x in range(a.x,b.x):
					var i := z*side+x
					bed[i] = _rest_bed[i]+delta[k]
					k+=2
		levels = bed.to_byte_array()
		uploads += tiles.size()
		soil.dirty.clear()
	var redraw_rings:=appearance!=null and (rings_active or _last_rings_active)
	_last_rings_active=rings_active
	if not running and tiles.is_empty() and not redraw_rings:
		return
	if not running and tiles.is_empty():
		RenderingServer.call_on_render_thread(_redraw_rings_rt.bind(rings,clock,rings_active))
		return
	_clock += clampf(dt,0.0,0.1)
	var steps := mini(6,floori((_clock+0.0000001)/STEP))
	if steps == 0 and tiles.is_empty():
		return
	_clock = maxf(0.0,_clock-steps*STEP)
	var previous_ticks := ticks
	ticks += steps
	var inspect := ticks/30 != previous_ticks/30
	var probe := probes_enabled and ticks/6 != previous_ticks/6
	var impacts := _impacts
	_impacts = PackedVector4Array()
	RenderingServer.call_on_render_thread(_advance_rt.bind(steps,tiles,levels,impacts,inspect,probe,_revision,diagnostics,rings,clock,rings_active))

func _texture(n: int, format: RenderingDevice.DataFormat, bytes: PackedByteArray) -> RID:
	var spec := RDTextureFormat.new()
	spec.width = n
	spec.height = n
	spec.format = format
	spec.usage_bits = (RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT |
		RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT |
		RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT)
	return _rd.texture_create(spec,RDTextureView.new(),[bytes])

func _zero(count: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(count)
	return bytes

func _setup_rt(levels: PackedByteArray, appearance_source: Texture2D, settings: Vector4, seeded_depth: PackedFloat32Array) -> void:
	_rd = RenderingServer.get_rendering_device()
	var bytecode:=Flow.get_spirv()
	if not bytecode.compile_error_compute.is_empty():
		push_error(bytecode.compile_error_compute)
		return
	var floor_data := levels.to_float32_array()
	var state := PackedFloat32Array()
	state.resize(side*side*2)
	var surface := Image.create_empty(side,side,false,Image.FORMAT_RGBAH)
	for i in floor_data.size():
		var h := maxf(0.0,datum-floor_data[i]) if seeded_depth.is_empty() else seeded_depth[i]
		state[i*2] = h
		surface.set_pixel(i%side,i/side,Color(0,h,0,smoothstep(0.0003,0.003,h)))
	_atlas = _texture(Soil.SIDE,RenderingDevice.DATA_FORMAT_R32G32_SFLOAT,_zero(Soil.SIDE*Soil.SIDE*8))
	_staging = _texture(Soil.TILE,RenderingDevice.DATA_FORMAT_R32G32_SFLOAT,_zero(Soil.TILE*Soil.TILE*8))
	_bath = _texture(side,RenderingDevice.DATA_FORMAT_R32_SFLOAT,levels)
	_state = _texture(side,RenderingDevice.DATA_FORMAT_R32G32_SFLOAT,state.to_byte_array())
	_flux = _texture(side,RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT,_zero(side*side*16))
	_transport = _texture(side,RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT,_zero(side*side*16))
	_momentum = _texture(side,RenderingDevice.DATA_FORMAT_R32G32_SFLOAT,_zero(side*side*8))
	_surface = _texture(side,RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,surface.get_data())
	_peak = _rd.storage_buffer_create(4,_zero(4))
	_shader = _rd.shader_create_from_spirv(bytecode,"Mire column flow")
	_pipe = _rd.compute_pipeline_create(_shader)
	var uniforms: Array[RDUniform] = []
	var resources := [_bath,_state,_flux,_transport,_surface,_peak,_momentum]
	for i in resources.size():
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER if i==5 else RenderingDevice.UNIFORM_TYPE_IMAGE
		u.binding = i
		u.add_id(resources[i])
		uniforms.append(u)
	_set = _rd.uniform_set_create(uniforms,_shader,0)
	ground_tex.texture_rd_rid = _atlas
	water_tex.texture_rd_rid = _surface
	if appearance:
		appearance.setup_rt(_rd,RenderingServer.texture_get_rd_texture(appearance_source.get_rid()),_atlas,_surface,settings)

func _dispatch(list: int, pass_id: int, origin: Vector2i, groups: Vector2i, impact: Vector4, measure := false) -> void:
	var pc := PackedInt32Array([pass_id,origin.x,origin.y,int(measure)]).to_byte_array()
	pc.append_array(PackedFloat32Array([STEP,dx,datum,0.0,impact.x,impact.y,impact.z,impact.w]).to_byte_array())
	_rd.compute_list_set_push_constant(list,pc,pc.size())
	_rd.compute_list_dispatch(list,groups.x,groups.y,1)
	_rd.compute_list_add_barrier(list)

func _advance_rt(steps: int, tiles: Dictionary, levels: PackedByteArray, impacts: PackedVector4Array,
		inspect: bool, probe: bool, revision: int, timed: bool,rings: PackedVector4Array,clock: float,rings_active: bool) -> void:
	if _closed or not _pipe.is_valid():
		return
	if timed:
		_rd.capture_timestamp("mire_begin")
	for tile: Vector2i in tiles:
		_rd.texture_update(_staging,0,tiles[tile])
		_rd.texture_copy(_staging,_atlas,Vector3.ZERO,Vector3(tile.x*Soil.TILE,tile.y*Soil.TILE,0),
			Vector3(Soil.TILE,Soil.TILE,1),0,0,0,0)
	if not levels.is_empty():
		_rd.texture_update(_bath,0,levels)
	if inspect:
		_rd.buffer_clear(_peak,0,4)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list,_pipe)
	_rd.compute_list_bind_uniform_set(list,_set,0)
	for event in impacts:
		var radius := ceili(event.z/dx)+1
		var origin := (Vector2i(floori(event.x),floori(event.y))-Vector2i.ONE*radius).max(Vector2i.ZERO)
		var group_count := ceili((radius*2.0+2.0)/8.0)
		_dispatch(list,2,origin,Vector2i.ONE*group_count,event)
	for i in steps:
		_dispatch(list,0,Vector2i.ZERO,Vector2i.ONE*(side/8),Vector4.ZERO)
		_dispatch(list,1,Vector2i.ZERO,Vector2i.ONE*(side/8),Vector4.ZERO,inspect and i==steps-1)
	_rd.compute_list_end()
	if timed:
		_rd.capture_timestamp("mire_end")
	if appearance:
		var changed:=Rect2i()
		for tile: Vector2i in tiles:
			var rect:=Rect2i(tile*Soil.TILE,Vector2i.ONE*Soil.TILE)
			changed=changed.merge(rect) if changed.has_area() else rect
		if changed.has_area(): changed=changed.grow(1).intersection(Rect2i(0,0,Soil.SIDE,Soil.SIDE))
		appearance.update_rt(changed,true,rings,clock,rings_active)
		if timed:
			_rd.capture_timestamp("mire_optics_end")
	if inspect:
		_rd.buffer_get_data_async(_peak,_receive_activity.bind(revision))
	if probe and not _probing:
		_probing = true
		_rd.texture_get_data_async(_surface,0,_receive_probe)

func _redraw_rings_rt(rings: PackedVector4Array, clock: float, rings_active: bool) -> void:
	if not _closed and _pipe.is_valid():
		appearance.update_rt(Rect2i(),true,rings,clock,rings_active)

func _receive_activity(data: PackedByteArray, revision: int) -> void:
	if not _closed and data.size()>=4:
		_check_activity.call_deferred(data.decode_float(0),revision)

func _check_activity(peak: float, revision: int) -> void:
	if revision!=_revision or not running:
		return
	_quiet = _quiet+1 if peak < 0.0018 else 0
	if _quiet>=3:
		running = false
		_clock = 0.0

func _receive_probe(bytes: PackedByteArray) -> void:
	_probing = false
	if not _closed:
		_publish_probe.call_deferred(bytes)

func _publish_probe(bytes: PackedByteArray) -> void:
	if bytes.size()==side*side*8:
		probe_image = Image.create_from_data(side,side,false,Image.FORMAT_RGBAH,bytes)
		probe_revision += 1

## Used only by the validation harness, on the render thread.
func snapshot_rt() -> Dictionary:
	return {"state":_rd.texture_get_data(_state,0).to_float32_array(),
		"soil":_rd.texture_get_data(_atlas,0).to_float32_array(),
		"surface":_rd.texture_get_data(_surface,0),"bed":_rd.texture_get_data(_bath,0).to_float32_array()}

func release_rt() -> void:
	_closed = true
	if appearance: appearance.release_rt()
	ground_tex.texture_rd_rid = RID()
	water_tex.texture_rd_rid = RID()
	for rid: RID in [_set,_pipe,_shader,_peak,_surface,_momentum,_transport,_flux,_state,_bath,_staging,_atlas]:
		if rid.is_valid():
			_rd.free_rid(rid)
