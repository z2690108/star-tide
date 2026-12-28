extends Node2D
const Config = preload("res://art/direction.gd")
var field = MultiMeshInstance2D.new()
var shader = ShaderMaterial.new()
var gradient = GradientTexture2D.new()
var height = 840.0
var base = Color.BLACK
var tint = Color.BLACK
var surface = SubViewport.new()
var sky = Node2D.new()
var last_frame = -100
var budget = 1.0
var last_blend = -1
var last_quiet = false
var quality = -1

func _ready():
	gradient.width = 128
	gradient.height = 128
	gradient.fill = GradientTexture2D.FILL_RADIAL
	gradient.fill_from = Vector2(0.5,0.5)
	gradient.fill_to = Vector2(1,0.5)
	gradient.gradient = Gradient.new()
	gradient.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	shader.shader = preload("res://art/current.gdshader")
	field.material = shader
	# 背景按逻辑像素离屏绘制，保留原生分辨率的碰撞层与文字。
	surface.disable_3d = true
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	surface.size = Vector2i(480,840)
	add_child(surface)
	surface.add_child(sky)
	sky.add_child(field)
	sky.draw.connect(paint_sky)

func density(level):
	if quality == level: return
	quality = level
	var batch = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.custom_aabb = AABB(Vector3(-32,0,-1),Vector3(544,1600,2))
	batch.instance_count = Config.POINTS[level]
	var columns = [96,160,216][level]
	# 局部随机源只用于固定的采样抖动。
	var rng = RandomNumberGenerator.new()
	rng.seed = 907
	for i in batch.instance_count:
		# 交错排放整条经线，递减可见实例时仍能覆盖完整曲面。
		var row = ((i/columns)*5)%(batch.instance_count/columns)
		var layer = 0.0 if row%7==0 else (1.0 if row%11==0 else 0.5)
		var seed4 = Color((i%columns+rng.randf()*0.55)/columns,float(row*columns)/batch.instance_count,layer,rng.randf())
		if row%6==2:
			seed4 = Color((i%columns+0.5)/columns,seed4.g,0.65,1.0/columns)
		batch.set_instance_transform_2d(i,Transform2D.IDENTITY)
		batch.set_instance_custom_data(i,seed4)
	field.multimesh = batch
	fit(window_rect)

var window_rect=Rect2(0,0,480,840)

func fit(rect:Rect2):
	window_rect=rect
	# 以同一片曲面覆盖窗口。超宽窗口限制离屏像素，固定实例上限。
	var ratio=minf(1.,minf(1536./rect.size.x,1200./rect.size.y))
	surface.size=Vector2i((rect.size*ratio).ceil()).max(Vector2i.ONE)
	var zoom=Vector2(surface.size)/rect.size
	sky.scale=zoom
	sky.position=-rect.position*zoom
	if field.multimesh: field.multimesh.custom_aabb=AABB(Vector3(rect.position.x-64,rect.position.y-64,-1),Vector3(rect.size.x+128,rect.size.y+128,2))
	shader.set_shader_parameter("span",Vector2(rect.position.x,rect.size.x))
	queue_redraw()

func sync(fx,h,force=true):
	var frame = Engine.get_process_frames()
	var fps = Engine.get_frames_per_second()
	var stride = 4 if fps<28 else (2 if fps<53 or fx.quality==0 else 1)
	# 慢设备优先保留碰撞画面。负载恢复后逐步补回背景采样，避免反复切档。
	if not force and fps>0 and frame>15 and frame!=last_frame:
		if fps<42: budget=maxf(0.28,budget-0.035)
		elif fps>=58: budget=minf(1.0,budget+0.005)
	if fx.quiet: stride=maxi(3,stride)
	if not force and frame-last_frame<stride and fx.index==last_blend and fx.quiet==last_quiet: return
	last_frame=frame
	last_blend=fx.index
	last_quiet=fx.quiet
	density(fx.quality)
	field.multimesh.visible_instance_count=roundi(field.multimesh.instance_count*budget)
	shader.set_shader_parameter("detail",budget)
	if height!=h:
		height=h

		queue_redraw()
	base = fx.palette[0]
	tint = fx.palette[1]
	shader.set_shader_parameter("phase",fx.time)
	shader.set_shader_parameter("height_px",h)
	shader.set_shader_parameter("water",tint)
	shader.set_shader_parameter("foam",fx.palette[2])
	for key in ["source","index","weight"]:
		shader.set_shader_parameter(key,fx.get(key))
	shader.set_shader_parameter("audio",fx.bands)
	shader.set_shader_parameter("charge",fx.energy)
	shader.set_shader_parameter("bloom",fx.crest())
	shader.set_shader_parameter("impact",fx.origin)
	shader.set_shader_parameter("sweep",fx.sweep)
	sky.queue_redraw()
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE

func _draw():
	draw_texture_rect(surface.get_texture(),window_rect,false)

func paint_sky():
	sky.draw_rect(window_rect,base)
	var y = minf(height,1050)*0.35
	sky.draw_texture_rect(gradient,Rect2(-220,y-262,670,520),false,Color(tint,0.22))
	sky.draw_texture_rect(gradient,Rect2(120,y-180,600,490),false,Color(tint,0.13))
	sky.draw_texture_rect(gradient,Rect2(-70,height-410,610,640),false,Color(tint,0.07))
