extends SceneTree

const Difficulty = preload("res://balance/difficulty_model.gd")
const Rewards = preload("res://balance/reward_model.gd")
const Balance = preload("res://balance/balance_config.gd")

func _initialize():
	# 暂停重开会删除存档，拒绝在已有本地记录的目录执行测试。
	for path in ["user://star-round-v1.dat","user://record.cfg","user://sound.cfg","user://view.cfg"]:
		if FileAccess.file_exists(path):
			push_error("请使用独立的空存档目录运行测试")
			quit(1)
			return
	var g = load("res://main.tscn").instantiate()
	root.add_child(g)
	if "--balance" in OS.get_cmdline_user_args():
		var trials = 8
		var turns = 100
		var offset = 0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--trials="): trials = arg.get_slice("=",1).to_int()
			if arg.begins_with("--offset="): offset = arg.get_slice("=",1).to_int()
			if arg.begins_with("--turns="): turns = arg.get_slice("=",1).to_int()
		assert(trials > 0 and turns > 0 and offset >= 0)
		preload("res://balance/simulator.gd").run(g,trials,turns,offset)
		quit()
		return
	# 等场景进入树并创建真实声音节点，再检查声部与菜单。
	await process_frame
	check_audio()
	check_loss(g)
	check_volley(g)
	check_generation(g)
	check_traps(g)
	check_shake(g)
	g.reset()
	assert(g.count == 1)
	g.press(Vector2(240,500))
	g.release(Vector2(240,80),g.aim_started_ms+150)
	assert(g.state == g.AIM)
	g.press(Vector2(240,500))
	g.release(Vector2(240,500),g.aim_started_ms+150)
	for i in 600:
		g._physics_process(1.0/60)
		if g.state == g.AIM: break
	assert(g.wave == 2 and g.count >= 2 and g.score >= 10)
	assert(not g.blocks.has(Vector2i(3,4)))
	assert(g.balls.is_empty())
	g.press(Vector2(240,500))
	g.release(Vector2(240,500),g.aim_started_ms+150)
	for i in 10: g._physics_process(1.0/60)
	assert(g.balls.size() >= 2 and g.wave == 2)
	for i in 900: g._physics_process(1.0/60)
	assert(g.wave == 3 and g.balls.is_empty())
	g.reset()
	# Permanent upgrades and timed pickups settle together after the volley.
	g.add_block(Vector2i(1,5),1,g.PAD)
	g.add_block(Vector2i(5,7),1,g.POWER)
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
	assert(g.blocks[tile].hp==4 and shot.pierce_left==2)
	assert(g.balls.size()==2 and not g.balls[0].split)
	g.advance()
	g.advance()
	assert(g.blocks.has(tile) and not g.active(g.FREEZE) and g.rows_spawned == 0)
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
	check_aim(g)
	check_visuals(g)
	check_damage_and_density(g)
	check_menu(g)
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
			g.press(Vector2(240,target.y))
			g.release(Vector2(240+(target.x-240)*0.55,target.y),g.aim_started_ms+150)
			for tick in 1800:
				g._physics_process(1.0/60)
				if g.state == g.LOST or g.state == g.AIM: break
			assert(g.balls.is_empty() and g.pending == 0)
			if g.state == g.LOST: break
			assert(g.wave == turn+2)
	check_search(g)
	print("PASS")
	quit()

