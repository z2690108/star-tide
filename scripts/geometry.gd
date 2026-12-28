extends SceneTree

# 直接跑主场景脚本。每一步比较原始 Variant 字节，不对生命、速度、坐标取整。
const SIZES=[Vector2(480,840),Vector2(360,640),Vector2(390,844),Vector2(375,812),Vector2(768,1024),Vector2(1366,768),Vector2(1920,1080),Vector2(3440,1440)]
const DRAGS=[0,37,-53,71,0,-89,51,-9,76,22]
class Replay extends "res://main.gd":
	var events=[]
	func hit(cell,amount,direct=true,ball:Ball=null,point=Vector2.INF,outgoing=Vector2.ZERO,source_cell=null):
		events.append([cell,amount,direct,point,outgoing,source_cell])
		super.hit(cell,amount,direct,ball,point,outgoing,source_cell)
	func collect(cell):
		events.append([cell,blocks[cell].kind])
		super.collect(cell)

var reference=[]
var scores=[]
var steps=0
var signature=HashingContext.new()
var baseline=false
var resize=false

func snapshot(g):
	var active=[]
	for b in g.balls:
		active.append([b.p,b.v,b.pierce_left,b.inside,b.split,b.used,b.contacts])
	var data=var_to_bytes([g.state,g.wave,g.score,g.count,g.rows_spawned,g.level,g.earned,g.pending,g.delay,g.timer,g.direction,g.blocks,g.events,active,g.loss_x])
	g.events.clear()
	if baseline:
		reference.append(data)
		signature.update(data)
	elif steps>=reference.size() or reference[steps]!=data:
		print("首处分歧 step=",steps," expected=",bytes_to_var(reference[steps]) if steps<reference.size() else null," got=",bytes_to_var(data))
		quit(1)
		return false
	steps+=1
	return true

func run(g,size,dpr,rate):
	seed(1001)
	g.reset()
	g.curved=true
	g.learned=true
	g.events.clear()
	steps=0
	var area=size*dpr
	if g.has_method("fit_board"): g.fit_board(area,Rect2(Vector2.ZERO,area))
	if not snapshot(g): return false
	var accumulator=0
	var first=[]
	for i in 100:
		var start=Vector2(240,540)
		var end=start+Vector2(DRAGS[i%10],0)
		if baseline:
			g.press(start)
			g.release(end,g.aim_started_ms+220)
		else:
			# 通过真实输入处理器走一遍正逆坐标变换，轮换鼠标和单指。
			var e=InputEventScreenTouch.new() if i%2 else InputEventMouseButton.new()
			if e is InputEventMouseButton: e.button_index=MOUSE_BUTTON_LEFT
			e.position=g.to_global(start)
			e.pressed=true
			g._input(e)
			assert(g.aiming)
			g.aim_started_ms=Time.get_ticks_msec()-220
			e.position=g.to_global(end)
			e.pressed=false
			g._input(e)
			assert(g.state==g.FLIGHT)
		while g.state not in [g.AIM,g.LOST]:
			accumulator+=60
			while accumulator>=rate and g.state not in [g.AIM,g.LOST]:
				accumulator-=rate
				if resize and steps%83==0:
					var other=SIZES[(steps/83)%8]
					g.fit_board(other,Rect2(Vector2.ZERO,other))
				g._physics_process(1./60.)
				if not snapshot(g): return false
				assert(steps<100000)
		if i<10: first.append(g.score)
		if g.state==g.LOST: break
	# 连续读取后续全局随机数，只在终局检查，避免改变补行顺序。
	for i in 16: g.events.append(randi())
	if not snapshot(g): return false
	if baseline:
		scores=first
		print("TRACE ",signature.finish().hex_encode()," scores=",first," lost=",g.wave," steps=",steps," h=",g.board_h)
	else:
		assert(steps==reference.size() and g.state==g.LOST and g.board_h==840)
		print("PASS ",size," DPR=",dpr," Hz=",rate," steps=",steps," scores=",first," lost=",g.wave)
	return true

