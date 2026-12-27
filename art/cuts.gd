extends MultiMeshInstance2D
# 四边形仅是承载材质的局部画布。轮廓使用原碰撞顶点的法线与半径。
const CAPACITY=84
var brush=ShaderMaterial.new()
var used=0

func _ready():
	brush.shader=preload("res://art/cut.gdshader")
	material=brush
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_2D
	batch.use_custom_data=true
	batch.use_colors=true
	var quad=QuadMesh.new()
	quad.size=Vector2(64,64)
	batch.mesh=quad
	batch.instance_count=CAPACITY
	batch.visible_instance_count=0
	multimesh=batch

func begin(fx):
	used=0
	brush.set_shader_parameter("source",fx.source)
	brush.set_shader_parameter("target",fx.index)
	brush.set_shader_parameter("crossfade",fx.weight)
	brush.set_shader_parameter("phase",fx.time)
	brush.set_shader_parameter("foam",fx.palette[2])
	brush.set_shader_parameter("prize",fx.palette[4])
	brush.set_shader_parameter("still",fx.quiet)
	brush.set_shader_parameter("detail",fx.quality*0.5)

func add(g,p,b):
	var n=b.vertices.size()
	var angle=(b.vertices[0]+b.vertices[1]).angle() if n else 0.0
	var wear=1.0-float(b.hp)/maxi(b.hp,b.get("initial_hp",b.hp))
	var close=0.0
	if g.art.quality and not g.art.quiet and g.balls.size()<=8:
		for ball in g.balls:
			close=maxf(close,1.0-ball.p.distance_squared_to(p)/9200.0)
	var hit_angle=0.0
	if b.flash>0:
		for e in g.art.events:
			if e.center.distance_squared_to(p)<40:
				hit_angle=e.axis.angle() if e.p==e.center else (e.p-e.center).angle()
	# 蓝通道区分普通、临时和常驻道具。相位来自固定格位，避开震动与上升偏移。
	var category=0.0
	var variation=inverse_lerp(g.AMBER.g,g.LEMON.g,b.color.g)
	if b.kind!=g.PLAIN:
		category=0.2 if b.kind in g.DURATION else 0.6
		if g.item_color(b.kind)==g.art.palette[4]: category+=0.2
		variation=fposmod(b.kind*0.382+roundf(p.x/64.0)*0.237,1.0)
	multimesh.set_instance_transform_2d(used,Transform2D(0.0,p))
	multimesh.set_instance_custom_data(used,Color(n,angle,wear,b.flash/0.13))
	multimesh.set_instance_color(used,Color(variation,close,category,fposmod(hit_angle/TAU,1.0)))
	used+=1

func finish():
	multimesh.visible_instance_count=used
