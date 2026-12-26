extends RefCounted
const Config = preload("res://art/direction.gd")
const Audio = preload("res://art/envelope.gd")
var quality = 1
var quiet = false
var palette: Array[Color] = []
var old: Array[Color] = []
var target: Array[Color] = []
var index = -1
var fold = 0.0
var last_fold = 0.0
var blend = 1.0
var bands = Vector3.ZERO
var time = 0.0
var energy = 0.0
var pressure = 0.0
var sweep = 1.0
var origin = Vector2.ZERO
var chain = 0
var hold = 0.0
var displayed = 0.0
var events = []
var pad_x = 240.0
var pad_time = 1.0

func _init():
	select(1,true)

func select(wave,instant=false):
	var next = ((wave-1)/Config.WAVES)%Config.THEMES.size()
	if next==index and not instant: return
	index = next
	last_fold = fold
	old = palette.duplicate()
	target.clear()
	for j in range(1,6): target.append(Color(Config.THEMES[index][j]))
	if instant:
		palette = target.duplicate()
		fold = index
	blend = 1.0 if instant else 0.0

func reset(wave,score):
	select(wave,true)
	displayed = score
	events.clear()
	chain = 0
	hold = 0.0
	energy = 0.0
	pressure = 0.0
	sweep = 1.0
	pad_time = 1.0

func crest():
	return sin(blend*PI)*(0.12 if quiet else 1.0)

func tick(dt,g):
	select(g.wave)
	if blend<1:
		blend = minf(1,blend+dt/Config.TRANSITION)
		var k = smoothstep(0,1,blend)
		for i in palette.size(): palette[i]=old[i].lerp(target[i],k)
		fold = lerpf(last_fold,index,k)
	var music = g.feedback.music
	var level = Vector3.ZERO
	if music.playing and g.feedback.enabled[0]:
		var pos = int(music.get_playback_position()*Audio.RATE)%Audio.DATA.size()
		var value = Audio.DATA[pos]
		level = Vector3(value>>16,(value>>8)&255,value&255)/255.0
	bands = bands.lerp(level*(0.2 if quiet else 1.0),1-exp(-dt*6))
	hold = maxf(0,hold-dt)
	if hold==0: chain=0
	var speed = 0.0
	for ball in g.balls: speed=maxf(speed,ball.v.length_squared())
	var drive = pressure+minf(0.14,chain*0.03)+minf(0.19,sqrt(speed)*0.00016)+bands.x*0.1+crest()*0.45
	drive += 0.08*float((g.wave-1)%Config.WAVES)/Config.WAVES
	energy = lerpf(energy,minf(1,drive)*(0.2 if quiet else 1.0),1-exp(-dt*5))
	pressure *= exp(-dt*1.65)
	time += dt*Config.DRIFT*(0.15 if quiet else 1+energy*0.75)
	sweep = minf(1,sweep+dt*1.3)
	pad_time += dt
	displayed = lerpf(displayed,g.score,1-exp(-dt*18))
	if absf(g.score-displayed)<0.8 or quiet: displayed=g.score
	for i in range(events.size()-1,-1,-1):
		events[i].age += dt
		if events[i].age >= Config.DUST: events.remove_at(i)

func contact(p,normal,velocity,center,kind,broken,vertices=null):
	var strength = clampf(velocity.length()/850,0.35,1.15)
	if broken:
		chain += 1
		hold = Config.COMBO
	if kind == -2:
		if absf(p.x-240)<10: pressure+=0.13
		pad_x = p.x
		pad_time = 0
	pressure = minf(1.45,pressure+strength*(0.04 if kind==-1 else 0.12)+(0.24 if broken else 0)+(0.16 if kind>0 or kind==-2 else 0))
	if not quiet and (broken or kind==-2):
		origin = p
		sweep = 0.0
	var limit = 3 if quiet else Config.BURSTS[quality]
	while events.size()>=limit:
		if not broken and kind!=-2: return
		events.pop_front()
	events.append({"p":p,"axis":normal,"center":center,"kind":kind,"broken":broken,"vertices":vertices,"age":0.0,"strength":strength,"serial":chain})

# 重复使用绘制缓冲，避免每个砖块每帧创建一套顶点数组。
var outer = PackedVector2Array()
var inner = PackedVector2Array()
var colors = PackedColorArray()
var facets = PackedColorArray()

