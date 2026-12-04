class_name MireBuoyancy3D
extends Node3D
## Add beneath a RigidBody3D. Probe points are in body-local metres.
@export var patch: MirePatch3D
@export var points := PackedVector3Array([Vector3(-0.24,0,0),Vector3(0.24,0,0)])
@export_range(0.0001,5.0) var displacement_m3 := 0.014
@export_range(0.015,2.0) var draft_m := 0.13
@export_range(0.0,12.0) var drag := 2.7
@export var entry_splash := true
var _body: RigidBody3D
var _wet := PackedFloat32Array()

func _ready() -> void:
	_body = get_parent() as RigidBody3D
	_wet.resize(points.size())
	if patch and _body and not points.is_empty():
		patch.request_water_probes(true)
	else:
		set_physics_process(false)

func _physics_process(dt: float) -> void:
	if not is_instance_valid(patch) or _body.sleeping:
		return
	var up := patch.global_basis.y.normalized()
	var volume := displacement_m3/points.size()
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	for i in points.size():
		var arm := _body.global_basis*points[i]
		var local := patch.to_local(_body.global_position+arm)
		var p := Vector2(local.x,local.z)
		var sample := patch.sample_surface(p)
		if sample.is_empty():
			_wet[i] = 0
			continue
		var wet := clampf((sample.water_height-local.y)/draft_m+0.5,0,1)*smoothstep(0.0,draft_m*0.5,sample.depth)
		var velocity := _body.linear_velocity+_body.angular_velocity.cross(arm)
		if entry_splash and wet>0.04 and _wet[i]<0.04 and velocity.dot(up)<-0.13:
			patch.splash(p,maxf(draft_m*1.3,0.16),minf(-velocity.dot(up)*0.7,1.8))
		_wet[i] = wet
		var force := up*1000.0*gravity*volume*wet
		# Cap drag impulse at the velocity change needed to stop this share of mass.
		var damping := minf(drag*(1.0+velocity.length())*wet,0.8/maxf(dt,0.0001))
		force -= velocity*(_body.mass/points.size())*damping
		_body.apply_force(force,arm)

func _exit_tree() -> void:
	if is_instance_valid(patch) and _body and not points.is_empty():
		patch.request_water_probes(false)
