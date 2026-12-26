extends Node2D

const Balance = preload("res://balance.gd")
const ICE = Color("61ffdb")
const GOLD = Color("ffcc65")
const LILAC = Color("cf9aff")
const RED = Color("ff6483")
const PALE = Color("acbfe3")
const INK = Color("080e26")
const ORIGIN = Vector2(240, 60)
const LIMIT = 92
const GRAVITY = 820.0
const LAUNCH = 520.0
const BOUNCE = 0.63
const STEP = 1.0 / 240
const AMBER = Color("ffb732")
const LEMON = Color("ffe453")
const FONT = preload("res://Orbit.otf")
enum { AIM, FLIGHT, RISE, LOST }
enum { PLAIN, EXTRA, POWER, NOVA, ATTACK, SIZE, PAD, CRIT, PIERCE, SPLIT, MIRROR, GIANT, FREEZE, FLOAT, SPRING, ROW, COLUMN, CROSS }
const COLORS = [AMBER, ICE, GOLD, LILAC, RED, Color("ff985c"), ICE, RED, LILAC, Color("70cbff"), ICE, GOLD, Color("69dfff"), LILAC, ICE, RED, RED, GOLD]
const DURATION = {POWER:3, PIERCE:3, SPLIT:2, MIRROR:3, GIANT:2, FREEZE:2, FLOAT:2, SPRING:3}
const CAPS = {SIZE:5,PAD:5,CRIT:10}
const TRAPS = [NOVA,ROW,COLUMN,CROSS]
var level = {}
var earned = {}
var state = AIM
var blocks = {}
var balls = []
var effects = []
var count = 1
var wave = 1
var rows_spawned = 0
var board_h = 840.0
var radius = 7.0
var gravity = GRAVITY
var rebound = BOUNCE
var pad_flash = 0.0
var page = 0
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

var touch_id = -1
var toast = 0
var toast_time = 0.0

func layout():
	var area = get_viewport_rect().size
	position.x = (area.x-480)/2
	board_h = maxf(840,area.y)
	queue_redraw()

func _ready():
	layout()
	get_viewport().size_changed.connect(layout)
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
	rows_spawned = 0
	score = 0
	level.clear()
	earned.clear()
	refresh_stats()
	pad_flash = 0
	pending = 0
	direction = Vector2.DOWN
	aiming = false
	toast_time = 0
	timer = 0
	add_block(Vector2i(3,5),1,EXTRA)
	for entry in Balance.OPENING:
		add_block(Vector2i(entry[0],entry[1]),entry[2],PLAIN)

# Geometry is generated once per brick. Rising moves the cell without
# changing its outline, collision normals or the position of its number.
func add_block(cell,hp,kind):
	var sides = [0,3,4,4,5].pick_random() if kind == PLAIN else 0
	var tile_radius = 27.0 if sides == 0 else 31.0
	var vertices = PackedVector2Array()
	var angle = randf_range(-PI,PI)
	for i in sides:
		vertices.append(Vector2.UP.rotated(angle + TAU*i/sides)*tile_radius)
	var color = COLORS[kind]
	if kind == PLAIN:
		color = AMBER.lerp(LEMON,randf())
	blocks[cell] = {"hp":hp,"kind":kind,"flash":0.0,"vertices":vertices,"radius":tile_radius,"color":color}

func center(cell):
	return Vector2(48+64*cell.x,board_h-645+64*cell.y)

func _input(e):
	if e is InputEventScreenTouch:
		if e.pressed and touch_id == -1:
			touch_id = e.index
			press(to_local(e.position))
		elif not e.pressed and e.index == touch_id:
			touch_id = -1
			if e.canceled: aiming = false
			release(to_local(e.position))
	elif e is InputEventScreenDrag and e.index == touch_id:
		point_at(to_local(e.position))
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and touch_id == -1:
		if e.pressed: press(to_local(e.position))
		else: release(to_local(e.position))
	elif e is InputEventMouseMotion and touch_id == -1:
		point_at(to_local(e.position))

func press(p):
	if help:
		if board_h/2+243 < p.y and p.y < board_h/2+325 and absf(p.x-240)>62:
			page = 1-page
		else:
			help = false
		queue_redraw()
	elif p.y < 64 and (p.x > 398 or p.x < 82):
		page = 0 if p.x < 82 else 1
		help = true
		queue_redraw()
	elif state == LOST:
		if Rect2(103,board_h/2+60,274,66).has_point(p): reset()
	elif state == FLIGHT:
		fast = not fast
	elif state == AIM and LIMIT < p.y and p.y < board_h-36 and 0 <= p.x and p.x <= 480:
		aiming = true
		point_at(p)

