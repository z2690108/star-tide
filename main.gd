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
const BOARD_WIDTH = 480
const BOARD_HEIGHT = 840
const LEFT_WALL = 16
const RIGHT_WALL = 464
const GRID_SIZE = 64
const ORIGIN = Vector2(240, 60)
const LIMIT = 92
const GRAVITY = 820.0
const LAUNCH = 520.0
const BOUNCE = 0.63
const STEP = 1.0 / 240
const AMBER = Color("ffb732")
const LEMON = Color("ffe453")
const HAN = preload("res://Orbit.otf")
const FONT = preload("res://fonts/SpaceGrotesk600.ttf")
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
var render_fx = false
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
# 只有读入旧局时可能使用额外的完整网格行，禁止从窗口反推。
var board_h = float(BOARD_HEIGHT)
var legacy_round = false
var browser_layout
var browser_callback
var mouse_down = false
var mouse_hint=false
var compact=false
var tap_size=64.0
var radius = 7.0
var gravity = GRAVITY
var rebound = BOUNCE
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
enum Menu { CLOSED, PAUSE, HELP, RESTART, DEVELOPER, VISUAL }
var menu = Menu.CLOSED
var direction = Vector2.DOWN

var guide_paths = []
var guide_dirty = true
var backdrop: Node2D
var cuts
# 每格只记最近一次命中。与限额粒子池分开，不进存档。
var strike_angles = {}
var underlay
const Tide = preload("res://art/tide.gd")
const Ocean = preload("res://art/ocean.gd")
var art = Tide.new()
var halo: GradientTexture2D
var disk: GradientTexture2D

var rim = PackedVector2Array()
var warning_dashes = PackedVector2Array()
var touch_id = -1
var toast = 0
var toast_time = 0.0

func cancel_pointer():
	touch_id=-1
	mouse_down=false
	if aiming:
		stop_aim()
		queue_redraw()

func browser_changed(args):
	cancel_pointer()
	if args[0]=="layout": layout()

func layout():
	var area=get_viewport_rect().size
	if area.x<=0 or area.y<=0: return
	var safe=Rect2(Vector2.ZERO,area)
	if browser_layout:
		var inset=browser_layout.insets()
		safe.position=area*Vector2(inset[0],inset[1])
		safe.size=area-safe.position-area*Vector2(inset[2],inset[3])
	elif OS.has_feature("mobile"):
		safe=safe.intersection(Rect2(DisplayServer.get_display_safe_area()))
	fit_board(area,safe)

func fit_board(area:Vector2,safe:Rect2):
	if not safe.has_area(): return
	cancel_pointer()
	var logical=Vector2(BOARD_WIDTH,board_h)
	var zoom=minf(safe.size.x/logical.x,safe.size.y/logical.y)
	# 仅把 CSS 热区换算到本地坐标，不改变场地或输入坐标。
	var unit=1.0 if DisplayServer.get_name()=="headless" else zoom
	if browser_layout: unit*=browser_layout.cssWidth()/area.x
	tap_size=clampf(44.0/maxf(unit,.01),64.,144.)
	compact=tap_size>72.
	scale=Vector2.ONE*zoom
	position=safe.position+(safe.size-logical*zoom)*0.5
	if backdrop: backdrop.fit(Rect2(-position/zoom,area/zoom))
	guide_dirty = true
	# 亚像素画幅下也绘制抗锯齿警戒线，判定仍使用原始 LIMIT。
	warning_dashes.clear()
	for x in range(27,456,12):
		warning_dashes.append(Vector2(x,LIMIT))
		warning_dashes.append(Vector2(x+6,LIMIT))
	left_edge=PackedVector2Array([Vector2(16,53),Vector2(16,108),Vector2(16,board_h-65)])
	right_edge=PackedVector2Array([Vector2(464,53),Vector2(464,108),Vector2(464,board_h-65)])
	rim.clear()
	for x in range(16,465,4): rim.append(Vector2(x,drain_y(x)))
	if backdrop and backdrop.is_node_ready(): backdrop.sync(art,board_h)
	queue_redraw()

func clear_shake():
	shake_left = 0.0
	shake_power = 0.0

func _notification(what):
	if what==NOTIFICATION_WM_MOUSE_EXIT and mouse_down: cancel_pointer()
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:
		view_active = true
		if feedback: feedback.realign=true
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		view_active = false
		cancel_pointer()
		clear_shake()
		queue_redraw()

func toggle_shake():
	shake_enabled = not shake_enabled
	clear_shake()
	save_view()

func save_view():
	var settings = ConfigFile.new()
	settings.set_value("view","shake",shake_enabled)
	settings.set_value("view","quality",art.quality)
	settings.set_value("view","quiet",art.quiet)
	settings.set_value("view","learned",learned)
	if DEV_MENU: settings.set_value("view","curved",curved)
	settings.save(VIEW_SETTINGS)

func kick(cell,hits,broken,direct):
	if art.quiet or not shake_enabled or not view_active: return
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
	FONT.set_fallbacks([HAN])
	var view = ConfigFile.new()
	if view.load(VIEW_SETTINGS) == OK:
		shake_enabled = view.get_value("view","shake",true) == true
		art.quality = clampi(int(view.get_value("view","quality",1)),0,2)
		art.quiet = view.get_value("view","quiet",false)==true
		learned = view.get_value("view","learned",false) == true
		if DEV_MENU: curved = view.get_value("view","curved",DEFAULT_CURVE) == true
	feedback = Feedback.new()
	add_child(feedback)
	backdrop = Ocean.new()
	# 只给光核和接触点叠加局部辉光。
	halo = GradientTexture2D.new()
	halo.width = 128
	halo.height = 128
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5,0.5)
	halo.fill_to = Vector2(1,0.5)
	halo.gradient = Gradient.new()
	halo.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	# 缓存带窄抗锯齿边缘的圆片，白芯和章节色共用纹理，避免每球反复细分圆形。
	disk=halo.duplicate()
	disk.gradient=halo.gradient.duplicate()
	disk.gradient.offsets=PackedFloat32Array([.84,1.])
	backdrop.show_behind_parent = true
	add_child(backdrop)
	underlay=preload("res://art/underlay.gd").new()
	underlay.show_behind_parent=true
	add_child(underlay)
	cuts=preload("res://art/cuts.gd").new()
	cuts.show_behind_parent=true
	add_child(cuts)
	if OS.has_feature("web"):
		JavaScriptBridge.eval(FileAccess.get_file_as_string("res://art/window.js"),true)
		browser_layout=JavaScriptBridge.get_interface("StarTideWindow")
		browser_callback=JavaScriptBridge.create_callback(browser_changed)
		browser_layout.listen(browser_callback)
		mouse_hint=not browser_layout.touch()
	layout()
	get_viewport().size_changed.connect(layout)
	var save = ConfigFile.new()
	if save.load("user://record.cfg") == OK:
		best = save.get_value("game","best",0)
	reset()
	if OS.has_feature("web"): restore_round()
	render_fx = DisplayServer.get_name()!="headless"
	art.reset(wave,score)

