class_name Quality
extends Node
## Качество картинки: уровни из assets/content/quality.json, выбор «Авто» по видеочипу и присмотр за скоростью.
## Если видеочип не успевает, сначала падает чёткость трёхмерной картинки, а при «Авто» и сам уровень. Надписи остаются чёткими.

signal lowered(level: String)     ## «Авто» опустило уровень, его стоит запомнить

const AUTO := "auto"
const RENDER := "user://render.cfg"   ## читает сам движок при запуске, см. project_settings_override в project.godot
static var T: Dictionary = Content.quality
var choice := AUTO
var level := ""
var watching := true              ## замер скорости меряет телефон как есть
var _top := 1.0                   ## чёткость этого уровня на этом экране
var _t := 0.0
var _frames := 0
var _gpu := 0.0
var _bad := 0
var _world: World


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	get_viewport().size_changed.connect(_sharpen)


## picked: что выбрал игрок; found: до чего «Авто» дошло раньше, пусто если ещё не знает.
func choose(picked: String, found := "") -> void:
	choice = picked if T.levels.has(picked) else AUTO
	_set_level(choice if choice != AUTO else found if T.levels.has(found) else guess(RenderingServer.get_video_adapter_name(), simple()))


func dress(w: World) -> void:
	_world = w
	_world.set_quality(T.levels[level])
	_rest()


## С чего начать на незнакомом видеочипе.
static func guess(chip: String, plain: bool) -> String:
	if plain:
		return T.guess_simple
	for g: Array in T.guess:
		if RegEx.create_from_string(g[0]).search(chip):
			return g[1]
	return T.guess_else


static func simple() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## Простой рендер выбран самим игроком. Сменится при следующем запуске.
static func asked_simple() -> bool:
	return FileAccess.file_exists(RENDER)


static func ask_simple(on: bool) -> void:
	if not on:
		DirAccess.remove_absolute(RENDER)
		return
	var f := ConfigFile.new()
	for key: String in ["renderer/rendering_method", "renderer/rendering_method.mobile"]:
		f.set_value("rendering", key, "gl_compatibility")
	f.save(RENDER)


## Какая доля строк экрана нужна уровню.
static func sharp(l: Dictionary, lines: float) -> float:
	return 1.0 if l.lines == 0 else clampf(l.lines / maxf(lines, 1.0), 0.25, 1.0)


func _set_level(id: String) -> void:
	level = id
	var l: Dictionary = T.levels[id]
	get_viewport().msaa_3d = int(l.msaa) as Viewport.MSAA
	if l.shadow > 0:
		RenderingServer.directional_shadow_atlas_set_size(int(l.shadow), true)
	_sharpen()
	if is_instance_valid(_world):
		_world.set_quality(l)


func _sharpen() -> void:
	_top = sharp(T.levels[level], get_window().size.y) if level != "" else 1.0
	get_viewport().scaling_3d_scale = _top
	_rest()


func _rest() -> void:
	_t = 0.0
	_frames = 0
	_gpu = 0.0
	_bad = 0


func _process(dt: float) -> void:
	_t += dt
	_frames += 1
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	var w: Dictionary = T.watch
	if _t < w.every:
		return
	var goal := float(Engine.max_fps) if Engine.max_fps > 0 else 60.0
	var screen := DisplayServer.screen_get_refresh_rate()
	if screen > 0.0:
		goal = minf(goal, screen)
	if watching:
		_judge(_frames / _t / goal, _gpu / _frames * goal / 1000.0)
	_t = 0.0
	_frames = 0
	_gpu = 0.0


## pace: доля нужных кадров; load_: какую часть кадра занят видеочип, 0 если он не говорит (простой рендер на телефоне).
func _judge(pace: float, load_: float) -> void:
	var w: Dictionary = T.watch
	if pace >= w.slow or (load_ > 0.0 and load_ < w.busy):
		_bad = 0
		return
	var vp := get_viewport()
	var floor_ := _top * float(T.levels[level].least)
	if vp.scaling_3d_scale > floor_ + 0.001:
		vp.scaling_3d_scale = maxf(floor_, vp.scaling_3d_scale - float(w.step) * _top)
		return
	_bad = _bad + 1 if pace < w.bad else 0
	var next: int = T.order.find(level) + 1
	if choice == AUTO and _bad >= w.times and next < T.order.size():
		_set_level(T.order[next])
		lowered.emit(level)
