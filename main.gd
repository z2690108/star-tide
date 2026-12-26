extends Node2D

const ICE = Color("61ffdb")
const GOLD = Color("ffcc65")
const LILAC = Color("cf9aff")
const RED = Color("ff6483")
const PALE = Color("acbfe3")
const INK = Color("080e26")
const ORIGIN = Vector2(240, 139)
const LIMIT = 181
const HALF = 28
const R = 7
const COLORS = [Color("59bcff"), ICE, GOLD, LILAC]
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

func add_block(cell,hp,kind):
	blocks[cell] = {"hp":hp,"kind":kind,"flash":0.0}

func center(cell):
	return Vector2(48+64*cell.x,214+64*cell.y)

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
	elif p.y < 90 and p.x > 398:
		help = true
	elif state == LOST:
		if Rect2(103,480,274,66).has_point(p): reset()
	elif state == FLIGHT:
		fast = not fast
	elif state == AIM and p.y > LIMIT:
		aiming = true
		point_at(p)

func point_at(p):
	if aiming:
		direction = Vector2.DOWN.rotated(clampf((p-ORIGIN).angle()-PI/2,-1.19,1.19))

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
	effects.append([center(cell),COLORS[b.kind],0.0])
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

# Each substep is shorter than the ball radius. Resolve against the nearest
# point on each square so the corners deflect the ball radially.
func move_ball(ball,dt):
	var p = ball.p + ball.v * dt
	var v = ball.v
	if p.x < 23 or p.x > 457:
		p.x = clampf(p.x,23,457)
		v.x *= -1
	if p.y > 753:
		p.y = 753
		v.y = -absf(v.y)
	var grid = Vector2i(roundi((p.x-48)/64),roundi((p.y-214)/64))
	for x in range(grid.x-1,grid.x+2):
		for y in range(grid.y-1,grid.y+2):
			var cell = Vector2i(x,y)
			if not blocks.has(cell): continue
			var rel = p-center(cell)
			var diff = rel-rel.clamp(-Vector2.ONE*HALF,Vector2.ONE*HALF)
			if diff.length_squared() >= R*R: continue
			var n = diff.normalized()
			p += n*(R-diff.length()+0.02)
			if v.dot(n) < 0:
				v = v.bounce(n)
				hit(cell,2 if boost > 0 else 1)
	ball.p = p
	ball.v = v
	return p.y < ORIGIN.y and v.y < 0

func advance():
	boost = 3 if next_boost else maxi(0,boost-1)
	next_boost = false
	var shifted = {}
	for cell in blocks:
		shifted[cell+Vector2i.UP] = blocks[cell]
	blocks = shifted
	for cell in blocks:
		if center(cell).y-HALF <= LIMIT:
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
				balls.append({"p":ORIGIN,"v":direction*740,"trail":[],"age":0.0})
				pending -= 1
				delay = 0.095
			for ball in balls.duplicate():
				ball.age += dt
				ball.trail.push_front(ball.p)
				if ball.trail.size()>7: ball.trail.pop_back()
				for step in 4:
					if move_ball(ball,dt/4) or ball.age > 10:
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
	draw_rect(Rect2(0,0,480,840),Color("070c21"))
	for i in range(28,0,-1):
		draw_circle(Vector2(385,385),i*12,Color("6346db",0.013))
		draw_circle(Vector2(42,585),i*11,Color("0db8ff",0.01))
	for i in 165:
		var p = Vector2((i*163)%477,(i*i*13+i*37)%837)
		var c = Color(PALE,0.45+0.25*sin(clock*1.7+i))
		draw_circle(p,0.6+i%3*0.42,c)
		if i%19==0:
			draw_line(p-Vector2(0,5),p+Vector2(0,5),c)
			draw_line(p-Vector2(4,0),p+Vector2(4,0),c)
	var planet = Vector2(384,310)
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
	var c = COLORS[b.kind]
	if b.kind == PLAIN and b.hp > 3: c = Color("ff899c") if b.hp>7 else Color("9499ff")
	var rect = Rect2(p-Vector2(28,28),Vector2(56,56))
	box(rect.grow(3),Color(c,0.08),Color(c,0.05),13)
	box(rect,INK.lerp(c,0.23+b.flash*4),c)
	draw_colored_polygon(PackedVector2Array([p+Vector2(-24,-15),p+Vector2(-15,-24),p+Vector2(16,-24),p+Vector2(24,-16),p+Vector2(-24,10)]),Color(c,0.075))
	draw_line(p+Vector2(-16,-23),p+Vector2(16,-23),Color(c,0.48),2)
	if b.kind:
		label(["","+1","×2","星爆"][b.kind],p.x,p.y-6,14,c)
	label(str(b.hp),p.x,p.y+(19 if b.kind else 9),24 if b.hp<100 else 19)

