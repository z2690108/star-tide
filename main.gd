extends Node2D

const Feedback = preload("res://audio/feedback.gd")
var feedback: Feedback
const Difficulty = preload("res://balance/difficulty_model.gd")
const Rewards = preload("res://balance/reward_model.gd")
const Balance = preload("res://balance/balance_config.gd")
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
# 短暂绘制数据不写入存档。连锁时按格合并伤害，限制同时绘制的波纹数量。
var blasts = []
var damage_marks = {}
const BLAST_TIME = 0.38
const MARK_TIME = 0.56
const SHAKE_TIME = 0.16
const SHAKE_LIMIT = 4.5
const VIEW_SETTINGS = "user://view.cfg"
var shake_enabled = true
var view_active = true
var shake_power = 0.0
var shake_left = 0.0
var shake_side = 1.0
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
var shot_index = 0
var delay = 0.0
var timer = 0.0
var elapsed = 0.0
var clock = 0.0
# 距离使用球场宽度和可见高度的比例，横屏留白不计入滑动范围。
const AIM_WIDTH = 480.0
const AIM_RANGE = 0.25
const DEAD_ZONE = 0.01
const CANCEL_START = 0.10
const CANCEL_DISTANCE = 0.20
const MAX_ANGLE = 1.46
const DEV_MENU = true
const DEFAULT_CURVE = true
var curved = DEFAULT_CURVE
var learned = false
var edge_hint = 0.0
const MIN_HOLD_MS = 150
var aim_started_ms = 0
var aim_start = Vector2.ZERO
var cancel_ready = false
var cancel_hint = false
var aiming = false
var fast = false
enum Menu { CLOSED, PAUSE, HELP, RESTART, DEVELOPER }
var menu = Menu.CLOSED
var direction = Vector2.DOWN

var guide_paths = []
var guide_dirty = true
var backdrop: Node2D
var planet_map: ImageTexture
var halo: GradientTexture2D
var sky_time = 0.0
var rim = PackedVector2Array()
var touch_id = -1
var toast = 0
var toast_time = 0.0

func layout():
	var area = get_viewport_rect().size
	position.x = (area.x-480)/2
	board_h = maxf(840,area.y)
	guide_dirty = true
	rim.clear()
	for x in range(16,465,4): rim.append(Vector2(x,drain_y(x)))
	if backdrop: backdrop.queue_redraw()
	queue_redraw()

func clear_shake():
	shake_left = 0.0
	shake_power = 0.0

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:
		view_active = true
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		view_active = false
		touch_id = -1
		if aiming: stop_aim()
		clear_shake()
		queue_redraw()

func toggle_shake():
	shake_enabled = not shake_enabled
	clear_shake()
	save_view()

func save_view():
	var settings = ConfigFile.new()
	settings.set_value("view","shake",shake_enabled)
	settings.set_value("view","learned",learned)
	if DEV_MENU: settings.set_value("view","curved",curved)
	settings.save(VIEW_SETTINGS)

func kick(cell,hits,broken,direct):
	if not shake_enabled or not view_active: return
	# 同一帧只保留最强冲击。机关连锁合并，绝不叠加成大幅位移。
	var power = 1.25+0.47*clampi(hits,0,5) if direct else 0.85
	if broken: power += 1.8
	if power >= shake_power*shake_left/SHAKE_TIME:
		shake_power = minf(SHAKE_LIMIT,power)
		shake_side = -1.0 if cell.x<3 else 1.0
		shake_left = SHAKE_TIME

func board_offset() -> Vector2:
	if shake_left <= 0: return Vector2.ZERO
	# 连续命中只更新包络强度，振动相位沿用游戏时钟，不消耗关卡随机数。
	var phase = clock*94.0
	var wobble = Vector2(shake_side*cos(phase),sin(phase)*0.8)
	return wobble*shake_power*pow(shake_left/SHAKE_TIME,2)

func _ready():
	var view = ConfigFile.new()
	if view.load(VIEW_SETTINGS) == OK:
		shake_enabled = view.get_value("view","shake",true) == true
		learned = view.get_value("view","learned",false) == true
		if DEV_MENU: curved = view.get_value("view","curved",DEFAULT_CURVE) == true
	feedback = Feedback.new()
	add_child(feedback)
	backdrop = Node2D.new()
	# 两张渐变代替每帧叠画 56 个大圆，减少高分屏的透明像素混合。
	planet_map = make_planet()
	halo = GradientTexture2D.new()
	halo.width = 128
	halo.height = 128
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5,0.5)
	halo.fill_to = Vector2(1,0.5)
	halo.gradient = Gradient.new()
	halo.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	backdrop.show_behind_parent = true
	add_child(backdrop)
	backdrop.draw.connect(sky)
	layout()
	get_viewport().size_changed.connect(layout)
	var save = ConfigFile.new()
	if save.load("user://record.cfg") == OK:
		best = save.get_value("game","best",0)
	reset()
	if OS.has_feature("web"): restore_round()

