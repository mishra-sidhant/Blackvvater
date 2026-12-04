extends "blackwater.gd"

signal depth_reached(depth_m: float)

const Pass := preload("bank_pass.gd")
const Props := preload("bank_props.gd")
const APPROACH_S := 0.95
const DEPART_S := 1.10
const ENTRY := Vector2(3.48,-0.46)
const EXIT := Vector2(-2.92,-2.83)
var wheel_frame := Node3D.new()
var wheel: Node3D
var gauge: RigidBody3D
var replay := Pass.new()
var started := false
var loaded := true
var triggered := false
var depth_m := 0.0
var gauge_start_y := 0.0
var drive_clock := 0.0
var readout := Label.new()
var grip_readout := Label.new()
var state_label := Label.new()
var status_title := Label.new()
var controls := CanvasLayer.new()

func _enter_tree() -> void:
	super()
	banks.foreground_clearance=Rect2(-0.35,0.10,2.55,1.55)
	banks.stump_at=Vector2(2.40,-1.82)

func _lighting() -> void:
	super()
	environment.ambient_light_energy=0.81
	environment.tonemap_exposure=1.05

func view(_index: int) -> void:
	focus=Vector3(-0.10,-0.010,-0.02)
	var eye := Vector3(0.33,1.66,2.72)
	var offset := eye-focus
	distance=offset.length()
	pitch=asin(offset.y/distance)
	yaw=atan2(offset.x,offset.z)
	camera.fov=43.0
	position_camera()

func _seed_tracks() -> void:
	patch.request_water_probes(true)
	patch.material.set_shader_parameter("wind",1.35)
	add_child(wheel_frame)
	wheel=Props.wheel()
	wheel_frame.add_child(wheel)
	_pose_wheel(ENTRY,Pass.heading(0.0))
	gauge=Props.gauge(patch,Pass.PROBE,self)

func start_pass(deform: bool) -> void:
	if started: return
	loaded=deform
	started=true
	gauge_start_y=gauge.position.y
	status_title.text="Cutting the bank" if loaded else "Bank intact"
	help.text="R   Reset      1   Explore marsh"

func _pose_wheel(at: Vector2, bearing: float) -> void:
	wheel_frame.position=Vector3(at.x,patch.soil.height_at(at)+0.433,at.y)
	wheel_frame.rotation.y=-bearing

func _drive(dt: float) -> void:
	var previous:=Vector2(wheel_frame.position.x,wheel_frame.position.z)
	var last_clock:=drive_clock
	drive_clock+=dt
	var contact_time:=clampf(drive_clock-APPROACH_S,0.0,Pass.DURATION)
	if contact_time>0.0 and replay.elapsed<Pass.DURATION:
		replay.advance(contact_time-clampf(last_clock-APPROACH_S,0.0,Pass.DURATION),patch,loaded)
	var t:=contact_time/Pass.DURATION
	var at:=Pass.point(t)
	if drive_clock<=APPROACH_S:
		at=ENTRY.lerp(at,drive_clock/APPROACH_S)
	elif drive_clock>=APPROACH_S+Pass.DURATION:
		at=at.lerp(EXIT,minf(1.0,(drive_clock-APPROACH_S-Pass.DURATION)/DEPART_S))
		if loaded: status_title.text="Bank cut"
	var dir:=at-previous
	wheel.rotation.x-=dir.length()/0.433
	if dir.length_squared()>0.00000001:
		_pose_wheel(at,atan2(dir.x,-dir.y))

func _physics_process(dt: float) -> void:
	if started and drive_clock<APPROACH_S+Pass.DURATION+DEPART_S:
		_drive(dt)
	var sample := patch.sample_surface(Pass.PROBE)
	grip_readout.text="%.3f" % float(sample.traction)
	if sample.water_revision>0:
		depth_m=sample.depth
		if not triggered and depth_m>=Pass.TRIGGER_DEPTH:
			triggered=true
			depth_reached.emit(depth_m)
	readout.text="%.1f cm" % (100.0*depth_m)
	var rise:=maxf(0.0,gauge.position.y-gauge_start_y)*100.0 if started else 0.0
	state_label.text="Float lift %.1f cm    ·    %s" % [rise,"4 cm trigger reached" if triggered else "4 cm trigger armed"]

func _process(dt: float) -> void:
	mirror.refresh(dt,started and (drive_clock<APPROACH_S+Pass.DURATION+DEPART_S or absf(gauge.linear_velocity.y)>0.005))

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo): return
	match event.keycode:
		KEY_SPACE: start_pass(true)
		KEY_C: start_pass(false)
		KEY_R: get_tree().reload_current_scene()
		KEY_1: get_tree().change_scene_to_file("res://demo/blackwater.tscn")
		KEY_H: controls.visible=not controls.visible

func _label(parent: Control, label: Label, value: String, size: int, colour: Color) -> void:
	label.text=value
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",colour)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)

func _help() -> void:
	add_child(controls)
	var footer := PanelContainer.new()
	controls.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	var style := StyleBoxFlat.new()
	style.bg_color=Color(0.037,0.048,0.041,0.90)
	style.content_margin_left=28
	style.content_margin_right=28
	style.content_margin_top=11
	style.content_margin_bottom=12
	footer.add_theme_stylebox_override("panel",style)
	footer.grow_vertical=Control.GROW_DIRECTION_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",24)
	footer.add_child(row)
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(left_col)
	var right_col := VBoxContainer.new()
	row.add_child(right_col)
	var bone := Color(0.94,0.94,0.84)
	var moss := Color(0.73,0.80,0.66)
	_label(left_col,status_title,"Cut the bank",24,bone)
	_label(left_col,help,"Space   Load tyre      C   Run control      R   Reset      1   Explore marsh",16,moss)
	var gauge_row := HBoxContainer.new()
	gauge_row.alignment=BoxContainer.ALIGNMENT_END
	gauge_row.add_theme_constant_override("separation",12)
	right_col.add_child(gauge_row)
	_label(gauge_row,Label.new(),"Downstream",18,moss)
	_label(gauge_row,readout,"0.0 cm",24,bone)
	_label(gauge_row,Label.new(),"Grip",18,moss)
	_label(gauge_row,grip_readout,"0.632",24,bone)
	_label(right_col,state_label,"Float lift 0.0 cm    ·    4 cm trigger armed",16,moss)
	state_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