# 仅在回合边界保存，页面重载最多重打当前一轮。Web 的 user:// 由浏览器持久化。
const ROUND_FILE = "user://star-round-v1.dat"

var save_blocked=false

func save_round():
	if save_blocked: return
	var file = FileAccess.open(ROUND_FILE,FileAccess.WRITE)
	if file:
		file.store_var([wave,rows_spawned,score,count,elapsed,level,blocks,board_h,legacy_round])
		file.close()

func restore_round(path=ROUND_FILE) -> bool:
	if not FileAccess.file_exists(path): return false
	var file = FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length() < 4 or file.get_length() > 262144: return false
	var data = file.get_var(false)
	if not data is Array or data.size() not in [7,9]: return false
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
		if b.kind==PLAIN:
			if not b.has("initial_hp"): b.initial_hp=b.hp
			if not b.initial_hp is int or b.initial_hp<b.hp: return false
		if b.kind in TRAPS:
			# 旧版机关按补行序号定血量。冻结不移格，故可从当前行反推原始值。
			if not b.has("initial_hp"):
				var row = maxi(1,data[1]-(8-cell.y))
				b.initial_hp = maxi(b.hp,mini(6,1+floori(row/8.0)))
			if not b.initial_hp is int or b.initial_hp < b.hp or b.hp < 1: return false
	file.close()
	var height=float(BOARD_HEIGHT)
	if data.size()==7:
		# 原档不记录窗口高度。向上按整行扩展，直至最高砖的包围圆完全在危险线下。
		for cell in data[6]:
			height=maxf(height,BOARD_HEIGHT+maxi(0,-1-cell.y)*GRID_SIZE)
		var backup=ROUND_FILE+".legacy"
		var raw=FileAccess.get_file_as_bytes(ROUND_FILE)
		var number=0
		while FileAccess.file_exists(backup) and FileAccess.get_file_as_bytes(backup)!=raw:
			number+=1
			backup=ROUND_FILE+".legacy."+str(number)
		if not FileAccess.file_exists(backup):
			if DirAccess.copy_absolute(ROUND_FILE,backup)!=OK or FileAccess.get_file_as_bytes(backup)!=raw:
				push_error("无法备份旧局，保留原存档")
				save_blocked=true
	else:
		if not data[7] is float or not data[8] is bool: return false
		height=data[7]
		if not is_finite(height) or height<BOARD_HEIGHT or (not data[8] and height!=BOARD_HEIGHT): return false
	legacy_round=data.size()==7 or data[8]
	board_h=height
	wave = data[0]
	rows_spawned = data[1]
	score = data[2]
	count = data[3]
	elapsed = data[4]
	level = data[5]
	blocks = data[6]
	strike_angles.clear()
	for brick_data in blocks.values(): brick_data.flash=0.0
	refresh_stats()
	guide_dirty = true
	if is_inside_tree(): layout()
	if data.size()==7: save_round()
	return true

func finish_round():
	stop_aim()
	state = AIM
	if OS.has_feature("web"): save_round()

var loss_time = 1.
var loss_x = 240.

func reset():
	loss_x=ORIGIN.x
	legacy_round=false
	save_blocked=false
	if board_h!=BOARD_HEIGHT:
		board_h=float(BOARD_HEIGHT)
		if is_inside_tree(): layout()
	loss_time=1.
	danger=0.
	if feedback: feedback.restart()
	strike_angles.clear()
	art.reset(1,0)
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
	blasts.clear()
	damage_marks.clear()
	count = 1
	wave = 1
	rows_spawned = 0
	score = 0
	level.clear()
	earned.clear()
	refresh_stats()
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
	if kind in TRAPS or kind==PLAIN: blocks[cell].initial_hp = hp

func center(cell):
	return Vector2(LEFT_WALL+GRID_SIZE*0.5+GRID_SIZE*cell.x,board_h-645+GRID_SIZE*cell.y)

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE:
		if browser_layout and browser_layout.fullscreen(): return
		cancel_pointer()
		if state==LOST: return
		if menu==Menu.CLOSED:
			clear_shake()
			menu=Menu.PAUSE
		else:
			menu=Menu.CLOSED if menu==Menu.PAUSE else Menu.PAUSE
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if not (e is InputEventMouse or e is InputEventScreenTouch or e is InputEventScreenDrag): return
	# Godot 已把设备像素转换到视口，唯一逆变换是球场节点自身。
	if e is InputEventScreenTouch or (e is InputEventMouse and touch_id==-1):
		var next=e is InputEventMouse
		if mouse_hint!=next:
			mouse_hint=next
			queue_redraw()
	var p=(to_local(e.position)*1000.).round()/1000.
	var inside=Rect2(0,0,BOARD_WIDTH,board_h).has_point(p)
	if e is InputEventScreenTouch:
		if e.pressed and inside and touch_id==-1 and not mouse_down:
			touch_id=e.index
			press(p)
		elif not e.pressed and e.index==touch_id:
			touch_id=-1
			if e.canceled or not inside: cancel_pointer()
			else: release(p)
	elif e is InputEventScreenDrag and e.index==touch_id:
		point_at(p)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and touch_id==-1:
		if e.pressed and inside:
			mouse_down=true
			press(p)
		elif not e.pressed and mouse_down:
			mouse_down=false
			if inside: release(p)
			else: cancel_pointer()
	elif e is InputEventMouseMotion and mouse_down:
		point_at(p)

