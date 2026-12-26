extends Node2D

const ICE = Color("61ffdb")
const GOLD = Color("ffcc65")
const LILAC = Color("cf9aff")
const RED = Color("ff6483")
const PALE = Color("acbfe3")
const INK = Color("080e26")
const ORIGIN = Vector2(240, 108)
const LIMIT = 140
const GRAVITY = 820.0
const LAUNCH = 520.0
const BOUNCE = 0.63
const STEP = 1.0 / 240
const AMBER = Color("ffb732")
const LEMON = Color("ffe453")
const R = 7
const COLORS = [AMBER, ICE, GOLD, LILAC]
const FONT = preload("res://Orbit.otf")
enum { AIM, FLIGHT, RISE, LOST }
enum { PLAIN, EXTRA, POWER, NOVA }
var state = AIM
var blocks = {}
var balls = []
var effects = []
var count = 1
var wave = 1
var boost = 0
var score = 0
var best = 0
var pending = 0
var delay = 0.0
var timer = 0.0
var elapsed = 0.0
var clock = 0.0
var aiming = false
var fast = false
var help = false
var direction = Vector2.DOWN
var next_boost = false
var touch_id = -1
var toast = ""
var toast_time = 0.0

func _ready():
	var save = ConfigFile.new()
	if save.load("user://record.cfg") == OK:
		best = save.get_value("game","best",0)
	reset()

func reset():
	elapsed = 0.0
	state = AIM
	blocks.clear()
	balls.clear()
	effects.clear()
	count = 1
	wave = 1
	score = 0
	boost = 0
	pending = 0
	next_boost = false
	direction = Vector2.DOWN
	aiming = false
	toast_time = 0
	timer = 0
	for entry in [[1,5,2,0],[3,5,1,1],[5,5,2,0],[0,6,1,0],[2,6,2,0],[4,6,1,3],[6,6,1,0],[1,7,2,0],[3,7,1,0],[5,7,2,2],[0,8,2,0],[2,8,1,0],[4,8,2,0],[6,8,1,0]]:
		add_block(Vector2i(entry[0],entry[1]),entry[2],entry[3])

# Geometry is generated once per brick. Rising moves the cell without
# changing its outline, collision normals or the position of its number.
func add_block(cell,hp,kind):
	var sides = [0,3,4,4,5].pick_random() if kind == PLAIN else 0
	var radius = 27.0 if sides == 0 else 31.0
	var vertices = PackedVector2Array()
	var angle = randf_range(-PI,PI)
	for i in sides:
		vertices.append(Vector2.UP.rotated(angle + TAU*i/sides)*radius)
	var color = COLORS[kind]
	if kind == PLAIN:
		color = AMBER.lerp(LEMON,randf())
	blocks[cell] = {"hp":hp,"kind":kind,"flash":0.0,"vertices":vertices,"radius":radius,"color":color}

func center(cell):
	return Vector2(48+64*cell.x,176+64*cell.y)

func _input(e):
	if e is InputEventScreenTouch:
		if e.pressed and touch_id == -1:
			touch_id = e.index
			press(e.position)
		elif not e.pressed and e.index == touch_id:
			touch_id = -1
			if e.canceled: aiming = false
			release(e.position)
	elif e is InputEventScreenDrag and e.index == touch_id:
		point_at(e.position)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and touch_id == -1:
		if e.pressed: press(e.position)
		else: release(e.position)
	elif e is InputEventMouseMotion and touch_id == -1:
		point_at(e.position)

func press(p):
	if help:
		help = false
	elif p.y < 64 and (p.x > 398 or p.x < 82):
		help = true
		queue_redraw()
	elif state == LOST:
		if Rect2(103,480,274,66).has_point(p): reset()
	elif state == FLIGHT:
		fast = not fast
	elif state == AIM and p.y > LIMIT:
		aiming = true
		point_at(p)

func point_at(p):
	if aiming:
		# Solve for the shallow launch that crosses the finger under gravity.
		# Clamp near the top so shots always start downwards.
		var d = p-ORIGIN
		var speed2 = LAUNCH*LAUNCH
		var disc = speed2*speed2 + 2*GRAVITY*d.y*speed2 - GRAVITY*GRAVITY*d.x*d.x
		var t2 = 2*d.length_squared()/maxf(1,speed2+GRAVITY*d.y+sqrt(maxf(0,disc)))
		var slope = atan2(d.x,d.y-GRAVITY*t2*0.5)
		direction = Vector2.DOWN.rotated(-clampf(slope,-1.46,1.46))

