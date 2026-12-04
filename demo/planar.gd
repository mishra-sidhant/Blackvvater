extends SubViewport
## Static scenery reflection. Reproject the last capture and refresh on camera/body motion.
var reflected := Camera3D.new()
var _camera: Camera3D
var _mat: ShaderMaterial
var _last_eye := Vector3(INF,INF,INF)
var _last_forward := Vector3.ZERO
var _last_fov := -1.0
var _elapsed := 1.0
var _level := 0.0
var _capture_width := 768
var _eye_threshold_sq := 0.000016
var _turn_threshold := 0.99999
var _overscan := 1.0

func setup(source: Camera3D, patch: MirePatch3D, daylight: Environment) -> void:
	_camera=source
	_mat=patch.material
	_level=patch.water_level+patch.global_position.y
	if patch.economy_surface:
		_capture_width=576
		_overscan=1.08
		_turn_threshold=cos(deg_to_rad(1.25))
		mesh_lod_threshold=1.6
		screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	size=Vector2i(_capture_width,_capture_width*9/16)
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	world_3d=source.get_viewport().world_3d
	use_hdr_2d=true
	positional_shadow_atlas_size=0
	var env := daylight.duplicate() as Environment
	env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure=1.0
	env.ssr_enabled=false
	reflected.environment=env
	reflected.cull_mask=2
	reflected.near=0.035
	reflected.far=100.0
	add_child(reflected)
	reflected.current=true
	_mat.set_shader_parameter("bank_reflection",get_texture())
	refresh(1.0)

func refresh(dt: float, moving_prop := false) -> bool:
	_elapsed+=dt
	var eye:=_camera.global_position
	var forward:=-_camera.global_basis.z
	if _overscan>1.0:
		# Rotation about a fixed eye reprojects exactly inside the captured frustum.
		# Translation introduces parallax, particularly very close to the waterline.
		var travel:=clampf(absf(eye.y-_level)*0.034,0.007,0.045)
		_eye_threshold_sq=travel*travel
	var cut:=_last_fov!=_camera.fov or (eye-_last_eye).length_squared()>0.36
	if not cut:
		if _elapsed<1.0/12.0 or (not moving_prop and eye.distance_squared_to(_last_eye)<_eye_threshold_sq and forward.dot(_last_forward)>_turn_threshold):
			return false
	_elapsed=0
	_last_fov=_camera.fov
	_last_eye=eye
	_last_forward=forward
	var ratio:=_camera.get_viewport().get_visible_rect().size.aspect()
	size=Vector2i(_capture_width,maxi(1,roundi(_capture_width/maxf(0.1,ratio))))
	eye.y=2.0*_level-eye.y
	forward.y=-forward.y
	reflected.global_position=eye
	reflected.look_at(eye+forward,Vector3.UP)
	reflected.fov=rad_to_deg(2.0*atan(tan(deg_to_rad(_camera.fov)*0.5)*_overscan))
	var projection:=reflected.get_camera_projection()*Projection(reflected.global_transform.affine_inverse())
	_mat.set_shader_parameter("mirror_projection",projection)
	_mat.set_shader_parameter("has_bank_reflection",true)
	render_target_update_mode=SubViewport.UPDATE_ONCE
	return true

func _exit_tree() -> void:
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	if _mat:
		_mat.set_shader_parameter("has_bank_reflection",false)
		_mat.set_shader_parameter("bank_reflection",null)
	_mat=null
	world_3d=null