func pause_target():
	return Rect2(480-maxf(82.,tap_size),0,maxf(82.,tap_size),tap_size)

func again_target():
	return Rect2(103,board_h/2+60,274,maxf(66.,tap_size))

func quality_button(i):
	if compact: return Rect2(21+147*i,board_h/2-154,144,144)
	return Rect2(84+106*i,board_h/2-82,100,58)

func menu_button(row):
	if compact:
		var mid=board_h/2
		if menu==Menu.PAUSE:
			if row==0: return Rect2(24,mid-116,432,144)
			var col=1 if row in [2,3] else 0
			return Rect2(24+col*220,mid+(36 if row<3 else 188),212 if row!=4 or DEV_MENU else 432,144)
		if menu==Menu.DEVELOPER: return Rect2(24,mid-130+row*154,432,144)
		return Rect2(24,mid+(0 if row==0 else 200),432,144)
	if row==3 and DEV_MENU: return Rect2(244,board_h/2+212,152,58)
	if row==4: return Rect2(84,board_h/2+212,152 if DEV_MENU else 312,58)
	return Rect2(84,board_h/2+2+70*row,312,58)

func confirm_button(restart):
	if compact: return Rect2(24+220*int(restart),board_h/2+24,212,144)
	return Rect2(85+160*int(restart),board_h/2+33,150,56)

# 绘制和框外点按共用边界，二级页也直接回到原局。
func menu_bounds():
	var mid = board_h/2
	if compact:
		if menu==Menu.RESTART: return Rect2(12,mid-194,456,388)
		return Rect2(12,mid-388,456,776)
	match menu:
		Menu.PAUSE: return Rect2(56,mid-248,368,566)
		Menu.DEVELOPER, Menu.VISUAL: return Rect2(56,mid-200,368,434)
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
				if art.quiet: menu=Menu.VISUAL
				else: toggle_shake()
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
			elif menu_button(4).has_point(p):
				menu = Menu.VISUAL
		Menu.VISUAL:
			for i in 3:
				if quality_button(i).has_point(p):
					art.quality=i
					backdrop.sync(art,board_h)
					save_view()
			if menu_button(0).has_point(p):
				art.quiet = not art.quiet
				clear_shake()
				save_view()
			elif menu_button(2).has_point(p): menu=Menu.PAUSE
		Menu.DEVELOPER:
			for i in 2:
				if menu_button(i).has_point(p):
					curved = i == 1
					save_view()
			if menu_button(2).has_point(p): menu = Menu.PAUSE
		Menu.HELP:
			if (Rect2(24,board_h/2+234,432,144) if compact else Rect2(38,board_h/2+246,404,70)).has_point(p):
				if absf(p.x-240) > (72 if compact else 90): page = 1-page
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
		if feedback: feedback.ui()
		press_menu(p)
		queue_redraw()
	elif p.y < 64 or (pause_target().has_point(p) and (p.y<=LIMIT or p.x>360)):
		if pause_target().has_point(p) and state != LOST:
			clear_shake()
			stop_aim()
			menu = Menu.PAUSE
			if feedback: feedback.ui()
			queue_redraw()
	elif state == LOST:
		if again_target().has_point(p): reset()
	elif state == FLIGHT:
		fast = not fast
		if feedback: feedback.ui(true)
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
	if feedback and OS.has_feature("web"): feedback.unlock()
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
	if render_fx and b.kind in DURATION: art.contact(center(cell),Vector2.UP,Vector2.UP*520,center(cell),b.kind,true)
	if feedback: feedback.pickup("ball" if b.kind==EXTRA else ("temporary" if b.kind in DURATION else "permanent"),center(cell).x)
	toast = b.kind
	toast_time = 0.85
	earned[b.kind] = earned.get(b.kind,0)+DURATION.get(b.kind,1)

