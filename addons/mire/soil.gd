extends RefCounted
## Metres, newtons and pascals. The original elevation is the plastic loading datum.

const SIDE := 512
const TILE := 32
const SPAN := 10.24
const DX := SPAN / SIDE
enum Shape { BOOT_LEFT, BOOT_RIGHT, WHEEL, PAD }

var relief := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGF)
var dirty := {}
var basin: Image
var basin_span := 48.0
var range_m := Vector2(-0.5, 1.1)
var water_datum := 0.0
var compacted_m3 := 0.0
var last_cut_m3 := 0.0
var last_heave_m3 := 0.0

func _init() -> void:
	relief.fill(Color(0, 0, 0, 1))

func configure(image: Image, size_m: float, elevation: Vector2, datum := 0.0) -> void:
	basin = image
	basin_span = size_m
	range_m = elevation
	water_datum = datum

func contains(p: Vector2, margin := 0.0) -> bool:
	return p.is_finite() and maxf(absf(p.x), absf(p.y)) < SPAN * 0.5 - margin

func _decode(c: Color) -> float:
	return range_m.x + (range_m.y-range_m.x) * (c.r*256.0+c.g)/257.0

func _sample(image: Image, uv: Vector2) -> Color:
	var size := image.get_size()
	var pos := (uv * Vector2(size) - Vector2.ONE*0.5).clamp(Vector2.ZERO, Vector2(size-Vector2i.ONE))
	var a := Vector2i(pos)
	var b := (a+Vector2i.ONE).min(size-Vector2i.ONE)
	var f := pos-Vector2(a)
	return image.get_pixel(a.x,a.y).lerp(image.get_pixel(b.x,a.y),f.x).lerp(
		image.get_pixel(a.x,b.y).lerp(image.get_pixel(b.x,b.y),f.x),f.y)

func rest_at(p: Vector2) -> float:
	return _decode(_sample(basin,p/basin_span+Vector2.ONE*0.5))

func state_at(p: Vector2) -> Color:
	return _sample(relief,p/SPAN+Vector2.ONE*0.5) if contains(p) else Color(0,0,0,1)

func height_at(p: Vector2) -> float:
	return rest_at(p) + state_at(p).r

func normal_at(p: Vector2) -> Vector3:
	var ex := Vector2(DX,0)
	var ez := Vector2(0,DX)
	return Vector3(height_at(p-ex)-height_at(p+ex),2.0*DX,height_at(p-ez)-height_at(p+ez)).normalized()

func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell)+Vector2.ONE*0.5)*DX-Vector2.ONE*SPAN*0.5

## Signed distance in normalized footprint space. u is lateral, v is heel to toe.
func _shape_distance(u: float, v: float, shape: int) -> float:
	if shape == Shape.BOOT_LEFT or shape == Shape.BOOT_RIGHT:
		var side := -1.0 if shape == Shape.BOOT_LEFT else 1.0
		var arch := exp(-pow((v+0.12)/0.34,2.0))
		var width := 0.82+0.13*v-0.21*arch
		u = (u-0.13*arch*side)/width
		return pow(pow(absf(u),3.05)+pow(absf(v),3.05),1.0/3.05)
	if shape == Shape.WHEEL:
		return pow(pow(absf(u),3.6)+pow(absf(v),3.6),1.0/3.6)
	return sqrt(u*u+v*v)