func release(p):
	if not aiming: return
	point_at(p)
	aiming = false
	if p.y <= LIMIT: return
	state = FLIGHT
	timer = 0
	delay = 0
	pending = count
	fast = false
	toast_time = 0

func hit(cell,damage):
	if not blocks.has(cell): return
	var b = blocks[cell]
	score += mini(b.hp,damage)*10
	b.hp -= damage
	b.flash = 0.13
	if b.hp > 0: return
	blocks.erase(cell)
	effects.append([center(cell),b.color,0.0])
	if b.kind == PLAIN: return
	toast_time = 1.45
	match b.kind:
		EXTRA:
			count += 1
			toast = "弹球 +1"
		POWER:
			next_boost = true
			toast = "双倍伤害 · 3 回合"
		NOVA:
			toast = "星爆！"
			for other in blocks.keys():
				if (cell-other).length_squared() <= 2: hit(other,1)

# Return the minimum separation vector for the ball, including at vertices.
# A zero vector indicates a miss. Vertices wind clockwise on screen.
func separation(local: Vector2, b) -> Vector2:
	var reach = b.radius + R
	if local.length_squared() >= reach*reach: return Vector2.ZERO
	if b.vertices.is_empty():
		return local.normalized()*(reach-local.length())
	var nearest = Vector2.INF
	for i in b.vertices.size():
		var a = b.vertices[i-1]
		var end = b.vertices[i]
		var diff = local - Geometry2D.get_closest_point_to_segment(local,a,end)
		if diff.length_squared() < nearest.length_squared(): nearest = diff
	if nearest.length_squared() >= R*R: return Vector2.ZERO
	return nearest.normalized()*(R-nearest.length())

func drain_y(x):
	return 773.0 - 29.0*pow((x-240.0)/224.0,2)

# Aim and play share the same integrator. Preview stops at the first tile
# and must never change health, score or rewards.
func move_ball(ball,dt,preview=false):
	var v = ball.v + Vector2.DOWN*GRAVITY*dt
	var p = ball.p + v*dt
	if p.x < 23 or p.x > 457:
		p.x = clampf(p.x,23,457)
		v.x *= -1
	if p.y < ORIGIN.y:
		p.y = ORIGIN.y
		v.y = absf(v.y)*BOUNCE
	var grid = Vector2i(roundi((p.x-48)/64),roundi((p.y-176)/64))
	for x in range(grid.x-1,grid.x+2):
		for y in range(grid.y-1,grid.y+2):
			var cell = Vector2i(x,y)
			if not blocks.has(cell): continue
			var push = separation(p-center(cell),blocks[cell])
			if push.is_zero_approx(): continue
			var n = push.normalized()
			p += push + n*0.02
			var incoming = v.dot(n)
			if incoming >= 0: continue
			if preview:
				ball.p = p
				return true
			# Dampen only the normal component. A small kick avoids resting
			# contacts scoring a hit every physics tick.
			v += n*(maxf(145,-incoming*BOUNCE)-incoming)
			hit(cell,2 if boost > 0 else 1)
	ball.p = p
	ball.v = v
	return p.y >= drain_y(p.x)

func advance():
	boost = 3 if next_boost else maxi(0,boost-1)
	next_boost = false
	var shifted = {}
	for cell in blocks:
		shifted[cell+Vector2i.UP] = blocks[cell]
	blocks = shifted
	for cell in blocks:
		if cell.y < 0:
			state = LOST
			if score > best:
				best = score
				var save = ConfigFile.new()
				save.set_value("game","best",best)
				save.save("user://record.cfg")
			return
	wave += 1
	var slots = range(7)
	slots.shuffle()
	var reward = EXTRA if wave%2 == 0 else (NOVA if wave%4 == 3 else POWER)
	for i in range(mini(5,3+wave/10)):
		var hp = randi_range(1,2+int(wave*0.52))
		add_block(Vector2i(slots[i],8),mini(hp,1+wave/6) if i==0 else hp,reward if i==0 else PLAIN)
	state = AIM