# 仅在回合边界保存，页面重载最多重打当前一轮。Web 的 user:// 由浏览器持久化。
const ROUND_FILE = "user://star-round-v1.dat"

func save_round():
	var file = FileAccess.open(ROUND_FILE,FileAccess.WRITE)
	if file:
		file.store_var([wave,rows_spawned,score,count,elapsed,level,blocks])
		file.close()

func restore_round() -> bool:
	if not FileAccess.file_exists(ROUND_FILE): return false
	var file = FileAccess.open(ROUND_FILE,FileAccess.READ)
	if not file or file.get_length() < 4 or file.get_length() > 262144: return false
	var data = file.get_var(false)
	if not data is Array or data.size() != 7: return false
	for i in 4:
		if not data[i] is int or data[i] < 0: return false
	if data[0] < 2 or data[1] >= data[0] or data[3] < 1 or data[3] > data[0]+1: return false
	if not data[4] is float or not data[5] is Dictionary or not data[6] is Dictionary: return false
	for k in data[5]:
		if not k is int or k < 1 or k >= COLORS.size() or not data[5][k] is int: return false
	for cell in data[6]:
		var b = data[6][cell]
		if not cell is Vector2i or not b is Dictionary: return false
		if not b.get("hp") is int or not b.get("kind") is int or b.kind < 0 or b.kind >= COLORS.size(): return false
		if not b.get("vertices") is PackedVector2Array or not b.get("color") is Color: return false
		if not b.get("radius") is float or not b.get("flash") is float: return false
		if b.kind in TRAPS:
			# 旧版机关按补行序号定血量。冻结不移格，故可从当前行反推原始值。
			if not b.has("initial_hp"):
				var row = maxi(1,data[1]-(8-cell.y))
				b.initial_hp = maxi(b.hp,mini(6,1+floori(row/8.0)))
			if not b.initial_hp is int or b.initial_hp < b.hp or b.hp < 1: return false
	wave = data[0]
	rows_spawned = data[1]
	score = data[2]
	count = data[3]
	elapsed = data[4]
	level = data[5]
	blocks = data[6]
	refresh_stats()
	guide_dirty = true
	return true

func finish_round():
	stop_aim()
	state = AIM
	if OS.has_feature("web"): save_round()

func reset():
	clear_shake()
	menu = Menu.CLOSED
	fast = false
	shot_index = 0
	delay = 0
	guide_dirty = true
	elapsed = 0.0
	state = AIM
	blocks.clear()
	balls.clear()
	effects.clear()
	blasts.clear()
	damage_marks.clear()
	count = 1
	wave = 1
	rows_spawned = 0
	score = 0
	level.clear()
	earned.clear()
	refresh_stats()
	pad_flash = 0
	pending = 0
	stop_aim()
	edge_hint = 0.0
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
	if kind in TRAPS: blocks[cell].initial_hp = hp

func center(cell):
	return Vector2(48+64*cell.x,board_h-645+64*cell.y)

func _input(e):
	if e is InputEventScreenTouch:
		if e.pressed and touch_id == -1:
			touch_id = e.index
			press(to_local(e.position))
		elif not e.pressed and e.index == touch_id:
			touch_id = -1
			if e.canceled and aiming: stop_aim()
			release(to_local(e.position))
	elif e is InputEventScreenDrag and e.index == touch_id:
		point_at(to_local(e.position))
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and touch_id == -1:
		if e.pressed: press(to_local(e.position))
		else: release(to_local(e.position))
	elif e is InputEventMouseMotion and touch_id == -1:
		point_at(to_local(e.position))

func menu_button(row):
	return Rect2(84,board_h/2+2+70*row,312,58)

func confirm_button(restart):
	return Rect2(85+160*int(restart),board_h/2+33,150,56)

# 绘制和框外点按共用边界，二级页也直接回到原局。
func menu_bounds():
	var mid = board_h/2
	match menu:
		Menu.PAUSE: return Rect2(56,mid-248,368,566 if DEV_MENU else 496)
		Menu.DEVELOPER: return Rect2(56,mid-200,368,434)
		Menu.RESTART: return Rect2(56,mid-123,368,246)
		Menu.HELP: return Rect2(24,mid-327,432,654)
	return Rect2()

func press_menu(p):
	if not menu_bounds().has_point(p):
		menu = Menu.CLOSED
		return
	match menu:
		Menu.PAUSE:
			for i in 2:
				if sound_button(i).has_point(p):
					feedback.toggle(i)
					return
			if shake_button().has_point(p):
				toggle_shake()
			elif menu_button(0).has_point(p):
				menu = Menu.CLOSED
			elif menu_button(1).has_point(p):
				# 原右上问号默认打开限时道具页。
				page = 1
				menu = Menu.HELP
			elif menu_button(2).has_point(p):
				menu = Menu.RESTART
			elif DEV_MENU and menu_button(3).has_point(p):
				menu = Menu.DEVELOPER
		Menu.DEVELOPER:
			for i in 2:
				if menu_button(i).has_point(p):
					curved = i == 1
					save_view()
			if menu_button(2).has_point(p): menu = Menu.PAUSE
		Menu.HELP:
			if Rect2(38,board_h/2+246,404,70).has_point(p):
				if absf(p.x-240) > 90: page = 1-page
				else: menu = Menu.PAUSE
		Menu.RESTART:
			if confirm_button(false).has_point(p):
				menu = Menu.PAUSE
			elif confirm_button(true).has_point(p):
				# 重开只清当前局，刷新时不能再读回上一轮。保留最高分和声音设置。
				if FileAccess.file_exists(ROUND_FILE):
					DirAccess.remove_absolute(ROUND_FILE)
				record_best()
				reset()

