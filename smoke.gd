extends SceneTree

func _initialize():
	var g = load("res://main.tscn").instantiate()
	root.add_child(g)
	g.reset()
	assert(g.count == 1)
	g.press(Vector2(240,500))
	g.release(Vector2(240,110))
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
	assert(g.balls.size() == 2 and g.wave == 2)
	for i in 900: g._physics_process(1.0/60)
	assert(g.wave == 3 and g.balls.is_empty())
	g.reset()
	g.hit(Vector2i(5,7),1)
	assert(g.blocks[Vector2i(5,7)].hp == 1)
	g.hit(Vector2i(4,6),1)
	assert(g.next_boost and not g.blocks.has(Vector2i(5,7)))
	assert(g.count == 2)
	g.advance()
	assert(g.boost == 3)
	g.blocks.clear()
	g.add_block(Vector2i(3,3),2,g.PLAIN)
	g.press(Vector2(240,500))
	g.release(Vector2(240,500))
	for i in 900:
		g._physics_process(1.0/60)
		if g.state == g.AIM: break
	assert(g.boost == 2 and not g.blocks.has(Vector2i(3,2)))
	g.score = 0
	g.add_block(Vector2i(0,0),1,g.PLAIN)
	g.advance()
	assert(g.state == g.LOST)
	g.press(Vector2(240,505))
	assert(g.state == g.AIM and g.wave == 1 and g.count == 1)
	# Gravity reverses an upward bounce and collection only occurs at the rim.
	g.blocks.clear()
	var ball = {"p":Vector2(181,350),"v":Vector2(0,-200)}
	for i in 60: assert(not g.move_ball(ball,g.STEP))
	assert(ball.v.y > 0 and ball.p.y < 350)
	while not g.move_ball(ball,g.STEP): pass
	assert(ball.p.y >= g.drain_y(ball.p.x))
	g.press(Vector2(420,640))
	var aimed = {"p":g.ORIGIN,"v":g.direction*g.LAUNCH}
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
