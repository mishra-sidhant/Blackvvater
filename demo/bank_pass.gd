extends RefCounted
## The wheel travels across the sill, then out of the hollow's line of sight.
## advance() replays the same poses for the intact control and the loaded pass.

const PROBE := Vector2(1.20,0.08)
const TRIGGER_DEPTH := 0.040
const DURATION := 2.0
const SPACING := 0.055
const FOOTPRINT := Vector2(0.70,0.37)
const LOAD_N := 24500.0
var elapsed := 0.0
var next_stamp := 0

static func point(t: float) -> Vector2:
	var bend := smoothstep(0.43,1.0,t)
	return Vector2(lerpf(0.61,-1.05,t),lerpf(0.04,-1.40,bend))

static func heading(t: float) -> float:
	var dir := point(minf(1.0,t+0.003))-point(maxf(0.0,t-0.003))
	return atan2(dir.x,-dir.y)

func advance(dt: float, patch: MirePatch3D, deform: bool) -> void:
	elapsed = minf(DURATION,elapsed+dt)
	# Sample the path at fixed intervals, independent of frame rate.
	var steps := ceili(2.6/SPACING)
	var last := floori(elapsed/DURATION*steps+0.00001)
	while next_stamp<=last:
		var t := next_stamp/float(steps)
		if deform:
			patch.press_contact(point(t),heading(t),FOOTPRINT,LOAD_N,patch.Soil.Shape.WHEEL,0.0,false)
		next_stamp+=1