func press(p):
	if feedback: feedback.unlock()
	if menu != Menu.CLOSED:
		press_menu(p)
		queue_redraw()
	elif p.y < 64:
		if 398 <= p.x and p.x <= 480 and state != LOST:
			clear_shake()
			stop_aim()
			menu = Menu.PAUSE
			queue_redraw()
	elif state == LOST:
		if Rect2(103,board_h/2+60,274,66).has_point(p): reset()
	elif state == FLIGHT:
		fast = not fast
	elif state == AIM and LIMIT < p.y and p.y < board_h-36 and 0 <= p.x and p.x <= 480:
		if absf(p.x-ORIGIN.x) > AIM_WIDTH*(0.5-AIM_RANGE):
			edge_hint = 1.4
			return
		edge_hint = 0.0
		aim_started_ms = Time.get_ticks_msec()
		aim_start = p
		aiming = true
		point_at(p)

func stop_aim():
	aiming = false
	cancel_ready = false
	cancel_hint = false
	direction = Vector2.DOWN
	guide_dirty = true

func point_at(p):
	if not aiming: return
	var up = (aim_start.y-p.y)/board_h
	cancel_ready = up >= CANCEL_DISTANCE or p.y <= LIMIT
	cancel_hint = up >= CANCEL_START
	var dx = (p.x-aim_start.x)/AIM_WIDTH
	# 扣除死区后再归一化，两种曲线均能连续到达左右极限。
	var t = clampf((absf(dx)-DEAD_ZONE)/(AIM_RANGE-DEAD_ZONE),0,1)
	if curved: t = t*(0.5+0.5*t)
	direction = Vector2.DOWN.rotated(-signf(dx)*t*MAX_ANGLE)
	guide_dirty = true

func release(p, now_ms=Time.get_ticks_msec()):
	if not aiming: return
	point_at(p)
	if cancel_ready or now_ms-aim_started_ms < MIN_HOLD_MS:
		stop_aim()
		return
	aiming = false
	cancel_hint = false
	if not learned:
		learned = true
		save_view()
	launch_volley()

func launch_volley():
	shot_index = 0
	if feedback: feedback.launch()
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

func hit(cell,damage,direct=true,ball: Ball=null):
	if not blocks.has(cell): return
	var b = blocks[cell]
	if b.kind in DURATION: return
	var applied = mini(b.hp,damage)
	score += applied*10
	if not direct and feedback:
		var prior = damage_marks.get(cell)
		damage_marks[cell] = [applied+(prior[0] if prior else 0),0.0]
	b.hp -= damage
	if feedback:
		kick(cell,b.get("hits",0),b.hp<=0,direct)
		feedback.impact(b,48+64*cell.x,direct,ball.tone if ball else 0,ball.contacts if ball else 0)
	if direct and ball: ball.contacts += 1
	b.flash = 0.13
	if b.hp > 0: return
	if b.kind != PLAIN and b.kind not in TRAPS:
		collect(cell)
		return
	blocks.erase(cell)
	effects.append([center(cell),b.color,0.0])
	if b.kind == PLAIN: return
	# 先移除再传播，避免连锁回击源头。每个机关使用自己的出生血量。
	if feedback:
		if blasts.size() >= 10: blasts.pop_front()
		blasts.append([cell,b.kind,0.0])
	for other in blocks.keys():
		var d = cell-other
		if (b.kind == NOVA and d.length_squared()<=2) or (b.kind in [ROW,CROSS] and d.y==0) or (b.kind in [COLUMN,CROSS] and d.x==0):
			hit(other,b.initial_hp,false)

func damage():
	var base = 1+level.get(ATTACK,0)
	if active(POWER): base *= 2
	if active(CRIT) and randf()<0.05*level[CRIT]: base *= 3
	return base

class Ball:
	var p: Vector2
	var v: Vector2
	var trail: Array[Vector2] = []
	var pierce_left: int
	var inside: Dictionary = {}
	var split: bool
	var used := false
	var tone := 0
	var contacts := 0

func make_ball(p: Vector2,v: Vector2) -> Ball:
	var ball = Ball.new()
	ball.p = p
	ball.v = v
	ball.pierce_left = 3 if active(PIERCE) else 0
	ball.split = active(SPLIT)
	return ball