func hit(cell,damage,direct=true,ball: Ball=null,point=Vector2.INF,outgoing=Vector2.ZERO,source_cell=null):
	if not blocks.has(cell): return
	var b = blocks[cell]
	if b.kind in DURATION: return
	var applied = mini(b.hp,damage)
	score += applied*10
	if not direct and feedback:
		var prior = damage_marks.get(cell)
		damage_marks[cell] = [applied+(prior[0] if prior else 0),0.0]
	b.hp -= damage
	if render_fx:
		var at = center(cell)
		if point==Vector2.INF: point=at
		var axis = outgoing.normalized() if ball else (at-art.origin).normalized()
		if axis.is_zero_approx(): axis=Vector2.UP
		if b.hp>0:
			# 直接碰撞取表面点，连锁来自施伤机关，缺失接触信息时复用材质方向。
			if source_cell!=null:
				strike_angles[cell]=Vector2(source_cell-cell).angle()
			else:
				strike_angles[cell]=(point-at).angle() if point!=at else b.color.g*TAU
		else:
			strike_angles.erase(cell)
		art.contact(point,axis,ball.v if ball else axis*520,at,b.kind,b.hp<=0,b.vertices)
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
	if b.kind == PLAIN: return
	# 先移除再传播，避免连锁回击源头。每个机关使用自己的出生血量。
	if feedback:
		if direct: feedback.chain(center(cell).x)
		if blasts.size() >= 10: blasts.pop_front()
		blasts.append([cell,b.kind,0.0])
	for other in blocks.keys():
		var d = cell-other
		if (b.kind == NOVA and d.length_squared()<=2) or (b.kind in [ROW,CROSS] and d.y==0) or (b.kind in [COLUMN,CROSS] and d.x==0):
			hit(other,b.initial_hp,false,null,Vector2.INF,Vector2.ZERO,cell)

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
	if p.x < LEFT_WALL+radius or p.x > RIGHT_WALL-radius:
		p.x = clampf(p.x,LEFT_WALL+radius,RIGHT_WALL-radius)
		v.x *= -1
		if render_fx and not preview:
			art.corner(ball,p,balls.size())
			art.contact(Vector2(16 if v.x>0 else 464,p.y),v.normalized(),v,p,-1,false)
		if not preview and feedback: feedback.wall(p.x)
	if p.y < ORIGIN.y:
		p.y = ORIGIN.y
		v.y = absf(v.y)*rebound
		if render_fx and not preview:
			art.corner(ball,p,balls.size())
			if not art.quiet: art.mark_wall(p,true)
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
					hit(cell,damage(),true,ball,p+push-push.normalized()*radius,v)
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
			if render_fx: art.corner(ball,p,balls.size())
			hit(cell,damage(),true,ball,p-n*radius,v)
			split_ball(ball,p,v)
	# One return per ball. A child inherits the parent's spent return.
	if not ball.used and active(PAD) and absf(p.x-240)<=22.4*level[PAD] and v.y>0 and p.y+radius>=board_h-57:
		ball.used = true
		if not preview and feedback: feedback.pad(p.x)
		p.y = board_h-57-radius
		v.y = -clampf(absf(v.y)*0.78,410,835)
		if not preview and render_fx:
			art.corner(ball,p,balls.size())
			art.contact(p+Vector2.DOWN*radius,v.normalized(),v,p,-2,false)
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
	if state==LOST: return
	strike_angles.clear()
	for brick_data in blocks.values(): brick_data.flash=0.0
	guide_dirty = true
	var frozen = active(FREEZE)
	settle()
	wave += 1
	if frozen:
		finish_round()
		return
	var shifted = {}
	for cell in blocks:
		if center(cell).y-GRID_SIZE-31 <= LIMIT and blocks[cell].kind in DURATION: continue
		shifted[cell+Vector2i.UP] = blocks[cell]
	blocks = shifted
	# 同行从左到右选择主落点。判定仍取原来的包围半径，音色取换章前的画面。
	var first = Vector2.INF
	for cell in blocks:
		var p = center(cell)
		if p.y-31 <= LIMIT and (p.y<first.y or (p.y==first.y and p.x<first.x)):
			first=p
	if first!=Vector2.INF:
		state = LOST
		loss_x=first.x
		loss_time=0.
		clear_shake()
		art.events.clear()
		if feedback: feedback.lost(art,loss_x)
		if OS.has_feature("web") and not save_blocked and FileAccess.file_exists(ROUND_FILE):
			DirAccess.remove_absolute(ROUND_FILE)
		record_best()
		return
	# 冻结仅推进回合计数，不能跳过奖励或提前提高难度。
	rows_spawned += 1
	spawn_row(rows_spawned)
	finish_round()

func _physics_process(dt):
	if menu != Menu.CLOSED or state == LOST: return
	clock += dt
	shake_left = maxf(0,shake_left-dt)
	if render_fx:
		update_danger(dt)
		art.tick(dt,self)
		backdrop.sync(art,board_h,false)
	if state != LOST: elapsed += dt
	toast_time -= dt
	edge_hint -= dt
	for b in blocks.values(): b.flash = maxf(0,b.flash-dt)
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
				if render_fx: art.sample(ball,initial)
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

func glow(p,r,c,strength=1.0):
	draw_texture_rect(halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(c,Tide.Config.GLOW*strength))

func brick(p,b,angle):
	var c = item_color(b.kind).lerp(Color.WHITE,b.flash*2.5)
	if b.kind == PLAIN:
		art.mineral(self,p,b,angle)
	else:
		cuts.add(self,p,b,angle)

		if b.kind in DURATION:
			for i in 8:
				var start = (0.0 if art.quiet else art.time*0.72)+i*PI/4
				draw_arc(p,25,start,start+0.52,10,Color(c,0.92),1.9,true)
			icon(b.kind,p,12)
		else:
			draw_arc(p,26,0,TAU,64,Color(c,0.77),1.45,true)
			if b.kind in TRAPS:
				for i in 4:
					var v=Vector2.RIGHT.rotated(PI*0.25+i*PI*0.5)
					draw_line(p+v*20,p+v*24,Color(c,0.94),1.6,true)
			icon(b.kind,p+Vector2(0,-9.5),9)
			art.numbers.draw(self,p,b,art.ink_color(),true)

# Reuse the same symbols in the field, duration strip and manual.
func item_color(kind):
	return art.palette[4] if kind in TRAPS or kind in [EXTRA,ATTACK,POWER] else art.palette[2]