func check_generation(g):
	assert(Balance.MIN_BRICKS >= 1 and Balance.MAX_BRICKS <= 5)
	assert(Balance.SPREAD >= 0 and Balance.SPREAD < 1 and Balance.BUDGET >= 0)
	assert(Balance.VALUES.size() == 4 and Balance.VALUES.min() > 0)
	var previous = Vector3.ZERO
	for row in range(1,1001):
		var point = Difficulty.profile(row)
		assert(point.x >= previous.x and point.x <= 5 and point.y >= 1 and point.y <= point.z)
		assert(point.y >= previous.y and point.z >= previous.z)
		previous = point
	assert(is_equal_approx(Difficulty.profile(int(Balance.MIDPOINT)).x,(Balance.MIN_BRICKS+Balance.MAX_BRICKS)/2))
	assert(Balance.REWARD_HP_STEP > 0 and Balance.REWARD_HP_CAP >= 1)
	assert(Balance.WEIGHTS.size() == 4 and Balance.WEIGHTS.min() >= 0 and Balance.WEIGHTS.max() > 0)
	assert(not Balance.REWARDS.is_empty())
	seed(321)
	var value = 0.0
	for i in 20000:
		var group = Rewards.draw()
		if group >= 0: value += Balance.VALUES[group]
	assert(absf(value/20000-minf(Balance.BUDGET,Rewards.expected())) < 0.05)
	g.reset()
	assert(g.blocks.size() == Balance.OPENING.size()+1)
	assert(g.blocks[Vector2i(3,5)].kind == g.EXTRA)
	for row in range(1,201):
		g.blocks.clear()
		g.spawn_row(row)
		var stats = Difficulty.profile(row)
		var slot = Balance.REWARDS[(row-1)%Balance.REWARDS.size()]
		assert(slot in [0,1,2])
		var plain = 0
		for cell in g.blocks:
			assert(cell.y == 8 and cell.x in range(7))
			var b = g.blocks[cell]
			if b.kind == g.PLAIN:
				plain += 1
				assert(b.hp >= roundi(stats.y) and b.hp <= roundi(stats.z))
			else:
				assert((slot == 1) == (b.kind == g.EXTRA))
				if b.kind in g.TRAPS:
					assert(b.initial_hp == b.hp and b.hp >= roundi(stats.y) and b.hp <= roundi(stats.z))
				else:
					assert(b.hp >= 1 and b.hp <= Balance.REWARD_HP_CAP)
		assert(plain in [floori(stats.x),ceili(stats.x)])
		var bonus = g.blocks.size()-plain
		assert(g.blocks.size() <= 6 and bonus in [0,1])
		if slot != 2: assert(bonus == slot)

func check_audio():
	var sound = preload("res://audio/feedback.gd").new()
	assert(sound.enabled == [true,true])
	var bed=sound.track("bed")
	assert(bed.loop and absf(bed.get_length()-96.)<.01)
	for bank in sound.BANKS:
		var lead=sound.track(bank)
		assert(lead.loop and absf(lead.get_length()-96.)<.01)
		for key in sound.ACTIONS:
			assert(load("res://audio/tide/%s/%s.wav"%[bank,key]).get_length()>0)
	var first = {"hp":20}
	var other = {"hp":3}
	for i in 12:
		sound.impact(first,240,true)
		assert(first.hits == mini(i+1,5))
	sound.impact(other,48,false)
	assert(not other.has("hits"))
	sound.impact(other,48,true)
	assert(other.hits == 1 and first.hits == 5)
	sound.music.free()
	sound.free()

func check_search(g):
	# 启用暴击，确认候选试射不消耗真实关卡或瞄准随机序列。
	g.reset()
	g.wave = 2
	g.level[g.CRIT] = 10
	var rng = RandomNumberGenerator.new()
	rng.seed = 1234
	var initial = rng.state
	var blocks = g.blocks.duplicate(true)
	seed(830)
	var expected = randi()
	seed(830)
	var target = preload("res://balance/simulator.gd").aim(g,"search",rng)
	assert(randi() == expected and rng.state == initial)
	assert(g.blocks == blocks and g.state == g.AIM and g.score == 0 and g.wave == 2)
	assert(g.level == {g.CRIT:10} and g.earned.is_empty() and g.balls.is_empty())
	assert(target.y > g.LIMIT and target.y < g.board_h-36)

func check_volley(g):
	g.reset()
	var fx = g.feedback
	assert(fx.voices.size() == 6)
	g.level = {g.MIRROR:1,g.SPLIT:1}
	g.press(Vector2(240,500))
	g.release(Vector2(240,500),g.aim_started_ms+150)
	g._physics_process(1.0/60)
	assert(g.balls.size() == 2)
	var ball = g.balls[0]
	assert(ball.tone != g.balls[1].tone)
	g.split_ball(ball,ball.p,ball.v)
	assert(g.balls.size() == 4 and g.balls[2].tone != g.balls[3].tone)
	assert(g.balls[2].tone != ball.tone and g.balls[3].tone != ball.tone)
	var cell = Vector2i(1,6)
	g.hit(cell,1,true,ball)
	g.hit(Vector2i(5,6),1,true,ball)
	assert(ball.contacts == 2 and g.balls[1].contacts == 0)
	g.shot_index = 0
	var new_notes = []
	for i in 5:
		var note = fx.note_for(g.launch_ball(Vector2.DOWN).tone,0,0)
		assert(note not in new_notes)
		new_notes.append(note)
	assert(fx.note_for(0,0,0) < fx.note_for(0,0,5))
	for i in 24:
		var note = fx.note_for(3,i,5)
		assert(note != fx.last_note and note >= 0 and note < fx.TONES.size())
		fx.last_note = note
	fx.enabled[1] = false
	var last = fx.last_note
	fx.impact({"hp":2},240,true)
	assert(fx.last_note == last)
	fx.enabled[1] = true
	g.reset()

