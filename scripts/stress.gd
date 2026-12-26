extends SceneTree
# 仅离线运行，使用隔离的 user://。该脚本不打入公开 Web 包。
const Simulator = preload("res://balance/simulator.gd")

func _initialize():
	var g=load("res://main.tscn").instantiate()
	root.add_child(g)
	var samples=[]
	var peak=0
	var start=Time.get_ticks_usec()
	for trial in 6:
		seed(990+trial)
		g.reset()
		g.blocks.clear()
		for row in range(3,9):
			for x in 6: g.add_block(Vector2i(x,row),25,g.PLAIN)
		g.count=40
		g.level={g.MIRROR:2,g.SPLIT:2}
		g.press(Vector2(215,380))
		g.release(Vector2(215,380))
		g.fast=true
		for frame in 1800:
			peak=max(peak,g.balls.size())
			var t=Time.get_ticks_usec()
			g._physics_process(1.0/60)
			samples.append(Time.get_ticks_usec()-t)
			if g.state!=g.FLIGHT: break
		assert(g.balls.is_empty() and g.state == g.RISE)
		print(trial," ",g.score," ",g.balls.size()," ",Performance.get_monitor(Performance.MEMORY_STATIC))
	samples.sort()
	print("peak ",peak," ticks ",samples.size()," p95 us ",samples[int(samples.size()*0.95)]," total ms ",(Time.get_ticks_usec()-start)/1000)
	for i in 3:
		long_game(g,1000+i)
	quit()

func long_game(g, run_seed):
	seed(run_seed)
	g.reset()
	var rng = RandomNumberGenerator.new()
	for turn in 55:
		var target = Simulator.aim(g,"high",rng)
		g.press(target)
		g.release(target)
		g.press(target)
		assert(g.fast)
		for frame in 2400:
			g._physics_process(1.0/60)
			if g.state in [g.AIM,g.LOST]: break
		assert(g.state in [g.AIM,g.LOST] and g.balls.is_empty())
		if g.state == g.LOST: break
		if g.wave == 40:
			var saved = [g.blocks.duplicate(true),g.level.duplicate(),g.wave,g.score,g.count,g.rows_spawned]
			g.save_round()
			var copy = load("res://main.tscn").instantiate()
			copy.reset()
			assert(copy.restore_round())
			assert(saved == [copy.blocks,copy.level,copy.wave,copy.score,copy.count,copy.rows_spawned])
			copy.free()
			DirAccess.remove_absolute(g.ROUND_FILE)
			print("Round 40 restored ",run_seed," balls ",g.count)
	print("Fast run ",run_seed," wave ",g.wave," score ",g.score)