func icon(kind,p,r):
	var c = item_color(kind)
	draw_set_transform(p,0,Vector2.ONE*r/10.0)
	match kind:
		EXTRA, POWER:
			label("+1" if kind==EXTRA else "×2",0,6,18,c)
		NOVA:
			for i in 8:
				var v=Vector2.UP.rotated(i*PI/4)
				draw_line(v*4,v*(11 if i%2==0 else 8),c,2.2,true)
		FREEZE:
			for i in 6:
				var v=Vector2.UP.rotated(i*PI/3)
				draw_line(Vector2.ZERO,v*11,c,1.85,true)
				for a in [-.85,.85]: draw_line(v*5,v*5+v.rotated(a)*4.3,c,1.6,true)
		CRIT:
			draw_colored_polygon(PackedVector2Array([Vector2(0,-11),Vector2(3,-3),Vector2(10,0),Vector2(3,3),Vector2(0,11),Vector2(-3,3),Vector2(-10,0),Vector2(-3,-3)]),c)
			draw_circle(Vector2(7,-7),1.8,c)
		SIZE,GIANT:
			draw_circle(Vector2.ZERO,4.6 if kind==SIZE else 6.5,c,true,-1,true)
			for i in 4:
				var a=PI*.5*i
				draw_arc(Vector2.ZERO,10.8,a-.46,a+.46,6,c,1.9,true)
			if kind==GIANT: draw_arc(Vector2.ZERO,10.8,0,TAU,32,c,1.9,true)
		PAD:
			draw_line(Vector2(-11,8),Vector2(11,8),c,3,true)
			draw_polyline(PackedVector2Array([Vector2(-8,-6),Vector2(0,3),Vector2(7,-8)]),c,2,true)
			draw_circle(Vector2(7,-8),2.5,c)
		SPRING:
			for y in [-3,5]:
				draw_polyline(PackedVector2Array([Vector2(-8,y),Vector2(0,y-6),Vector2(8,y)]),c,2.5,true)
			draw_line(Vector2(-9,10),Vector2(9,10),c,2,true)
		SPLIT:
			for x in [-9,0,9]:
				draw_line(Vector2(0,5),Vector2(x,-7),c,2,true)
				draw_circle(Vector2(x,-7),2.6,c)
			draw_line(Vector2(0,4),Vector2(0,11),c,2,true)
		MIRROR:
			for x in [-6,6]:
				draw_line(Vector2(x,9),Vector2(x,-7),c,2.1,true)
				draw_circle(Vector2(x,-7),3.2,c)
		ROW,COLUMN,CROSS:
			for i in 4:
				if (kind==ROW and i%2==1) or (kind==COLUMN and i%2==0): continue
				var v=Vector2.RIGHT.rotated(i*PI/2)
				var k=v.orthogonal()*3.2
				draw_line(Vector2.ZERO,v*10,c,2,true)
				draw_polyline(PackedVector2Array([v*6-k,v*10,v*6+k]),c,1.9,true)
		FLOAT:
			draw_circle(Vector2.ZERO,4.7,c,true,-1,true)
			# 用浮点比例，避免小尺寸时轨道纵轴被整数除法截断。
			draw_set_transform(p,-0.52,Vector2(r/10.0,r/22.0))
			draw_arc(Vector2.ZERO,11,0,TAU,32,c,2.7,true)
		ATTACK:
			draw_colored_polygon(PackedVector2Array([Vector2(-8,0),Vector2(3,-11),Vector2(0,-2),Vector2(8,-2),Vector2(-4,11),Vector2(-1,0)]),c)
		PIERCE:
			draw_line(Vector2(-10,1),Vector2(10,1),c,2.4,true)
			draw_line(Vector2(0,11),Vector2(0,-9),c,2.5,true)
			draw_polyline(PackedVector2Array([Vector2(-5,-4),Vector2(0,-10),Vector2(5,-4)]),c,2.3,true)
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
	var ink = RED if cancel_ready else art.palette[2]
	for path in guide_paths:
		for point in path[0]:
			draw_circle(point,2.9,Color(INK,0.8))
			draw_circle(point,1.9,Color(ink,1.0 if aiming else 0.68))
		draw_arc(path[1],radius,0,TAU,32,ink,2,true)

func hud_score():
	return str(mini(score,9999999))

# 复用两条连续渐隐线，顶部只有实际反弹时出现短反光。
const RAIL_WIDTH=[1.36,1.12,1.30,1.52,1.06]
const RAIL_ALPHA=[.43,.47,.49,.37,.44]
var left_edge=PackedVector2Array()
var right_edge=PackedVector2Array()
var edge_inks=PackedColorArray([Color.TRANSPARENT,Color.WHITE,Color.WHITE])
var danger=0.

func update_danger(dt):
	var distance=180.
	var shift=64.*smoothstep(0,.32,timer) if state==RISE and not active(FREEZE) else 0.
	for cell in blocks:
		if blocks[cell].kind not in DURATION:
			distance=minf(distance,center(cell).y-31-shift-LIMIT)
	danger=lerpf(danger,1.-smoothstep(0.,154.,distance),1.-exp(-dt*6.))

func draw_edges():
	var a=art.source
	var b=art.index
	var w=art.weight
	var ink=art.palette[3].lerp(art.palette[2],.36)
	var rail=Color(ink,lerpf(RAIL_ALPHA[a],RAIL_ALPHA[b],w))
	var width=lerpf(RAIL_WIDTH[a],RAIL_WIDTH[b],w)
	edge_inks[0]=Color(ink,0)
	edge_inks[1]=rail
	edge_inks[2]=rail
	draw_polyline_colors(left_edge,edge_inks,width,true)
	draw_polyline_colors(right_edge,edge_inks,width,true)
	draw_polyline(rim,Color(ink,.28),1.25,true)
	draw_multiline(warning_dashes,Color(RED,.45+.40*danger),1.35,true)
	if art.quiet: return
	for mark in art.wall_marks:
		var t=clampf(mark.age/.20,0.,1.)
		var p=mark.p
		var light=art.palette[2]
		if mark.top:
			var half=8.+11.*t
			draw_line(Vector2(maxf(16,p.x-half),ORIGIN.y),Vector2(minf(464,p.x+half),ORIGIN.y),Color(light,.62*(1.-t)),1.55,true)
		else:
			if a!=b: reflect_edge(p,t,a,light,1.-w)
			reflect_edge(p,t,b,light,w if a!=b else 1.)

func streak(p,lo,hi,ink,alpha,width):
	var y0=maxf(ORIGIN.y,p.y+lo)
	var y1=minf(board_h-65,p.y+hi)
	if y1>y0:
		draw_line(Vector2(p.x,y0),Vector2(p.x,y1),Color(ink,alpha),width,true)

