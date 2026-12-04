extends SceneTree
## Run with --fixed-fps 60. Optional --frames=DIR or --stills=DIR records native renders.

const Scene := preload("res://demo/cut_bank.tscn")
const Pass := preload("res://demo/bank_pass.gd")
const DT := 1.0/60.0
var frames_dir := ""
var stills_dir := ""
var report_file := ""
var grid := 64
var failed := false

func _initialize() -> void: call_deferred("_run")

func check(valid: bool, message: String) -> void:
	if not valid:
		failed=true
		push_error(message)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--frames="): frames_dir=arg.trim_prefix("--frames=")
		if arg.begins_with("--stills="): stills_dir=arg.trim_prefix("--stills=")
		if arg.begins_with("--report="): report_file=arg.trim_prefix("--report=")
		if arg.begins_with("--grid="): grid=int(arg.trim_prefix("--grid="))
	if not RenderingServer.get_rendering_device() or Engine.get_physics_ticks_per_second()!=60:
		push_error("Run on a Vulkan RenderingDevice at 60 physics ticks per second")
		quit(2)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080) if not (frames_dir+stills_dir).is_empty() else Vector2i(320,180)
	if not (frames_dir+stills_dir).is_empty():
		root.content_scale_size=Vector2i(1152,648)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var control: Dictionary=await trial(false)
	var cut: Dictionary=await trial(true)
	check(absf(control.initial_water_m3-cut.initial_water_m3)<0.000001,"Initial pond volumes differ")
	check(control.intact_bed_m==cut.intact_bed_m,"Initial bank heights differ")
	check(control.postcut_bed_m==control.intact_bed_m and cut.postcut_bed_m < -0.03,"Tyre must cut a floor more than 3 cm below water level")
	check(control.peak_depth_m<0.001 and not control.triggered,"The intact bank must isolate the receiver")
	check(cut.triggered and cut.trigger_s>cut.wheel_parked_s and cut.trigger_s<=cut.wheel_parked_s+20.0,"4 cm depth signal must fire after the wheel parks")
	check(cut.float_rise_m>=0.02 and absf(control.float_rise_m)<0.004,"Gauge must lift only in the flooded hollow")
	check(absf(control.final_traction-control.initial_traction)<0.001 and cut.initial_traction-cut.final_traction>0.20,"Flooding must reduce the receiver's available traction")
	check(cut.receiver_gain_m3>0.02 and cut.source_loss_m3>=cut.receiver_gain_m3-0.00001,"Pond loss must supply the downstream water")
	check(absf(cut.query_depth_m-cut.gpu_depth_m)<0.01,"Published gameplay depth and GPU column differ by over 1 cm")
	var report := {"godot":Engine.get_version_info().string,"device":RenderingServer.get_video_adapter_name(),"water_grid":grid,"physics_hz":60,"precut_seconds":5,
		"seconds_after_start":12,"trigger_threshold_m":Pass.TRIGGER_DEPTH,"control":control,"cut":cut,"passed":not failed}
	print("BANK_PROOF ",JSON.stringify(report))
	if not report_file.is_empty():
		var file := FileAccess.open(report_file,FileAccess.WRITE)
		file.store_string(JSON.stringify(report,"  ")+"\n")
	quit(1 if failed else 0)

func tick() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func water_state(patch: MirePatch3D) -> PackedFloat32Array:
	var out := {}
	var water := patch.water
	RenderingServer.call_on_render_thread(func():
		out.state=water._rd.texture_get_data(water._state,0).to_float32_array())
	RenderingServer.force_sync()
	return out.state

func capture(name_: String, frame: int) -> void:
	var save_frame := not frames_dir.is_empty() and ((frame%2==0 and frame>=0 and frame<780) or frame==779)
	var save_still := not stills_dir.is_empty() and frame in [20,105,177,414,779]
	if not save_frame and not save_still: return
	var image := root.get_texture().get_image()
	check(image.get_size()==Vector2i(1920,1080),"Expected a native 1080p capture")
	if save_frame:
		var dir := frames_dir.path_join(name_)
		DirAccess.make_dir_recursive_absolute(dir)
		var filename:="end.jpg" if frame==779 else "%04d.jpg"%(frame/2)
		check(image.save_jpg(dir.path_join(filename),0.96)==OK,"Failed to write frame")
	if save_still:
		DirAccess.make_dir_recursive_absolute(stills_dir)
		check(image.save_png(stills_dir.path_join("%s-%03d.png"%[name_,frame]))==OK,"Failed to write still")

