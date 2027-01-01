class_name SightView
extends Node3D
## Кто кого видит, на экране: пятно взгляда перед стражей, которая ещё никого не заметила, и птицы, вылетевшие из куста.
## Пятно упирается в стены и обрывы ровно там же, где взгляд: границу считает Sight. Видит его только игрок.

const CONES := 8
const RAYS := 16
const RINGS := 4               ## поясов от ног к краю: пятно лежит по земле, а не режет её
const BIRDS := 24

var so: Sortie
var _cones: Array[MeshInstance3D] = []
var _next := 0
var _flock: MultiMesh
var _birds: Array = []         ## птицы: [место, скорость, возраст, фаза]


func setup(s: Sortie) -> void:
	so = s
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.render_priority = -1
	for i in CONES:
		var c := MeshInstance3D.new()
		c.mesh = ArrayMesh.new()
		c.material_override = m
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.visible = false
		add_child(c)
		_cones.append(c)
	var wings := ShaderMaterial.new()
	wings.shader = preload("res://shaders/gull.gdshader")
	_flock = Draw.multi(self, IslandView.mesh_of("gull"), wings, BIRDS, true, true, false)
	so.event.connect(_on_event)


func present(dt: float) -> void:
	_next = (_next + 1) % CONES   # за кадр пересчитывается одно пятно: глаз этого не замечает
	var n := 0
	for b in so.foes:
		if n < CONES and Sight.idle(b) and not b.dead and so.result == 0:
			if n == _next or not _cones[n].visible:
				_spread(_cones[n].mesh, b)
				_cones[n].visible = true
			n += 1
	for i in range(n, CONES):
		_cones[i].visible = false
	_fly(dt)


func _spread(mesh: ArrayMesh, b: Body) -> void:
	var wide := float(Sight.K.guard.side)
	var far := Sight.reach(so, b)
	var tint := Look.color("sight_calm").lerp(Look.color("sight_wary"), clampf(b.alert / float(Sight.K.doubt), 0.0, 1.0))
	var pts := PackedVector3Array()
	var ink := PackedColorArray()
	var ids := PackedInt32Array()
	for i in RAYS + 1:
		var to := Vector2(sin(b.face + lerpf(-wide, wide, float(i) / RAYS)), cos(b.face + lerpf(-wide, wide, float(i) / RAYS)))
		var end := 0.5
		while end < far:
			var q := b.pos + to * end
			if so.data.height_at(q) > b.y + 0.5 or so.data.walled(q, b.y + 0.5):
				break
			end += 0.5
		for k in RINGS + 1:
			var p := b.pos + to * minf(end, far) * k / RINGS
			pts.append(Vector3(p.x, maxf(so.data.height_at(p), b.y - 0.6) + 0.07, p.y))
			ink.append(Color(tint, tint.a * (1.0 - 0.75 * k / RINGS)))
			if i < RAYS and k < RINGS:
				var a := i * (RINGS + 1) + k
				ids.append_array([a, a + 1, a + RINGS + 1, a + 1, a + RINGS + 2, a + RINGS + 1])
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = pts
	all[Mesh.ARRAY_COLOR] = ink
	all[Mesh.ARRAY_INDEX] = ids
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)


func _on_event(kind: String, at: Vector3, _who: Variant) -> void:
	if kind != "birds":
		return
	Sfx.at("birds", at)
	for i in 6:
		if _birds.size() >= BIRDS:
			_birds.pop_front()
		var to := Vector2.from_angle(randf() * TAU) * randf_range(1.2, 2.4)
		_birds.append([at + Vector3(to.x * 0.1, 0.25, to.y * 0.1), Vector3(to.x, randf_range(1.8, 2.8), to.y), -0.06 * i, randf() * TAU])


func _fly(dt: float) -> void:
	for i in range(_birds.size() - 1, -1, -1):
		var q: Array = _birds[i]
		q[2] += dt
		if q[2] > 4.0:
			_birds.remove_at(i)
			continue
		if q[2] > 0.0:
			q[0] += (q[1] as Vector3) * dt
			q[1] += Vector3(q[1].x, -0.35, q[1].z) * 0.3 * dt
		var k := 0.3 * smoothstep(0.0, 0.15, q[2]) * smoothstep(4.0, 3.0, q[2])
		_flock.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(q[1].x, q[1].z)).scaled(Vector3.ONE * maxf(k, 0.001)), q[0]))
		_flock.set_instance_color(i, Look.color("bird").srgb_to_linear())
		_flock.set_instance_custom_data(i, Color(q[3] + q[2] * 14.0, 1.6, 0, 0))
	_flock.visible_instance_count = _birds.size()