func mineral(g,p,b):
	var phase = time*0.61+p.x*0.009+p.y*0.005
	var light = 0.5+0.5*sin(phase)
	var flash = b.flash*4.6
	var wear = 1.0-float(b.hp)/maxi(b.hp,b.get("initial_hp",b.hp))
	# 黑曜石的暗面更深，极光陶瓷的漫反射更柔和。
	var glass = maxf(0,1-absf(fold-2.0))
	var ceramic = maxf(0,1-absf(fold-3.0))
	var near = 0.0
	if not quiet and g.balls.size()<=8 and quality>0:
		for ball in g.balls:
			near = maxf(near,1.0-ball.p.distance_squared_to(p)/9500.0)
	var c = palette[3].lerp(palette[2],0.14*light+0.10*energy)
	var rim = c.lerp(Color.WHITE,0.16+flash+near*0.18)
	var face = palette[0].lerp(c,0.26+0.13*light+flash*0.46+near*0.085-0.09*glass+0.04*ceramic)
	var shade = palette[0].lerp(c,0.13)
	var sides = b.vertices.size()
	if sides==0:
		g.draw_circle(p,b.radius,face,true,-1,true)
		g.draw_arc(p,b.radius,0,TAU,48,c,1.0,true)
		g.draw_arc(p,b.radius-2.2,3.47,5.7,20,rim,1.3,true)
		g.draw_arc(p,b.radius-3,0.15,2.82,24,shade,3,true)
	else:
		outer.resize(sides)
		inner.resize(sides)
		colors.resize(sides)
		facets.resize(sides)
		for i in sides:
			var v = b.vertices[i]
			outer[i]=p+v
			inner[i]=p+v*0.88
			var k = clampf(0.5-(v.y+v.x*0.42)/58,0,1)
			colors[i]=shade.lerp(rim,k)
			facets[i]=shade.lerp(face,0.26+k*0.74)
		g.draw_polygon(outer,colors)
		g.draw_polygon(inner,facets)
		outer.append(outer[0])
		g.draw_polyline(outer,Color(c,0.87),1.1,true)
	# 裂纹沿边缘向内部延展，限制在数字留白区之外。
	if wear>0.05:
		var start = b.vertices[0] if sides else Vector2(-20,-17)
		var edge = p+start*0.94
		var mid = p+start*(0.92-wear*0.33)+start.orthogonal()*0.09
		var end = p+start*(0.89-wear*0.47)
		g.draw_line(edge,mid,Color(rim,0.8),1.1,true)
		g.draw_line(mid,end,Color(rim,0.64),1.0,true)
	var size = 19 if b.hp<10 else 16
	if sides==3 and b.hp>=10: size=14
	if b.hp>=1000: size=12
	g.label(str(b.hp),p.x,p.y+round(size*0.37),size,Color("edf3f6"))

# 用历史样点间的四边形保留折点。只扰动外缘和逸散微尘，不平滑穿墙。
var strip = PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
var inks = PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE,Color.WHITE])
var uv = PackedVector2Array()

func sample(ball,count):
	if count>64:
		ball.trail.clear()
		return
	var n = 3 if quiet or count>24 else Config.SAMPLES[quality]
	ball.trail.push_front(ball.p)
	while ball.trail.size()>n: ball.trail.pop_back()

func ribbon(g,ball,offset,c):
	if g.balls.size()>64: return
	var speed = clampf(ball.v.length()/970,0.0,1.0)
	var n = mini(ball.trail.size(),int(3+speed*Config.SAMPLES[quality]))
	var a = ball.p+offset
	var right = ball.v.normalized().orthogonal()*g.radius*(0.53-0.18*speed)
	var ink = Color(c,0.42+speed*0.42)
	for i in n:
		var b = ball.trail[i]+offset
		if a.distance_squared_to(b)<0.01: continue
		var u = 1-float(i+1)/n
		var flutter = 1.0 if quiet else 1+0.09*sin(b.x*0.17+time*7+i)
		var next = (a-b).normalized().orthogonal()*g.radius*(0.53-0.18*speed)*u*flutter
		var dim = Color(c,ink.a*float(n-i-1)/(n-i))
		strip[0]=a-right
		strip[1]=a+right
		strip[2]=b+next
		strip[3]=b-next
		inks[0]=ink
		inks[1]=ink
		inks[2]=dim
		inks[3]=dim
		g.draw_primitive(strip,inks,uv)
		if i%5==3 and g.balls.size()<12 and not quiet:
			var dust = b+next*(3.0*sin(time*8+i*4+b.x*0.04))
			g.draw_line(dust,dust+(a-b)*0.23,Color(c,u*0.7),1,true)
		right=next
		a=b
		ink=dim