# 实弹才分配音级，预览和分裂不消耗下一颗主球的编号。
func launch_ball(track):
	var ball = make_ball(ORIGIN,track*LAUNCH)
	ball.tone = (wave-1+shot_index*2+int(shot_index/5))%5
	shot_index += 1
	return ball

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
		child.tone = (ball.tone+(1 if angle<0 else 3))%5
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
func move_ball(ball: Ball,dt: float,preview=false) -> bool:
	var v = ball.v + Vector2.DOWN*gravity*dt
	var p = ball.p + v*dt
	if p.x < 16+radius or p.x > 464-radius:
		p.x = clampf(p.x,16+radius,464-radius)
		v.x *= -1
		if not preview and feedback: feedback.wall(p.x)
	if p.y < ORIGIN.y:
		p.y = ORIGIN.y
		v.y = absf(v.y)*rebound
	if not ball.inside.is_empty():
		for cell in ball.inside.keys():
			if p.distance_squared_to(center(cell)) > pow(32+radius,2):
				ball.inside.erase(cell)
	# 普通砖外接半径最大 31。先过滤不可能接触的列和行，再查字典。
	# 碰撞后位置可能被推开，因此在循环内用最新位置判定，保持旧遍历顺序。
	var base_y: float = board_h-645
	var gx := roundi((p.x-48)/64)
	var gy := roundi((p.y-base_y)/64)
	var reach: float = 31+radius
	for x in range(gx-1,gx+2):
		var cx := 48+64*x
		if absf(p.x-cx) >= reach: continue
		for y in range(gy-1,gy+2):
			var cy := base_y+64*y
			if absf(p.y-cy) >= reach: continue
			var cell := Vector2i(x,y)
			var block = blocks.get(cell)
			if block == null or ball.inside.has(cell): continue
			var push = separation(p-Vector2(cx,cy),block)
			if push.is_zero_approx(): continue
			if block.kind in DURATION:
				if not preview: collect(cell)
				continue
			if ball.pierce_left>0:
				ball.pierce_left -= 1
				ball.inside[cell] = true
				if not preview:
					hit(cell,damage(),true,ball)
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
			hit(cell,damage(),true,ball)
			split_ball(ball,p,v)
	# One return per ball. A child inherits the parent's spent return.
	if not ball.used and active(PAD) and absf(p.x-240)<=22.4*level[PAD] and v.y>0 and p.y+radius>=board_h-57:
		ball.used = true
		if not preview and feedback: feedback.wall(p.x)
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
	var slot = Rewards.slot(row)
	if slot == 0: return PLAIN
	if slot == 1: return EXTRA
	var group = Rewards.draw()
	if group < 0: return PLAIN
	var pools = [TRAPS, [SIZE,PAD,POWER,SPRING,FREEZE], [PIERCE,SPLIT,CRIT,ATTACK], [MIRROR,FLOAT,GIANT]]
	var pool = pools[group].duplicate()
	for kind in CAPS:
		if level.get(kind,0)>=CAPS[kind]: pool.erase(kind)
	return pool.pick_random()

func roll_hp(stats):
	return randi_range(roundi(stats.y),roundi(stats.z))

func spawn_row(row):
	var slots = range(7)
	slots.shuffle()
	var stats = Difficulty.profile(row)
	# 小数密度按概率取整，避免跨节点突然多出整列，始终留一条空隙。
	var bricks = clampi(floori(stats.x+randf()),1,5)
	for i in bricks:
		add_block(Vector2i(slots[i],8),roll_hp(stats),PLAIN)
	var reward = reward_for(row)
	if reward != PLAIN:
		var hp = mini(Balance.REWARD_HP_CAP,1+floori(float(row)/Balance.REWARD_HP_STEP))
		if reward in TRAPS: hp = roll_hp(stats)
		add_block(Vector2i(slots[bricks],8),1 if reward in DURATION else hp,reward)

func record_best():
	if score > best:
		best = score
		var save = ConfigFile.new()
		save.set_value("game","best",best)
		save.save("user://record.cfg")

func advance():
	guide_dirty = true
	var frozen = active(FREEZE)
	settle()
	wave += 1
	if frozen:
		finish_round()
		return
	var shifted = {}
	for cell in blocks:
		if center(cell).y-64-31 <= LIMIT and blocks[cell].kind in DURATION: continue
		shifted[cell+Vector2i.UP] = blocks[cell]
	blocks = shifted
	for cell in blocks:
		if center(cell).y-31 <= LIMIT:
			state = LOST
			clear_shake()
			if OS.has_feature("web") and FileAccess.file_exists(ROUND_FILE):
				DirAccess.remove_absolute(ROUND_FILE)
			record_best()
			return
	# 冻结仅推进回合计数，不能跳过奖励或提前提高难度。
	rows_spawned += 1
	spawn_row(rows_spawned)
	finish_round()