func _physics_process(dt):
	if help: return
	clock += dt
	if state != LOST: elapsed += dt
	toast_time -= dt
	for b in blocks.values(): b.flash = maxf(0,b.flash-dt)
	for fx in effects.duplicate():
		fx[2] += dt
		if fx[2] > 0.42: effects.erase(fx)
	if state == RISE:
		timer += dt
		if timer >= 0.32: advance()
	elif state == FLIGHT:
		for tick in range(3 if fast else 1):
			timer += dt
			delay -= dt
			if pending > 0 and delay <= 0:
				balls.append({"p":ORIGIN,"v":direction*LAUNCH,"trail":[]})
				pending -= 1
				delay = 0.095
			for ball in balls.duplicate():
				ball.trail.push_front(ball.p)
				if ball.trail.size()>7: ball.trail.pop_back()
				for step in 4:
					if move_ball(ball,dt/4):
						balls.erase(ball)
						break
			if pending == 0 and balls.is_empty():
				state = RISE
				timer = 0
				break
	queue_redraw()

func label(s,x,y,size,ink=Color.WHITE):
	var width = FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	draw_string(FONT,Vector2(round(x-width/2),y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,ink)

func box(rect,fill,border,radius=10):
	var style = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	draw_style_box(style,rect)

func glow(p,r,c):
	for i in range(6,0,-1):
		draw_circle(p,r*i/6,Color(c,0.05))

func sky():
	draw_rect(Rect2(0,0,480,840),Color("040714"))
	for i in range(28,0,-1):
		draw_circle(Vector2(385,385),i*12,Color("6346db",0.007))
		draw_circle(Vector2(42,585),i*11,Color("0db8ff",0.005))
	for i in 165:
		var p = Vector2((i*163)%477,(i*i*13+i*37)%837)
		var c = Color(PALE,0.45+0.25*sin(clock*1.7+i))
		draw_circle(p,0.6+i%3*0.42,c)
		if i%19==0:
			draw_line(p-Vector2(0,5),p+Vector2(0,5),c)
			draw_line(p-Vector2(4,0),p+Vector2(4,0),c)
	var planet = Vector2(368,304)
	draw_set_transform(planet,-0.36,Vector2(1,0.24))
	draw_arc(Vector2.ZERO,104,PI,TAU,64,Color("413d80"),9,true)
	draw_set_transform(Vector2.ZERO)
	draw_circle(planet,63,Color("7268bc"),true,-1,true)
	for i in 25:
		draw_circle(planet+Vector2(i*0.6,i*0.85),62-i*0.42,Color("15163a",0.15))
	draw_set_transform(planet,-0.36,Vector2(1,0.24))
	draw_arc(Vector2.ZERO,104,0,PI,64,Color("6961aa"),9,true)
	draw_arc(Vector2.ZERO,112,0,PI,64,Color("8784c9"),2,true)
	draw_set_transform(Vector2.ZERO)

func brick(p,b):
	var c = b.color.lerp(Color.WHITE,b.flash*5)
	if b.kind == PLAIN:
		if b.vertices.is_empty():
			draw_circle(p,b.radius,c,true,-1,true)
		else:
			var poly = b.vertices.duplicate()
			for i in poly.size(): poly[i] += p
			draw_colored_polygon(poly,c)
			poly.append(poly[0])
			draw_polyline(poly,c,1.2,true)
		var size = 22 if b.hp < 10 else 17
		if b.vertices.size() == 3 and b.hp >= 10: size = 14
		label(str(b.hp),p.x,p.y+round(size*0.37),size,INK)
	else:
		draw_circle(p,26,INK)
		draw_circle(p,24,Color(c,0.17))
		for i in 8:
			var start = clock*0.6+i*PI/4
			draw_arc(p,26,start,start+0.56,10,c,3,true)
		label(["","+1","×2","星爆"][b.kind],p.x,p.y-3,13,c)
		label(str(b.hp),p.x,p.y+17,19)

func guide():
	var probe = {"p":ORIGIN,"v":direction*LAUNCH}
	var last = ORIGIN
	for i in 480:
		if move_ball(probe,STEP,true): break
		if probe.p.distance_to(last)>16:
			draw_circle(probe.p,2.45,Color(ICE,0.95 if aiming else 0.48))
			last = probe.p
	draw_arc(probe.p,R,0,TAU,32,ICE,2,true)

func arena():
	draw_circle(Vector2(35,33),18,Color("263149"))
	for x in [31,39]:
		draw_line(Vector2(x,26),Vector2(x,40),Color.WHITE,4)
	label("星 潮   /   STAR TIDE",240,40,18,ICE)
	label("?",445,41,22,PALE)
	var rail = Color("586783")
	for sign_x in [-1,1]:
		var x = 240+sign_x*224
		draw_polyline(PackedVector2Array([Vector2(x,744),Vector2(x,64),Vector2(240+sign_x*33,128),Vector2(240+sign_x*33,LIMIT)]),rail,3,true)
		for i in 3:
			var a = Vector2(x,731-i*12)
			draw_colored_polygon(PackedVector2Array([a+Vector2(-6,4),a+Vector2(6,4),a-Vector2(0,3)]),Color(ICE,0.85-0.23*i))
	var rim = PackedVector2Array()
	for x in range(16,465,4): rim.append(Vector2(x,drain_y(x)))
	draw_polyline(rim,rail,3,true)
	draw_dashed_line(Vector2(16,LIMIT),Vector2(464,LIMIT),Color(RED,0.78),1.6,7)
	label("时间",57,103,13,PALE)
	label("%02d:%02d"%[int(elapsed)/60,int(elapsed)%60],61,128,20)
	label("回合",424,103,13,PALE)
	label("%02d"%wave,424,129,23)
	label("%05d"%score,240,72,20)
	label("×%d"%count,305,112,17,ICE)
	if boost: label("双倍 · %d"%boost,160,112,15,GOLD)
	elif next_boost: label("双倍就绪",160,112,14,GOLD)

func _draw():
	sky()
	arena()
	for cell in blocks:
		var p = center(cell)
		if state == RISE: p.y -= smoothstep(0,0.32,timer)*64
		brick(p,blocks[cell])
	if state == AIM: guide()
	var tint = GOLD if boost else ICE
	glow(ORIGIN,42,tint)
	draw_arc(ORIGIN,22,-PI*1.15,PI*0.15,40,tint,4,true)
	draw_circle(ORIGIN,10,tint)
	draw_circle(ORIGIN,7,Color.WHITE)
	for ball in balls:
		for i in ball.trail.size():
			draw_circle(ball.trail[i],7-i*0.8,Color(tint,0.5-i*0.065))
		glow(ball.p,21,tint)
		draw_circle(ball.p,R,Color.WHITE)
	for fx in effects:
		var u = fx[2]/0.42
		for i in 12:
			draw_circle(fx[0]+Vector2.RIGHT.rotated(i*PI/6)*(15+u*52),4*(1-u),fx[1])
	if toast_time>0:
		box(Rect2(128,12,224,39),INK,ICE)
		label(toast,240,38,16,ICE)
	if state == FLIGHT:
		label("3× 加速中 · 点击恢复" if fast else "点击画面加速 ",240,800,17,ICE)
	else:
		label("按住瞄准 · 松开发射",240,800,17)
	label("+1 加球",90,823,15,ICE)
	label("×2 双倍",240,823,15,GOLD)
	label("星爆 扩散",390,823,15,LILAC)
	if help or state == LOST:
		draw_rect(Rect2(0,0,480,840),Color(INK,0.78))
		box(Rect2(34,214,412,390),Color("111b3b"),Color("465c93"),24)
		if help:
			label("暂停 · 飞行手册",240,267,26,ICE)
			label("v1.1.0",240,291,13,PALE)
			var lines = ["按住场地瞄准，松开发射","滑到警戒线上方松手可取消","弹球向下落，底部收球","每轮上升一格，触线即结束","+1  本局永久增加一个球","×2  接下来三回合伤害翻倍","星爆  周围八格各受 1 点伤害","点击继续"]
			for i in lines.size(): label(lines[i],240,319+i*35,18,[Color.WHITE,PALE,Color.WHITE,RED,ICE,GOLD,LILAC,PALE][i])
		else:
			label("防线失守",240,298,32,RED)
			label("%d"%score,240,380,50)
			label("回合 %d   ·   最高分 %d"%[wave,best],240,430,19,PALE)
			box(Rect2(103,480,274,66),ICE,ICE,18)
			label("再来一局",240,522,22,INK)
