extends SceneTree

var failed := false
func _initialize() -> void: call_deferred("_run")
func check(ok: bool, label: String) -> void:
	if not ok:
		failed=true
		push_error(label)

func _run() -> void:
	root.size=Vector2i(960,540)
	var force_economy:=OS.get_cmdline_user_args().has("--economy")
	var scene:=preload("res://demo/blackwater_economy.tscn") if force_economy else preload("res://demo/blackwater.tscn")
	var demo=scene.instantiate()
	root.add_child(demo)
	for i in 18: await physics_frame
	var patch: MirePatch3D=demo.patch
	if force_economy or RenderingServer.get_video_adapter_type()==RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		check(patch.economy_surface and patch.water.side==64 and patch.material.shader==patch.PanoramaSurface,"playable economy scene uses the outdoor shader and 64² solver")
		print("PLAYABLE_ECONOMY grid=",patch.water.side," sky_probe=",patch.material.shader==patch.PanoramaSurface)
	demo.view(2)
	var p:=Vector2(-0.63,1.15)
	var point:=Vector3(p.x,maxf(patch.soil.height_at(p),patch.water_level),p.y)
	var screen: Vector2=demo.camera.unproject_position(point)
	var hit: Vector2=demo.pick(screen)
	check(hit.distance_to(p)<0.025,"camera selection finds the displayed shore")
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=screen
	event.pressed=true
	var toggle: bool=demo.left
	demo._unhandled_input(event)
	check(toggle!=demo.left and patch.soil.state_at(hit).r<0,"normal left click produces a boot contact")
	demo.drop_wood()
	var last_y:=INF
	var max_tail_motion:=0.0
	for i in 390:
		await physics_frame
		if i>340: max_tail_motion=maxf(max_tail_motion,absf(demo.driftwood.position.y-last_y))
		last_y=demo.driftwood.position.y
	var pos: Vector3=demo.driftwood.position
	var surface:=patch.sample_surface(Vector2(pos.x,pos.z))
	print("BUOY position=",pos," depth=",surface.depth," clearance=",pos.y-surface.height," velocity=",demo.driftwood.linear_velocity.length(),
		" final_step_dy=",max_tail_motion," probes=",patch.water.probe_revision)
	check(absf(pos.y-surface.water_height)<0.060 and pos.y-surface.height>0.06 and max_tail_motion<0.002,"wood settles afloat clear of the bed")
	var body:=RigidBody3D.new()
	body.mass=85
	var at:=Vector2(-2.1,1.65)
	var initial:=patch.soil.height_at(at)
	body.position=Vector3(at.x,initial+0.20,at.y)
	body.lock_rotation=true
	var collider:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(0.14,0.10,0.23)
	collider.shape=shape
	body.add_child(collider)
	var foot:=preload("res://addons/mire/ground_contact.gd").new()
	foot.patch=patch
	foot.size_m=Vector2(0.14,0.23)
	foot.shape=patch.Soil.Shape.PAD
	foot.position.y=-0.05
	body.add_child(foot)
	demo.add_child(body)
	for i in 160: await physics_frame
	var bed:=patch.soil.height_at(Vector2(body.position.x,body.position.z))
	print("CONTACT_BODY sink_m=",initial-bed," collider_clearance_m=",body.position.y-0.05-bed)
	check(initial-bed>0.006 and absf(body.position.y-0.05-bed)<0.060,"rigid-body probe loads and contacts the real height map")
	demo.queue_free()
	await process_frame
	await process_frame
	RenderingServer.force_sync()
	print("GAMEPLAY_PASS" if not failed else "GAMEPLAY_FAIL")
	quit(1 if failed else 0)