func check_menu(g):
	g.reset()
	g.wave = 2
	g.score = g.best+100
	var record = g.score
	g.save_round()
	g.press(Vector2(32,32))
	assert(g.menu == g.Menu.CLOSED)
	g.press(Vector2(240,500))
	g.release(Vector2(240,500),g.aim_started_ms+150)
	g._physics_process(1.0/60)
	g.press(Vector2(240,500))
	assert(g.fast)
	var pos = g.balls[0].p
	var paused = g.elapsed
	g.press(Vector2(448,32))
	g.press(Vector2(10,400))
	assert(g.menu==g.Menu.CLOSED and g.fast and g.balls[0].p==pos)
	g.press(Vector2(448,32))
	assert(g.menu == g.Menu.PAUSE)
	if g.DEV_MENU:
		g.press(g.menu_button(3).get_center())
		assert(g.menu == g.Menu.DEVELOPER)
		for i in 2:
			g.press(g.menu_button(i).get_center())
			assert(g.curved == (i==1))
			var settings = ConfigFile.new()
			assert(settings.load(g.VIEW_SETTINGS)==OK and settings.get_value("view","curved")==g.curved)
		g.press(g.menu_button(2).get_center())
		assert(g.menu == g.Menu.PAUSE)
	g.press(g.menu_button(1).get_center())
	assert(g.menu == g.Menu.HELP and g.page == 1)
	g.press(Vector2(84,g.board_h/2+280))
	assert(g.page == 0)
	g._physics_process(0.1)
	assert(g.balls[0].p == pos and g.elapsed == paused)
	g.press(Vector2(240,g.board_h/2+280))
	assert(g.menu == g.Menu.PAUSE)
	g.press(g.menu_button(2).get_center())
	assert(g.menu == g.Menu.RESTART)
	g.press(g.confirm_button(false).get_center())
	assert(g.menu == g.Menu.PAUSE and FileAccess.file_exists(g.ROUND_FILE))
	g.press(g.menu_button(0).get_center())
	assert(g.menu == g.Menu.CLOSED and g.fast and g.balls[0].p == pos)
	g.press(Vector2(448,32))
	g.press(g.sound_button(1).get_center())
	g.press(g.menu_button(2).get_center())
	g.press(g.confirm_button(true).get_center())
	assert(g.menu == g.Menu.CLOSED and g.state == g.AIM and not g.fast)
	assert(g.wave == 1 and g.count == 1 and g.score == 0 and g.best == record)
	assert(g.balls.is_empty() and g.level.is_empty() and not g.restore_round())
	assert(g.feedback.enabled == [true,false])
	g.feedback.toggle(1)

func check_traps(g):
	var c = Vector2i(3,5)
	for kind in g.TRAPS:
		g.reset()
		g.blocks.clear()
		for x in 7:
			for y in range(2,9): g.add_block(Vector2i(x,y),80,g.PLAIN)
		g.add_block(c,30,kind)
		g.hit(c,29)
		assert(g.blocks[c].hp == 1 and g.blasts.is_empty() and g.score == 290)
		g.hit(c,9)
		var targets = 0
		for k in g.blocks:
			var near = absi(k.x-c.x)<=1 and absi(k.y-c.y)<=1
			var affected = (kind==g.NOVA and near) or (kind in [g.ROW,g.CROSS] and k.y==c.y) or (kind in [g.COLUMN,g.CROSS] and k.x==c.x)
			assert(g.blocks[k].hp == (50 if affected else 80))
			if affected: targets += 1
		assert(g.score == 300+300*targets and g.damage_marks.size()==targets and g.blasts.size()==1)
	g.reset()
	g.blocks.clear()
	g.add_block(c,12,g.ROW)
	g.add_block(Vector2i(1,5),7,g.COLUMN)
	g.add_block(Vector2i(1,4),30,g.PLAIN)
	g.add_block(Vector2i(2,5),1,g.FREEZE)
	g.hit(c,11)
	var projectile = g.make_ball(g.center(c)-Vector2(0,35),Vector2(0,500))
	for i in 4: g.move_ball(projectile,g.STEP)
	assert(g.blocks[Vector2i(1,4)].hp == 23 and g.blocks.size()==2)
	assert(g.score == 260 and g.blasts.size()==2 and g.earned.is_empty())
	assert(g.damage_marks[Vector2i(1,5)][0] == 7)
	g._physics_process(0.6)
	assert(g.blasts.is_empty() and g.damage_marks.is_empty())
	g.reset()
	g.blocks.clear()
	g.wave = 25
	g.rows_spawned = 24
	g.add_block(c,32,g.NOVA)
	g.hit(c,30)
	g.save_round()
	g.reset()
	assert(g.restore_round() and g.blocks[c].initial_hp==32 and g.blocks[c].hp==2)
	# v1.4 旧档中第 21 行机关应有 3 点初始生命。
	g.blocks[c].erase("initial_hp")
	g.save_round()
	assert(g.restore_round() and g.blocks[c].initial_hp==3 and g.blocks[c].hp==2)
	DirAccess.remove_absolute(g.ROUND_FILE)
	g.reset()