func _physics_process(dt):
	if menu != Menu.CLOSED or state == LOST: return
	pad_flash = maxf(0,pad_flash-dt)
	clock += dt
	shake_left = maxf(0,shake_left-dt)
	if clock >= sky_time:
		sky_time = clock+0.125
		if backdrop: backdrop.queue_redraw()
	if state != LOST: elapsed += dt
	toast_time -= dt
	edge_hint -= dt
	for b in blocks.values(): b.flash = maxf(0,b.flash-dt)
	for fx in effects.duplicate():
		fx[2] += dt
		if fx[2] > 0.42: effects.erase(fx)
	for blast in blasts:
		blast[2] += dt
	while not blasts.is_empty() and blasts[0][2] >= BLAST_TIME:
		blasts.pop_front()
	if not damage_marks.is_empty():
		for cell in damage_marks.keys():
			damage_marks[cell][1] += dt
			if damage_marks[cell][1] >= MARK_TIME: damage_marks.erase(cell)
	if state == RISE:
		timer += dt
		if timer >= 0.32: advance()
	elif state == FLIGHT:
		# Web 单线程只在预算内追赶倍速，始终完整执行一次物理步。
		var started = Time.get_ticks_usec()
		for tick in range(3 if fast else 1):
			if tick > 0 and OS.has_feature("web") and Time.get_ticks_usec()-started >= 8000: break
			timer += dt
			delay -= dt
			if pending > 0 and delay <= 0:
				for track in tracks(): balls.append(launch_ball(track))
				pending -= 1
				delay = 0.095
			# 只处理本步开始时的球，分裂子球下一步再动。按原顺序压紧存活球。
			var initial = balls.size()
			var kept = 0
			for index in initial:
				var ball: Ball = balls[index]
				ball.trail.push_front(ball.p)
				if ball.trail.size()>7: ball.trail.pop_back()
				var drained = false
				for step in 4:
					if move_ball(ball,dt/4):
						drained = true
						break
				if not drained:
					balls[kept] = ball
					kept += 1
			if kept < initial:
				for index in range(initial,balls.size()):
					balls[kept] = balls[index]
					kept += 1
				balls.resize(kept)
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
	draw_texture_rect(halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(c,0.45))

# 只在加载时生成球面明暗和弧形云带，星空重绘时复用纹理。
func make_planet():
	var img = Image.create(160,160,false,Image.FORMAT_RGBA8)
	var light = Vector3(-0.72,-0.66,0.22).normalized()
	for y in 160:
		for x in 160:
			var uv = (Vector2(x,y)-Vector2(79.5,79.5))/79.5
			if uv.length_squared() > 1: continue
			var n = Vector3(uv.x,uv.y,sqrt(1-uv.length_squared()))
			var lit = maxf(0,n.dot(light))
			var lat = n.y+0.34*n.x-0.19*n.z
			var bands = sin(lat*24+sin(lat*8))+0.4*sin(lat*74)
			var tone = Color("10132f").lerp(Color("6456b5"),lit*(0.8+0.1*bands))
			tone = tone.lerp(Color("94ceff"),pow(1-n.z,3)*(0.22+0.75*lit))
			tone.a = smoothstep(0,0.18,n.z)
			img.set_pixel(x,y,tone)
	return ImageTexture.create_from_image(img)

func sky():
	backdrop.draw_rect(Rect2(0,0,480,board_h),Color("040714"))
	backdrop.draw_texture_rect(halo,Rect2(49,49,672,672),false,Color("6048bf",0.26))
	backdrop.draw_texture_rect(halo,Rect2(-266,277,616,616),false,Color("0db8ff",0.18))
	for i in 165:
		var p = Vector2((i*163)%477,(i*i*13+i*37)%int(board_h))
		var c = Color(PALE,0.45+0.25*sin(clock*1.7+i))
		backdrop.draw_circle(p,0.6+i%3*0.42,c)
		if i%19==0:
			backdrop.draw_line(p-Vector2(0,5),p+Vector2(0,5),c)
			backdrop.draw_line(p-Vector2(4,0),p+Vector2(4,0),c)
	var planet = Vector2(368,304)
	backdrop.draw_set_transform(planet,-0.36,Vector2(1,0.24))
	backdrop.draw_arc(Vector2.ZERO,104,PI,TAU,64,Color("413d80"),9,true)
	backdrop.draw_set_transform(Vector2.ZERO)
	backdrop.draw_texture_rect(planet_map,Rect2(planet-Vector2(65,65),Vector2(130,130)),false)
	backdrop.draw_set_transform(planet,-0.36,Vector2(1,0.24))
	backdrop.draw_arc(Vector2.ZERO,104,0,PI,64,Color("8378db",0.65),7,true)
	backdrop.draw_arc(Vector2.ZERO,112,0,PI,64,Color("b1b6ff",0.7),1.6,true)
	backdrop.draw_set_transform(Vector2.ZERO)

