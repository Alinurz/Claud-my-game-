class_name HeroRig
extends MeshInstance3D
## Тело героя: поза задаётся кистями, стопами и поворотами корпуса, локти и колени находятся сами.
## Между позами тело переходит на пружинах, поэтому движения мягкие и с отдачей.

enum { ROOT, TURN, PELV, CHEST, HEAD, FOOT_L, FOOT_R, HAND_R, ARMS, HAND_L, SHIELD, CAPE, N }
const B_CHEST := 0
const B_PELV := 1
const P_HIP := Vector3(0, 0.235, 0)
const P_CHEST := Vector3(0, 0.255, 0)
const P_HEAD := Vector3(0, 0.43, 0)
const P_CAPE := Vector3(0, 0.4, -0.078)
const P_TH: Array[Vector3] = [Vector3(0.047, 0.245, 0), Vector3(-0.047, 0.245, 0)]
const P_SH: Array[Vector3] = [Vector3(0.052, 0.135, 0.002), Vector3(-0.052, 0.135, 0.002)]
const P_AN: Array[Vector3] = [Vector3(0.052, 0.045, -0.004), Vector3(-0.052, 0.045, -0.004)]
const P_UA: Array[Vector3] = [Vector3(0.114, 0.392, 0), Vector3(-0.114, 0.392, 0)]
const P_FA: Array[Vector3] = [Vector3(0.13, 0.295, -0.004), Vector3(-0.13, 0.295, -0.004)]
const P_HA: Array[Vector3] = [Vector3(0.135, 0.19, 0.02), Vector3(-0.135, 0.19, 0.02)]

var style := "sword"          ## sword, shield, spear, dual, great, bow, staff
var pose := PackedVector3Array()
var vel := PackedVector3Array()
var goal := PackedVector3Array()
var stiff := 260.0
var damp := 22.0
var phase := 0.0
var clock := 0.0
var mat := ShaderMaterial.new()
var _rows := PackedVector4Array()
var _keys: Dictionary = {}
static var _books: Dictionary = {}   ## движения каждого вида оружия, одни на всех


static func create(look: Dictionary, st: String) -> HeroRig:
	var r := HeroRig.new()
	r.style = st
	r.mesh = HeroLook.build(look)
	r.mat.shader = preload("res://shaders/hero.gdshader")
	r.material_override = r.mat
	r._rows.resize(42)
	r.goal = rest(st)
	r.pose = r.goal.duplicate()
	r.vel.resize(N)
	r.clock = randf() * 10.0
	if not _books.has(st):
		r._bake()
		_books[st] = r._keys
	r._keys = _books[st]
	return r


static func _p(base: PackedVector3Array, d: Dictionary) -> PackedVector3Array:
	var p := base.duplicate()
	for k: int in d:
		p[k] = d[k]
	return p


## Спокойная стойка: оружие опущено или на плече.
static func rest(st: String) -> PackedVector3Array:
	var p := PackedVector3Array()
	p.resize(N)
	p[ROOT] = Vector3(0, -0.006, 0)
	p[FOOT_L] = P_AN[0] + Vector3(0.008, 0, 0.012)
	p[FOOT_R] = P_AN[1] + Vector3(-0.008, 0, -0.012)
	p[HAND_R] = Vector3(-0.155, 0.21, 0.045)
	p[ARMS] = Vector3(0.45, -0.15, 0)
	p[HAND_L] = Vector3(0.155, 0.21, 0.03)
	match st:
		"spear", "staff":
			p[HAND_R] = Vector3(-0.17, 0.285, 0.075)
			p[ARMS] = Vector3(-1.5, 0, 0)
		"great":
			p[HAND_R] = Vector3(-0.12, 0.31, 0.095)
			p[ARMS] = Vector3(-2.35, 0.12, 0)
		"shield":
			p[HAND_L] = Vector3(0.15, 0.25, 0.06)
			p[SHIELD] = Vector3(0, -0.6, 0)
		"bow":
			p[HAND_L] = Vector3(0.16, 0.24, 0.07)
			p[SHIELD] = Vector3(0.5, -0.3, 0)
			p[ARMS] = Vector3.ZERO
	return p


