extends RefCounted
## One roughness-filtered HDR cubemap per distinct panorama, shared across patches.
const Filter := preload("shaders/sky_filter.res")
const SIDE := 256
const LAST_LEVEL := 5
static var _active := {}
var texture := TextureCubemapRD.new()
var _source: Texture2D
var _users := 0
var _cube: RID

static func acquire(source: Texture2D) -> RefCounted:
	var key:=source.get_instance_id()
	var probe: RefCounted=_active.get(key)
	if not probe:
		probe=new()
		probe._source=source
		_active[key]=probe
		RenderingServer.call_on_render_thread(probe._bake_rt)
	probe._users+=1
	return probe

func release() -> void:
	_users-=1
	if _users==0:
		_active.erase(_source.get_instance_id())
		RenderingServer.call_on_render_thread(_release_rt)

func _release_rt() -> void:
	texture.texture_rd_rid=RID()
	if _cube.is_valid():
		RenderingServer.get_rendering_device().free_rid(_cube)

func _bake_rt() -> void:
	var rd:=RenderingServer.get_rendering_device()
	var fmt:=RDTextureFormat.new()
	fmt.texture_type=RenderingDevice.TEXTURE_TYPE_CUBE
	fmt.format=RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	fmt.width=SIDE
	fmt.height=SIDE
	fmt.array_layers=6
	fmt.mipmaps=LAST_LEVEL+1
	fmt.usage_bits=RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	_cube=rd.texture_create(fmt,RDTextureView.new())
	var shader:=rd.shader_create_from_spirv(Filter.get_spirv(),"Mire sky prefilter")
	var pipeline:=rd.compute_pipeline_create(shader)
	var sampler_state:=RDSamplerState.new()
	sampler_state.min_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler_state.mag_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler_state.mip_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler_state.repeat_u=RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	var sampler:=rd.sampler_create(sampler_state)
	var source:=RDUniform.new()
	source.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	source.binding=0
	source.add_id(sampler)
	source.add_id(RenderingServer.texture_get_rd_texture(_source.get_rid(),true))
	var sets: Array[RID]=[]
	var faces: Array[RID]=[]
	for mip in LAST_LEVEL+1:
		for face in 6:
			var view:=rd.texture_create_shared_from_slice(RDTextureView.new(),_cube,face,mip)
			var dst:=RDUniform.new()
			dst.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE
			dst.binding=1
			dst.add_id(view)
			sets.append(rd.uniform_set_create([source,dst],shader,0))
			faces.append(view)
	var list:=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,pipeline)
	for mip in LAST_LEVEL+1:
		var groups:=ceili((SIDE>>mip)/8.0)
		for face in 6:
			rd.compute_list_bind_uniform_set(list,sets[mip*6+face],0)
			var pc:=PackedInt32Array([face,mip,LAST_LEVEL,128]).to_byte_array()
			rd.compute_list_set_push_constant(list,pc,pc.size())
			rd.compute_list_dispatch(list,groups,groups,1)
	rd.compute_list_end()
	texture.texture_rd_rid=_cube
	for rid in sets: rd.free_rid(rid)
	for rid in faces: rd.free_rid(rid)
	for rid: RID in [pipeline,shader,sampler]: rd.free_rid(rid)