func trial(deform: bool) -> Dictionary:
	var name_ := "cut" if deform else "control"
	var demo = Scene.instantiate()
	demo.get_node("Mire").water_resolution=grid
	root.add_child(demo)
	var patch: MirePatch3D=demo.patch
	var dry_peak := 0.0
	var start := water_state(patch)
	var signals: Array[float]=[]
	demo.depth_reached.connect(func(d: float): signals.append(d))
	for i in 300:
		await tick()
		dry_peak=maxf(dry_peak,demo.depth_m)
		capture(name_,i-240)
	var pre := water_state(patch)
	var pre_drift := 0.0
	for i in range(0,pre.size(),2): pre_drift=maxf(pre_drift,absf(pre[i]-start[i]))
	check(dry_peak<0.001 and pre_drift<0.00001 and patch.water.probe_revision>0,"Pond must be still and the downstream gauge dry for five seconds")
	var gate:=Vector2(0.0,0.04)
	var first_bed:=patch.soil.height_at(gate)
	var first_traction: float=patch.sample_surface(Pass.PROBE).traction
	var event:=InputEventKey.new()
	event.keycode=KEY_SPACE if deform else KEY_C
	event.pressed=true
	demo._unhandled_input(event)
	var initial_tick:=Engine.get_physics_frames()
	check(demo.started and demo.loaded==deform,"Normal keyboard input must start the selected pass")
	var peak := 0.0
	var trigger_s := -1.0
	for i in 720:
		await tick()
		peak=maxf(peak,demo.depth_m)
		if not signals.is_empty() and trigger_s<0: trigger_s=(i+1)*DT
		capture(name_,i+60)
	check(Engine.get_physics_frames()-initial_tick==720,"Use --fixed-fps 60 for a matched one-tick-per-frame replay")
	check(signals.size()<=1,"Depth event fired multiple times")
	var end:=water_state(patch)
	var first_volume:=0.0
	var last_volume:=0.0
	var source_loss:=0.0
	var dry_gain:=0.0
	var receiver_gain:=0.0
	var minimum:=INF
	var cell_area:=patch.water.dx*patch.water.dx
	for i in range(grid*grid):
		var a:=start[2*i]*cell_area
		var b:=end[2*i]*cell_area
		first_volume+=a
		last_volume+=b
		minimum=minf(minimum,end[2*i])
		if a>0: source_loss+=a-b
		else: dry_gain+=b
		var x: float=(i%grid+0.5)*patch.water.dx-patch.Soil.SPAN/2.0
		if x>=0.48: receiver_gain+=b-a
	var cell:=Vector2i((Pass.PROBE+Vector2.ONE*patch.Soil.SPAN*0.5)/patch.water.dx)
	var result := {"initial_water_m3":first_volume,"final_water_m3":last_volume,"drift_m3":last_volume-first_volume,
		"intact_bed_m":first_bed,"postcut_bed_m":patch.soil.height_at(gate),"precut_max_depth_m":dry_peak,
		"initial_traction":first_traction,"final_traction":patch.sample_surface(Pass.PROBE).traction,
		"precut_max_column_change_m":pre_drift,"peak_depth_m":peak,"query_depth_m":demo.depth_m,
		"gpu_depth_m":end[2*(cell.y*grid+cell.x)],"source_loss_m3":source_loss,
		"initially_dry_gain_m3":dry_gain,"receiver_gain_m3":receiver_gain,"trigger_s":trigger_s,
		"triggered":demo.triggered,"wheel_parked_s":demo.APPROACH_S+Pass.DURATION+demo.DEPART_S,
		"float_rise_m":demo.gauge.position.y-demo.gauge_start_y}
	check(minimum>=0 and absf(last_volume-first_volume)<0.005*first_volume,"Closed patch exceeded 0.5 percent volume drift or produced negative depth")
	check(patch._last_ring<0,"A direct water impulse occurred during the gravity-only trial")
	demo.queue_free()
	await tick()
	await tick()
	return result
