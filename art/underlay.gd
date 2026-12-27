extends Node2D
# 机关光束和碎片在实体背后，不穿过数字。
func glow(p,r,c):
	draw_texture_rect(get_parent().halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(c,0.54))

func _draw():
	var g=get_parent()
	var shift=g.board_offset()
	g.draw_blasts(self,shift)
	g.art.render(self,shift)