func check_shake(g):
	g.reset()
	g.blocks.clear()
	var c = Vector2i(3,5)
	g.add_block(c,12,g.PLAIN)
	g.add_block(Vector2i(1,5),12,g.PLAIN)
	var pos = g.center(c)
	g.hit(c,1)
	var first = g.shake_power
	g.hit(c,1)
	assert(g.shake_power > first and g.center(c)==pos)
	g._physics_process(0.2)
	assert(g.board_offset()==Vector2.ZERO)
	g.hit(Vector2i(1,5),1)
	assert(g.shake_power==first)
	for i in 10: g.hit(c,1)
	assert(g.shake_power==g.SHAKE_LIMIT and g.board_offset().length()<=g.SHAKE_LIMIT)
	g.press(Vector2(448,32))
	assert(g.board_offset()==Vector2.ZERO)
	g.press(g.shake_button().get_center())
	g.press(g.menu_button(0).get_center())
	g.hit(Vector2i(1,5),1)
	assert(not g.shake_enabled and g.board_offset()==Vector2.ZERO)
	g.toggle_shake()
	g.hit(Vector2i(1,5),1)
	g.notification(g.NOTIFICATION_APPLICATION_FOCUS_OUT)
	g.hit(Vector2i(1,5),1)
	assert(g.board_offset()==Vector2.ZERO)
	g.notification(g.NOTIFICATION_APPLICATION_FOCUS_IN)
	g.reset()

