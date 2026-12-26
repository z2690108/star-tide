extends SceneTree

func _initialize():
	var g = load("res://main.tscn").instantiate()
	root.add_child(g)
	g.reset()
	assert(g.count == 1)
	g.press(Vector2(240,500))
	g.release(Vector2(240,80))
	assert(g.state == g.AIM)
	g.press(Vector2(240,500))
	g.release(Vector2(240,500))
	for i in 600:
		g._physics_process(1.0/60)
		if g.state == g.AIM: break
	assert(g.wave == 2 and g.count >= 2 and g.score >= 10)
	assert(not g.blocks.has(Vector2i(3,4)))
	assert(g.balls.is_empty())
	g.press(Vector2(240,500))
	g.release(Vector2(240,500))
	for i in 10: g._physics_process(1.0/60)
	assert(g.balls.size() >= 2 and g.wave == 2)
	for i in 900: g._physics_process(1.0/60)
	assert(g.wave == 3 and g.balls.is_empty())
	g.reset()
	# Permanent upgrades and timed pickups settle together after the volley.
	g.hit(Vector2i(1,5),1)
	g.hit(Vector2i(3,5),1)
	assert(g.count==1 and not g.active(g.PAD))
	g.collect(Vector2i(5,7))
	g.advance()
	assert(g.count==2 and g.level[g.PAD]==1 and g.level[g.POWER]==3)
	g.earned[g.POWER]=3
	g.settle()
	assert(g.level[g.POWER]==5)
	g.blocks.clear()
	var bounce = g.make_ball(Vector2(240,g.board_h-65),Vector2(0,500))
	assert(not g.move_ball(bounce,g.STEP))
	assert(bounce.used and bounce.v.y<0)
	bounce.p.y=g.board_h-45
	bounce.v.y=800
	assert(g.move_ball(bounce,g.STEP))
	g.earned={g.SIZE:8,g.GIANT:2,g.FLOAT:2,g.SPRING:3,g.PAD:9,g.ATTACK:2,g.CRIT:14}
	g.settle()
	assert(g.radius==21 and g.level[g.PAD]==5 and g.level[g.CRIT]==10)
	assert(g.damage() in [6,18] and g.gravity<300 and g.rebound==0.88)
	g.reset()
	g.blocks.clear()
	var tile = Vector2i(3,5)
	g.add_block(tile,1,g.PIERCE)
	var through = g.make_ball(g.center(tile)-Vector2(0,35),Vector2(0,500))
	g.move_ball(through,g.STEP)
	assert(g.blocks.is_empty() and through.v.y>0 and not g.active(g.PIERCE))
	g.earned[g.MIRROR]=3
	g.earned[g.SPLIT]=2
	g.earned[g.FREEZE]=2
	g.settle()
	assert(g.tracks().size()==2)
	g.add_block(tile,5,g.EXTRA)
	var shot = g.make_ball(g.center(tile)-Vector2(0,35),Vector2(0,500))
	for i in 36: g.move_ball(shot,g.STEP)
	assert(g.blocks[tile].hp==4 and shot["pass"]==2)
	assert(g.balls.size()==2 and not g.balls[0].split)
	g.advance()
	g.advance()
	assert(g.blocks.has(tile) and not g.active(g.FREEZE))
	g.reset()
	g.blocks.clear()
	g.add_block(tile,1,g.CROSS)
	g.add_block(Vector2i(1,5),1,g.COLUMN)
	g.add_block(Vector2i(1,3),1,g.ROW)
	g.add_block(Vector2i(4,3),1,g.NOVA)
	g.hit(tile,1)
	assert(g.blocks.is_empty())
	g.score=0
	g.add_block(Vector2i(0,-1),1,g.PLAIN)
	g.advance()
	assert(g.state==g.LOST)
	g.press(Vector2(240,505))
	assert(g.state==g.AIM and g.wave==1 and g.count==1)
	# Gravity reverses an upward bounce and collection only occurs at the rim.
	g.blocks.clear()
	var ball = g.make_ball(Vector2(181,350),Vector2(0,-200))
	for i in 60: assert(not g.move_ball(ball,g.STEP))
	assert(ball.v.y > 0 and ball.p.y < 350)
	while not g.move_ball(ball,g.STEP): pass
	assert(ball.p.y >= g.drain_y(ball.p.x))
	g.press(Vector2(420,640))
	var aimed = g.make_ball(g.ORIGIN,g.direction*g.LAUNCH)
	while aimed.p.y < 640: g.move_ball(aimed,g.STEP)
	assert(absf(aimed.p.x-420)<3)
	g.aiming = false
	g.press(Vector2(35,33))
	var paused = g.elapsed
	g._physics_process(0.1)
	assert(g.help and g.elapsed == paused)
	g.press(Vector2(35,33))
	# Seeded playthroughs cover different rotations, volleys and side banks.
	for trial in range(24):
		seed(103+trial)
		g.reset()
		if trial%4==0:
			g.earned=g.DURATION.duplicate()
			g.earned[g.PAD]=5
			g.earned[g.SIZE]=5
			g.settle()
		for turn in 12:
			var target = Vector2(randf_range(25,455),randf_range(165,720))
			g.press(target)
			g.release(target)
			for tick in 1800:
				g._physics_process(1.0/60)
				if g.state == g.LOST or g.state == g.AIM: break
			assert(g.balls.is_empty() and g.pending == 0)
			if g.state == g.LOST: break
			assert(g.wave == turn+2)
	print("PASS")
	quit()
