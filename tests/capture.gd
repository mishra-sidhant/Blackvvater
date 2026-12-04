extends SceneTree

var demo
var out := ""
var film := false
var economy := false
var frame_index := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	out=ProjectSettings.globalize_path("res://.godot/captures")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
		if arg=="--film": film=true
		if arg=="--economy": economy=true
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	demo=preload("res://demo/blackwater.tscn").instantiate()
	demo.auto_tier=false
	if economy:
		demo.get_node("Mire").economy_surface=true
		demo.get_node("Mire").water_resolution=64
	root.add_child(demo)
	if not demo.patch.has_device:
		push_error("Capture requires a real RenderingDevice")
		quit(2)
		return
	demo.set_process(false)
	demo.patch.set_physics_process(false)
	for i in 48: await tick()
	if film:
		for f in 312:
			if f==0: demo.view(1)
			if f==95: demo.view(2)
			if f==172:
				demo.view(3)
				demo.focus=Vector3(-0.77,0.02,1.0)
				demo.distance=2.75
				demo.pitch=0.87
			if f==246:
				demo.view(3)
				demo.focus=Vector3(0.15,0,-0.10)
				demo.distance=3.4
				demo.pitch=0.69
			if f<95: demo.yaw+=0.00065
			elif f<246: demo.yaw+=0.0005
			else: demo.yaw-=0.00075
			demo.position_camera()
			if f==16 or f==52: demo.patch.splash(Vector2(0.34,-0.08),0.25,1.2)
			if f==119: demo.patch.footprint(Vector2(-0.64,1.12),-0.42,true,980)
			if f==148: demo.patch.footprint(Vector2(-0.43,0.87),-0.52,false,890)
			if f>=183 and f<230:
				var dist: float=(f-183)/46.0
				var at:=Vector2(-1.20+0.90*dist,1.91-1.34*dist)
				demo.patch.press_contact(at,0.59,Vector2(0.22,0.32),3150,demo.patch.Soil.Shape.WHEEL,0.72)
			if f==260: demo.drop_wood()
			demo.patch.set_physics_process(false)
			await tick()
			await tick()
			if root.get_texture().get_image().save_jpg(out.path_join("%04d.jpg"%f),0.94)!=OK:
				quit(2)
				return
	else:
		for index in [1,2,3]:
			demo.view(index)
			for i in 20: await tick()
			if root.get_texture().get_image().save_png(out.path_join("view-%d.png"%index))!=OK:
				quit(2)
				return
	print("CAPTURE_COMPLETE ",out)
	demo.queue_free()
	await process_frame
	await process_frame
	RenderingServer.force_sync()
	quit()

func tick() -> void:
	demo.mirror.refresh(1.0/60.0,is_instance_valid(demo.driftwood))
	demo.patch.advance(1.0/60.0)
	await process_frame
	await RenderingServer.frame_post_draw