func point_at(p):
	if aiming:
		# Solve for the shallow launch that crosses the finger under gravity.
		# Clamp near the top so shots always start downwards.
		var d = p-ORIGIN
		var speed2 = LAUNCH*LAUNCH
		var disc = speed2*speed2 + 2*gravity*d.y*speed2 - gravity*gravity*d.x*d.x
		var t2 = 2*d.length_squared()/maxf(1,speed2+gravity*d.y+sqrt(maxf(0,disc)))
		var slope = atan2(d.x,d.y-gravity*t2*0.5)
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

func active(kind):
	return level.get(kind,0) > 0

func refresh_stats():
	radius = 7.0*(1+0.1*level.get(SIZE,0))*(2 if active(GIANT) else 1)
	gravity = GRAVITY*(0.3 if active(FLOAT) else 1.0)
	rebound = 0.88 if active(SPRING) else BOUNCE

# Acquisitions are queued so every ball in a volley uses the same stats.
func collect(cell):
	var b = blocks[cell]
	blocks.erase(cell)
	effects.append([center(cell),b.color,0.0])
	toast = b.kind
	toast_time = 0.85
	earned[b.kind] = earned.get(b.kind,0)+DURATION.get(b.kind,1)

func hit(cell,damage):
	if not blocks.has(cell): return
	var b = blocks[cell]
	if b.kind in DURATION: return
	score += mini(b.hp,damage)*10
	b.hp -= damage
	b.flash = 0.13
	if b.hp > 0: return
	if b.kind != PLAIN and b.kind not in TRAPS:
		collect(cell)
		return
	blocks.erase(cell)
	effects.append([center(cell),b.color,0.0])
	if b.kind == PLAIN: return
	for other in blocks.keys():
		var d = cell-other
		if (b.kind == NOVA and d.length_squared()<=2) or (b.kind in [ROW,CROSS] and d.y==0) or (b.kind in [COLUMN,CROSS] and d.x==0):
			hit(other,1)

func damage():
	var base = 1+level.get(ATTACK,0)
	if active(POWER): base *= 2
	if active(CRIT) and randf()<0.05*level[CRIT]: base *= 3
	return base

func make_ball(p,v):
	return {"p":p,"v":v,"trail":[],"pass":3 if active(PIERCE) else 0,"inside":{},"split":active(SPLIT),"used":false}

func tracks():
	if not active(MIRROR): return [direction]
	var left = direction
	if absf(left.x)<0.05: left = Vector2.DOWN.rotated(0.09)
	return [left, Vector2(-left.x,left.y)]

# Penetration ignores a tile until exit, including for children born on contact.
func split_ball(ball,p,v):
	if not ball.split: return
	ball.split = false
	for angle in [-0.48,0.48]:
		var child = make_ball(p,v.rotated(angle))
		child.split = false
		child.used = ball.used
		child.inside = ball.inside.duplicate()
		balls.append(child)

func separation(local: Vector2, b) -> Vector2:
	var reach = b.radius + radius
	if local.length_squared() >= reach*reach: return Vector2.ZERO
	if b.vertices.is_empty():
		return local.normalized()*(reach-local.length())
	var nearest = Vector2.INF
	for i in b.vertices.size():
		var a = b.vertices[i-1]
		var end = b.vertices[i]
		var diff = local - Geometry2D.get_closest_point_to_segment(local,a,end)
		if diff.length_squared() < nearest.length_squared(): nearest = diff
	if nearest.length_squared() >= radius*radius: return Vector2.ZERO
	return nearest.normalized()*(radius-nearest.length())

func drain_y(x):
	return board_h-44.0 - 21.0*pow((x-240.0)/224.0,2)