## Боевая стойка: ноги шире, корпус вперёд, оружие навстречу врагу.
static func guard(st: String) -> PackedVector3Array:
	var p := rest(st)
	p[ROOT] = Vector3(0, -0.026, 0)
	p[TURN] = Vector3.ZERO
	p[CHEST] = Vector3(0.14, -0.25, 0)
	p[HEAD] = Vector3(-0.08, 0.22, 0)
	p[FOOT_L] = Vector3(0.062, 0.045, 0.075)
	p[FOOT_R] = Vector3(-0.07, 0.045, -0.07)
	p[HAND_R] = Vector3(-0.13, 0.31, 0.12)
	p[ARMS] = Vector3(-0.85, 0.3, 0)
	p[HAND_L] = Vector3(0.12, 0.3, 0.12)
	match st:
		"shield":
			p[HAND_L] = Vector3(0.07, 0.31, 0.15)
			p[SHIELD] = Vector3(0, -1.45, 0)
			p[HAND_R] = Vector3(-0.17, 0.35, 0.05)
			p[ARMS] = Vector3(-0.75, 0.15, 0)
		"spear":
			p[CHEST] = Vector3(0.12, -0.5, 0)
			p[HEAD] = Vector3(-0.06, 0.45, 0)
			p[HAND_R] = Vector3(-0.13, 0.29, 0.02)
			p[ARMS] = Vector3(-0.1, 0.42, 0)
		"dual":
			p[ROOT] = Vector3(0, -0.04, 0)
			p[CHEST] = Vector3(0.3, -0.15, 0)
			p[HEAD] = Vector3(-0.25, 0.12, 0)
			p[HAND_R] = Vector3(-0.13, 0.3, 0.12)
			p[ARMS] = Vector3(-0.5, 0.35, 0)
			p[HAND_L] = Vector3(0.12, 0.33, 0.13)
			p[SHIELD] = Vector3(-0.9, -0.4, 0)
		"great":
			p[CHEST] = Vector3(0.12, -0.4, 0)
			p[HEAD] = Vector3(-0.06, 0.38, 0)
			p[HAND_R] = Vector3(-0.1, 0.32, 0.1)
			p[ARMS] = Vector3(-1.0, 0.25, 0)
		"bow":
			p[CHEST] = Vector3(0.02, -1.05, 0)
			p[HEAD] = Vector3(0, 0.95, 0)
			p[HAND_L] = Vector3(0.24, 0.37, 0.12)
			p[SHIELD] = Vector3(0, 1.05, 0)
			p[HAND_R] = Vector3(-0.06, 0.36, 0.12)
			p[ARMS] = Vector3.ZERO
		"staff":
			p[HAND_R] = Vector3(-0.16, 0.33, 0.11)
			p[ARMS] = Vector3(-1.25, 0.1, 0)
			p[HAND_L] = Vector3(0.13, 0.31, 0.13)
	return p


