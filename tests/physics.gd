extends SceneTree

const Mire := preload("res://addons/mire/mire.gd")
const Soil := preload("res://addons/mire/soil.gd")
var failed := false
var patch: MirePatch3D

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failed=true
		push_error(label)

func _run() -> void:
	var compile_error:=preload("res://addons/mire/shaders/flow.res").get_spirv().compile_error_compute
	if not compile_error.is_empty():
		push_error(compile_error)
		quit(2)
		return
	if RenderingServer.get_rendering_device()==null:
		push_error("GPU physics validation requires a RenderingDevice")
		quit(2)
		return
	root.size=Vector2i(256,144)
	patch=Mire.new()
	patch.draw_surroundings=false
	patch.elevation_map=preload("res://demo/art/basin.png")
	root.add_child(patch)
	await frames(2)
	var initial := snapshot()
	var volume := water_volume(initial)
	patch.water.wake()
	await frames(75)
	var rest := snapshot()
	var max_delta := 0.0
	for i in range(0,rest.state.size(),2):
		max_delta=maxf(max_delta,absf(rest.state[i]-initial.state[i]))
	check(max_delta<0.00001,"still water must remain level on variable terrain")
	print("REST max_depth_change_m=%.9f volume_m3=%.7f"%[max_delta,volume])
	var shore := Vector2.ZERO
	var candidate := -1
	var n := patch.water.side
	for z in range(n/4,3*n/4):
		for x in range(n/4,3*n/4):
			var i := z*n+x
			if initial.bed[i]>0.001 and initial.bed[i]<0.012 and minf(initial.bed[i-1],initial.bed[i+1]) < -0.008:
				candidate=i
				break
		if candidate>=0: break
	check(candidate>=0,"fixture includes an initially dry cell next to water")
	if candidate>=0:
		shore=(Vector2(candidate%n+0.5,candidate/n+0.5)*patch.water.dx)-Vector2.ONE*Soil.SPAN*0.5
		var before := patch.soil.height_at(shore)
		check(patch.press_contact(shore,0,Vector2(0.31,0.43),4700,Soil.Shape.PAD),"shore press accepted")
		check(not patch.press_contact(shore,0,Vector2(0.31,0.43),4700,Soil.Shape.PAD),"steady load does not ratchet")
		var sink := before-patch.soil.height_at(shore)
		patch.splash(shore,0.33,1.12)
		patch.request_water_probes(true)
		await frames(120)
		var end := snapshot()
		var err := water_volume(end)-volume
		var min_depth := INF
		var suspended := 0.0
		var max_mismatch := 0.0
		var image := patch.soil.relief.get_data().to_float32_array()
		var net_mud := 0.0
		for i in range(0,image.size(),2):
			net_mud+=image[i]*Soil.DX*Soil.DX
			max_mismatch=maxf(max_mismatch,absf(image[i]-end.soil[i]))
		for i in range(0,end.state.size(),2):
			min_depth=minf(min_depth,end.state[i])
			suspended+=end.state[i+1]*patch.water.dx*patch.water.dx
		print("SHORE position=%s sink_m=%.6f refill_m=%.6f water_error_m3=%.9f suspended=%.8f min_depth=%.9f soil_residual_m3=%.10f cpu_gpu_max_error=%.9f"%
			[shore,sink,end.state[2*candidate],err,suspended,min_depth,net_mud+patch.soil.compacted_m3,max_mismatch])
		check(sink>0.026 and end.state[2*candidate]>0.009,"adjacent water flows into a new depression")
		check(min_depth>=0 and absf(err)<volume*0.00002 and suspended>0.000001,"closed water and nonnegative sediment transport")
		check(absf(net_mud+patch.soil.compacted_m3)<0.0000001 and max_mismatch<0.000001,"soil volume ledger and rendered dirty tiles agree")
		check(patch.water.probe_revision>0,"asynchronous water probes arrive")
	check(not patch.footprint(Vector2(5.10,5.10)) and not patch.footprint(Vector2(NAN,0)),"invalid and clipped contacts rejected")
	await retire()
	for depth in [0.05,0.20]:
		await wave_trial(depth)
	await plate_trials()
	wheel_trial()
	await standing_wave()
	await economy_optics_trial()
	await quit_clean()