func guide():
	var pos = ORIGIN
	var v = direction
	for i in 240:
		pos += v*4
		if pos.x<23 or pos.x>457:
			pos.x = clampf(pos.x,23,457)
			v.x *= -1
		if pos.y>=753: break
		var cell = Vector2i(roundi((pos.x-48)/64),roundi((pos.y-214)/64))
		if blocks.has(cell):
			var d = pos-center(cell)
			if (d-d.clamp(-Vector2.ONE*28,Vector2.ONE*28)).length()<=R: break
		if i%4 == 0: draw_circle(pos,2.6,Color(ICE,0.85 if aiming else 0.5))
	draw_arc(pos,9,0,TAU,32,ICE,2,true)

func _draw():
	sky()
	draw_rect(Rect2(0,0,480,87),Color("0e1633"))
	label("星 潮",63,43,27,ICE)
	label("STAR TIDE",63,65,12,PALE)
	label("回合",171,31,14,PALE)
	label("%02d"%wave,171,65,27)
	label("得分",305,31,14,PALE)
	label("%05d"%score,305,65,27)
	draw_circle(Vector2(435,44),21,Color("243258"))
	label("?",435,52,22)
	draw_line(Vector2(16,87),Vector2(464,87),Color("28375d"),2)
	for x in [16,464]:
		draw_line(Vector2(x,LIMIT),Vector2(x,760),Color("34456e"),2)
	draw_line(Vector2(16,760),Vector2(464,760),PALE,2)
	draw_dashed_line(Vector2(16,LIMIT),Vector2(464,LIMIT),RED,2,8)
	label("警戒线",51,169,14,RED)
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
	label("×%d"%count,286,146,20,ICE)
	if boost: label("双倍 · %d"%boost,401,144,16,GOLD)
	elif next_boost: label("双倍就绪",401,144,15,GOLD)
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
		box(Rect2(128,90,224,32),INK,ICE)
		label(toast,240,113,16,ICE)
	if state == FLIGHT:
		label("3× 加速中 · 点击恢复" if fast else "点击画面加速 ",240,792,18,ICE)
	else:
		label("按住瞄准 · 松开发射",240,792,18)
	label("+1 加球",90,823,15,ICE)
	label("×2 双倍",240,823,15,GOLD)
	label("星爆 扩散",390,823,15,LILAC)
	if help or state == LOST:
		draw_rect(Rect2(0,0,480,840),Color(INK,0.78))
		box(Rect2(34,214,412,390),Color("111b3b"),Color("465c93"),24)
		if help:
			label("飞行手册",240,272,28,ICE)
			var lines = ["按住场地瞄准，松开发射","滑到警戒线上方松手可取消","每次碰撞减 1，归零击碎","每轮上升一格，触线即结束","+1  本局永久增加一个球","×2  接下来三回合伤害翻倍","星爆  周围八格各受 1 点伤害","点击继续"]
			for i in lines.size(): label(lines[i],240,319+i*35,18,[Color.WHITE,PALE,Color.WHITE,RED,ICE,GOLD,LILAC,PALE][i])
		else:
			label("防线失守",240,298,32,RED)
			label("%d"%score,240,380,50)
			label("回合 %d   ·   最高分 %d"%[wave,best],240,430,19,PALE)
			box(Rect2(103,480,274,66),ICE,ICE,18)
			label("再来一局",240,522,22,INK)
