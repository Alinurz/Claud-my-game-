class_name HeroLook
extends RefCounted
## Собирает модель героя из деталей heroes.glb и красит их: кожа, волосы, две ткани.

const SHEET := "res://assets/models/heroes.glb"
const SKINS: Array[String] = ["f3c9a5", "eab98f", "d9a27a", "b97f58", "8a5a40"]
const HAIRS: Array[String] = ["4a3328", "2b2526", "8a5a34", "c98f4a", "e4c27a", "b5502e", "9a9aa2", "e8e6e2"]

static var _parts: Dictionary = {}   ## имя детали -> массивы сетки
static var _ready_made: Dictionary = {}


static func _load() -> void:
	if not _parts.is_empty():
		return
	var scene: Node = (load(SHEET) as PackedScene).instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_parts[String(mi.name)] = mi.mesh.surface_get_arrays(0)
	scene.free()


## Враг вылазки: цвета вида постоянные, лица и бороды разные.
static func foe(cls: String, n: int) -> Dictionary:
	var c: Array = {"e_grunt": ["66718c", "d8452f", "axe", "round"], "e_shield": ["565f7a", "2fb3ae", "sword", "tower"], "e_bow": ["6b7a78", "a9cf3e", "bow", ""],
		"e_runner": ["7a6a86", "b455d8", "daggers", ""], "e_brute": ["5e6884", "f0ad25", "maul", ""]}[cls]
	return {"trade": cls, "sex": "m", "face": ["m_a", "m_old", "m_a"][n % 3], "hair": {"e_runner": "messy", "e_bow": "short"}.get(cls, ""), "beard": "" if cls in ["e_bow", "e_brute", "e_runner"] else ["full", "moustache", "goatee"][n % 3],
		"weapon": c[2], "off": c[3], "skin": ["d9b79a", "c9a58c", "b08a72"][n % 3], "hair_color": ["4a4254", "8a5a34", "9a9aa2"][n % 3], "cloth": c[0], "trim": c[1], "shield": c[1]}


## look: sex "m"/"f", trade, face, hair, beard, weapon, off, skin, hair_color, cloth, trim (цвета строками).
static func build(look: Dictionary) -> ArrayMesh:
	var key := str(look)
	if _ready_made.has(key):
		return _ready_made[key]
	_load()
	var names: Array[String] = ["o_%s_%s" % [look.trade, look.sex], "f_" + String(look.face)]
	for k: Array in [["h_", "hair"], ["b_", "beard"], ["w_", "weapon"], ["s_", "off"]]:
		var v := String(look.get(k[1], ""))
		if v != "":
			names.append(String(k[0]) + v)
	var dyes: Array[Color] = [Color.WHITE, Color(String(look.skin)).srgb_to_linear(), Color(String(look.hair_color)).srgb_to_linear(), Color(String(look.cloth)).srgb_to_linear(), Color(String(look.trim)).srgb_to_linear()]
	var ver := PackedVector3Array()
	var nor := PackedVector3Array()
	var uvs := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for n: String in names:
		if not _parts.has(n):
			push_warning("Нет детали героя: " + n)
			continue
		var a: Array = _parts[n]
		var base := ver.size()
		ver.append_array(a[Mesh.ARRAY_VERTEX])
		nor.append_array(a[Mesh.ARRAY_NORMAL])
		var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for i in u.size():
			var code := int(u[i].y + 0.5)
			var k := clampi(code >> 4, 0, 4)
			var d: Color = dyes[4 if k == 3 and n.begins_with("s_") and look.has("shield") else k]   # у врага щит яркого цвета вида
			c[i] = Color(c[i].r * d.r, c[i].g * d.g, c[i].b * d.b, c[i].a)
			u[i].y = float(code & 15)
		uvs.append_array(u)
		col.append_array(c)
		var from: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in from:
			idx.append(i + base)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = ver
	out[Mesh.ARRAY_NORMAL] = nor
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_COLOR] = col
	out[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	m.custom_aabb = AABB(Vector3(-0.8, -0.3, -0.8), Vector3(1.6, 1.7, 1.6))
	_ready_made[key] = m
	return m