# ---------- удары: ключи [доля времени, поза] ----------
func _bake() -> void:
	var g := guard(style)
	var add := func(n: String, list: Array) -> void:
		var out: Array = [[0.0, g]]
		for k: Array in list:
			out.append([k[0], _p(g, k[1])])
		out.append([1.0, g])
		_keys[n] = out
	# сбоку: замах за спину, проход поперёк с разворотом плеч и шагом
	add.call("slash", [
		[0.26, {ROOT: Vector3(-0.01, -0.03, -0.03), CHEST: Vector3(0.02, -0.95, 0.06), HEAD: Vector3(-0.02, 0.8, 0), HAND_R: Vector3(-0.21, 0.4, -0.03), ARMS: Vector3(-0.7, -1.7, 0)}],
		[0.42, {ROOT: Vector3(0.0, -0.045, 0.06), CHEST: Vector3(0.25, 0.25, -0.05), HEAD: Vector3(-0.12, -0.2, 0), HAND_R: Vector3(-0.05, 0.33, 0.19), ARMS: Vector3(0.0, 0.1, 0), FOOT_R: Vector3(-0.07, 0.045, 0.02)}],
		[0.56, {ROOT: Vector3(0.0, -0.045, 0.07), CHEST: Vector3(0.28, 0.85, -0.05), HEAD: Vector3(-0.1, -0.6, 0), HAND_R: Vector3(0.05, 0.3, 0.16), ARMS: Vector3(0.25, 1.3, 0), FOOT_R: Vector3(-0.07, 0.045, 0.05)}]])
	# обратный ход клинка
	add.call("back", [
		[0.22, {CHEST: Vector3(0.12, 0.85, 0), HEAD: Vector3(-0.05, -0.65, 0), HAND_R: Vector3(0.05, 0.36, 0.13), ARMS: Vector3(-0.2, 1.9, 0), ROOT: Vector3(0.01, -0.035, 0)}],
		[0.42, {CHEST: Vector3(0.18, -0.2, 0), HAND_R: Vector3(-0.1, 0.36, 0.19), ARMS: Vector3(-0.1, 0.0, 0), ROOT: Vector3(0, -0.04, 0.05)}],
		[0.56, {CHEST: Vector3(0.12, -0.85, 0), HEAD: Vector3(-0.05, 0.7, 0), HAND_R: Vector3(-0.24, 0.37, 0.08), ARMS: Vector3(-0.2, -1.2, 0), ROOT: Vector3(0, -0.035, 0.06)}]])
	# сверху изо всех сил
	add.call("chop", [
		[0.32, {ROOT: Vector3(0, 0.0, -0.03), CHEST: Vector3(-0.32, -0.3, 0), HEAD: Vector3(0.15, 0.25, 0), HAND_R: Vector3(-0.1, 0.55, -0.02), ARMS: Vector3(-2.3, 0.1, 0), HAND_L: Vector3(0.08, 0.5, 0.05)}],
		[0.46, {ROOT: Vector3(0, -0.06, 0.08), CHEST: Vector3(0.6, 0.15, 0), HEAD: Vector3(-0.35, -0.1, 0), HAND_R: Vector3(-0.03, 0.27, 0.19), ARMS: Vector3(0.35, 0.05, 0), FOOT_R: Vector3(-0.075, 0.045, 0.06)}],
		[0.66, {ROOT: Vector3(0, -0.065, 0.08), CHEST: Vector3(0.64, 0.15, 0), HEAD: Vector3(-0.35, -0.1, 0), HAND_R: Vector3(-0.03, 0.25, 0.18), ARMS: Vector3(0.45, 0.05, 0), FOOT_R: Vector3(-0.075, 0.045, 0.06)}]])
	# выпад
	add.call("thrust", [
		[0.26, {ROOT: Vector3(0, -0.035, -0.045), CHEST: Vector3(0.05, -0.8, 0), HEAD: Vector3(-0.02, 0.75, 0), HAND_R: Vector3(-0.15, 0.32, -0.1), ARMS: Vector3(-0.05, 0.75, 0)}],
		[0.42, {ROOT: Vector3(0, -0.06, 0.1), CHEST: Vector3(0.38, 0.35, 0), HEAD: Vector3(-0.25, -0.25, 0), HAND_R: Vector3(-0.08, 0.35, 0.19), ARMS: Vector3(-0.3, -0.3, 0), FOOT_L: Vector3(0.062, 0.045, 0.17)}],
		[0.6, {ROOT: Vector3(0, -0.06, 0.1), CHEST: Vector3(0.38, 0.35, 0), HEAD: Vector3(-0.25, -0.25, 0), HAND_R: Vector3(-0.08, 0.35, 0.185), ARMS: Vector3(-0.3, -0.3, 0), FOOT_L: Vector3(0.062, 0.045, 0.17)}]])
	# левой рукой: второй кинжал или край щита
	add.call("left", [
		[0.24, {CHEST: Vector3(0.18, 0.6, 0), HEAD: Vector3(-0.1, -0.5, 0), HAND_L: Vector3(0.17, 0.34, 0.0), SHIELD: g[SHIELD] + Vector3(-0.2, 0.4, 0)}],
		[0.42, {ROOT: Vector3(0, -0.045, 0.09), CHEST: Vector3(0.32, -0.6, 0), HEAD: Vector3(-0.2, 0.5, 0), HAND_L: Vector3(0.06, 0.35, 0.21), SHIELD: Vector3(-0.1, -0.1, 0) if style == "dual" else Vector3(0, -1.55, 0)}],
		[0.58, {ROOT: Vector3(0, -0.045, 0.09), CHEST: Vector3(0.32, -0.7, 0), HEAD: Vector3(-0.2, 0.55, 0), HAND_L: Vector3(0.0, 0.34, 0.2), SHIELD: Vector3(0, -0.7, 0) if style == "dual" else Vector3(0, -1.55, 0)}]])
	# пинок
	add.call("kick", [
		[0.24, {ROOT: Vector3(0, -0.012, -0.03), CHEST: Vector3(0.1, -0.1, 0), FOOT_R: Vector3(-0.05, 0.16, 0.09)}],
		[0.42, {ROOT: Vector3(0, -0.015, 0.03), CHEST: Vector3(-0.3, 0.2, 0), HEAD: Vector3(0.2, 0, 0), FOOT_R: Vector3(-0.03, 0.22, 0.22)}],
		[0.58, {ROOT: Vector3(0, -0.015, 0.03), CHEST: Vector3(-0.28, 0.2, 0), HEAD: Vector3(0.2, 0, 0), FOOT_R: Vector3(-0.03, 0.2, 0.21)}]])
	# толкает обеими руками
	var both := {ROOT: Vector3(0, -0.055, 0.1), CHEST: Vector3(0.45, 0, 0), HEAD: Vector3(-0.3, 0, 0), HAND_R: Vector3(-0.06, 0.36, 0.21), ARMS: Vector3(-1.5, 0.4, 0), HAND_L: Vector3(0.06, 0.36, 0.21), SHIELD: Vector3(0, -1.5, 0), FOOT_R: Vector3(-0.07, 0.045, 0.05)}
	add.call("shove", [
		[0.24, {ROOT: Vector3(0, -0.045, -0.05), CHEST: Vector3(-0.05, 0, 0), HAND_R: Vector3(-0.09, 0.33, 0.07), ARMS: Vector3(-1.5, 0.2, 0), HAND_L: Vector3(0.09, 0.33, 0.07), SHIELD: Vector3(0, -1.5, 0)}],
		[0.4, both], [0.6, both]])
	# подножка: приседает и бьёт понизу
	add.call("trip", [
		[0.24, {ROOT: Vector3(0, -0.07, -0.02), CHEST: Vector3(0.35, 0.4, 0.1), FOOT_R: Vector3(-0.14, 0.07, -0.02), HAND_L: Vector3(0.2, 0.34, 0.03)}],
		[0.42, {ROOT: Vector3(0, -0.09, 0.0), CHEST: Vector3(0.1, -0.5, -0.2), HEAD: Vector3(0.0, 0.4, 0), FOOT_R: Vector3(0.04, 0.07, 0.21), HAND_L: Vector3(0.22, 0.38, -0.04), HAND_R: Vector3(-0.2, 0.3, -0.03)}],
		[0.6, {ROOT: Vector3(0, -0.08, 0.0), CHEST: Vector3(0.1, -0.6, -0.2), HEAD: Vector3(0.0, 0.45, 0), FOOT_R: Vector3(0.09, 0.07, 0.17), HAND_L: Vector3(0.22, 0.38, -0.04)}]])
	# лбом
	add.call("head", [
		[0.28, {ROOT: Vector3(0, -0.01, -0.05), CHEST: Vector3(-0.4, 0, 0), HEAD: Vector3(-0.45, 0, 0), HAND_R: Vector3(-0.2, 0.3, -0.02), HAND_L: Vector3(0.13, 0.36, 0.14)}],
		[0.42, {ROOT: Vector3(0, -0.03, 0.1), CHEST: Vector3(0.65, 0, 0), HEAD: Vector3(0.5, 0, 0), HAND_R: Vector3(-0.19, 0.28, -0.04), HAND_L: Vector3(0.12, 0.33, 0.14), FOOT_L: Vector3(0.062, 0.045, 0.13)}],
		[0.56, {ROOT: Vector3(0, -0.03, 0.09), CHEST: Vector3(0.55, 0, 0), HEAD: Vector3(0.3, 0, 0)}]])
	# топчет лежачего
	add.call("stomp", [
		[0.3, {ROOT: Vector3(0, 0.0, 0.01), CHEST: Vector3(-0.15, 0.1, 0), HEAD: Vector3(0.35, 0, 0), FOOT_R: Vector3(-0.04, 0.24, 0.12)}],
		[0.46, {ROOT: Vector3(0, -0.05, 0.06), CHEST: Vector3(0.4, 0, 0), HEAD: Vector3(0.15, 0, 0), FOOT_R: Vector3(-0.03, 0.06, 0.16)}],
		[0.64, {ROOT: Vector3(0, -0.05, 0.06), CHEST: Vector3(0.38, 0.1, 0), HEAD: Vector3(0.15, 0, 0), FOOT_R: Vector3(-0.03, 0.06, 0.16)}]])
	# налетает плечом
	var ram := {ROOT: Vector3(0, -0.07, 0.08), CHEST: Vector3(0.75, 0.75, 0), HEAD: Vector3(-0.4, -0.5, 0), HAND_R: Vector3(-0.12, 0.3, 0.02), HAND_L: Vector3(0.05, 0.3, 0.14), SHIELD: Vector3(0, -1.5, 0), FOOT_L: Vector3(0.06, 0.07, 0.12), FOOT_R: Vector3(-0.06, 0.09, -0.15)}
	add.call("tackle", [[0.24, {ROOT: Vector3(0, -0.07, -0.05), CHEST: Vector3(0.4, 0.4, 0)}], [0.44, ram], [0.62, ram]])
	# хватает и бросает через себя
	add.call("toss", [
		[0.24, {ROOT: Vector3(0, -0.05, 0.07), CHEST: Vector3(0.45, 0, 0), HAND_R: Vector3(-0.07, 0.32, 0.21), ARMS: Vector3(-0.4, 0.9, 0), HAND_L: Vector3(0.07, 0.32, 0.21)}],
		[0.4, {ROOT: Vector3(0, -0.085, 0.03), CHEST: Vector3(0.3, 0, 0), HAND_R: Vector3(-0.08, 0.3, 0.14), ARMS: Vector3(-1.0, 0.9, 0), HAND_L: Vector3(0.08, 0.3, 0.14)}],
		[0.58, {ROOT: Vector3(0, 0.01, -0.05), CHEST: Vector3(-0.6, 0, 0), HEAD: Vector3(-0.3, 0, 0), HAND_R: Vector3(-0.1, 0.55, -0.04), ARMS: Vector3(-2.4, 0.5, 0), HAND_L: Vector3(0.1, 0.55, -0.04)}],
		[0.72, {ROOT: Vector3(0, -0.01, -0.05), CHEST: Vector3(-0.5, 0, 0), HEAD: Vector3(-0.2, 0, 0), HAND_R: Vector3(-0.12, 0.52, -0.04), ARMS: Vector3(-2.2, 0.4, 0), HAND_L: Vector3(0.12, 0.52, -0.03)}]])
	# прыжок с ударом сверху
	add.call("leap", [
		[0.18, {ROOT: Vector3(0, -0.09, -0.03), CHEST: Vector3(0.4, 0, 0), HAND_R: Vector3(-0.2, 0.27, -0.06), HAND_L: Vector3(0.18, 0.27, -0.04)}],
		[0.4, {ROOT: Vector3(0, 0.2, 0.03), CHEST: Vector3(-0.35, -0.2, 0), HEAD: Vector3(0.2, 0.2, 0), HAND_R: Vector3(-0.1, 0.55, -0.02), ARMS: Vector3(-2.3, 0.1, 0), HAND_L: Vector3(0.14, 0.5, 0.06), FOOT_L: Vector3(0.06, 0.13, 0.08), FOOT_R: Vector3(-0.06, 0.17, -0.1)}],
		[0.56, {ROOT: Vector3(0, -0.07, 0.08), CHEST: Vector3(0.65, 0.15, 0), HEAD: Vector3(-0.35, 0, 0), HAND_R: Vector3(-0.03, 0.26, 0.19), ARMS: Vector3(0.35, 0.05, 0), FOOT_L: Vector3(0.07, 0.045, 0.12), FOOT_R: Vector3(-0.075, 0.045, -0.06)}],
		[0.74, {ROOT: Vector3(0, -0.075, 0.07), CHEST: Vector3(0.6, 0.1, 0), HEAD: Vector3(-0.3, 0, 0), HAND_R: Vector3(-0.03, 0.25, 0.18), ARMS: Vector3(0.4, 0.05, 0)}]])
	# машет зажмурившись
	add.call("flail", [
		[0.24, {ROOT: Vector3(0.01, -0.01, -0.05), CHEST: Vector3(-0.25, -0.8, 0.15), HEAD: Vector3(-0.25, 0.9, 0.2), HAND_R: Vector3(-0.23, 0.5, -0.03), ARMS: Vector3(-1.6, -1.0, 0), HAND_L: Vector3(0.22, 0.43, 0.06)}],
		[0.42, {ROOT: Vector3(0.0, -0.04, 0.07), CHEST: Vector3(0.45, 0.4, -0.2), HEAD: Vector3(-0.1, 0.4, -0.3), HAND_R: Vector3(-0.02, 0.3, 0.19), ARMS: Vector3(0.1, 0.5, 0), HAND_L: Vector3(0.23, 0.45, 0.0)}],
		[0.62, {ROOT: Vector3(0.02, -0.05, 0.08), CHEST: Vector3(0.55, 1.1, -0.25), HEAD: Vector3(0.0, -0.2, -0.3), HAND_R: Vector3(0.09, 0.25, 0.12), ARMS: Vector3(0.6, 1.6, 0), HAND_L: Vector3(0.24, 0.4, -0.06), FOOT_R: Vector3(-0.05, 0.08, 0.08)}]])
	# теряет равновесие
	add.call("stumble", [
		[0.25, {ROOT: Vector3(0.03, -0.05, 0.08), CHEST: Vector3(0.75, 0.3, 0.2), HEAD: Vector3(-0.4, 0, 0), HAND_R: Vector3(-0.26, 0.38, 0.03), HAND_L: Vector3(0.27, 0.42, 0.05), FOOT_R: Vector3(-0.04, 0.12, -0.12)}],
		[0.6, {ROOT: Vector3(-0.03, -0.06, 0.06), CHEST: Vector3(0.5, -0.3, -0.25), HEAD: Vector3(-0.3, 0, 0), HAND_R: Vector3(-0.27, 0.44, 0.0), HAND_L: Vector3(0.25, 0.32, 0.08), FOOT_R: Vector3(-0.07, 0.05, 0.13)}]])
	# раскрутка: корпус делает полный оборот
	var a := {CHEST: Vector3(0.2, -0.7, 0), HAND_R: Vector3(-0.23, 0.33, 0.06), ARMS: Vector3(0.0, -1.2, 0), ROOT: Vector3(0, -0.055, 0)}
	var b := {CHEST: Vector3(0.22, 0.4, 0), HAND_R: Vector3(-0.1, 0.33, 0.19), ARMS: Vector3(0.0, 0.2, 0), ROOT: Vector3(0, -0.055, 0), TURN: Vector3(0, TAU * 0.6, 0)}
	var c := {CHEST: Vector3(0.22, 0.7, 0), HAND_R: Vector3(0.02, 0.32, 0.17), ARMS: Vector3(0.1, 1.0, 0), ROOT: Vector3(0, -0.05, 0), TURN: Vector3(0, TAU, 0)}
	add.call("spin", [[0.24, a], [0.44, b], [0.62, c], [0.8, c]])
	_keys.spin[-1][1] = _p(g, {TURN: Vector3(0, TAU, 0)})
	# отбил удар
	add.call("parry", [
		[0.18, {ROOT: Vector3(0, -0.035, -0.02), CHEST: Vector3(0.0, 0.15, 0), HAND_R: Vector3(-0.02, 0.4, 0.17), ARMS: Vector3(-0.7, 1.25, 0), HAND_L: Vector3(0.04, 0.38, 0.18)}],
		[0.5, {ROOT: Vector3(0, -0.035, -0.03), CHEST: Vector3(-0.08, -0.3, 0), HAND_R: Vector3(-0.17, 0.44, 0.14), ARMS: Vector3(-1.1, 0.4, 0), HAND_L: Vector3(0.05, 0.4, 0.17)}]])
	# получил удар
	add.call("hurt", [
		[0.14, {ROOT: Vector3(0, -0.03, -0.07), CHEST: Vector3(-0.35, 0.35, 0.18), HEAD: Vector3(-0.35, -0.2, 0.2), HAND_R: Vector3(-0.23, 0.33, 0.04), HAND_L: Vector3(0.22, 0.36, 0.06)}],
		[0.45, {ROOT: Vector3(0, -0.045, -0.05), CHEST: Vector3(0.35, 0.1, 0.1), HEAD: Vector3(0.2, 0, 0.1)}]])
	# выстрел: тянет тетиву к щеке, отпускает
	add.call("shoot", [
		[0.12, {HAND_R: Vector3(0.12, 0.38, 0.13)}],
		[0.42, {HAND_R: Vector3(-0.09, 0.4, 0.05), CHEST: Vector3(-0.04, -1.2, 0), HEAD: Vector3(0.02, 1.1, 0.05), SHIELD: Vector3(0, 1.2, 0)}],
		[0.56, {HAND_R: Vector3(-0.1, 0.4, 0.045), CHEST: Vector3(-0.04, -1.22, 0), HEAD: Vector3(0.02, 1.12, 0.05), SHIELD: Vector3(0, 1.22, 0)}],
		[0.62, {HAND_R: Vector3(-0.2, 0.41, 0.0), CHEST: Vector3(0.0, -1.2, 0), HEAD: Vector3(0.02, 1.1, 0), SHIELD: Vector3(0.15, 1.2, 0)}]])
	# волшба: посох вверх, свободная рука вперёд
	add.call("cast", [
		[0.34, {ROOT: Vector3(0, 0.0, -0.02), CHEST: Vector3(-0.3, -0.3, 0), HEAD: Vector3(-0.2, 0.2, 0), HAND_R: Vector3(-0.15, 0.55, 0.06), ARMS: Vector3(-1.5, 0, 0), HAND_L: Vector3(0.16, 0.5, 0.09)}],
		[0.5, {ROOT: Vector3(0, -0.04, 0.06), CHEST: Vector3(0.35, 0.1, 0), HEAD: Vector3(-0.25, 0, 0), HAND_R: Vector3(-0.1, 0.38, 0.19), ARMS: Vector3(-0.35, 0.05, 0), HAND_L: Vector3(0.12, 0.37, 0.2)}],
		[0.72, {ROOT: Vector3(0, -0.04, 0.06), CHEST: Vector3(0.32, 0.1, 0), HEAD: Vector3(-0.22, 0, 0), HAND_R: Vector3(-0.1, 0.38, 0.19), ARMS: Vector3(-0.4, 0.05, 0), HAND_L: Vector3(0.12, 0.37, 0.2)}]])
	# радость
	add.call("cheer", [
		[0.2, {ROOT: Vector3(0, -0.05, 0), CHEST: Vector3(0.2, 0, 0)}],
		[0.4, {ROOT: Vector3(0, 0.09, 0), CHEST: Vector3(-0.2, 0, 0), HEAD: Vector3(-0.3, 0, 0), HAND_R: Vector3(-0.15, 0.57, 0.03), ARMS: Vector3(-1.5, 0, 0), HAND_L: Vector3(0.16, 0.57, 0.03), FOOT_L: Vector3(0.07, 0.13, 0.02), FOOT_R: Vector3(-0.07, 0.13, -0.02)}],
		[0.62, {ROOT: Vector3(0, -0.03, 0), CHEST: Vector3(-0.1, 0, 0), HEAD: Vector3(-0.2, 0, 0), HAND_R: Vector3(-0.15, 0.56, 0.03), ARMS: Vector3(-1.5, 0, 0), HAND_L: Vector3(0.16, 0.5, 0.05)}]])