func reflect_edge(p,t,chapter,ink,weight):
	var fade=(1.-t)*weight
	match chapter:
		0:
			var reach=6.+25.*(1.-(1.-t)*(1.-t))
			streak(p,-reach,reach,ink,.32*fade,2.4)
			streak(p,reach-7,reach,ink,.61*fade,1.65)
			streak(p,-reach,7-reach,ink,.61*fade,1.65)
		1:
			streak(p,-11,11,ink,.71*fade,1.6)
			if art.quality>0:
				var inward=1 if p.x<240 else -1
				for i in 3:
					var dust=p+Vector2(inward*(6+i*5),(i-1)*14)*sqrt(t)
					if dust.y>=ORIGIN.y and dust.y<board_h-65:
						draw_circle(dust,1.12,Color(ink,.78*fade),true,-1,true)
		2:
			var hot=ink.lerp(art.palette[1],t)
			var length=6.+10.*fade
			streak(p,-length,length,hot,.42*fade,2.5)
			streak(p,-length*.4,length*.4,hot,.8*fade,1.65)
		3:
			var travel=33.*t
			streak(p,-13.-travel,12.-travel,ink,.34*fade,2.8)
			streak(p,-13.-travel,1.-travel,ink,.7*fade,1.3)
		4:
			streak(p,-9,9,ink,.7*fade*(1.-t),1.3)

func arena():
	var tint = art.palette[2]
	var muted = Color("afc1cd")
	var points = str(mini(roundi(art.displayed),9999999)) if state!=LOST and menu==Menu.CLOSED else hud_score()
	# 左侧计分及章节，中心球数对齐发射器，右侧回合和暂停。
	draw_string(FONT,Vector2(22,29),points,HORIZONTAL_ALIGNMENT_LEFT,-1,24,art.ink_color())
	var caption=Tide.Config.THEMES[art.index][0]
	var fade=.80+.17*art.crest()
	draw_string(FONT,Vector2(23,48),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color(tint,fade*smoothstep(0,.45,art.blend)))
	draw_string(FONT,Vector2(270,30),"第 %d 回合"%wave,HORIZONTAL_ALIGNMENT_RIGHT,128,16,muted)
	label("×%d"%count,240,27,17,tint)
	if art.chain>=2 and not art.quiet:
		var combo="击碎 %d"%art.chain
		draw_string(FONT,Vector2(270,51),combo,HORIZONTAL_ALIGNMENT_RIGHT,128,15,Color(art.palette[4],smoothstep(0,.15,art.hold)))
	for x in [442,452]: draw_line(Vector2(x,15 if compact else 19),Vector2(x,40 if compact else 35),art.ink_color(),4.5 if compact else 3.2,true)
	draw_edges()
	if active(PAD):
		var w = 44.8*level[PAD]
		art.paddle(self,w)
	draw_status()
	if state == FLIGHT:
		label("3×" if fast else ">>",445,board_h-16,18,tint if fast else Color(tint,.8))

const BUFFS=[ATTACK,SIZE,PAD,CRIT,POWER,PIERCE,SPLIT,MIRROR,GIANT,FREEZE,FLOAT,SPRING]
var status_levels={}
var slots_cache=[]
var separator=0.0
var double_row=false

# 只在效果变化时测字。左组固定顺序，右组超宽时平分两行，不挤占倍速。
func layout_status():
	status_levels=level.duplicate()
	slots_cache.clear()
	separator=0.0
	var permanent=[]
	var timed=[]
	var left_width=0.0
	var right_width=0.0
	for k in BUFFS:
		if not active(k): continue
		var value=str(level[k])
		var w=25.0+FONT.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		if k in DURATION:
			timed.append([k,value,w])
			right_width+=w
		else:
			permanent.append([k,value,w])
			left_width+=w
	double_row=left_width+right_width+14>396
	var x=22.
	for slot in permanent:
		slots_cache.append([slot[0],slot[1],Vector2(x+9,-23)])
		x+=slot[2]
	var cols=ceili(timed.size()*.5) if double_row else timed.size()
	for row in (2 if double_row else 1):
		var group=timed.slice(row*cols,(row+1)*cols)
		var start=414.
		for slot in group: start-=slot[2]
		if group and permanent:
			separator=(x+start)*.5 if separator==0 else minf(separator,(x+start)*.5)
		for slot in group:
			slots_cache.append([slot[0],slot[1],Vector2(start+9,(-32+21*row) if double_row else -23)])
			start+=slot[2]

func draw_status():
	if status_levels!=level: layout_status()
	if separator>0:
		draw_line(Vector2(separator,board_h-31),Vector2(separator,board_h-15),Color(art.palette[2],.48),1.3,true)
	for slot in slots_cache:
		var p=slot[2]+Vector2.DOWN*board_h
		icon(slot[0],p,8.)
		draw_string(FONT,p+Vector2(12,5),slot[1],HORIZONTAL_ALIGNMENT_LEFT,-1,15,art.ink_color())

const INFO = {
	EXTRA:"加球   本局多一球",ATTACK:"强攻   基础伤害 +1",SIZE:"巨化   半径 +10% · 最多五层",
	PAD:"反弹板   加宽 10% · 每球限一次",CRIT:"暴击   三倍伤害概率 +5%",
	NOVA:"星爆   周围八格",ROW:"横扫   同行",COLUMN:"纵击   同列",CROSS:"十字   同行和同列",
	POWER:"狂暴   伤害翻倍",PIERCE:"穿透   每球穿过三个砖块",SPLIT:"分裂   首次碰撞一分为三",
	MIRROR:"镜像   双轨发射",GIANT:"超级巨化   半径翻倍",FREEZE:"冻结   暂停升行",
	FLOAT:"失重   重力降低 70%",SPRING:"超级弹跳   增强反弹"
}

func sound_button(i):
	if compact: return Rect2(24+144*i,board_h/2-268,144,144)
	return Rect2(81+100*i,board_h/2-81,99,60)

func shake_button():
	if compact: return sound_button(2)
	return Rect2(281,board_h/2-81,118,60)

