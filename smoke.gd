extends SceneTree

func _initialize():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = Vector2(360, 680)
	game._input(tap)
	game._process(0.1)
	assert(game.running and game.ship > 240)
	game.start()
	game.drops.append(Vector3(240,680,1))
	game._process(0.01)
	assert(game.score == 1)
	game.drops.append(Vector3(240,680,-1))
	game._process(0.01)
	assert(game.finished and not game.running)
	game.start()
	assert(game.score == 0 and game.drops.is_empty() and game.running)
	print("PASS")
	quit()