func has_clip(n: String) -> bool:
	return _keys.has(n)


## Поза удара в доле времени k. Начало плавное, сам удар с разгоном.
func clip(n: String, k: float) -> PackedVector3Array:
	var keys: Array = _keys[n]
	var i := 1
	while i < keys.size() - 1 and k > float(keys[i][0]):
		i += 1
	var a: Array = keys[i - 1]
	var b: Array = keys[i]
	var t := clampf((k - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var out := PackedVector3Array()
	out.resize(N)
	var pa: PackedVector3Array = a[1]
	var pb: PackedVector3Array = b[1]
	for q in N:
		out[q] = pa[q].lerp(pb[q], t)
	return out


## Шаг и бег поверх позы. amp 0 стоит, 1 бежит. side: шаг вбок относительно взгляда.
func gait(p: PackedVector3Array, amp: float, ready: bool, side := 0.0) -> void:
	if amp < 0.02:
		var br := sin(clock * 2.1)
		p[CHEST] += Vector3(0.012 * br, 0, 0)
		p[ROOT] += Vector3(0.003 * sin(clock * 0.7), 0.0025 * br, 0)
		p[HEAD] += Vector3(0.015 * sin(clock * 1.3), 0.05 * sin(clock * 0.43), 0)
		p[HAND_R] += Vector3(0, 0.003 * br, 0)
		p[HAND_L] += Vector3(0, 0.003 * br, 0)
		return
	var s := sin(phase)
	var c := cos(phase)
	var len := 0.05 + 0.105 * amp
	var up := 0.03 + 0.06 * amp
	var fwd := 1.0 - absf(side)
	p[FOOT_L] = Vector3(0.05 + side * s * len, 0.045 + maxf(0.0, c) * up, s * len * fwd - 0.01)
	p[FOOT_R] = Vector3(-0.05 - side * s * len, 0.045 + maxf(0.0, -c) * up, -s * len * fwd - 0.01)
	p[ROOT] += Vector3(0.006 * c, absf(c) * 0.03 * amp - 0.012, 0)
	p[PELV] += Vector3(0, -0.16 * s * amp, 0.05 * c)
	p[CHEST] += Vector3(0.24 * amp, 0.24 * s * amp, 0)
	p[HEAD] += Vector3(-0.16 * amp, -0.1 * s * amp, 0)
	p[CAPE] += Vector3(0.75 * amp + 0.1 * sin(phase * 2.0), 0, 0)
	if not ready:
		p[HAND_R] += Vector3(0.01, 0.03 * amp, -s * 0.09 * amp + 0.02)
		p[HAND_L] += Vector3(-0.02, 0.05 * amp, s * 0.09 * amp + 0.02)


## Мягко тянет тело к goal и пересчитывает кости.
func settle(dt: float) -> void:
	clock += dt
	var left := minf(dt, 0.05)
	while left > 0.0:
		var h := minf(left, 0.009)
		left -= h
		for i in N:
			vel[i] += ((goal[i] - pose[i]) * stiff * (0.25 if i == CAPE else 1.0) - vel[i] * damp * (0.35 if i == CAPE else 1.0)) * h
			pose[i] += vel[i] * h
	apply()


func snap() -> void:
	pose = goal.duplicate()
	vel.fill(Vector3.ZERO)
	apply()


static func _rot(e: Vector3) -> Basis:
	return Basis.from_euler(e, EULER_ORDER_YXZ)


static func _at(b: Basis, pivot: Vector3) -> Transform3D:
	return Transform3D(b, pivot - b * pivot)


static func _limb(s: Vector3, t: Vector3, a: Vector3, m: Vector3, z: Vector3, pole: Vector3) -> Array[Transform3D]:
	## Плечо в s, цель t; a, m, z: плечо, локоть и кисть в исходной модели.
	var l1 := a.distance_to(m)
	var l2 := m.distance_to(z)
	var d := t - s
	var L := clampf(d.length(), absf(l1 - l2) + 0.004, l1 + l2 - 0.0015)
	var dir := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var x := (l1 * l1 - l2 * l2 + L * L) / (2.0 * L)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var side := (pole - dir * pole.dot(dir))
	side = side.normalized() if side.length() > 0.001 else Vector3.BACK
	var e := s + dir * x + side * h
	var w := s + dir * L
	var b1 := Basis(Quaternion((m - a).normalized(), (e - s).normalized()))
	var b2 := Basis(Quaternion((z - m).normalized(), (w - e).normalized()))
	return [Transform3D(b1, s - b1 * a), Transform3D(b2, e - b2 * m)]


func apply() -> void:
	var p := pose
	var root := Transform3D(_rot(p[TURN]), p[ROOT])
	var pelv := root * _at(_rot(p[PELV]), P_HIP)
	var chest := root * _at(_rot(p[CHEST]), P_CHEST)
	var head := chest * _at(_rot(p[HEAD]), P_HEAD)
	var cape := chest * _at(_rot(p[CAPE] + Vector3(-p[CHEST].x * 0.6, 0, 0)), P_CAPE)
	_bone(0, chest)
	_bone(1, pelv)
	_bone(10, head)
	_bone(11, cape)
	var fw := root.basis.z
	var base := Transform3D(Basis(Vector3.UP, p[TURN].y), Vector3(p[ROOT].x, 0, p[ROOT].z)) if absf(p[TURN].x) + absf(p[TURN].z) < 0.3 else root
	for i in 2:
		var foot := base * (p[FOOT_L + i] - Vector3(p[ROOT].x, 0, p[ROOT].z) * 0.75) if base != root else root * p[FOOT_L + i]
		var leg := _limb(pelv * P_TH[i], foot, P_TH[i], P_SH[i], P_AN[i], fw + root.basis.x * (0.22 if i == 0 else -0.22))
		_bone(2 + i * 2, leg[0])
		_bone(3 + i * 2, leg[1])
	var wr := chest.basis * _rot(p[ARMS])
	var hr := chest * p[HAND_R]
	var arm := _limb(chest * P_UA[1], hr, P_UA[1], P_FA[1], P_HA[1], chest.basis * Vector3(-0.75, -0.8, -0.5))
	var got := arm[1] * P_HA[1]
	_bone(8, arm[0])
	_bone(9, arm[1])
	_bone(12, Transform3D(wr, got - wr * P_HA[1]))
	var hl := chest * p[HAND_L]
	var wl := chest.basis * _rot(p[SHIELD])
	if style == "spear" or style == "great":
		# левая держится за древко там, где до него дотягивается
		var to := chest * P_UA[0]
		var along := clampf((to - got).dot(wr.z), 0.06, 0.22 if style == "spear" else 0.1) if style == "spear" else -0.055
		if p[HAND_L].x < 0.2:
			hl = got + wr.z * along
			wl = wr
	var arm_l := _limb(chest * P_UA[0], hl, P_UA[0], P_FA[0], P_HA[0], chest.basis * Vector3(0.75, -0.8, -0.5))
	var got_l := arm_l[1] * P_HA[0]
	_bone(6, arm_l[0])
	_bone(7, arm_l[1])
	_bone(13, Transform3D(wl, got_l - wl * P_HA[0]))
	mat.set_shader_parameter("bones", _rows)


func _bone(i: int, t: Transform3D) -> void:
	var b := t.basis
	_rows[i * 3] = Vector4(b.x.x, b.y.x, b.z.x, t.origin.x)
	_rows[i * 3 + 1] = Vector4(b.x.y, b.y.y, b.z.y, t.origin.y)
	_rows[i * 3 + 2] = Vector4(b.x.z, b.y.z, b.z.z, t.origin.z)