func render(g,offset):
	for fx in events:
		var t = fx.age
		var p = fx.p+offset
		var center = fx.center+offset
		var ink = palette[4] if fx.kind>0 else palette[2]
		var strength = fx.strength
		if t<0.105:
			var flash = 1-smoothstep(Config.FLASH,0.105,t)
			g.glow(p,(11+16*strength)*flash,ink)
			g.draw_circle(p,3.5*flash,Color(Color.WHITE,flash))
		if quiet: continue
		var axis = fx.axis
		if t<0.15:
			for i in (4 if fx.broken else 2):
				var dir = axis.rotated((i-1.5)*0.59+0.28)
				var spot = p+dir*strength*(1-exp(-t*11))*(14+7*i)
				g.draw_line(spot,spot+dir*6,Color(ink,1-t/0.15),1.35,true)
		if not fx.broken and fx.kind!=-2: continue
		if t<0.32 and (fx.kind!=0 or fx.serial>=3):
			g.draw_arc(p,9+54*(1-exp(-t*7)),0,TAU,36,Color(ink,0.46*(1-t/0.32)),1.1,true)
		if not fx.broken: continue
		if t<0.115:
			var fade = 1-smoothstep(0.055,0.115,t)
			if fx.vertices!=null and not fx.vertices.is_empty():
				var hull = fx.vertices.duplicate()
				for i in hull.size(): hull[i]+=center
				g.draw_colored_polygon(hull,Color(ink,0.48*fade))
			else:
				g.draw_circle(center,26,Color(ink,0.42*fade))
			var tip = p.lerp(center,smoothstep(0.0,Config.CRACK,t))
			g.draw_line(p,tip,Color(Color.WHITE,fade),1.7,true)
			for i in 3:
				g.draw_line(tip,tip+axis.rotated(i*2.1)*t*170,Color(ink,fade),1,true)
		if t<0.06: continue
		var u = (t-0.06)/(Config.DUST-0.06)
		var drift = 1-exp(-u*5)
		var pieces = 3 if events.size()>6 else Config.SHARDS[quality]
		for i in pieces:
			var spin = i*2.39996+fx.serial*0.84
			var ray = axis.rotated(spin)
			var shift = (ray*(26+9*(i%4))+axis*strength*23)*drift
			shift += Vector2(sin(time*3+spin)*18,32*u-20)*u
			var pos = center+shift
			var k = maxf(0,1-u*2.65)
			var size = (3.6+i%4)*k
			if k>0.1:
				var a = ray.rotated(u*8)*size
				var b = a.orthogonal()*0.53
				strip[0]=pos+a
				strip[1]=pos+b
				strip[2]=pos-a*0.8
				strip[3]=pos-b*0.44
				inks[0]=Color(Color.WHITE,k)
				inks[1]=Color(ink,k)
				inks[2]=Color(palette[3],k*0.36)
				inks[3]=inks[1]
				g.draw_primitive(strip,inks,uv)
			g.draw_circle(pos,1.23-u*0.65,Color(ink,0.74*(1-u)))

func paddle(g,width):
	var k = 0.0 if quiet else maxf(0,1-pad_time/0.31)
	var y = g.board_h-57
	var mid = Vector2(240,y)
	var left = mid-Vector2(width/2,0)
	var right = mid+Vector2(width/2,0)
	var ink = palette[2]
	var compression = sin(pad_time*35)*k*2
	g.draw_line(left+Vector2.DOWN*3,right+Vector2.DOWN*3,Color(ink,0.24),7-compression)
	g.draw_line(left,right,ink,2,true)
	var reach = width*(1-k)
	var at = Vector2(pad_x,y)
	if k>0:
		g.glow(at,32*k,ink)
		g.draw_line(Vector2(maxf(left.x,pad_x-reach),y),Vector2(minf(right.x,pad_x+reach),y),Color(Color.WHITE,k),3,true)
	for tip in [left,right]: g.draw_circle(tip,2.3,ink)

func corner(ball,p,count):
	if count<=64:
		ball.trail.push_front(p)
		if ball.trail.size()>Config.SAMPLES[quality]: ball.trail.pop_back()
