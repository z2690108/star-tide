extends SceneTree
# ST-019 只在离线子类中实验，不修改玩家当前局或随机抽取顺序。
const Sim=preload("res://balance/simulator.gd")
class Lab extends "res://main.gd":
	var gain=0.
	var layout_trial=false
	func spawn_row(row):
		super.spawn_row(row)
		if row<=120: return
		var extra=roundi((row-120)*gain)
		var empty=[]
		var run=0
		var pivot=-1
		for x in 7:
			var cell=Vector2i(x,8)
			if not blocks.has(cell): empty.append(x)
			if not blocks.has(cell) or blocks[cell].kind!=PLAIN:
				run=0
				continue
			var b=blocks[cell]
			b.hp+=extra
			b.initial_hp+=extra
			run+=1
			if run==4: pivot=x-2
		# 打断连续四砖，同时不把相邻普通砖重新连成整段。只允许移动普通砖。
		if layout_trial and pivot>=0:
			for gap in empty:
				var left=gap-1
				var right=gap+1
				while left>=0 and left!=pivot and blocks.has(Vector2i(left,8)) and blocks[Vector2i(left,8)].kind==PLAIN: left-=1
				while right<7 and right!=pivot and blocks.has(Vector2i(right,8)) and blocks[Vector2i(right,8)].kind==PLAIN: right+=1
				if right-left>4: continue
				blocks[Vector2i(gap,8)]=blocks[Vector2i(pivot,8)]
				blocks.erase(Vector2i(pivot,8))
				break
	func record_best(): pass

func _initialize():
	var args=OS.get_cmdline_user_args()
	assert(args.size()==4)
	var policy=args[0]
	var sample=int(args[1])
	var variant=args[2]
	var limit=int(args[3])
	assert(policy in ["high","casual"] and variant in ["0","0.22","0.35","0.42","0.50","layout"])
	var g=Lab.new()
	g.layout_trial=variant=="layout"
	g.gain=0. if g.layout_trial else float(variant)
	var rng=RandomNumberGenerator.new()
	rng.seed=5000+sample-1000
	seed(sample)
	g.reset()
	assert(g.board_h==840)
	var risk=0
	var saves=0
	var low=0
	var total=0
	var late=0
	var late_risk=0
	var late_saves=0
	var late_low=0
	var late_total=0
	for turn in range(1,limit+1):
		var imminent=false
		var is_late=g.rows_spawned>120
		if is_late: late+=1
		for cell in g.blocks:
			var b=g.blocks[cell]
			if b.kind not in g.DURATION and g.center(cell).y-64-31<=g.LIMIT: imminent=true
			if b.kind==g.PLAIN:
				total+=1
				if cell.y>=6: low+=1
				if is_late:
					late_total+=1
					if cell.y>=6: late_low+=1
		if imminent:
			risk+=1
			if is_late: late_risk+=1
		var target=Sim.aim(g,"high",rng)
		if policy=="casual" and turn>1:
			target.x=clampf(snappedf(target.x-240.,64.)+240.+rng.randf_range(-24.,24.),16.,464.)
		Sim.fire_at(g,target)
		# 极晚期高耐久砖可能使少数球多次回弹。保留每个物理步，单列超长回合。
		var ticks=0
		while ticks<72000:
			g._physics_process(1./60.)
			ticks+=1
			if g.state in [g.AIM,g.LOST]: break
			if ticks%7200==0:
				print("SLOW ",[policy,sample,variant,turn,ticks,g.pending,g.balls.size(),g.score])
		if g.state not in [g.AIM,g.LOST] or g.wave!=turn+1:
			push_error("未正常结算，禁止当作失守或存活 %s" % str([sample,variant,turn,ticks]))
			g.free()
			quit(1)
			return
		if ticks>7200: print("SETTLED ",[turn,ticks,g.score])
		if imminent and g.state!=g.LOST:
			saves+=1
			if is_late: late_saves+=1
		if turn%100==0 or g.state==g.LOST or turn==limit:
			print("RESULT ",[policy,sample,variant,turn,g.rows_spawned,g.score,g.state==g.LOST,low,total,risk,saves,late,late_low,late_total,late_risk,late_saves])
		if g.state==g.LOST: break
	g.free()
	print("ENDURANCE PASS")
	quit()
