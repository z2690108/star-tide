extends RefCounted
# 在未入树的副本中只模拟到收球。跳过随机暴击，不执行补行或存档。
class Forecast extends "res://main.gd":
	func damage():
		return (1+level.get(ATTACK,0)) * (2 if active(POWER) else 1)

# 离线策略仍按目标点解算重力弹道，不依赖玩家的触摸起点或曲线设置。
static func fire_at(g, target):
	var d = target-g.ORIGIN
	var speed2 = g.LAUNCH*g.LAUNCH
	var disc = speed2*speed2 + 2*g.gravity*d.y*speed2 - g.gravity*g.gravity*d.x*d.x
	var t2 = 2*d.length_squared()/maxf(1,speed2+g.gravity*d.y+sqrt(maxf(0,disc)))
	var slope = atan2(d.x,d.y-g.gravity*t2*0.5)
	g.direction = Vector2.DOWN.rotated(-clampf(slope,-g.MAX_ANGLE,g.MAX_ANGLE))
	g.launch_volley()

static func evaluate(g, target):
	var sim = Forecast.new()
	sim.board_h = g.board_h
	sim.count = g.count
	sim.level = g.level.duplicate()
	sim.blocks = g.blocks.duplicate(true)
	sim.refresh_stats()
	fire_at(sim,target)
	for tick in 7200:
		sim._physics_process(1.0/60)
		if sim.state == sim.RISE: break
	assert(sim.state == sim.RISE)
	var safe = true
	var threat = 0
	for cell in sim.blocks:
		var brick = sim.blocks[cell]
		if brick.kind in sim.DURATION: continue
		if not sim.active(sim.FREEZE) and sim.center(cell).y-64-31 <= sim.LIMIT:
			safe = false
		threat += maxi(0,4-cell.y)*brick.hp
	var value = sim.score + 80*sim.earned.size() + 120*sim.earned.get(sim.EXTRA,0)
	sim.free()
	return [int(safe), -threat, value]

static func search(g, rng):
	var high = aim(g,"high",rng)
	var priority = aim(g,"priority",rng)
	var candidates = [high,priority,Vector2(65,270),Vector2(415,270)]
	if priority == high: candidates[1] = Vector2(240,500)
	var best = []
	var target = high
	for p in candidates:
		var rating = evaluate(g,p)
		if best.is_empty() or rating > best:
			best = rating
			target = p
	return target


# 瞄准的随机数与关卡 RNG 分离。各策略都从首发直射开始。
static func aim(g, policy, rng):
	if g.wave == 1: return Vector2(240,500)
	if policy == "search": return search(g,rng)
	if policy == "random":
		return Vector2(rng.randf_range(25,455),rng.randf_range(165,720))
	var target = Vector2(240,500)
	var best = INF
	for c in g.blocks:
		var b = g.blocks[c]
		if b.kind in g.DURATION: continue
		var cost = c.y*10+abs(c.x-3)-(15 if b.kind==g.EXTRA else 0)
		if policy == "priority" and c.y >= 2:
			if b.kind in [g.ATTACK,g.PAD,g.EXTRA]: cost -= 24
			if b.kind in g.TRAPS: cost -= 8
			cost += minf(8,b.hp*0.3)
		if cost < best:
			best = cost
			target = g.center(c)
	return target

static func hp(g, bottom_only=false):
	var total = 0
	for c in g.blocks:
		if g.blocks[c].kind == g.PLAIN and (not bottom_only or c.y==8):
			total += g.blocks[c].hp
	return total

static func run(g, trials=8, turns=100, offset=0):
	print("policy,seed,turn,balls,added,removed,remaining,lost")
	for policy in ["random","high","priority","search"]:
		for i in range(offset, offset+trials):
			seed(1000+i)
			var rng = RandomNumberGenerator.new()
			rng.seed = 5000+i
			g.reset()
			for turn in turns:
				var before = hp(g)
				var rows = g.rows_spawned
				var target = aim(g,policy,rng)
				fire_at(g,target)
				for tick in 7200:
					g._physics_process(1.0/60)
					if g.state in [g.AIM,g.LOST]: break
				assert(g.wave == turn+2 and g.state in [g.AIM,g.LOST])
				# 只有真正补行时底行才是新增负载，冻结时不能重复计数。
				var added = hp(g,true) if g.rows_spawned > rows else 0
				var remaining = hp(g)
				print("%s,%d,%d,%d,%d,%d,%d,%d" % [policy,1000+i,turn+1,g.count,added,before+added-remaining,remaining,int(g.state==g.LOST)])
				if g.state == g.LOST: break
