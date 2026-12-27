extends Node2D
# 机关光束和碎片在实体背后，不穿过数字。
var radius: float

func glow(p,r,c,strength=1.0):
	draw_texture_rect(get_parent().halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(c,get_parent().Tide.Config.GLOW*strength))

func _draw():
	var g=get_parent()
	radius=g.radius
	var shift=g.board_offset()
	g.draw_blasts(self,shift)
	g.art.render(self,shift)
	g.light_paths(self,shift)
