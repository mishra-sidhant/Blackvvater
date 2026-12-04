extends Node3D

const Banks := preload("banks.gd")
const Buoyancy := preload("../addons/mire/buoyancy.gd")
const Log := preload("art/alder_log.glb")
@export var auto_tier := true
@onready var patch: MirePatch3D = $Mire
var camera := Camera3D.new()
var focus := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var distance := 1.0
var mode := 0
var left := true
var held := false
var last_rut := Vector2(INF,INF)
var help := Label.new()
var environment := Environment.new()
var rain := false
var rain_clock := 0.0
var rng := RandomNumberGenerator.new()
var driftwood: RigidBody3D
var mirror := preload("planar.gd").new()
var banks := Banks.new()

func _enter_tree() -> void:
	if auto_tier and RenderingServer.get_video_adapter_type()==RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		var mire:=get_node("Mire") as MirePatch3D
		mire.economy_surface=true
		mire.water_resolution=64

func _ready() -> void:
	rng.seed=18967
	_lighting()
	add_child(banks)
	banks.dress(patch)
	add_child(camera)
	camera.current=true
	camera.near=0.035
	camera.far=100
	view(1)
	add_child(mirror)
	mirror.setup(camera,patch,environment)
	_seed_tracks()
	_help()

func _seed_tracks() -> void:
	for i in 8:
		var z := 2.35-i*0.38
		patch.footprint(Vector2(-0.94-0.14*cos(z*1.3)+(0.095 if i%2==0 else -0.095),z),
			0.18+0.11*sin(z*2.0),i%2==0,555+i*19)

func _lighting() -> void:
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama=preload("art/canopy.hdr")
	var sky := Sky.new()
	sky.radiance_size=Sky.RADIANCE_SIZE_512
	sky.sky_material=sky_material
	environment.background_mode=Environment.BG_SKY
	environment.sky=sky
	environment.sky_rotation.y=0.40
	environment.background_energy_multiplier=0.72
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy=0.66
	environment.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode=Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure=0.94
	environment.fog_enabled=true
	environment.fog_light_color=Color(0.59,0.66,0.58)
	environment.fog_light_energy=0.65
	environment.fog_density=0.009
	environment.fog_sky_affect=0.10
	var world := WorldEnvironment.new()
	world.environment=environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color=Color(1.0,0.897,0.71)
	sun.light_energy=0.76
	sun.shadow_enabled=true
	sun.rotation_degrees=Vector3(-34,-130,0)
	sun.directional_shadow_max_distance=26.0
	sun.shadow_bias=0.035
	add_child(sun)

func view(index: int) -> void:
	var eye: Vector3
	match index:
		2:
			eye=Vector3(0.30,0.43,2.27)
			focus=Vector3(-0.80,0.005,1.12)
			camera.fov=43.0
		3:
			eye=Vector3(2.26,2.95,2.77)
			focus=Vector3(-0.20,0.01,-0.18)
			camera.fov=47.0
		_:
			eye=Vector3(1.73,0.83,2.37)
			focus=Vector3(-0.66,0.03,0.45)
			camera.fov=43.0
	var lens:=CameraAttributesPractical.new()
	lens.dof_blur_far_enabled=true
	lens.dof_blur_far_distance=eye.distance_to(focus)+(0.17 if index==2 else 1.4)
	lens.dof_blur_far_transition=3.2 if index==2 else 8.0
	lens.dof_blur_amount=0.085 if index==2 else 0.055
	camera.attributes=lens
	var delta := eye-focus
	distance=delta.length()
	pitch=asin(delta.y/distance)
	yaw=atan2(delta.x,delta.z)
	position_camera()

func position_camera() -> void:
	camera.position=focus+distance*Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var pos := Vector2(camera.position.x,camera.position.z)
	camera.position.y=maxf(camera.position.y,patch.soil.height_at(pos)+0.12)
	camera.look_at(focus,Vector3.UP)

func pick(screen: Vector2) -> Vector2:
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	# March the visible upper surface along the actual pointer ray, including raised banks.
	var lo := 0.0
	var hi := 0.0
	for k in 160:
		hi += 0.04+hi*0.034
		var p := origin+hi*direction
		var xz := Vector2(p.x,p.z)
		if p.y<=maxf(patch.water_level,patch.soil.height_at(xz)):
			for j in 11:
				var mid := (lo+hi)*0.5
				var hit := origin+mid*direction
				if hit.y>maxf(patch.water_level,patch.soil.height_at(Vector2(hit.x,hit.z))):
					lo=mid
				else:
					hi=mid
			var hit := origin+hi*direction
			var result := Vector2(hit.x,hit.z)
			return result if patch.soil.contains(result,0.10) else Vector2(INF,INF)
		lo=hi
	return Vector2(INF,INF)

