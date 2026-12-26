extends RefCounted

# 瞄准的随机数与关卡 RNG 分离。三种策略都从首发直射开始。
static func aim(g, policy, rng):
	if g.wave == 1: return Vector2(240,500)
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

static func run(g, trials=8, turns=50):
	print("policy,seed,turn,balls,added,removed,remaining,lost")
	for policy in ["random","high","priority"]:
		for i in trials:
			seed(1000+i)
			var rng = RandomNumberGenerator.new()
			rng.seed = 5000+i
			g.reset()
			for turn in turns:
				var before = hp(g)
				var rows = g.rows_spawned
				var target = aim(g,policy,rng)
				g.press(target)
				g.release(target)
				for tick in 7200:
					g._physics_process(1.0/60)
					if g.state in [g.AIM,g.LOST]: break
				assert(g.wave == turn+2 and g.state in [g.AIM,g.LOST])
				# 只有真正补行时底行才是新增负载，冻结时不能重复计数。
				var added = hp(g,true) if g.rows_spawned > rows else 0
				var remaining = hp(g)
				print("%s,%d,%d,%d,%d,%d,%d,%d" % [policy,1000+i,turn+1,g.count,added,before+added-remaining,remaining,int(g.state==g.LOST)])
				if g.state == g.LOST: break
