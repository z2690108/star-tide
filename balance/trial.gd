extends "res://main.gd"
# 只由隔离候选和离线测量使用。主场景默认仍绑定 main.gd。
var delta_hp=0.0
const OPTIONS=[0.0,0.22,0.35,0.42,0.50]

static func adjusted(hp0:int,n:int,exponent:float)->int:
	return maxi(1,roundi(hp0*pow(maxf(1.0,float(n)/120.0),exponent)))

func roll_hp(stats):
	# 原生成器只对普通砖和同档机关调用此方法。保留原始整数抽取次数。
	var hp0=super.roll_hp(stats)
	return adjusted(hp0,rows_spawned,delta_hp)