# Aim and play share the same integrator. Preview stops at the first tile
# and must never change health, score or rewards.
func move_ball(ball,dt,preview=false):
	var v = ball.v + Vector2.DOWN*gravity*dt
	var p = ball.p + v*dt
	if p.x < 16+radius or p.x > 464-radius:
		p.x = clampf(p.x,16+radius,464-radius)
		v.x *= -1
	if p.y < ORIGIN.y:
		p.y = ORIGIN.y
		v.y = absf(v.y)*rebound
	var grid = Vector2i(roundi((p.x-48)/64),roundi((p.y-board_h+645)/64))
	for cell in ball.inside.keys():
		if p.distance_squared_to(center(cell)) > pow(32+radius,2):
			ball.inside.erase(cell)
	for x in range(grid.x-1,grid.x+2):
		for y in range(grid.y-1,grid.y+2):
			var cell = Vector2i(x,y)
			if not blocks.has(cell) or ball.inside.has(cell): continue
			var push = separation(p-center(cell),blocks[cell])
			if push.is_zero_approx(): continue
			if blocks[cell].kind in DURATION:
				if not preview: collect(cell)
				continue
			if ball["pass"]>0:
				ball["pass"] -= 1
				ball.inside[cell] = true
				if not preview:
					hit(cell,damage())
					split_ball(ball,p,v)
				continue
			var n = push.normalized()
			p += push + n*0.02
			var incoming = v.dot(n)
			if incoming >= 0: continue
			if preview:
				ball.p = p
				return true
			v += n*(maxf(145,-incoming*rebound)-incoming)
			hit(cell,damage())
			split_ball(ball,p,v)
	# One return per ball. A child inherits the parent's spent return.
	if not ball.used and active(PAD) and absf(p.x-240)<=22.4*level[PAD] and v.y>0 and p.y+radius>=board_h-57:
		ball.used = true
		p.y = board_h-57-radius
		v.y = -clampf(absf(v.y)*0.78,410,835)
		if not preview: pad_flash = 0.25
	ball.p = p
	ball.v = v
	return p.y >= drain_y(p.x)

func settle():
	for kind in DURATION:
		if active(kind): level[kind] -= 1
	for kind in earned:
		if kind == EXTRA: count += earned[kind]
		else: level[kind] = mini(level.get(kind,0)+earned[kind],CAPS.get(kind,2147483647))
	earned.clear()
	refresh_stats()

func reward_for(row):
	var slot = Balance.REWARDS[(row-1) % Balance.REWARDS.size()]
	if slot == 0: return PLAIN
	if slot == 1: return EXTRA
	var pools = [TRAPS, [SIZE,PAD,POWER,SPRING,FREEZE], [PIERCE,SPLIT,CRIT,ATTACK], [MIRROR,FLOAT,GIANT]]
	var total = 0
	for weight in Balance.WEIGHTS: total += weight
	var roll = randi_range(0,total-1)
	for i in pools.size():
		roll -= Balance.WEIGHTS[i]
		if roll >= 0: continue
		var pool = pools[i].duplicate()
		for kind in CAPS:
			if level.get(kind,0)>=CAPS[kind]: pool.erase(kind)
		return pool.pick_random()
	return PLAIN

func spawn_row(row):
	var slots = range(7)
	slots.shuffle()
	var stats = Balance.profile(row)
	# 小数密度按概率取整，避免跨节点突然多出整列，始终留一条空隙。
	var bricks = clampi(floori(stats.x+randf()),1,5)
	for i in bricks:
		add_block(Vector2i(slots[i],8),randi_range(roundi(stats.y),roundi(stats.z)),PLAIN)
	var reward = reward_for(row)
	if reward != PLAIN:
		var hp = mini(Balance.REWARD_HP_CAP,1+floori(float(row)/Balance.REWARD_HP_STEP))
		add_block(Vector2i(slots[bricks],8),1 if reward in DURATION else hp,reward)

func advance():
	var frozen = active(FREEZE)
	settle()
	wave += 1
	if frozen:
		state = AIM
		return
	var shifted = {}
	for cell in blocks:
		if center(cell).y-64-31 <= LIMIT and blocks[cell].kind in DURATION: continue
		shifted[cell+Vector2i.UP] = blocks[cell]
	blocks = shifted
	for cell in blocks:
		if center(cell).y-31 <= LIMIT:
			state = LOST
			if score > best:
				best = score
				var save = ConfigFile.new()
				save.set_value("game","best",best)
				save.save("user://record.cfg")
			return
	# 冻结仅推进回合计数，不能跳过奖励或提前提高难度。
	rows_spawned += 1
	spawn_row(rows_spawned)
	state = AIM

func _physics_process(dt):
	if help: return
	pad_flash = maxf(0,pad_flash-dt)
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
				for track in tracks(): balls.append(make_ball(ORIGIN,track*LAUNCH))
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
	draw_rect(Rect2(0,0,480,board_h),Color("040714"))
	for i in range(28,0,-1):
		draw_circle(Vector2(385,385),i*12,Color("6346db",0.007))
		draw_circle(Vector2(42,585),i*11,Color("0db8ff",0.005))
	for i in 165:
		var p = Vector2((i*163)%477,(i*i*13+i*37)%int(board_h))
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
		if b.kind in DURATION:
			for i in 8:
				var start = clock*0.6+i*PI/4
				draw_arc(p,25,start,start+0.52,10,c,2.6,true)
			icon(b.kind,p,12)
		else:
			draw_circle(p,26,Color(c,0.2))
			draw_arc(p,26,0,TAU,48,c,2.4,true)
			icon(b.kind,p+Vector2(0,-9),9)
			label(str(b.hp),p.x,p.y+19,18)

