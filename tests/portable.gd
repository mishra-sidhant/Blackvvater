extends SceneTree
## This file can be copied into a new project with only the extracted runtime.

const Scene := preload("res://addons/mire/mire.tscn")
var failed := false

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failed=true
		push_error(label)

func _run() -> void:
	var a: MirePatch3D=Scene.instantiate()
	a.economy_surface=true
	a.water_resolution=64
	a.landscape_span=10.24
	a.water_level=1.25
	a.elevation_range=Vector2(0.75,2.35)
	a.position=Vector3(9,1,-4)
	a.rotation.y=0.74
	root.add_child(a)
	check(a.has_device and not a.is_physics_processing(),"Default intact pool sleeps")
	var b: MirePatch3D=Scene.instantiate()
	b.economy_surface=true
	b.water_resolution=64
	b.water_level=a.water_level
	b.elevation_range=a.elevation_range
	# Both halves are 7 cm below the water line. Only the left half receives water at startup.
	b.landscape_span=10.24
	var mask:=Image.create_empty(2,1,false,Image.FORMAT_L8)
	mask.set_pixel(0,0,Color.WHITE)
	mask.set_pixel(1,0,Color.BLACK)
	b.initial_water_mask=ImageTexture.create_from_image(mask)
	root.add_child(b)
	check(a.get_child(0).mesh==b.get_child(0).mesh,"Patches on matching terrain share the rest mesh")
	var p:=Vector2(0.24,0.08)
	var local:=a.to_local(a.to_global(Vector3(p.x,0,p.y)))
	var before:=a.sample_surface(Vector2(local.x,local.z))
	check(b.sample_surface(p).depth==0.0 and b.sample_surface(-p).depth>0.06,"Mask must initialize gameplay depth on both sides")
	b.request_water_probes(true)
	check(a.footprint(p,0.4),"Contact accepted on transformed patch")
	check(b.soil.state_at(p).r==0.0,"Two patches keep independent ground")
	for i in 100: await physics_frame
	var after:=a.sample_surface(p)
	check(before.height-after.height>0.023,"Pressure deforms translated and yawed patch")
	a.queue_free()
	for i in 50: await physics_frame
	check(b.water.probe_revision>0 and b.sample_surface(p).depth>0.015,"Seeded water flows across its former mask boundary")
	print("PORTABLE_", "FAIL" if failed else "PASS"," sink_m=",before.height-after.height," wetting_m=",b.sample_surface(p).depth)
	b.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
