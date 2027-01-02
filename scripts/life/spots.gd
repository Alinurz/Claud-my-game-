class_name Spots
extends Node3D
## Мягкие пятна под людьми, когда настоящих теней нет или они грубые: без них люди будто висят над землёй. Числа в quality.json, раздел spot.

const MOST := 48
var ground: IslandData
var _spots: MultiMesh


func _ready() -> void:
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/spot.gdshader")
	m.render_priority = -2
	_spots = Draw.multi(self, flat, m, MOST, true, false, false)


func _process(_dt: float) -> void:
	if not visible:
		return
	var how: Dictionary = Content.quality.spot
	var n := 0
	for r: Node3D in get_tree().get_nodes_in_group(HeroRig.GROUP):
		if n == MOST or not r.is_visible_in_tree() or r.get_world_3d() != get_world_3d():
			continue
		var p := r.global_position
		var g := ground.floor_at(Vector2(p.x, p.z), p.y + 0.3)
		var k := 1.0 - clampf((p.y - g) / float(how.fade), 0.0, 1.0)
		if g < 0.0 or k <= 0.0:
			continue
		if p.y - g < 0.15:   # дощатый пол чуть выше земли
			g = maxf(g, p.y)
		var size := float(how.size) * r.global_basis.get_scale().x * (2.0 - k)
		_spots.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(size, 1.0, size)), Vector3(p.x, g + 0.01, p.z)))
		_spots.set_instance_color(n, Color(Color.BLACK, float(how.strong) * k))
		n += 1
	_spots.visible_instance_count = n