func sound_controls():
	var toggle = shake_button()
	var ink = art.palette[2] if shake_enabled and not art.quiet else PALE
	var pos = toggle.get_center()
	label("震动" if compact else "画面震动",pos.x-10,pos.y+8 if compact else pos.y+6,26 if compact else 17,ink)
	var enabled = shake_enabled and not art.quiet
	draw_circle(pos+Vector2(38,0),5,ink,enabled,-1 if enabled else 1.6,true)
	for i in 2:
		var rect = sound_button(i)
		var p = rect.get_center()
		var on = feedback.enabled[i]
		var c = art.palette[2] if on else PALE
		label("音乐" if i==0 else "音效",p.x+15,p.y+8 if compact else p.y+6,26 if compact else 17,c)
		draw_set_transform(p-Vector2(29 if compact else 22,0),0,Vector2.ONE*(1.12 if compact else .82))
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

func panel():
	var rect = menu_bounds()
	draw_rect(rect,art.palette[0].lerp(art.palette[3],0.065))
	draw_rect(rect,Color(art.palette[2],0.21),false,1)
	for side in [-1,1]:
		var x=rect.get_center().x+side*rect.size.x*.5
		for y in [rect.position.y,rect.end.y]:
			draw_line(Vector2(x,y),Vector2(x-side*17,y),Color(art.palette[2],.76),1.5,true)

func action_button(rect,caption,primary=false):
	var center = rect.get_center()
	var tint = art.palette[2]
	if primary: draw_rect(rect,Color(tint,0.88))
	else: draw_line(rect.end-Vector2(rect.size.x,0),rect.end,Color(tint,0.22),1)
	label(caption,center.x,center.y+(10 if compact else 7),29 if compact else 19,art.palette[0] if primary else Color(art.ink_color(),.78))

func pause_panel(mid):
	panel()
	if compact:
		label("已暂停",240,mid-325,36)
		label("第 %d 回合   ·   %d 分"%[wave,score],240,mid-280,23,PALE)
	else:
		pause_heading(mid)
	sound_controls()
	action_button(menu_button(0),"继续游戏",true)
	action_button(menu_button(1),"帮助")
	action_button(menu_button(2),"重新开始")
	if DEV_MENU: action_button(menu_button(3),"开发者")
	action_button(menu_button(4),"画面设置")
	label("v1.10.1-rc1",240,mid+(370 if compact else 299),17 if compact else 13,PALE)

func pause_heading(mid):
	for x in [235,245]:
		draw_line(Vector2(x,mid-213),Vector2(x,mid-191),art.palette[2],5)
	label("已暂停",240,mid-148,30)
	label("第 %d 回合   ·   %d 分"%[wave,score],240,mid-109,17,PALE)

# 失守时物理已停。这里不驱动回合时钟，也没有重开后仍能执行的回调。
func _process(dt):
	if state!=LOST or loss_time>=.70: return
	loss_time=minf(.70,loss_time+dt)
	if render_fx and not art.quiet:
		art.energy*=exp(-dt*7.)
		art.bands*=exp(-dt*8.)
		art.time+=dt*(1.-loss_time/.70)
		backdrop.sync(art,board_h,false)
	queue_redraw()

func loss_panel(mid):
	var t=loss_time
	var tint=art.palette[2]
	var fade=smoothstep(.33,.56,t)
	if t<.36:
		var reach=90.*smoothstep(.09,.35,t) if not art.quiet else 0.
		for side in [-1,1]:
			var x=loss_x+side*reach
			draw_line(Vector2(clampf(x,16,464),LIMIT),Vector2(clampf(x+side*19,16,464),LIMIT),Color(tint,1.-smoothstep(.09,.36,t)),2.4,true)
	if not art.quiet and t>.23 and t<.7:
		var u=smoothstep(.23,.70,t)
		for i in 9:
			var p=Vector2(loss_x+(i-4)*(4.+u*9.),LIMIT+(9.+i%3*5.)*u)
			if p.x>16 and p.x<464: draw_circle(p,1.35,Color(tint,.82*sin(u*PI)),true,-1,true)
	draw_rect(Rect2(0,0,480,board_h),Color(art.palette[0],.82*fade))
	draw_rect(Rect2(34,mid-195,412,390),Color(art.palette[0],fade))
	label("防线失守",240,mid-115,32,Color(RED,fade))
	var readout=smoothstep(.42,.61,t)
	label("%d"%score,240,mid-40,50,Color(art.ink_color(),readout))
	label("回合 %d   ·   最高分 %d"%[wave,best],240,mid+10,19,Color(PALE,readout))
	var button=smoothstep(.53,.7,t)
	draw_rect(again_target(),Color(tint,button))
	label("再来一局",240,again_target().get_center().y+9,26 if compact else 22,Color(INK,button))

