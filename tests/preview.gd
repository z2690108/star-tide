extends "res://balance/trial.gd"

var start_wave=1

func _ready():
	if OS.has_feature("web"):
		var requested=float(JavaScriptBridge.eval("Number(new URL(location.href).searchParams.get('delta'))||0",true))
		if requested in OPTIONS: delta_hp=requested
		var t=int(JavaScriptBridge.eval("Number(new URL(location.href).searchParams.get('wave'))||1",true))
		if t in [200,400]: start_wave=t
	super._ready()

func reset():
	seed(1004)
	super.reset()

func restore_round(_unused=ROUND_FILE) -> bool:
	if start_wave==1: return false
	var restored=super.restore_round("res://tests/fixtures/%d.dat"%start_wave)
	# v1.10.0 快照不含旧全局 RNG。统一重置续玩流，所有系数共享同一开局。
	seed(19000+start_wave)
	return restored

func save_round(): pass
func record_best(): pass

func pause_panel(mid):
	super.pause_panel(mid)
	label("原版" if delta_hp==0 else "+%.2f"%delta_hp,96,mid+(370 if compact else 299),17,art.palette[2])
