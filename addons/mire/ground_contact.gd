class_name MireGroundContact3D
extends Node3D
## Place at a tyre tread or sole beneath a RigidBody3D. The real height-map
## collider supplies normal support. This probe supplies soil yield and adhesion.
@export var patch: MirePatch3D
@export var size_m := Vector2(0.18,0.30)
@export_enum("Left boot","Right boot","Wheel","Pad") var shape := 2
@export_range(0.01,1.0) var load_fraction := 1.0
var _body: RigidBody3D
var _last := Vector2(INF,INF)
var _peak := 0.0
var _load := 0.0
var _seal := 0.0

func _ready() -> void:
	_body=get_parent() as RigidBody3D
	if not _body or not patch:
		set_physics_process(false)
		return
	patch.enable_collision()

func _physics_process(dt: float) -> void:
	if not is_instance_valid(patch) or _body.sleeping: return
	var local:=patch.to_local(global_position)
	var at:=Vector2(local.x,local.z)
	var sample:=patch.sample_surface(at)
	if sample.is_empty():
		_seal=0
		_last=Vector2(INF,INF)
		return
	var clearance: float=local.y-sample.height
	var normal: Vector3=(patch.global_basis*sample.normal).normalized()
	var arm:=global_position-_body.global_position
	var velocity:=_body.linear_velocity+_body.angular_velocity.cross(arm)
	var lift:=velocity.dot(normal)
	var supported:=1.0-smoothstep(0.008,0.037,clearance)
	var gravity: float=ProjectSettings.get_setting("physics/3d/default_gravity")
	var weight:=_body.mass*gravity*load_fraction
	_load=lerpf(_load,weight*supported*(1.0+clampf(-lift*0.25,0.0,1.0)),1.0-exp(-dt*20.0))
	if clearance>0.065:
		_last=Vector2(INF,INF)
		_peak=0
	var tangent:=velocity-normal*lift
	var moved:=not _last.is_finite() or at.distance_squared_to(_last)>pow(size_m.x*0.26,2)
	if supported>0.25 and _load>weight*0.12 and (moved or _load>_peak+weight*0.14):
		var axis:=patch.global_basis.inverse()*(-global_basis.z)
		patch.press_contact(at,atan2(axis.x,-axis.z),size_m,_load,shape,minf(tangent.length(),1.0))
		_peak=_load
		_last=at
	var dampness:=1.0-smoothstep(0.0,0.14,sample.height-patch.water_level)
	if patch.initial_water_mask: dampness=sample.wetness
	_seal=maxf(_seal*exp(-dt*9.0),supported*dampness)
	if clearance>0.08: _seal=0
	var shear_force: Vector3=-tangent.limit_length(0.75)*_load*(0.38+0.45*dampness)
	var suction:=minf(weight*0.42,weight*maxf(lift,0.0)*1.8)*_seal
	_body.apply_force(shear_force-normal*suction,arm)