# Reuse the same symbols in the field, duration strip and manual.
func icon(kind,p,r):
	var c = COLORS[kind]
	draw_set_transform(p,0,Vector2.ONE*r/10)
	match kind:
		EXTRA, POWER:
			label("+1" if kind==EXTRA else "×2",0,6,18,c)
		NOVA, FREEZE, CRIT:
			for i in (6 if kind==FREEZE else 8):
				var v = Vector2.UP.rotated(i*TAU/(6 if kind==FREEZE else 8))
				draw_line(v*(0 if kind==FREEZE else 5),v*(11 if i%2==0 or kind==FREEZE else 8),c,2,true)
				if kind==FREEZE:
					for a in [-0.8,0.8]: draw_line(v*6,v*6+v.rotated(a)*5,c,1.5,true)
			if kind==CRIT: draw_circle(Vector2.ZERO,3,c)
		SIZE,GIANT:
			draw_circle(Vector2.ZERO,5,c)
			draw_arc(Vector2.ZERO,9,0,TAU,24,c,2,true)
			if kind==GIANT: draw_arc(Vector2.ZERO,13,0,TAU,24,c,1,true)
		PAD,SPRING:
			draw_line(Vector2(-11,9),Vector2(11,9),c,3,true)
			draw_polyline(PackedVector2Array([Vector2(-8,-4),Vector2(0,5),Vector2(8,-9)]),c,2,true)
			if kind==SPRING: draw_line(Vector2(-6,-9),Vector2(0,-3),c,2,true)
		SPLIT,MIRROR:
			for x in ([-9,0,9] if kind==SPLIT else [-9,9]):
				draw_line(Vector2(0,9),Vector2(x,-7),c,2,true)
				draw_circle(Vector2(x,-7),3,c)
		ROW,COLUMN,CROSS:
			if kind!=COLUMN: draw_line(Vector2(-11,0),Vector2(11,0),c,3,true)
			if kind!=ROW: draw_line(Vector2(0,-11),Vector2(0,11),c,3,true)
			draw_circle(Vector2.ZERO,4,c)
		FLOAT:
			draw_circle(Vector2.ZERO,5,c)
			draw_set_transform(p,-0.45,Vector2(r/10,r/25))
			draw_arc(Vector2.ZERO,12,0,TAU,30,c,2,true)
		ATTACK,PIERCE:
			draw_colored_polygon(PackedVector2Array([Vector2(-8,0),Vector2(3,-11),Vector2(0,-2),Vector2(8,-2),Vector2(-4,11),Vector2(-1,0)]),c)
			if kind==PIERCE: draw_line(Vector2(-11,4),Vector2(11,4),c,2,true)
	draw_set_transform(Vector2.ZERO)

func guide():
	for track in tracks():
		var probe = make_ball(ORIGIN,track*LAUNCH)
		var last = ORIGIN
		for i in 480:
			if move_ball(probe,STEP,true): break
			if probe.p.distance_to(last)>16:
				draw_circle(probe.p,2.45,Color(ICE,0.95 if aiming else 0.48))
				last = probe.p
		draw_arc(probe.p,radius,0,TAU,32,ICE,2,true)

func arena():
	for x in [28,36]: draw_line(Vector2(x,19),Vector2(x,34),PALE,4)
	label("?",448,35,22,PALE)
	draw_arc(Vector2(77,26),8,0,TAU,24,PALE,2,true)
	draw_polyline(PackedVector2Array([Vector2(77,21),Vector2(77,26),Vector2(81,28)]),PALE,2,true)
	label("%02d:%02d"%[int(elapsed)/60,int(elapsed)%60],121,33,17)
	label("%05d"%score,240,32,21)
	for i in 3:
		draw_line(Vector2(347,21+i*5),Vector2(364-i*3,21+i*5),ICE,2)
	label("%02d"%wave,390,33,18)
	var rail = Color("465777")
	for x in [16,464]:
		draw_polyline(PackedVector2Array([Vector2(x,board_h-65),Vector2(x,53),Vector2(240+(x-240)*0.17,LIMIT)]),rail,2,true)
	var rim = PackedVector2Array()
	for x in range(16,465,4): rim.append(Vector2(x,drain_y(x)))
	draw_polyline(rim,rail,2,true)
	draw_dashed_line(Vector2(16,LIMIT),Vector2(464,LIMIT),Color(RED,0.75),1.5,7)
	label("×%d"%count,303,69,16,ICE)
	if active(PAD):
		var w = 44.8*level[PAD]
		var bar = Rect2(240-w/2,board_h-57,w,7)
		box(bar.grow(4),Color(ICE,0.12),Color(ICE,0.15),7)
		box(bar,ICE,Color.WHITE if pad_flash>0 else ICE,3)
	var kinds = []
	for k in level:
		if active(k): kinds.append(k)
	var gap = minf(37,388.0/maxi(1,kinds.size()))
	for i in kinds.size():
		var k = kinds[i]
		var x = 218+(i-(kinds.size()-1)*0.5)*gap
		icon(k,Vector2(x,board_h-22),8)
		label(str(level[k]),x+15,board_h-16,14)
	if state == FLIGHT:
		label("3×" if fast else ">>",445,board_h-16,18,ICE)