func economy_optics_trial() -> void:
	patch=Mire.new()
	patch.economy_surface=true
	patch.water_resolution=64
	patch.water_level=1.25
	patch.elevation_range=Vector2(0.75,2.35)
	root.add_child(patch)
	await frames(2)
	var sky_image:=Image.create_empty(32,16,true,Image.FORMAT_RGBAH)
	var expected_sky:=Color(0.25,0.5,1.0,1.0)
	sky_image.fill(expected_sky)
	sky_image.generate_mipmaps()
	var sky_material:=PanoramaSkyMaterial.new()
	sky_material.panorama=ImageTexture.create_from_image(sky_image)
	var scene_sky:=Sky.new()
	scene_sky.sky_material=sky_material
	var env:=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=scene_sky
	patch.refresh_environment(env)
	check(patch.material.shader==Mire.PanoramaSurface,"static HDR panorama selects the filtered lighting path")
	var others:=Mire.new()
	others.economy_surface=true
	root.add_child(others)
	await frames(2)
	others.refresh_environment(env)
	check(others._sky_probe==patch._sky_probe,"patches share the same filtered panorama")
	others.queue_free()
	var center:=Vector2(0.64,0.64) # Crosses four 32-texel update tiles.
	patch.footprint(center,0.35,true,1100)
	patch.splash(center,0.30,0.8)
	await frames(12)
	var data:={}
	var optics:=patch.water.appearance
	var light:=patch._sky_probe
	RenderingServer.call_on_render_thread(func():
		var rd:=RenderingServer.get_rendering_device()
		data.land=rd.texture_get_data(optics._land,0)
		data.pond=rd.texture_get_data(optics._pond,0)
		data.fluid=rd.texture_get_data(patch.water._surface,0)
		data.sky_face=rd.texture_get_data(light._cube,2))
	RenderingServer.force_sync()
	var ground:=Image.create_from_data(Soil.SIDE,Soil.SIDE,false,Image.FORMAT_RGBAH,data.land)
	var pond:=Image.create_from_data(optics.WATER_SIDE,optics.WATER_SIDE,false,Image.FORMAT_RGBAH,data.pond)
	var field:=Image.create_from_data(64,64,false,Image.FORMAT_RGBAH,data.fluid)
	var bed_error:=0.0
	var slope_error:=0.0
	var water_error:=0.0
	var peak_slope:=0.0
	var ex:=Vector2(Soil.DX,0)
	var ez:=Vector2(0,Soil.DX)
	for y in range(274,303):
		for x in range(274,303):
			var pos:=patch.soil.cell_center(Vector2i(x,y))
			var sample:=ground.get_pixel(x,y)
			bed_error=maxf(bed_error,absf(sample.b+patch.water_level-patch.soil.height_at(pos)))
			var dx:=clampf((patch.soil.height_at(pos+ex)-patch.soil.height_at(pos-ex))/(2*Soil.DX),-4,4)
			var dz:=clampf((patch.soil.height_at(pos+ez)-patch.soil.height_at(pos-ez))/(2*Soil.DX),-4,4)
			slope_error=maxf(slope_error,maxf(absf(sample.r-dx),absf(sample.g-dz)))
	for y in range(200,235):
		for x in range(200,235):
			var uv:=(Vector2(x,y)+Vector2.ONE*0.5)/optics.WATER_SIDE
			var sample:=pond.get_pixel(x,y)
			var water:=patch.soil._sample(field,uv)
			water_error=maxf(water_error,absf(sample.b/maxf(0.001,sample.a)-water.r/maxf(0.001,water.a)))
			peak_slope=maxf(peak_slope,Vector2(sample.r,sample.g).length())
	var face: PackedByteArray=data.sky_face
	var sky_error:=0.0
	for offset in [0,face.size()-8]:
		for channel in 3:
			sky_error=maxf(sky_error,absf(face.decode_half(offset+2*channel)-expected_sky[channel]))
	print("OPTICS bed_error_m=%.7f slope_error=%.7f water_error_m=%.7f peak_wave_slope=%.4f sky_error=%.7f"%[bed_error,slope_error,water_error,peak_slope,sky_error])
	check(bed_error<0.0003 and slope_error<0.004,"cached wet tread and one-texel normal halo follow CPU geometry")
	check(water_error<0.0004 and peak_slope>0.005,"cached water elevation and capillary slope respond to the splash")
	check(sky_error<0.002,"constant HDR energy survives both sharp and diffuse sky filters")
	patch.panorama_lighting=false
	patch.refresh_environment(env)
	check(patch.material.shader==Mire.EconomySurface and patch._sky_probe==null,"host lighting can be restored at runtime")
	patch.water.running=false
	var settled_ticks:=patch.water.ticks
	await frames(3)
	check(patch.water.ticks==settled_ticks,"an optical ring does not wake a settled fluid solver")
	await retire()

