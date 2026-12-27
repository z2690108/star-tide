extends SceneTree
var g
var f
var frame=0
func _initialize():
	call_deferred("start")

func start():
	# 测试盘会写最高分，必须使用隔离目录。
	for path in ["user://record.cfg","user://sound.cfg","user://view.cfg","user://star-round-v1.dat"]:
		if FileAccess.file_exists(path):
			push_error("请指定空存档目录")
			quit(1)
			return
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or (args[0]=="replay" and args.size()<2):
		push_error("参数 game、losses、transitions、checks 或 replay 0..4")
		quit(1)
		return
	var mode=args[0]
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	f=g.feedback
	seed(104)
	g.reset()
	g.learned=true
	g.art.time=0.
	g.art.quality=1
	var modern="clock" in f
	if modern:
		f.clock=func():return frame*1000/30
		f.decision.connect(func(action,note,result):print("audit,",frame,",",action,",",note,",",result))
	else: f.rng.seed=119
	if mode=="replay":
		root.size=Vector2i(96,168)
		g.hide()
		f.enabled[0]=false
	f.unlock()
	if mode=="checks":
		await checks()
		g.queue_free()
		await process_frame
		quit()
		return
	for i in (660 if mode=="transitions" else 450):
		frame=i
		if mode=="losses":
			var t=i%90
			if t==0:
				g.reset()
				g.wave=(i/90+1)*10
				g.score=17580
				g.art.reset(g.wave,g.score)
				g.blocks.clear()
				seed(165)
				for y in range(-1,9):
					for x in range(7):
						if (y==-1 and x==(i/90+1)) or (y>=0 and (y+x*3)%5<3): g.add_block(Vector2i(x,y),12,g.PLAIN)
				g.state=g.RISE
			if t<32:
				g.timer=clampf((t-12)/60.,0.,.32)
				g.art.tick(1./30,g)
				g.backdrop.sync(g.art,g.board_h)
				g.queue_redraw()
			if t==32:
				g.advance()
				print("loss ",g.wave," ",f.site)
		elif mode=="transitions":
			if i%126==24: g.wave+=10
			for j in 2: g._physics_process(1./60)
			if i%30==28:
				for k in f.leads: print("phase ",k," ",f.position()," ",f.leads[k].get_playback_position())
		elif mode=="replay":
			g.wave=int(args[1])*10+1
			if i==0: g.art.reset(g.wave,0)
			if i in [22,180,306]: f.launch()
			if i in [44,128,319,328,412]: f.wall(26)
			if i in [38,56,72,80,85,90,98,122,140,191,198,209,249,271,298,321,340,374,410]:
				f.impact({"hp":0 if i in [98,140,209,271,374] else (93-i%90),"initial_hp":100,"hits":mini(5,i%6)},100+i%300,true,i%5,i/15)
			if i>=216 and i<244:
				for j in 3: f.impact({"hp":i%4,"initial_hp":6},80+120*j,true,j,i)
			if modern:
				if i==105: f.pickup("ball",150)
				if i==158: f.pad(192)
				if i==271: f.chain(348)
				if i==280: f.pickup("temporary",144)
				if i==380: f.pickup("permanent",320)
				if i==398: f.ui(true)
		else:
			if i==32 or i==225:
				g.direction=Vector2(0. if i==32 else -.48,1).normalized()
				g.count=8
				if g.state==g.AIM: g.launch_volley()
			for j in 2: g._physics_process(1./60)
		await process_frame
	print("pos ",f.music.get_playback_position())
	g.queue_free()
	await process_frame
	quit()

func checks():
	assert(f.unlocked)
	for flags in [[true,true],[false,true],[false,false],[true,false]]:
		for j in 2:
			if flags[j]!=f.enabled[j]: f.toggle(j)
		for i in 12: await process_frame
		assert(f.enabled==flags)
		for k in [4,0,2,1]:
			g.wave=k*10+1
			g.art.tick(.25,g)
			await process_frame
			assert(f.leads.size()<=2)
		g.menu=g.Menu.PAUSE
		g._physics_process(.1)
		g.menu=g.Menu.CLOSED
		g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		await process_frame
		g.blocks.clear()
		g.add_block(Vector2i(2,-1),18,g.PLAIN)
		g.advance()
		assert(f.playing_loss==flags[1])
		assert(g.state==g.LOST)
		if not flags[0]: assert(f.bands()==Vector3.ZERO)
		g.reset()
		assert(not f.playing_loss)
		for j in 6: await process_frame
		assert(f.tails.is_empty())
		print("开关与中途失守 ",flags)
	if not f.enabled[1]: f.toggle(1)
	for speed in [false,true]:
		g.reset()
		g.blocks.clear()
		g.add_block(Vector2i(3,4),1000,g.PLAIN)
		g.level={g.SPLIT:2,g.MIRROR:2}
		g.refresh_stats()
		g.direction=Vector2.DOWN
		g.count=8
		g.launch_volley()
		g.fast=speed
		for j in 110:
			frame+=1
			g._physics_process(1./60)
			g._physics_process(1./60)
			await process_frame
			if g.state!=g.FLIGHT: break
		assert(g.score>10)
		print("连续发射 ",speed," 得分 ",g.score)
	print("CHECK PASS")
