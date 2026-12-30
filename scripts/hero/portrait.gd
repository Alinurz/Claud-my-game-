class_name Portrait
extends TextureRect
## Портрет героя: снимается один раз с настоящей модели и дальше лежит картинкой.

static var _cache: Dictionary = {}


static func of(h: Dictionary, px := 84.0) -> Portrait:
	var p := Portrait.new()
	p.custom_minimum_size = Vector2(px, px)
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key := str(h.look)
	if _cache.has(key):
		p.texture = _cache[key]
	else:
		p.tree_entered.connect(func() -> void: p._shoot(h, key), CONNECT_ONE_SHOT)
	return p


func _shoot(h: Dictionary, key: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var v := SubViewport.new()
	v.size = Vector2i(200, 200)
	v.own_world_3d = true
	v.transparent_bg = true
	v.msaa_3d = Viewport.MSAA_4X
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.65, -0.6, 0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 0.95
	v.add_child(sun)
	var r := HeroRig.create(h.look, HeroMaker.TRADES[h.trade].style)
	r.mat.set_shader_parameter("studio", 1.0)
	r.rotation.y = -0.28
	v.add_child(r)
	r.snap()
	var cam := Camera3D.new()
	cam.fov = 22
	v.add_child(cam)
	add_child(v)
	cam.look_at_from_position(Vector3(0.0, 0.62, 1.12), Vector3(0, 0.535, 0))
	for i in 3:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var t := ImageTexture.create_from_image(v.get_texture().get_image())
	_cache[key] = t
	texture = t
	v.queue_free()
