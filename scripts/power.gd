extends SceneTree
const Sim=preload("res://balance/simulator.gd")
class Meter extends "res://balance/trial.gd":
	var historical=false
	var traps=0
	var crits=0
	var contacts=0
	var trace=null
	var tick=0
	func record_best(): pass
	func spawn_row(row):
		super.spawn_row(row)
		if historical and row>120:
			for x in 7:
				var b=blocks.get(Vector2i(x,8))
				if b and b.kind==PLAIN:
					b.hp+=roundi(.22*(row-120))
					b.initial_hp=b.hp
	func hit(cell,amount,direct=true,ball:Ball=null,point=Vector2.INF,outgoing=Vector2.ZERO,source_cell=null):
		var b=blocks.get(cell)
		if b and b.kind not in DURATION:
			if b.kind in TRAPS and amount>=b.hp: traps+=1
			if direct:
				contacts+=1
				if amount>(1+level.get(ATTACK,0))*(2 if active(POWER) else 1): crits+=1
			if trace:
				trace.store_csv_line(PackedStringArray([tick,cell.x,cell.y,b.kind,b.hp,amount,direct,point.x,point.y]))
		super.hit(cell,amount,direct,ball,point,outgoing,source_cell)
	func top():
		var y=99
		for cell in blocks:
			if blocks[cell].kind not in DURATION: y=mini(y,cell.y)
		return y
	func risky(y):
		return center(Vector2i(0,y)).y-2*GRID_SIZE-31<=LIMIT

func _initialize():
	var args=OS.get_cmdline_user_args()
	var policy=args[0]
	var sample=int(args[1])
	var variant=args[2]
	var cap=int(args[3])
	var folder=args[4]
	DirAccess.make_dir_recursive_absolute(folder)
	var prefix=folder+"/"+policy+"-"+str(sample)+"-"+variant
	var f=FileAccess.open(prefix+".csv",FileAccess.WRITE)
	f.store_line("policy,seed,delta,turn,rows,score,lost,clear,empty,bottom3,low,plain,risk,rescue,attack,extra,crit,crits,split,freeze,traps,ticks,drain,last_hit,tail,solo,hits,aim_x,aim_y,first_y,end_y,plain_hp")
	var g=Meter.new()
	g.historical=variant=="linear"
	g.delta_hp=0. if g.historical else float(variant)
	assert(policy in ["high","casual"] and g.delta_hp in g.OPTIONS and cap>0)
	var rng=RandomNumberGenerator.new()
	rng.seed=sample+4000
	seed(sample)
	g.reset()
	var prefix_state=HashingContext.new()
	prefix_state.start(HashingContext.HASH_SHA256)
	var path=null
	var bottom=0
	var danger=0
	for t in range(1,cap+1):
		if sample==1004 and policy=="high" and not g.historical and t in [200,400]:
			var save=FileAccess.open(prefix+"-"+str(t)+".dat",FileAccess.WRITE)
			save.store_var([g.wave,g.rows_spawned,g.score,g.count,g.elapsed,g.level,g.blocks,g.board_h,false])
			save.close()
		if g.historical and t==409:
			g.trace=FileAccess.open(prefix+".hits",FileAccess.WRITE)
			g.trace.store_line("tick,x,y,kind,hp,damage,direct,px,py")
			path=FileAccess.open(prefix+".path",FileAccess.WRITE)
			path.store_line("tick,x,y,vx,vy,contacts,score")
		var y=g.top()
		var risk=g.risky(y)
		var stats=[g.level.get(g.ATTACK,0),g.count-1,g.level.get(g.CRIT,0),0,int(g.active(g.SPLIT)),int(g.active(g.FREEZE))]
		g.traps=0
		g.crits=0
		g.contacts=0
		var target=Sim.aim(g,"high",rng)
		if t>1 and policy=="casual": target.x+=rng.randf_range(-32.,32.)
		Sim.fire_at(g,target)
		var last=0
		var solo=0
		var drain=0
		var clear=false
		var empty=false
		g.tick=0
		while true:
			g.tick+=1
			var prev=g.score
			g._physics_process(1./60.)
			if g.score>prev: last=g.tick
			if g.state==g.FLIGHT and not g.pending and g.balls.size()==1:
				if solo==0: solo=g.tick
				if path:
					var b=g.balls[0]
					path.store_csv_line(PackedStringArray([g.tick,b.p.x,b.p.y,b.v.x,b.v.y,b.contacts,g.score]))
			elif g.state==g.FLIGHT: solo=0
			if g.state==g.RISE and drain==0:
				drain=g.tick
				clear=g.top()==99
				empty=g.blocks.is_empty()
			if g.state in [g.AIM,g.LOST]: break
			if g.tick%7200==0:
				print("SLOW ",[policy,sample,variant,t,g.tick,g.balls.size(),g.score])
				f.flush()
			if g.tick>=144000:
				push_error("未结算，测量中止 "+str([sample,t,g.tick]))
				g.free()
				quit(1)
				return
		if path:
			path.close()
			path=null
			g.trace.close()
			g.trace=null
		var lost=g.state==g.LOST
		var final_y=g.top()
		var low=0
		var total=0
		var hp=0
		for cell in g.blocks:
			if g.blocks[cell].kind==g.PLAIN:
				total+=1
				hp+=g.blocks[cell].hp
				if cell.y>=6: low+=1
		var kept=not lost and final_y>=6
		var rescue=risk and not lost and not g.risky(final_y)
		stats[3]=g.crits
		var record=[t,g.rows_spawned,g.score,int(lost),int(clear),int(empty),int(kept),low,total,int(risk),int(rescue)]+stats+[g.traps,g.tick,drain,last,drain-last,drain-solo if solo>0 else 0,g.contacts,target.x,target.y,y,final_y,hp]
		f.store_csv_line(PackedStringArray([policy,sample,variant]+record))
		if g.rows_spawned<=120: prefix_state.update(var_to_bytes([record,g.blocks,g.level,rng.state]))
		if t>=301 and t<=500:
			bottom+=int(kept)
			danger+=int(risk)
		if t%100==0 or lost or t==cap:
			print("MEASURE ",[policy,sample,variant,t,g.rows_spawned,g.score,bottom,danger,lost])
			f.flush()
		if lost: break
	f.close()
	g.free()
	print("PREFIX ",sample," ",policy," ",variant," ",prefix_state.finish().hex_encode())
	print("POWER PASS")
	quit()