func brick(p,b):
	var c = b.color.lerp(Color.WHITE,b.flash*5)
	if b.kind == PLAIN:
		# 外沿沿用碰撞顶点，内层高光随朝向变化。受击时保留深色数字。
		var shade = c.lerp(Color("a44610"),0.52)
		var shine = c.lerp(Color("fffbd6"),0.68)
		if b.vertices.is_empty():
			var r = b.radius
			draw_circle(p,r,shade,true,-1,true)
			draw_circle(p+Vector2.UP*1.6,r-1.6,c,true,-1,true)
			draw_arc(p,r-1.5,3.42,5.95,28,shine,2.4,true)
			draw_arc(p,r-4.5,0.25,2.52,24,Color(shade,0.5),1.4,true)
		else:
			var outer = PackedVector2Array()
			var inner = PackedVector2Array()
			var colors = PackedColorArray()
			for v in b.vertices:
				outer.append(p+v)
				inner.append(p+v*0.85)
				colors.append(shade.lerp(shine,clampf(0.5-(v.y+v.x*0.35)/46,0,1)))
			draw_polygon(outer,colors)
			draw_colored_polygon(inner,c)
			outer.append(outer[0])
			draw_polyline(outer,Color(shine,0.65),1.2,true)
		var size = 22 if b.hp < 10 else 17
		if b.vertices.size() == 3 and b.hp >= 10: size = 14
		label(str(b.hp),p.x,p.y+round(size*0.37),size,INK)
	else:
		draw_circle(p,26,INK)
		draw_circle(p,21,Color(c,0.10))
		if b.kind in DURATION:
			for i in 8:
				var start = clock*0.6+i*PI/4
				draw_arc(p,25,start,start+0.52,10,c,2.6,true)
			icon(b.kind,p,12)
		else:
			draw_circle(p,26,Color(c,0.2))
			draw_arc(p,26,0,TAU,48,c,2.4,true)
			icon(b.kind,p+Vector2(0,-9),9)
			label(str(b.hp),p.x,p.y+19,18 if b.hp<1000 else 14)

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
	if guide_dirty:
		guide_paths.clear()
		for track in tracks():
			var probe = make_ball(ORIGIN,track*LAUNCH)
			var last = ORIGIN
			var points = PackedVector2Array()
			for i in 480:
				if move_ball(probe,STEP,true): break
				if probe.p.distance_to(last)>16:
					points.append(probe.p)
					last = probe.p
			guide_paths.append([points,probe.p])
		guide_dirty = false
	var ink = RED if cancel_ready else ICE
	for path in guide_paths:
		for point in path[0]:
			draw_circle(point,2.45,Color(ink,0.95 if aiming else 0.48))
		draw_arc(path[1],radius,0,TAU,32,ink,2,true)

func hud_score():
	return str(mini(score,9999999))

func arena():
	var divider = 136
	draw_string(FONT,Vector2(20,35),hud_score(),HORIZONTAL_ALIGNMENT_RIGHT,96,23)
	draw_line(Vector2(divider,17),Vector2(divider,37),Color(PALE,0.4),1.5)
	draw_string(FONT,Vector2(divider+18,33),"第 %d 回合"%wave,HORIZONTAL_ALIGNMENT_LEFT,-1,17,ICE)
	for x in [442,452]: draw_line(Vector2(x,18),Vector2(x,36),PALE,4)
	var rail = Color("536990")
	draw_arc(Vector2(447,27),19,0,TAU,40,Color(ICE,0.32),1.5,true)
	for x in [16,464]:
		draw_line(Vector2(x,54),Vector2(x,board_h-66),Color(ICE,0.065),6)
		for y in [LIMIT,board_h-66]:
			draw_circle(Vector2(x,y),3,RED if y==LIMIT else ICE,true,-1,true)
		draw_polyline(PackedVector2Array([Vector2(x,board_h-65),Vector2(x,53),Vector2(240+(x-240)*0.17,LIMIT)]),rail,2,true)
	draw_polyline(rim,rail,2,true)
	draw_arc(Vector2(240,board_h-45),3,0,TAU,12,ICE,1.5,true)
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

func sound_button(i):
	return Rect2(81+100*i,board_h/2-81,99,60)

func shake_button():
	return Rect2(281,board_h/2-81,118,60)

func sound_controls():
	var toggle = shake_button()
	var ink = ICE if shake_enabled else PALE
	box(toggle.grow(-3),Color("101932"),Color(ink,0.5),14)
	var pos = toggle.get_center()
	label("画面震动",pos.x-10,pos.y+6,17,ink)
	draw_circle(pos+Vector2(38,0),5,ink,shake_enabled,-1 if shake_enabled else 1.6,true)
	for i in 2:
		var rect = sound_button(i)
		var p = rect.get_center()
		var on = feedback.enabled[i]
		var c = ICE if on else PALE
		box(rect.grow(-3),Color("101932"),Color(c,0.5),14)
		label("音乐" if i==0 else "音效",p.x+15,p.y+6,17,c)
		draw_set_transform(p-Vector2(22,0),0,Vector2(0.82,0.82))
		match i:
			0:
				for x in [-9,6]:
					draw_circle(Vector2(x,7),4,c)
					draw_line(Vector2(x+3,7),Vector2(x+3,-9),c,2.5,true)
				draw_line(Vector2(-6,-8),Vector2(9,-10),c,3,true)
			1:
				draw_colored_polygon(PackedVector2Array([Vector2(-13,-4),Vector2(-8,-4),Vector2(-1,-10),Vector2(-1,10),Vector2(-8,4),Vector2(-13,4)]),c)
				for r in [7,12]: draw_arc(Vector2.ZERO,r,-0.9,0.9,16,c,2,true)
		if not on: draw_line(Vector2(-16,14),Vector2(16,-14),c,2.5,true)
		draw_set_transform(Vector2.ZERO)