func migration(g):
	g.reset()
	g.add_block(Vector2i(2,-4),100,g.PLAIN)
	g.blocks[Vector2i(2,-4)].hp=13
	var prior=[80,73,40840,21,12.5,{g.PAD:2,g.FLOAT:2},g.blocks.duplicate(true)]
	var f=FileAccess.open(g.ROUND_FILE,FileAccess.WRITE)
	f.store_var(prior)
	f.close()
	var raw=FileAccess.get_file_as_bytes(g.ROUND_FILE)
	assert(g.restore_round() and g.legacy_round and g.board_h==1032)
	assert(FileAccess.get_file_as_bytes(g.ROUND_FILE+".legacy")==raw)
	assert([g.wave,g.rows_spawned,g.score,g.count,g.elapsed,g.level,g.blocks]==prior)
	assert(g.center(Vector2i(2,-4)).y-31>g.LIMIT)
	g.reset()
	assert(g.board_h==840 and not g.legacy_round)
	assert(g.restore_round() and g.board_h==1032 and g.blocks==prior[6])
	for area in SIZES:
		g.fit_board(area,Rect2(Vector2(8,28),area-Vector2(12,56)))
		assert(g.board_h==1032 and g.to_global(Vector2(480,1032)).y<=area.y-27.99)
	g.reset()
	g.press(Vector2(240,540))
	g.layout()
	g.release(Vector2(240,540),g.aim_started_ms+220)
	assert(g.state==g.AIM and g.wave==1 and not g.aiming)
	print("MIGRATION PASS")

func _initialize():
	call_deferred("test")

func test():
	var g=Replay.new()
	if FileAccess.file_exists(g.ROUND_FILE) or FileAccess.file_exists("user://record.cfg"):
		quit(1)
		return
	root.add_child(g)
	g.set_physics_process(false)
	baseline=true
	signature.start(HashingContext.HASH_SHA256)
	if not run(g,SIZES[0],1,60): return
	if g.has_method("fit_board"):
		baseline=false
		for size in SIZES:
			for dpr in [1,2,3]:
				resize=dpr==3
				if not run(g,size,dpr,[30,60,144][dpr-1]): return
		migration(g)
		late_round(g)
		print("GEOMETRY PASS")
	quit()

func late_round(g):
	# 同一个旧格式快照不包含全局随机流，显式设置相同的续玩种子。
	var ref=[]
	for size in SIZES:
		for fast in [false,true]:
			g.reset()
			var data=FileAccess.get_file_as_bytes("res://tests/fixtures/400.dat")
			var f=FileAccess.open(g.ROUND_FILE,FileAccess.WRITE)
			f.store_buffer(data)
			f.close()
			assert(g.restore_round() and g.wave==400)
			seed(19400)
			g.fit_board(size,Rect2(Vector2.ZERO,size))
			var peak=0
			var states=[]
			for shot in 2:
				if shot==1:
					g.count=43
					g.level[g.MIRROR]=2
					g.level[g.SPLIT]=2
					g.refresh_stats()
				g.events.clear()
				g.press(Vector2(240,540))
				g.release(Vector2(267,540),g.aim_started_ms+220)
				if fast: g.press(Vector2(240,440))
				assert(g.fast==fast)
				for tick in 14400:
					g._physics_process(1./60.)
					peak=maxi(peak,g.balls.size())
					if tick==30:
						var rotated=Vector2(size.y,size.x)
						g.fit_board(rotated,Rect2(Vector2(18,6),rotated-Vector2(46,20)))
					if g.state in [g.AIM,g.LOST]: break
				assert(g.state==g.AIM and g.wave==401+shot)
				states.append(var_to_bytes([g.wave,g.score,g.rows_spawned,g.blocks,g.count,g.level,g.events,randi()]))
			if ref.is_empty(): ref=states
			assert(ref==states)
			print("LATE ",size," fast=",fast," peak=",peak," score=",g.score)
	DirAccess.remove_absolute(g.ROUND_FILE)