func act(screen: Vector2) -> void:
	var at := pick(screen)
	if not at.is_finite():
		return
	match mode:
		0:
			patch.footprint(at,-yaw,left)
			left=not left
		1:
			if not last_rut.is_finite():
				patch.press_contact(at,-yaw,Vector2(0.22,0.32),3300,patch.Soil.Shape.WHEEL,0.7)
				last_rut=at
			else:
				var travel := at-last_rut
				var steps := mini(40,floori(travel.length()/0.082))
				if steps>0:
					var dir := travel.normalized()
					for j in steps:
						last_rut+=dir*0.082
						patch.press_contact(last_rut,atan2(dir.x,-dir.y),Vector2(0.22,0.32),3300,patch.Soil.Shape.WHEEL,0.7)
		2:
			patch.splash(at,0.29,1.4)

func drop_wood(at := Vector2(0.65,0.12)) -> void:
	if is_instance_valid(driftwood):
		driftwood.queue_free()
	patch.enable_collision()
	driftwood=RigidBody3D.new()
	driftwood.mass=5.3
	driftwood.position=Vector3(at.x,0.56,at.y)
	driftwood.rotation=Vector3(0.16,0.58,-0.10)
	driftwood.can_sleep=false
	var model := Log.instantiate() as Node3D
	model.scale=Vector3.ONE*0.19
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		mesh.layers=2
		mesh.material_override=banks.timber_material(false)
	driftwood.add_child(model)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius=0.069
	capsule.height=0.72
	collision.shape=capsule
	collision.rotation.z=PI/2.0
	driftwood.add_child(collision)
	var floats := Buoyancy.new()
	floats.patch=patch
	floats.displacement_m3=0.0095
	floats.draft_m=0.138
	floats.points=PackedVector3Array([Vector3(-0.24,0,-0.035),Vector3(-0.24,0,0.035),
		Vector3(0.24,0,-0.035),Vector3(0.24,0,0.035)])
	driftwood.add_child(floats)
	add_child(driftwood)

func _help() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	hud.add_child(help)
	help.position=Vector2(26,22)
	help.add_theme_font_size_override("font_size",16)
	help.add_theme_constant_override("outline_size",5)
	help.add_theme_color_override("font_outline_color",Color(0.055,0.066,0.052,0.9))
	help.text="BLACKVVATER\n1–3   Cameras     4   Cut the bank     RMB   Orbit     Wheel   Zoom     Arrows   Pan\nF   Boot     T   Drag tyre     S   Splash     B   Drop wood     R   Rain     H   Controls"
	help.visible=false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1,KEY_2,KEY_3: view(event.keycode-KEY_1+1)
			KEY_4: get_tree().change_scene_to_file("res://demo/cut_bank.tscn")
			KEY_F: mode=0
			KEY_T: mode=1
			KEY_S: mode=2
			KEY_H: help.visible=not help.visible
			KEY_R: rain=not rain
			KEY_B: drop_wood()
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			held=event.pressed
			last_rut=Vector2(INF,INF)
			if held: act(event.position)
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			distance=clampf(distance*(0.86 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.16),0.55,10.0)
			position_camera()
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw-=event.relative.x*0.005
			pitch=clampf(pitch+event.relative.y*0.004,0.035,1.43)
			position_camera()
		elif held and mode==1:
			act(event.position)

func _process(dt: float) -> void:
	mirror.refresh(dt,is_instance_valid(driftwood) and driftwood.linear_velocity.length_squared()>0.0004)
	var movement := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	if movement.length_squared()>0.0:
		var dir := Vector2(movement.x*cos(yaw)+movement.y*sin(yaw),-movement.x*sin(yaw)+movement.y*cos(yaw))
		focus.x=clampf(focus.x+dir.x*dt*1.8,-4.1,4.1)
		focus.z=clampf(focus.z+dir.y*dt*1.8,-4.1,4.1)
		position_camera()
	if rain:
		rain_clock+=dt
		if rain_clock>0.07:
			rain_clock=0.0
			patch.splash(Vector2(rng.randf_range(-3,3),rng.randf_range(-4,4)),rng.randf_range(0.12,0.21),0.24)
