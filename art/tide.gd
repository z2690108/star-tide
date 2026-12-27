extends RefCounted
const Config = preload("res://art/direction.gd")
const Audio = preload("res://art/envelope.gd")
var numbers = preload("res://art/numerals.gd").new()
var quality = 1
var quiet = false
var palette: Array[Color] = []
var old: Array[Color] = []
var target: Array[Color] = []
var index = -1
var source = 0
var weight = 1.0
var blend = 1.0
var bands = Vector3.ZERO
var time = 0.0
var energy = 0.0
var density = 0.0
var pressure = 0.0
var sweep = 1.0
var origin = Vector2.ZERO
var chain = 0
var hold = 0.0
var displayed = 0.0
var events = []
var wall_marks = []
var pad_x = 240.0
var pad_time = 1.0

func _init():
	select(1,true)

func select(wave,instant=false):
	var next = ((wave-1)/Config.WAVES)%Config.THEMES.size()
	if next==index and not instant: return
	source = next if instant else index
	index = next
	old = palette.duplicate()
	target.clear()
	for j in range(1,6): target.append(Color(Config.THEMES[index][j]))
	if instant:
		palette = target.duplicate()
	blend = 1.0 if instant else 0.0
	weight = blend

func reset(wave,score):
	select(wave,true)
	displayed = score
	events.clear()
	wall_marks.clear()
	chain = 0
	hold = 0.0
	energy = 0.0
	density = 0.0
	pressure = 0.0
	sweep = 1.0
	pad_time = 1.0

func crest():
	return sin(blend*PI)*(0.12 if quiet else 1.0)

func tick(dt,g):
	select(g.wave)
	# 按真实帧时间追随分裂和回收，避免镜像、三倍速造成全场亮度阶跃。
	density=lerpf(density,smoothstep(12.,80.,float(g.balls.size())),1.-exp(-dt*14.))
	if blend<1:
		blend = minf(1,blend+dt/Config.TRANSITION)
		weight = smoothstep(0,1,blend)
		for i in palette.size():
			var c=old[i].lerp(target[i],weight)
			if source==2 and index==3:
				var gray=c.get_luminance()
				c=c.lerp(Color(gray,gray,gray),sin(PI*weight))
			palette[i]=c
		if blend==1: source=index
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
	for i in range(wall_marks.size()-1,-1,-1):
		wall_marks[i].age+=dt
		if wall_marks[i].age>=.2: wall_marks.remove_at(i)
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
	# 侧壁短亮段独立于碎片池，同一侧相邻碰撞合并。
	if kind==-1 and not quiet:
		for i in range(wall_marks.size()-1,-1,-1):
			if wall_marks[i].p.distance_squared_to(p)<225:
				wall_marks.remove_at(i)
		if wall_marks.size()>=8: wall_marks.pop_front()
		wall_marks.append({"p":p,"age":0.})
	var limit = 3 if quiet else Config.BURSTS[quality]
	while events.size()>=limit:
		if not broken and kind!=-2: return
		events.pop_front()
	events.append({"p":p,"material":source if weight<0.5 else index,"axis":normal,"center":center,"kind":kind,"broken":broken,"vertices":vertices,"age":0.0,"strength":strength,"serial":chain})

func ink_color():
	return numbers.TEMPERATURE[source].lerp(numbers.TEMPERATURE[index],weight)

func mineral(g,p,b,angle):
	g.cuts.add(g,p,b,angle)
	numbers.draw(g,p,b,ink_color())

# 用历史样点间的四边形保留折点。只扰动外缘和逸散微尘，不平滑穿墙。
var strip = PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
var inks = PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE,Color.WHITE])
var uv = PackedVector2Array()

func trail_limit(count):
	var load=smoothstep(12.,86.,float(count))
	return 3 if quiet else roundi(lerpf(Config.SAMPLES[quality],2.,load))

func sample(ball,count):
	var n=trail_limit(count)
	ball.trail.push_front(ball.p)
	while ball.trail.size()>n: ball.trail.pop_back()

func ribbon(g,ball,offset,c):
	var speed = clampf(ball.v.length()/970,0.0,1.0)
	var n = mini(ball.trail.size(),int(3+speed*Config.SAMPLES[quality]))
	var a = ball.p+offset
	var right = ball.v.normalized().orthogonal()*g.radius*(0.53-0.18*speed)
	var ink = Color(c,(0.42+speed*0.42)*(1.-density*.68))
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
		if i%5==3 and density<.12 and quality>0 and not quiet:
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
		var material = fx.material
		if material==0 and t<0.27 and fx.kind>=0:
			g.draw_arc(p,5+29*(1-exp(-t*8)),0,TAU,32,Color(ink,.42*(1-t/.27)),1,true)
		if material==1 and t<0.14:
			var glint=1-t/0.14
			for spoke in [Vector2(15,-3),Vector2(4,20)]:
				g.draw_line(p-spoke*glint,p+spoke*glint,Color(ink,glint),1.0,true)
		if t<0.15 and material!=4:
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
		if material==4: pieces=mini(4,pieces)
		for i in pieces:
			var spin = i*2.39996+fx.serial*0.84
			var ray = axis.rotated(spin)
			var shift = (ray*(26+9*(i%4))+axis*strength*23)*drift
			shift += Vector2(sin(time*3+spin)*18,32*u-20)*u
			if material==0: shift.y-=38*u*u
			if material==3:
				shift.x+=10*sin(spin+3*u)*u
				shift.y-=40*u
			if material==1: shift.y-=32*u*u
			if material==2: shift+=axis*drift*16+Vector2.DOWN*66*u*u
			if material==4: shift*=0.74
			var pos = center+shift
			var k = maxf(0,1-u*2.65)
			var size = (3.6+i%4)*k
			if material==2:
				ink=Color("ffab4c").lerp(Color("7b251b"),smoothstep(0,.55,u))
				if i%2==0 and k>0:
					g.draw_line(pos,pos+(ray+axis)*k*10,Color(ink,k),1.15,true)
			if material==3:
				g.draw_line(pos,pos+Vector2(2*sin(spin+u),12+i%4)*(1-u),Color(ink,.68*(1-u)),1.1,true)
			if k>0.1 and material!=4 and material!=3:
				var a = ray.rotated(u*8)*size
				var b = a.orthogonal()*0.53
				strip[0]=pos+a
				strip[1]=pos+b
				strip[2]=pos-a*0.8
				strip[3]=pos-b*0.44
				inks[0]=Color(Color("842f20") if material==2 else Color.WHITE,k)
				inks[1]=Color(ink,k)
				inks[2]=Color(palette[3],k*0.36)
				inks[3]=inks[1]
				if material==0:
					inks[1]=Color(ink,.36*k)
					inks[2]=Color(ink,.06*k)
					inks[3]=Color(ink,.52*k)
				if material==2:
					inks[1]=Color("38191a",k)
					inks[2]=Color("571b19",k)
				g.draw_primitive(strip,inks,uv)
			g.draw_circle(pos,(0.94 if material==4 else 1.23)-u*0.65,Color(ink,0.74*(1-u)))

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
	ball.trail.push_front(p)
	if ball.trail.size()>trail_limit(count): ball.trail.pop_back()
