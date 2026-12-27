extends RefCounted
const FONT = preload("res://fonts/SpaceGrotesk600.ttf")
# 来自静态字库 glyf 与 hmtx。单位为 1/1000 em，基线向上为正。
const METRICS = [
	[646,52,-14,594,714],[444,13,0,374,700],[596,45,0,555,714],
	[607,37,-14,564,700],[633,27,0,610,700],[600,41,-14,562,700],
	[617,52,-14,574,714],[556,28,0,531,700],[606,33,-14,573,714],[617,43,-14,564,714]
]
const TEMPERATURE = [Color("e5f3fa"),Color("e9ebfd"),Color("ffe9cd"),Color("e0f9ed"),Color("ede8df")]
const GAP = 3.5
var plans = {}
var runs = {}

func fit(b):
	var n = b.vertices.size()
	var cols = str(maxi(10,b.get("initial_hp",b.hp))).length()
	var key = Vector3(b.vertices[0].x,b.vertices[0].y,n*100+cols) if n else Vector3(0,0,cols)
	if plans.has(key): return plans[key]
	# 用最宽数字的可见包围盒做整段生命期的保守预算，不随 100→99 重排。
	var half = Vector2((0.646*cols-0.061)/2,0.364)
	var size = 21.0
	var shift = Vector2.ZERO
	if n==0:
		size=minf(size,(b.radius-GAP)/half.length())
	else:
		var apothem = b.radius*cos(PI/n)-GAP
		var normal = (b.vertices[0]+b.vertices[1]).normalized()
		var peak = 0.0
		var average = 0.0
		for i in n:
			var d = normal.abs().dot(half)
			average += d/n
			peak = maxf(peak,d)
			shift -= normal*d*2.0/n
			normal = normal.rotated(TAU/n)
		if n==3:
			# 等边三角形三条法线的投影余量相等时，水平文字矩形面积最大。
			size=minf(size,apothem/average)
			shift*=floor(size)
		else:
			shift=Vector2.ZERO
			size=minf(size,apothem/peak)
	if plans.size()>512: plans.clear()
	var result=Vector3(shift.x,shift.y,floor(size))
	plans[key]=result
	return result

func draw(g,p,b,ink,reward=false):
	var plan=fit(b) if not reward else Vector3(0,9.5,minf(17,floor(36.0/(0.646*str(b.get("initial_hp",b.hp)).length()))))
	var size=maxi(1,int(plan.z))
	var key=Vector2i(b.hp,size)
	if not runs.has(key):
		var text=str(b.hp)
		var pen=0
		var right=0
		var left=METRICS[text.unicode_at(0)-48][1]
		var x=PackedFloat32Array()
		for i in text.length():
			var m=METRICS[text.unicode_at(i)-48]
			x.append(pen*size*0.001)
			right=pen+m[3]
			pen+=m[0]
		if runs.size()>1024: runs.clear()
		runs[key]=[text,x,Vector2(-(left+right)*0.0005,(METRICS[0][4]+METRICS[0][2])*0.0005)*size]
	var run=runs[key]
	var start=p+Vector2(plan.x,plan.y)+run[2]
	var screen=g.get_screen_transform()
	start=screen.affine_inverse()*(screen*start).round()
	for i in run[0].length():
		g.draw_char(FONT,start+Vector2(run[1][i],0),run[0][i],size,ink)