func action_button(rect,caption,primary=false):
	var center = rect.get_center()
	box(Rect2(rect.position+Vector2.DOWN*3,rect.size),Color("070f25"),Color("070f25"),14)
	box(rect,ICE if primary else Color("1a2946"),ICE if primary else Color("40557c"),14)
	draw_line(rect.position+Vector2(15,2),rect.position+Vector2(rect.size.x-15,2),Color(Color.WHITE,0.42 if primary else 0.13),1.5)
	label(caption,center.x,center.y+7,20,INK if primary else Color.WHITE)

func pause_panel(mid):
	box(menu_bounds(),Color("101932"),Color("435581"),24)
	draw_arc(Vector2(240,mid-202),24,0,TAU,42,Color(ICE,0.35),1.5,true)
	for x in [235,245]:
		draw_line(Vector2(x,mid-213),Vector2(x,mid-191),ICE,5)
	label("已暂停",240,mid-148,30)
	label("第 %d 回合   ·   %d 分"%[wave,score],240,mid-109,17,PALE)
	sound_controls()
	action_button(menu_button(0),"继续游戏",true)
	action_button(menu_button(1),"帮助")
	action_button(menu_button(2),"重新开始")
	if DEV_MENU: action_button(menu_button(3),"开发者")
	label("v1.7.0",240,mid+(299 if DEV_MENU else 229),13,PALE)

func overlay():
	var mid = board_h/2
	draw_rect(Rect2(0,0,480,board_h),Color(INK,0.84))
	if menu == Menu.CLOSED:
		box(Rect2(34,mid-195,412,390),Color("111b3b"),Color("465c93"),24)
		label("防线失守",240,mid-115,32,RED)
		label("%d"%score,240,mid-40,50)
		label("回合 %d   ·   最高分 %d"%[wave,best],240,mid+10,19,PALE)
		box(Rect2(103,mid+60,274,66),ICE,ICE,18)
		label("再来一局",240,mid+102,22,INK)
		return
	if menu == Menu.DEVELOPER:
		box(menu_bounds(),Color("101932"),Color("435581"),24)
		label("开发者",240,mid-141,28)
		label("瞄准灵敏度曲线",240,mid-94,19,ICE)
		label("中间更精细，向两侧逐渐加速" if curved else "滑动距离与角度成正比",240,mid-44,16,PALE)
		action_button(menu_button(0),"线性",not curved)
		action_button(menu_button(1),"非线性",curved)
		action_button(menu_button(2),"返回暂停")
		return
	if menu == Menu.PAUSE:
		pause_panel(mid)
		return
	if menu == Menu.RESTART:
		box(menu_bounds(),Color("101932"),Color("435581"),24)
		label("重新开始？",240,mid-56,28)
		label("本局进度将被清除",240,mid-12,18,PALE)
		action_button(confirm_button(false),"取消")
		action_button(confirm_button(true),"确认重开",true)
		return
	box(menu_bounds(),Color("101932"),Color("435581"),20)
	label("击碎获得 · 本局永久" if page==0 else "触碰获得 · 回合叠加",240,mid-274,23,ICE)
	label("中央按住，左右滑动瞄准，松开发射，上滑取消" if page==0 else "下回合生效 · 飞行时轻触切换三倍速",240,mid-235,16,PALE)
	var y = mid-192
	for k in INFO:
		if (k in DURATION) != (page==1): continue
		if k==NOVA:
			label("机关 · 击碎按初始生命造成伤害",240,y+3,17,PALE)
			y += 42
		icon(k,Vector2(71,y),10)
		label(INFO[k],245,y+6,17)
		if page==1: label(str(DURATION[k]),404,y+6,16,GOLD)
		y += 43 if page==0 else 51
	label("%d / 2"%(page+1),240,mid+235,15,PALE)
	label("<",84,mid+285,25,ICE)
	label("返回暂停",240,mid+285,20)
	label(">",396,mid+285,25,ICE)

func beam(a,b,c,fade):
	draw_line(a,b,Color(c,0.20*fade),22*fade,true)
	draw_line(a,b,Color(c,0.75*fade),7*fade,true)
	draw_line(a,b,Color(Color.WHITE,fade),2*fade,true)