func check_aim(g):
	g.reset()
	for n in [0,15,1234567,9999999,10000000]:
		g.score = n
		assert(g.hud_score()==str(mini(n,9999999)) and g.score==n)
	g.reset()
	for ms in [0,80,149]:
		g.press(Vector2(240,500))
		g.release(Vector2(315,500),g.aim_started_ms+ms)
		assert(g.state==g.AIM and not g.aiming and g.pending==0 and g.direction==Vector2.DOWN)
	for panel in [g.Menu.PAUSE,g.Menu.DEVELOPER,g.Menu.HELP,g.Menu.RESTART,g.Menu.VISUAL]:
		g.menu = panel
		g.press(g.menu_bounds().position+Vector2(22,22))
		assert(g.menu==panel)
		g.press(Vector2(240,780))
		g.release(Vector2(240,780),g.aim_started_ms+200)
		assert(g.menu==g.Menu.CLOSED and not g.aiming and g.state==g.AIM)
	for x in [119,361]:
		g.press(Vector2(x,500))
		g.release(Vector2(240,500),g.aim_started_ms+150)
		assert(not g.aiming and g.state==g.AIM)
	for x in [120,240,360]:
		g.press(Vector2(x,500))
		assert(g.aiming and g.direction==Vector2.DOWN)
		g.point_at(Vector2(x+4,460))
		assert(g.direction==Vector2.DOWN)
		for side in [-1,1]:
			for curved in [false,true]:
				g.curved = curved
				g.point_at(Vector2(x+side*120,500))
				assert(is_equal_approx(g.direction.angle_to(Vector2.DOWN),side*g.MAX_ANGLE))
				g.point_at(Vector2(x+side*62.4,500))
				var angle = side*g.MAX_ANGLE*(0.375 if curved else 0.5)
				assert(is_equal_approx(g.direction.angle_to(Vector2.DOWN),angle))
		g.point_at(Vector2(x,400))
		assert(g.cancel_hint and not g.cancel_ready)
		g.release(Vector2(x,320),g.aim_started_ms+150)
		assert(g.state==g.AIM and g.wave==1 and g.pending==0 and not g.aiming)
	g.press(Vector2(230,500))
	g.point_at(Vector2(250,300))
	assert(g.cancel_ready)
	g.point_at(Vector2(250,500))
	assert(not g.cancel_ready)
	var d = g.direction
	g.release(Vector2(250,500),g.aim_started_ms+150)
	assert(g.state==g.FLIGHT and g.direction==d and d.x>0)
	g.notification(g.NOTIFICATION_APPLICATION_FOCUS_OUT)
	g.notification(g.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert(g.direction==d)
	g.reset()
	g.press(Vector2(240,500))
	g.notification(g.NOTIFICATION_APPLICATION_FOCUS_OUT)
	g.release(Vector2(240,500),g.aim_started_ms+150)
	assert(g.state==g.AIM and not g.aiming)
	g.notification(g.NOTIFICATION_APPLICATION_FOCUS_IN)

func check_visuals(g):
	# 章节回绕只能在两个端点之间变形，余烬到极光的中点需去饱和。
	for i in 5:
		var fx=g.Tide.new()
		fx.reset(i*10+1,0)
		g.wave=i*10+11
		fx.tick(1.8,g)
		assert(fx.source==i and fx.index==(i+1)%5 and is_equal_approx(fx.weight,0.5))
		if i==2: assert(fx.palette[2].s<0.001)
		fx.tick(1.8,g)
		assert(fx.source==fx.index and fx.weight==1)
	# 高频连续扣血不触发普通砖的排版变化。
	var layout_test=g.art.numbers
	for sides in [0,3,4,5]:
		var vertices=PackedVector2Array()
		for j in sides: vertices.append(Vector2.UP.rotated(0.72+j*TAU/sides)*31)
		var brick={"hp":1000,"initial_hp":1000,"radius":27 if sides==0 else 31,"vertices":vertices}
		var plan=layout_test.fit(brick)
		for hp in range(999,0,-1):
			brick.hp=hp
			assert(plan==layout_test.fit(brick))
	g.reset()
	var art = g.art
	var dt = 1.0/60
	var baseline = g.blocks.duplicate(true)
	var colors = art.palette.duplicate()
	g.wave = 11
	art.tick(dt,g)
	assert(art.index==1 and art.blend<0.02 and art.palette[2].r-colors[2].r<0.01)
	for i in 240: art.tick(dt,g)
	assert(art.blend==1 and art.palette!=colors)
	assert(g.blocks==baseline and g.score==0)
	g.press(Vector2(448,32))
	g.press(g.menu_button(4).get_center())
	assert(g.menu==g.Menu.VISUAL)
	for i in [0,2,1]:
		g.press(g.quality_button(i).get_center())
		assert(art.quality==i and g.backdrop.field.multimesh.instance_count==art.Config.POINTS[i])
	g.press(g.menu_button(0).get_center())
	assert(art.quiet)
	g.kick(Vector2i(1,1),5,true,true)
	assert(g.shake_left==0)
	g.press(g.menu_button(0).get_center())
	g.press(Vector2(10,400))
	assert(g.menu==g.Menu.CLOSED and not art.quiet)
	g.reset()
	g.render_fx = true
	g.blocks.clear()
	var b = g.make_ball(Vector2(24,180),Vector2(-800,180))
	g.move_ball(b,g.STEP,true)
	assert(art.events.is_empty() and b.trail.is_empty())
	b = g.make_ball(Vector2(24,180),Vector2(-800,180))
	g.move_ball(b,g.STEP)
	assert(b.v.x>0 and b.trail.size()==1 and art.events.back().kind==-1)
	g.level[g.PAD]=3
	var pad = g.make_ball(Vector2(230,g.board_h-65),Vector2(0,800))
	g.move_ball(pad,g.STEP)
	assert(pad.used and pad.v.y<0 and art.pad_x==230 and art.events.back().kind==-2)
	for i in 30:
		g.add_block(Vector2i(3,4),1,g.PLAIN)
		g.hit(Vector2i(3,4),1)
	assert(art.events.size()==art.Config.BURSTS[art.quality])
	for i in 15: art.tick(dt,g)
	assert(art.energy>0.5 and art.energy<=1 and art.chain==30)
	for i in 240: art.tick(dt,g)
	assert(art.events.is_empty() and art.chain==0 and art.energy<0.02)
	assert(g.score==300 and art.displayed==300)
	g.render_fx = DisplayServer.get_name()!="headless"
	g.reset()

func check_damage_and_density(g):
	g.reset()
	g.render_fx=true
	var art=g.art
	var c=Vector2i(3,5)
	var dt=1./60
	var old_quality=art.quality
	art.quality=0
	art.quiet=true
	g.blocks.clear()
	g.add_block(c,1000,g.PLAIN)
	var brick=g.blocks[c]
	brick.vertices=PackedVector2Array()
	brick.radius=27.
	var p=g.center(c)
	# 先塞满事件池。预览与实弹使用不同的球，穿透仍应保留物理接触方向。
	for i in 8: art.contact(p,Vector2.UP,Vector2.UP,p,0,true)
	g.level[g.PIERCE]=1
	for preview in [true,false]:
		var probe=g.make_ball(p+Vector2.UP*35,Vector2.DOWN*700)
		g.move_ball(probe,g.STEP,preview)
		if preview: assert(brick.hp==1000 and g.strike_angles.is_empty())
	assert(brick.hp==999 and is_equal_approx(g.strike_angles[c],-PI/2))
	for i in 12:
		g.hit(c,1,true,null,p+Vector2.RIGHT*27)
		assert(g.strike_angles[c]==0 and brick.flash==.13)
		g._physics_process(dt)
	assert(brick.hp==987)
	g.add_block(Vector2i(1,5),3,g.ROW)
	g.hit(Vector2i(1,5),3)
	assert(brick.hp==984 and is_equal_approx(absf(g.strike_angles[c]),PI))
	g.menu=g.Menu.PAUSE
	g._physics_process(.3)
	assert(brick.flash==.13)
	g.menu=g.Menu.CLOSED
	for i in 9: g._physics_process(dt)
	assert(brick.flash==0 and brick.initial_hp==1000)
	g.advance()
	assert(g.strike_angles.is_empty())
	var moved=c+Vector2i.UP
	g.save_round()
	g.reset()
	assert(g.restore_round())
	assert(g.blocks[moved].hp==984 and g.blocks[moved].initial_hp==1000 and g.blocks[moved].color==brick.color)
	DirAccess.remove_absolute(g.ROUND_FILE)
	art.quiet=false
	for n in [1,23,24,25,26,64,65,100,170,24]:
		var prev=art.density
		g.balls.clear()
		for i in n: g.balls.append(g.make_ball(p,Vector2.DOWN*500))
		art.tick(dt,g)
		assert(absf(art.density-prev)<.22)
		for i in 24: art.sample(g.balls[0],n)
		assert(g.balls[0].trail.size()==art.trail_limit(n))
	g.reset()
	g.blocks.clear()
	for side in [-1,1]:
		var b=g.make_ball(Vector2(240+216*side,g.ORIGIN.y+1),Vector2(side*800,-600))
		g.move_ball(b,g.STEP)
		assert(b.p.x==240+(224-g.radius)*side and b.p.y==g.ORIGIN.y and b.v.x*side<0 and b.v.y>0)
	assert(art.wall_marks.size()==4)
	assert(art.wall_marks.filter(func(e):return e.top and e.p.y==g.ORIGIN.y).size()==2)
	art.tick(.21,g)
	assert(art.wall_marks.is_empty())
	art.quality=old_quality
	g.render_fx=DisplayServer.get_name()!="headless"
	g.reset()

func check_loss(g):
	for k in 5:
		g.reset()
		g.blocks.clear()
		g.wave=10*(k+1)
		g.art.reset(g.wave,0)
		for x in [4,2]: g.add_block(Vector2i(x,-1),8,g.PLAIN)
		g.advance()
		assert(g.state==g.LOST and g.loss_x==176 and g.feedback.site==[k,k,1.])
		g._process(.12)
		g.advance()
		assert(g.loss_time==.12 and g.wave==10*(k+1)+1)
		g.press(Vector2(240,505))
		assert(g.state==g.AIM and g.loss_time>=.7)
	g.blocks.clear()
	g.add_block(Vector2i(1,-1),1,g.POWER)
	g.advance()
	assert(g.state==g.AIM)
	g.reset()
	g.blocks.clear()
	g.level[g.FREEZE]=1
	g.add_block(Vector2i(1,-1),10,g.PLAIN)
	g.advance()
	assert(g.state==g.AIM)
	g.art.source=4
	g.art.index=0
	g.art.weight=.38
	g.advance()
	assert(g.feedback.site==[4,0,.38])
	g.reset()