func wave_trial(depth: float) -> void:
	patch=Mire.new()
	patch.draw_surroundings=false
	patch.elevation_range=Vector2(-depth,1.0-depth)
	var image := Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
	image.fill(Color(0,0,0.45,0.50))
	patch.elevation_map=ImageTexture.create_from_image(image)
	root.add_child(patch)
	await frames(2)
	var n := patch.water.side
	var dx := patch.water.dx
	var center := Vector2.ONE*dx*0.5
	patch.splash(center,0.45,0.10)
	var crest := PackedFloat32Array([0,0])
	var arrival := PackedFloat32Array([0,0])
	var cells := [8,19]
	for t in 160:
		await frames(1)
		var data := snapshot(false)
		for k in 2:
			var i: int = (n/2)*n+n/2+cells[k]
			var elevation: float = data.state[2*i]-depth
			if elevation>crest[k]:
				crest[k]=elevation
				arrival[k]=(t+1)/60.0
	var measured: float = (cells[1]-cells[0])*dx/maxf(1.0/60.0,arrival[1]-arrival[0])
	var expected := sqrt(9.81*depth)
	print("WAVE depth=%.3f crest_speed=%.4f sqrt_gd=%.4f near_mm=%.3f far_mm=%.3f t_near=%.3f t_far=%.3f"%
		[depth,measured,expected,crest[0]*1000,crest[1]*1000,arrival[0],arrival[1]])
	check(crest[1]>0.00001 and absf(measured/expected-1.0)<0.10,"radial pulse propagates at shallow-water speed")
	# Quiescence is determined from measured residual flux, depth change and silt.
	await frames(1200)
	check(not patch.water.running,"undriven flow eventually sleeps")
	var tick := patch.water.ticks
	await frames(20)
	check(tick==patch.water.ticks,"settled patch dispatches no new steps")
	await retire()

func plate_trials() -> void:
	var soil := Soil.new()
	var image := Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
	image.fill(Color(0,0,0.4,0.5))
	for w in [0.14,0.28]:
		var datum := 0.0 if w<0.2 else 1.25
		soil.configure(image,48,Vector2(-0.01,1.0)+Vector2.ONE*datum,datum)
		var max_err := 0.0
		for i in 5:
			var p := soil.cell_center(Vector2i(55+i*70,155 if w<0.2 else 330))
			var size_m := Vector2(w,0.32)
			var pressure := 8000.0+i*9000.0
			var load_n := pressure*size_m.x*size_m.y*0.84
			check(soil.press(p,0,size_m,load_n,Soil.Shape.PAD),"plate test accepted")
			var wet := 1.0-smoothstep(-0.015,0.19,-0.01)
			var expected := pow((pressure-lerpf(9200,2900,wet))/(lerpf(940000,530000,wet)+5400.0/w),1.0/1.13)
			max_err=maxf(max_err,absf(-soil.state_at(p).r-expected))
		print("PLATE width_m=%.3f water_datum_m=%.2f loads=5 max_error_m=%.9f"%[w,datum,max_err])
		check(max_err<0.00002,"pressure and width govern sinkage")

