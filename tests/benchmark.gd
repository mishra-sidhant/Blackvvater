extends SceneTree
## Run one mode per launch. Identical camera, dressing, geometry, initial ruts and resolution.
var demo
var mode := "active"
var samples := 900
var size := 1920
var grid := 128
var economy := false
var engine_lighting := false
var capture_path := ""
var frames_out := ""
var camera_view := 1
var gpu_steps := PackedFloat64Array()
var gpu_optics := PackedFloat64Array()
var last_stamp := -1
var stamp_recording := false
var frame_times := PackedFloat64Array()
var viewport_times := PackedFloat64Array()
var cpu_times := PackedFloat64Array()
var contact_times := PackedFloat64Array()
var mirror_refreshes := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): mode=arg.trim_prefix("--mode=")
		if arg.begins_with("--samples="): samples=int(arg.trim_prefix("--samples="))
		if arg.begins_with("--width="): size=int(arg.trim_prefix("--width="))
		if arg.begins_with("--grid="): grid=int(arg.trim_prefix("--grid="))
		if arg=="--economy": economy=true
		if arg=="--engine-light": engine_lighting=true
		if arg.begins_with("--capture="): capture_path=arg.trim_prefix("--capture=")
		if arg.begins_with("--frames-out="): frames_out=arg.trim_prefix("--frames-out=")
		if arg.begins_with("--view="): camera_view=int(arg.trim_prefix("--view="))
	if mode not in ["terrain","terrain_probe","plain","core","frozen","active"] or samples<60:
		quit(2)
		return
	if not frames_out.is_empty() and DirAccess.make_dir_recursive_absolute(frames_out)!=OK:
		push_error("Could not create capture directory "+frames_out)
		quit(2)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(96,54)
	var view:=SubViewport.new()
	view.size=Vector2i(size,roundi(size*9.0/16))
	view.own_world_3d=true
	view.use_taa=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	demo=preload("res://demo/blackwater.tscn").instantiate()
	demo.auto_tier=false
	demo.get_node("Mire").water_resolution=grid
	demo.get_node("Mire").economy_surface=economy
	demo.get_node("Mire").panorama_lighting=not engine_lighting
	view.add_child(demo)
	if camera_view!=1: demo.view(camera_view)
	if not demo.patch.has_device:
		quit(2)
		return
	demo.set_process(false)
	demo.patch.set_physics_process(false)
	for i in 90:
		demo.patch.advance(1.0/60.0)
		await draw()
	if mode in ["plain","terrain","terrain_probe"]:
		var material: ShaderMaterial=demo.patch.material.duplicate()
		if mode=="terrain_probe" and demo.patch.material.shader!=demo.patch.PanoramaSurface:
			push_error("The matched-lighting reference requires a filtered sky")
			quit(2)
			return
		material.shader=preload("res://tests/simple_probe.gdshader") if mode=="terrain_probe" else preload("res://tests/simple.gdshader")
		for key in ["basin","ground_state","water_state","silt_color","basin_span","level","elevation","dynamic_fields","mire_sky","mire_sky_energy","mire_sky_orientation"]:
			material.set_shader_parameter(key,demo.patch.material.get_shader_parameter(key))
		material.set_shader_parameter("silt_color",preload("res://addons/mire/art/silt.jpg"))
		for mesh in demo.patch.get_children():
			if mesh is MeshInstance3D: mesh.material_override=material
		if mode in ["terrain","terrain_probe"]:
			material.set_shader_parameter("dynamic_fields",false)
			# A conventional static 10.24 m terrain tile with 16 cm vertex spacing.
			var terrain:=PlaneMesh.new()
			terrain.size=Vector2.ONE*demo.patch.Soil.SPAN
			terrain.subdivide_width=63
			terrain.subdivide_depth=63
			for mesh in demo.patch.get_children():
				if mesh is MeshInstance3D and mesh.visibility_range_end==12:
					mesh.mesh=terrain
	if mode in ["core","plain","terrain","terrain_probe"]:
		demo.patch.material.set_shader_parameter("has_bank_reflection",false)
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),true)
	demo.patch.water.diagnostics=(mode in ["active","core"])
	for i in 90: await draw()
	var start_yaw: float=demo.yaw
	var start_uploads: int=demo.patch.water.uploads
	var initial_image:=view.get_texture().get_image()
	var last:=Time.get_ticks_usec()
	stamp_recording=true
	for f in samples:
		demo.yaw=start_yaw+0.055*sin(TAU*f/600.0)
		demo.position_camera()
		var reflected: bool=mode in ["active","frozen"] and demo.mirror.refresh(1.0/60.0)
		var begin:=Time.get_ticks_usec()
		if mode in ["active","core"]:
			var contact := f%20==0
			if contact:
				var k := f/20
				var p:=Vector2(-1.7+0.19*(k%18),2.8-0.29*((k/18)%17))
				demo.patch.footprint(p,0.48,k%2==0,820.0)
			if f%30==0: demo.patch.splash(Vector2(0.46,0.02),0.27,1.10)
			demo.patch.set_physics_process(false)
			demo.patch.advance(1.0/60.0)
			var elapsed:=(Time.get_ticks_usec()-begin)*0.001
			cpu_times.append(elapsed)
			if contact: contact_times.append(elapsed)
		await draw()
		var now:=Time.get_ticks_usec()
		frame_times.append((now-last)*0.001)
		last=now
		viewport_times.append(RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()))
		if reflected: mirror_refreshes+=1
		if mode in ["active","core"]:
			RenderingServer.call_on_render_thread(_timestamps)
		if not frames_out.is_empty() and f%2==0:
			if view.get_texture().get_image().save_jpg(frames_out.path_join("%04d.jpg"%(f/2)),0.96)!=OK:
				push_error("Could not record frame in "+frames_out)
				quit(2)
				return
	RenderingServer.force_sync()
	stamp_recording=false
	var final_image:=view.get_texture().get_image()
	if initial_image.get_data()==final_image.get_data() or initial_image.get_size()!=view.size:
		push_error("Benchmark did not render changing full-resolution frames")
		quit(2)
		return
	if not capture_path.is_empty() and final_image.save_png(capture_path)!=OK:
		push_error("Could not save the timed view to "+capture_path)
		quit(2)
		return
	print("BENCH ",JSON.stringify({"mode":mode,"resolution":str(view.size),"grid":grid,"economy_surface":economy,
		"samples":samples,"frame_sequence":not frames_out.is_empty(),"panorama_lighting":mode=="terrain_probe" or (mode in ["active","core","frozen"] and demo.patch.material.shader==demo.patch.PanoramaSurface),"wall_ms":stats(frame_times),"viewport_gpu_ms":stats(viewport_times),
		"solver_gpu_ms":stats(gpu_steps),"optics_gpu_ms":stats(gpu_optics),"physics_cpu_ms":stats(cpu_times),"contact_frame_cpu_ms":stats(contact_times),
		"mirror_refreshes":mirror_refreshes,
		"tiles_uploaded":demo.patch.water.uploads-start_uploads,
		"draw_calls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}))
	demo.queue_free()
	await process_frame
	await process_frame
	RenderingServer.force_sync()
	quit()

func draw() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _timestamps() -> void:
	var rd:=RenderingServer.get_rendering_device()
	var frame:=rd.get_captured_timestamps_frame()
	if frame==last_stamp or not stamp_recording: return
	last_stamp=frame
	var begin:=-1
	var optics_begin:=-1
	for i in rd.get_captured_timestamps_count():
		match rd.get_captured_timestamp_name(i):
			"mire_begin": begin=rd.get_captured_timestamp_gpu_time(i)
			"mire_end":
				optics_begin=rd.get_captured_timestamp_gpu_time(i)
				if begin>=0: gpu_steps.append((optics_begin-begin)/1e6)
			"mire_optics_end":
				if optics_begin>=0: gpu_optics.append((rd.get_captured_timestamp_gpu_time(i)-optics_begin)/1e6)

func stats(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty(): return {}
	values.sort()
	return {"n":values.size(),"p50":values[ceili((values.size()-1)*0.50)],
		"p95":values[ceili((values.size()-1)*0.95)],"p99":values[ceili((values.size()-1)*0.99)]}
