extends SceneTree
# 逐行重置同一个生成种子，比对原游戏与实验子类的全部字段及下一次随机抽取。
const Base=preload("res://main.gd")
const Trial=preload("res://balance/trial.gd")

func _initialize():
	var base=Base.new()
	var lab=Trial.new()
	var seen={}
	for n in range(1,1001):
		seed(99000+n)
		base.blocks.clear()
		base.rows_spawned=n
		base.spawn_row(n)
		var next=randi()
		for delta in lab.OPTIONS:
			seed(99000+n)
			lab.blocks.clear()
			lab.rows_spawned=n
			lab.delta_hp=delta
			lab.spawn_row(n)
			assert(randi()==next and lab.blocks.size()==base.blocks.size())
			for cell in base.blocks:
				var b=base.blocks[cell].duplicate(true)
				if n>120:
					seen[b.kind]=true
					if b.kind==base.PLAIN or b.kind in base.TRAPS:
						b.hp=maxi(1,roundi(b.hp*pow(float(n)/120.,delta)))
						b.initial_hp=b.hp
				assert(b==lab.blocks[cell])
	lab.reset()
	lab.rows_spawned=120
	lab.level[lab.FREEZE]=1
	lab.advance()
	assert(lab.rows_spawned==120)
	lab.advance()
	assert(lab.rows_spawned==121)
	assert(seen.size()==base.COLORS.size())
	base.free()
	lab.free()
	print("GUARD PASS ",seen.keys())
	quit()