func standing_wave() -> void:
	# A single Fourier mode isolates phase velocity from radial-pulse dispersion.
	patch=Mire.new()
	patch.water_level=0.0
	patch.elevation_range=Vector2(-0.2,0.8)
	var base:=Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
	base.fill(Color(0,0,0,1))
	patch.elevation_map=ImageTexture.create_from_image(base)
	root.add_child(patch)
	await frames(2)
	var n:=patch.water.side
	var state:=PackedFloat32Array()
	state.resize(n*n*2)
	for z in n:
		for x in n:
			state[(z*n+x)*2]=0.2+0.0002*cos(TAU*(x+0.5)/16.0)
	var w:=patch.water
	RenderingServer.call_on_render_thread(func(): w._rd.texture_update(w._state,0,state.to_byte_array()))
	patch.water.wake()
	var previous:=float(state[0])-0.2
	var crossings:=PackedFloat64Array()
	for i in 210:
		if i%24==0: patch.water.wake()
		await frames(1)
		var current: float=snapshot(false).state[0]-0.2
		if previous>0 and current<=0:
			crossings.append((i+previous/(previous-current))/60.0)
		previous=current
	check(crossings.size()>=3,"standing mode has at least three downward zero crossings")
	if crossings.size()>=3:
		var period:=(crossings[-1]-crossings[0])/(crossings.size()-1)
		var wave_no:=TAU/(16.0*w.dx)
		var gamma:=1.10+0.012/0.2
		var omega:=2.0/w.STEP*asin(w.STEP*sqrt(9.81*0.2)/w.dx*sin(wave_no*w.dx/2.0))
		var expected:=TAU/sqrt(omega*omega-gamma*gamma*0.25)
		print("MODE period_s=%.6f predicted_damped_s=%.6f error_percent=%.3f"%[period,expected,100*absf(period/expected-1.0)])
		check(absf(period/expected-1.0)<0.025,"standing wave phase agrees with the discrete dispersion relation")
	await retire()

func wheel_trial() -> void:
	var soil:=Soil.new()
	var base:=Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
	base.fill(Color(0,0,0,0))
	soil.configure(base,48,Vector2(-0.01,1))
	var start:=Vector2(-1.20,1.91)
	for i in 47:
		soil.press(start+Vector2(0.90,-1.34)*(i/46.0),0.59,Vector2(0.22,0.32),3150,Soil.Shape.WHEEL,0.72)
	var data:=soil.relief.get_data().to_float32_array()
	var total:=0.0
	var cut:=0.0
	var heave:=0.0
	for i in range(0,data.size(),2):
		total+=data[i]*Soil.DX*Soil.DX
		cut=minf(cut,data[i])
		heave=maxf(heave,data[i])
	print("RUT stamps=47 travel_m=1.61 floor_m=%.5f peak_berm_m=%.5f residual_m3=%.10f"%[cut,heave,total+soil.compacted_m3])
	check(heave<0.16 and absf(total+soil.compacted_m3)<0.000002 and cut< -0.06,"loaded tyre displaces mud into bounded shoulders")

func snapshot(full := true) -> Dictionary:
	var result := {}
	var water=patch.water
	RenderingServer.call_on_render_thread(func():
		if full:
			result.merge(water.snapshot_rt())
		else:
			result.state=water._rd.texture_get_data(water._state,0).to_float32_array())
	RenderingServer.force_sync()
	return result

func water_volume(data: Dictionary) -> float:
	var total := 0.0
	for i in range(0,data.state.size(),2):
		total+=data.state[i]
	return total*patch.water.dx*patch.water.dx

func frames(count: int) -> void:
	for i in count:
		patch.set_physics_process(false)
		patch.advance(1.0/60.0)
		await process_frame
		await RenderingServer.frame_post_draw

func retire() -> void:
	patch.queue_free()
	await process_frame
	await process_frame
	RenderingServer.force_sync()

func quit_clean() -> void:
	await process_frame
	print("PHYSICS_PASS" if not failed else "PHYSICS_FAIL")
	quit(1 if failed else 0)