const INFO = {
	EXTRA:"加球   本局多一球",ATTACK:"强攻   基础伤害 +1",SIZE:"巨化   半径 +10% · 最多五层",
	PAD:"反弹板   加宽 10% · 每球限一次",CRIT:"暴击   三倍伤害概率 +5%",
	NOVA:"星爆   周围八格",ROW:"横扫   同行",COLUMN:"纵击   同列",CROSS:"十字   同行和同列",
	POWER:"狂暴   伤害翻倍",PIERCE:"穿透   每球穿过三个砖块",SPLIT:"分裂   首次碰撞一分为三",
	MIRROR:"镜像   双轨发射",GIANT:"超级巨化   半径翻倍",FREEZE:"冻结   暂停升行",
	FLOAT:"失重   重力降低 70%",SPRING:"超级弹跳   增强反弹"
}

func overlay():
	var mid = board_h/2
	draw_rect(Rect2(0,0,480,board_h),Color(INK,0.84))
	if not help:
		box(Rect2(34,mid-195,412,390),Color("111b3b"),Color("465c93"),24)
		label("防线失守",240,mid-115,32,RED)
		label("%d"%score,240,mid-40,50)
		label("回合 %d   ·   最高分 %d"%[wave,best],240,mid+10,19,PALE)
		box(Rect2(103,mid+60,274,66),ICE,ICE,18)
		label("再来一局",240,mid+102,22,INK)
		return
	box(Rect2(24,mid-327,432,654),Color("101932"),Color("435581"),20)
	label("击碎获得 · 本局永久" if page==0 else "触碰获得 · 回合叠加",240,mid-274,23,ICE)
	label("按住瞄准，松开发射，红线上方取消" if page==0 else "下回合生效 · 飞行时轻触切换三倍速",240,mid-235,16,PALE)
	var y = mid-192
	for k in INFO:
		if (k in DURATION) != (page==1): continue
		if k==NOVA:
			label("机关 · 击碎立即触发",240,y+3,17,PALE)
			y += 42
		icon(k,Vector2(71,y),10)
		label(INFO[k],245,y+6,17)
		if page==1: label(str(DURATION[k]),404,y+6,16,GOLD)
		y += 43 if page==0 else 51
	label("v1.2.0",240,mid+235,13,PALE)
	label("<",84,mid+285,25,ICE)
	label("继续",240,mid+285,22)
	label(">",396,mid+285,25,ICE)

func _draw():
	sky()
	arena()
	for cell in blocks:
		var p = center(cell)
		if state==RISE and not active(FREEZE): p.y -= smoothstep(0,0.32,timer)*64
		brick(p,blocks[cell])
	if state==AIM: guide()
	var tint = GOLD if active(POWER) else ICE
	glow(ORIGIN,34,tint)
	draw_arc(ORIGIN,23,-PI*1.15,PI*0.15,40,tint,3,true)
	draw_circle(ORIGIN,radius,Color.WHITE)
	for ball in balls:
		for i in ball.trail.size():
			draw_circle(ball.trail[i],radius*(1-i*0.12),Color(tint,0.5-i*0.065))
		glow(ball.p,radius*2,tint)
		draw_circle(ball.p,radius,Color.WHITE)
	for fx in effects:
		var u = fx[2]/0.42
		for i in 12:
			draw_circle(fx[0]+Vector2.RIGHT.rotated(i*PI/6)*(15+u*52),4*(1-u),fx[1])
	if toast_time>0:
		icon(toast,Vector2(184,60),11)
	if help or state==LOST: overlay()