func overlay():
	var mid = board_h/2
	if menu == Menu.CLOSED:
		loss_panel(mid)
		return
	draw_rect(Rect2(0,0,480,board_h),Color(art.palette[0],0.82))
	if menu == Menu.VISUAL:
		panel()
		label("画面设置",240,mid-(285 if compact else 150),30)
		label("点云与粒子精度",240,mid-(212 if compact else 107),22 if compact else 16,PALE)
		for i in 3: action_button(quality_button(i),["低","中","高"][i],art.quality==i)
		action_button(menu_button(0),"减少动态效果 · "+("开" if art.quiet else "关"),art.quiet)
		label("开启后减缓潮汐，关闭震动和碎片",240,mid+(180 if compact else 101),19 if compact else 16,PALE)
		action_button(menu_button(2),"返回暂停")
		return
	if menu == Menu.DEVELOPER:
		panel()
		label("开发者",240,mid-(300 if compact else 141),28)
		label("瞄准灵敏度曲线",240,mid-(236 if compact else 94),23 if compact else 19,art.palette[2])
		label("中间更精细，向两侧逐渐加速" if curved else "滑动距离与角度成正比",240,mid-(175 if compact else 44),20 if compact else 16,PALE)
		action_button(menu_button(0),"线性",not curved)
		action_button(menu_button(1),"非线性",curved)
		action_button(menu_button(2),"返回暂停")
		return
	if menu == Menu.PAUSE:
		pause_panel(mid)
		return
	if menu == Menu.RESTART:
		panel()
		label("重新开始？",240,mid-56,28)
		label("本局进度将被清除",240,mid-12,18,PALE)
		action_button(confirm_button(false),"取消")
		action_button(confirm_button(true),"确认重开",true)
		return
	panel()
	label("击碎获得 · 本局永久" if page==0 else "触碰获得 · 回合叠加",240,mid-274,23,art.palette[2])
	var manual="中央按住，左右滑动瞄准，松开发射，上滑取消" if page==0 else "下回合生效 · 飞行时轻触切换三倍速"
	if mouse_hint: manual="左键按住，左右拖动瞄准，松开发射，上拖取消" if page==0 else "下回合生效 · 飞行时左键切换三倍速"
	label(manual,240,mid-235,16,PALE)
	var y = mid-192
	for k in INFO:
		if (k in DURATION) != (page==1): continue
		if k==NOVA:
			label("机关 · 击碎按初始生命造成伤害",240,y+3,17,PALE)
			y += 42
		icon(k,Vector2(71,y),10)
		var parts=INFO[k].split("   ",true,1)
		draw_string(FONT,Vector2(95,y+6),parts[0],HORIZONTAL_ALIGNMENT_LEFT,-1,17,art.ink_color())
		draw_string(FONT,Vector2(179,y+6),parts[1],HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("becbda"))
		if page==1: label(str(DURATION[k]),404,y+6,16,art.palette[4])
		y += 43 if page==0 else 51
	label("%d / 2"%(page+1),240,mid+(216 if compact else 235),15,PALE)
	if compact: mid+=30
	label("<",84,mid+285,25,art.palette[2])
	label("返回暂停",240,mid+285,20)
	label(">",396,mid+285,25,art.palette[2])

func beam(canvas,a,b,c,fade):
	canvas.draw_line(a,b,Color(c,0.20*fade),22*fade,true)
	canvas.draw_line(a,b,Color(c,0.58*fade),5*fade,true)
	canvas.draw_line(a,b,Color(Color.WHITE,0.8*fade),1.5*fade,true)

func draw_blasts(canvas,offset):
	for blast in blasts:
		var p = center(blast[0])+offset
		var kind = blast[1]
		var c = item_color(kind)
		var t = blast[2]/BLAST_TIME
		var fade = 1.0-t*t
		var reach = 1.0-pow(1.0-minf(t*2.5,1.0),3)
		canvas.draw_arc(p,9+31*t,0,TAU,28,Color(c,fade),3*fade,true)
		if kind == NOVA:
			for x in range(-1,2):
				for y in range(-1,2):
					if x==0 and y==0: continue
					var dest = p+Vector2(x,y)*64
					if dest.x<16 or dest.x>464 or dest.y<=LIMIT or dest.y>board_h-64: continue
					var end = p.lerp(dest,reach)
					beam(canvas,p.lerp(end,t),end,c,fade)
					canvas.draw_arc(end,5+22*t,0,TAU,20,Color(c,fade),2,true)
		if kind in [ROW,CROSS]:
			beam(canvas,Vector2(lerpf(p.x,16,reach),p.y),Vector2(lerpf(p.x,464,reach),p.y),c,fade)
		if kind in [COLUMN,CROSS]:
			beam(canvas,Vector2(p.x,lerpf(p.y,LIMIT,reach)),Vector2(p.x,lerpf(p.y,drain_y(p.x),reach)),c,fade)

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

func orb(p,tint):
	var edge=Vector2.ONE*radius/.92
	draw_texture_rect(disk,Rect2(p-edge,edge*2),false,tint)
	var core=edge*(.74+art.bands.z*.09)
	draw_texture_rect(disk,Rect2(p-core,core*2),false,Color.WHITE)

func _draw():
	arena()
	# 图标会重置画布变换，只给球场物件传绘制偏移，HUD、判定线和输入坐标不动。
	var offset = board_offset()
	underlay.queue_redraw()
	cuts.begin(art)
	for cell in blocks:
		var p = center(cell)
		if state==RISE and not active(FREEZE): p.y -= smoothstep(0,0.32,timer)*64
		brick(p+offset,blocks[cell],strike_angles.get(cell,0.0))
	cuts.finish()
	draw_damage_marks(offset)
	if state==AIM:
		guide()
		var hint = ""
		if cancel_ready: hint = "松手取消 · 下滑恢复"
		elif cancel_hint: hint = "继续上滑取消"
		elif edge_hint > 0: hint = "请在屏幕中央按住"
		elif not learned: hint = "左键按住拖动 · 松开发射 · 上拖取消" if mouse_hint else "中央按住左右滑动 · 松开发射 · 上滑取消"
		if hint:
			var ink = RED if cancel_ready else art.ink_color()
			label(hint,240,board_h-77,16,ink)
	var tint = art.palette[4] if active(POWER) else art.palette[2]
	draw_arc(ORIGIN,20,-PI*1.12,PI*0.12,40,Color(tint,0.58),1.5,true)
	if state==AIM:
		glow(ORIGIN,31,tint)
		orb(ORIGIN,tint)
	elif pending>0:
		draw_circle(ORIGIN,radius,Color(tint,0.38),false,1.5,true)
	for ball in balls:
		orb(ball.p+offset,tint)
	if toast_time>0:
		icon(toast,Vector2(184,60-(0 if art.quiet else 7*(1-toast_time))),11+(0 if art.quiet else sin(toast_time*3.6)*3))
	if menu != Menu.CLOSED or state==LOST: overlay()

func light_paths(canvas,offset):
	var tint = art.palette[4] if active(POWER) else art.palette[2]
	# 拖尾有独立的预算。密集时缩小外光，但保留章节色与白芯。
	var density = art.density
	var spread = radius*lerpf(2.7+art.energy,2.28,density)
	var power = lerpf(1.0,0.55,density)
	for ball in balls:
		art.ribbon(canvas,ball,offset,tint)
	for ball in balls:
		canvas.glow(ball.p+offset,spread,tint,power)