func press(p: Vector2, heading: float, size_m: Vector2, load_n: float, shape: int, slip: float = 0.0) -> bool:
	last_cut_m3 = 0.0
	last_heave_m3 = 0.0
	if not p.is_finite() or not size_m.is_finite() or not is_finite(heading) or not is_finite(load_n) or not is_finite(slip):
		return false
	if load_n <= 0.0 or minf(size_m.x,size_m.y) < DX*2.0 or maxf(size_m.x,size_m.y)>1.6 or shape<0 or shape>Shape.PAD:
		return false
	var half := size_m*0.5
	var c := cos(heading)
	var s := sin(heading)
	var saturation := 1.0-smoothstep(-0.015,0.19,rest_at(p)-water_datum)
	var outer := lerpf(1.69,1.98,saturation)*(1.13 if shape==Shape.WHEEL else 1.0)
	var bounds := Vector2(absf(c)*half.x+absf(s)*half.y,absf(s)*half.x+absf(c)*half.y)*outer + Vector2.ONE*DX
	if not contains(p+ bounds) or not contains(p-bounds):
		return false
	var area := size_m.x*size_m.y*(0.67 if shape <= Shape.BOOT_RIGHT else 0.84)
	var pressure := load_n/area
	var yield_pa := lerpf(9200.0,2900.0,saturation)
	var modulus := lerpf(940000.0,530000.0,saturation) + 5400.0/minf(size_m.x,size_m.y)
	var sink := minf(0.19,pow(maxf(0.0,pressure-yield_pa)/modulus,1.0/1.13))
	if sink < 0.00015:
		return false
	var first := Vector2i(((p-bounds)/DX+Vector2.ONE*SIDE*0.5).floor())
	var last := Vector2i(((p+bounds)/DX+Vector2.ONE*SIDE*0.5).ceil()).min(Vector2i.ONE*(SIDE-1))
	var rim_ids := PackedInt32Array()
	var rim_weights := PackedFloat32Array()
	var weight_sum := 0.0
	var cut := 0.0
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var offset := cell_center(Vector2i(x,z))-p
			var u := (offset.x*c+offset.y*s)/half.x
			var v := (offset.x*s-offset.y*c)/half.y
			if absf(u)>outer or absf(v)>outer:
				continue
			var d := _shape_distance(u,v,shape)
			if d>=outer:
				continue
			if d<1.0:
				var mask := 1.0-smoothstep(0.46,1.0,d)
				var tread := 1.0
				if shape != Shape.PAD:
					var chevron := absf(fposmod(v*half.y + absf(u)*half.x*0.56,0.061)-0.0305)
					tread = 0.69+0.31*smoothstep(0.007,0.018,chevron)
				var old := relief.get_pixel(x,z)
				var new_height := minf(old.r,-sink*mask*tread)
				var change := old.r-new_height
				if change>0.000005:
					cut += change
					relief.set_pixel(x,z,Color(new_height,maxf(old.g,mask*minf(sink/0.095,1.0)),0,1))
			else:
				var w := sin(PI*clampf((d-1.0)/(outer-1.0),0.0,1.0))
				w *= w*(1.0+0.60*clampf(slip,-1.0,1.0)*clampf(v,-1.0,1.0))
				# A rolling tread sheds mud sideways. Existing high ridges shed the next
				# deposit toward lower neighbours instead of growing a moving wall.
				if shape==Shape.WHEEL:
					var crest:=maxf(0.0,relief.get_pixel(x,z).r)/maxf(0.022,sink*0.47)
					w *= (0.10+0.90*smoothstep(0.65,1.25,absf(u)))/(1.0+crest*crest*crest)
				rim_ids.append(z*SIDE+x)
				rim_weights.append(w)
				weight_sum += w
	if cut <= 0.0:
		return false
	var fill := 0.0
	if weight_sum>0.0:
		fill=cut*lerpf(0.73,0.94,saturation)
		for i in rim_ids.size():
			var id := rim_ids[i]
			var old := relief.get_pixel(id%SIDE,id/SIDE)
			relief.set_pixel(id%SIDE,id/SIDE,Color(old.r+fill*rim_weights[i]/weight_sum,old.g,0,1))
	last_cut_m3 = cut*DX*DX
	last_heave_m3 = fill*DX*DX
	compacted_m3 += last_cut_m3-last_heave_m3
	for tz in range(first.y/TILE,last.y/TILE+1):
		for tx in range(first.x/TILE,last.x/TILE+1):
			dirty[Vector2i(tx,tz)] = true
	return true
