extends RefCounted
## Light-independent surface properties in patch space. Keep native screen-space lighting.
const Kernel := preload("shaders/appearance.res")
const SIDE := 512
const WATER_SIDE := 384
var land := Texture2DRD.new()
var pond := Texture2DRD.new()
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _set: RID
var _sampler: RID
var _events: RID
var _land: RID
var _pond: RID
var _settings: PackedByteArray
var _last_events := PackedVector4Array()

func _target(size: int) -> RID:
	var fmt:=RDTextureFormat.new()
	fmt.width=size
	fmt.height=size
	fmt.format=RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	fmt.usage_bits=RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	return _rd.texture_create(fmt,RDTextureView.new())

func setup_rt(rd: RenderingDevice, basin: RID, ground: RID, fluid: RID, settings: Vector4) -> void:
	_rd=rd
	_settings=PackedFloat32Array([settings.x,settings.y,settings.z,settings.w]).to_byte_array()
	var state:=RDSamplerState.new()
	state.mag_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	state.min_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler=rd.sampler_create(state)
	_land=_target(SIDE)
	_pond=_target(WATER_SIDE)
	_events=rd.storage_buffer_create(96)
	_shader=rd.shader_create_from_spirv(Kernel.get_spirv(),"Mire surface properties")
	_pipeline=rd.compute_pipeline_create(_shader)
	var bindings: Array[RDUniform]=[]
	var resources: Array[RID]=[basin,ground,fluid,_land,_pond,_events]
	for i in resources.size():
		var u:=RDUniform.new()
		u.binding=i
		if i<3:
			u.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			u.add_id(_sampler)
		else:
			u.uniform_type=RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER if i==5 else RenderingDevice.UNIFORM_TYPE_IMAGE
		u.add_id(resources[i])
		bindings.append(u)
	_set=rd.uniform_set_create(bindings,_shader,0)
	land.texture_rd_rid=_land
	pond.texture_rd_rid=_pond
	update_rt(Rect2i(0,0,SIDE,SIDE),true,PackedVector4Array(),0.0,false)

func update_rt(soil_region: Rect2i, water_changed: bool, rings: PackedVector4Array, clock: float, rings_active: bool) -> void:
	if not soil_region.has_area() and not water_changed: return
	if rings_active and _last_events!=rings:
		var bytes:=rings.to_byte_array()
		_rd.buffer_update(_events,0,bytes.size(),bytes)
		_last_events=rings
	var list:=_rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list,_pipeline)
	_rd.compute_list_bind_uniform_set(list,_set,0)
	if soil_region.has_area():
		_dispatch(list,0,soil_region,clock,rings_active)
	if water_changed:
		_dispatch(list,1,Rect2i(0,0,WATER_SIDE,WATER_SIDE),clock,rings_active)
	_rd.compute_list_end()

func _dispatch(list: int, pass_id: int, rect: Rect2i, clock: float, rings_active: bool) -> void:
	var pc:=PackedInt32Array([pass_id,rect.position.x,rect.position.y,int(rings_active)]).to_byte_array()
	pc.append_array(_settings)
	pc.append_array(PackedFloat32Array([clock,0,0,0]).to_byte_array())
	_rd.compute_list_set_push_constant(list,pc,pc.size())
	_rd.compute_list_dispatch(list,ceili(rect.size.x/8.0),ceili(rect.size.y/8.0),1)

func release_rt() -> void:
	land.texture_rd_rid=RID()
	pond.texture_rd_rid=RID()
	for rid: RID in [_set,_pipeline,_shader,_land,_pond,_sampler,_events]:
		if rid.is_valid(): _rd.free_rid(rid)