func draw_blasts(offset):
	for blast in blasts:
		var p = center(blast[0])+offset
		var kind = blast[1]
		var c = COLORS[kind]
		var t = blast[2]/BLAST_TIME
		var fade = 1.0-t*t
		var reach = 1.0-pow(1.0-minf(t*2.5,1.0),3)
		draw_arc(p,9+31*t,0,TAU,28,Color(c,fade),3*fade,true)
		if kind == NOVA:
			for x in range(-1,2):
				for y in range(-1,2):
					if x==0 and y==0: continue
					var dest = p+Vector2(x,y)*64
					if dest.x<16 or dest.x>464 or dest.y<=LIMIT or dest.y>board_h-64: continue
					var end = p.lerp(dest,reach)
					beam(p.lerp(end,t),end,c,fade)
					draw_arc(end,5+22*t,0,TAU,20,Color(c,fade),2,true)
		if kind in [ROW,CROSS]:
			beam(Vector2(lerpf(p.x,16,reach),p.y),Vector2(lerpf(p.x,464,reach),p.y),c,fade)
		if kind in [COLUMN,CROSS]:
			beam(Vector2(p.x,lerpf(p.y,LIMIT,reach)),Vector2(p.x,lerpf(p.y,drain_y(p.x),reach)),c,fade)

func draw_damage_marks(offset):
	for cell in damage_marks:
		var mark = damage_marks[cell]
		var t = mark[1]/MARK_TIME
		var p = center(cell)+offset
		p.y = maxf(LIMIT+11,p.y-20-24*t)
		var fade = 1.0-t*t
		var text = "-%d"%mark[0]
		draw_rect(Rect2(p.x-6*text.length(),p.y-15,12*text.length(),19),Color(INK,0.82*fade))
		label(text,p.x,p.y,16,Color(Color.WHITE,fade))

func orb(p,tint,detailed):
	if not detailed:
		draw_circle(p,radius,Color.WHITE)
		return
	draw_circle(p,radius,tint,true,-1,true)
	draw_circle(p+Vector2.UP*radius*0.1,radius*0.78,Color("e0ffff"),true,-1,true)
	draw_circle(p-Vector2.ONE*radius*0.28,radius*0.42,Color.WHITE,true,-1,true)

func draw_shards(offset):
	# 每组最多八片，连锁时缩减。固定角度和速度，不消耗关卡随机数。
	var pieces = 8 if effects.size()<=5 else 4
	for j in range(maxi(0,effects.size()-12),effects.size()):
		var fx = effects[j]
		var u = fx[2]/0.42
		var origin = fx[0]+offset
		if u<0.45: draw_arc(origin,10+u*56,0,TAU,24,Color(fx[1],0.85-u*1.85),2,true)
		for i in pieces:
			var axis = Vector2.RIGHT.rotated(i*TAU/pieces+j*0.7)
			var pos = origin+axis*(13+(1-pow(1-u,2))*(25+i%3*7))+Vector2.DOWN*18*u*u
			var edge = axis.rotated(u*3)*(1-u)*5
			draw_line(pos-edge,pos+edge,Color(fx[1],1-u),3*(1-u)+0.5,true)

func _draw():
	arena()
	# 图标会重置画布变换，只给球场物件传绘制偏移，HUD、判定线和输入坐标不动。
	var offset = board_offset()
	draw_blasts(offset)
	draw_shards(offset)
	for cell in blocks:
		var p = center(cell)
		if state==RISE and not active(FREEZE): p.y -= smoothstep(0,0.32,timer)*64
		brick(p+offset,blocks[cell])
	draw_damage_marks(offset)
	if state==AIM:
		guide()
		var hint = ""
		if cancel_ready: hint = "松手取消 · 下滑恢复"
		elif cancel_hint: hint = "继续上滑取消"
		elif edge_hint > 0: hint = "请在屏幕中央按住"
		elif not learned: hint = "中央按住左右滑动 · 松开发射 · 上滑取消"
		if hint:
			var ink = RED if cancel_ready else ICE
			box(Rect2(62,board_h-100,356,36),Color("101932"),Color(ink,0.55),16)
			label(hint,240,board_h-76,16,ink)
	var tint = GOLD if active(POWER) else ICE
	glow(ORIGIN,34,tint)
	draw_arc(ORIGIN,23,-PI*1.15,PI*0.15,40,tint,3,true)
	orb(ORIGIN,tint,true)
	var trail_limit = 0 if balls.size()>64 else (2 if balls.size()>24 else 7)
	for ball in balls:
		for i in mini(trail_limit,ball.trail.size()):
			draw_circle(ball.trail[i]+offset,radius*(1-i*0.12),Color(tint,0.5-i*0.065))
		if trail_limit == 7: glow(ball.p+offset,radius*2,tint)
		elif trail_limit: draw_circle(ball.p+offset,radius*1.5,Color(tint,0.22))
		orb(ball.p+offset,tint,trail_limit==7)
	if toast_time>0:
		icon(toast,Vector2(184,60),11)
	if menu != Menu.CLOSED or state==LOST: overlay()
