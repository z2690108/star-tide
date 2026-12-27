extends SceneTree
var g
var fx
const NUM = [1,8,10,36,108,888,1000]
func _initialize():
	call_deferred("start")

func stone(x,y,n,hp,rot):
	var c=Vector2i(x,y)
	g.add_block(c,hp,g.PLAIN)
	var b=g.blocks[c]
	b.radius=27.0 if n==0 else 31.0
	b.vertices=PackedVector2Array()
	for i in n: b.vertices.append(Vector2.UP.rotated(rot+TAU*i/n)*31)
	return b

func stage(id,mode):
	seed(140018)
	g.reset()
	g.blocks.clear()
	g.learned=true
	g.wave=10*id+1
	g.count=14
	g.score=217648
	g.state=g.AIM
	fx.reset(g.wave,g.score)
	fx.time=1.75
	fx.quality=2
	fx.energy=0.18
	g.clock=4
	if mode in ["font","before","after"]:
		g.state=g.FLIGHT
		for y in 8:
			for x in 7:
				var n=[3,3,3,4,4,5,5,0][y]
				var b=stone(x,y+1,n,NUM[x] if mode=="font" else [10,100,1000,10,100,1000,100][x],0.125*x+[0.0,0.79,1.7,0.0,0.78,0.0,0.4,0.0][y])
				if mode=="after": b.hp-=1
	elif mode=="items":
		for y in 4:
			for x in 7:
				var kinds=[[0,1,15,9,16,17,3],[2,4,5,6,7,8,10],[11,12,13,14,15,0,1],[0,1,15,9,0,3,17]]
				var k=kinds[y][x]
				if k==0: stone(x,y+5,0,NUM[x],0.0)
				else: g.add_block(Vector2i(x,y+5),1 if k in g.DURATION else NUM[x],k)
	else:
		for y in 5:
			for x in 7:
				if (y==0 and x not in [1,4]) or (y==1 and x in [0,3,5]) or (y==2 and x==2): continue
				var k=(y*7+x)
				var kind={8:1,13:15,17:9,21:3,26:2,31:17}.get(k,0)
				if kind:
					g.add_block(Vector2i(x,y+4),1 if kind in g.DURATION else 36,kind)
				else:
					var b=stone(x,y+4,[0,4,3,5,0,4,5][(x+y*3)%7],NUM[(x+2*y)%7],randf_range(0,TAU))
					if k%3==0: b.initial_hp=b.hp*4
		if mode in ["balls","hit"]:
			g.state=g.FLIGHT
			for i in 7:
				var ball=g.make_ball(Vector2(75+55*i,147+19*(i%3)),Vector2(700 if i%2 else -520,620))
				g.balls.append(ball)
				for j in 12:
					fx.sample(ball,7)
					for t in 4:g.move_ball(ball,g.STEP)
			if mode=="hit":
				g.hit(Vector2i(4,4),10000)
				g.hit(Vector2i(2,5),10000)
				g.hit(Vector2i(0,6),1)
				g.hit(Vector2i(6,6),1)
				for e in fx.events: e.age=0.123
				g.clear_shake()
				fx.energy=0.69
		if mode=="mid":
			g.wave+=10
			fx.select(g.wave)
			fx.tick(1.8,g)
			fx.time=1.75
	g.guide_dirty=true
	g.backdrop.budget=1
	g.backdrop.sync(fx,g.board_h)
	g.queue_redraw()

func snap(file):
	for i in 3: await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	im.save_png("user://"+file+".png")
	if file.begins_with("1440-"): im.get_region(Rect2i(24,1290,1392,990)).save_png("user://crop"+file+".png")

func start():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	fx=g.art
	var args=OS.get_cmdline_user_args()
	var full=args.has("full")
	var titles=[1,2,4] if not full else [0,1,2,3,4]
	for k in titles:
		for mode in (["still","balls","hit","items","mid"] if full else ["still","balls","items","hit"]):
			stage(k,mode)
			await snap(mode+str(k))
	stage(4,"font")
	await snap("font")
	for mode in ["before","after"]:
		stage(4,mode)
		await snap(mode)
	for mode in ["still","balls"]:
		stage(1,mode)
		var spans=[]
		for n in 70:
			var now=Time.get_ticks_usec()
			fx.time+=1.0/60
			g.backdrop.sync(fx,g.board_h)
			g.queue_redraw()
			await RenderingServer.frame_post_draw
			if n>=10: spans.append((Time.get_ticks_usec()-now)*0.001)
		spans.sort()
		print("sample ",mode," ",spans[30]," ",spans[56])
	for size in [Vector2i(390,844),Vector2i(1440,2520)]:
		root.size=size
		for i in 4: await process_frame
		for k in titles:
			stage(k,"still")
			await snap(str(size.x)+"-"+str(k))
		stage(4,"font")
		await snap(str(size.x)+"-font")
	quit()
