class_name HeroRig
extends MeshInstance3D
## Тело героя: поза задаётся кистями, стопами и поворотами корпуса, локти и колени находятся сами.
## Между позами тело переходит на пружинах, поэтому движения мягкие и с отдачей.

enum { ROOT, TURN, PELV, CHEST, HEAD, FOOT_L, FOOT_R, HAND_R, ARMS, HAND_L, SHIELD, CAPE, DRAW, N }
const PARTS: Array[String] = ["root", "turn", "pelvis", "chest", "head", "foot_l", "foot_r", "hand_r", "weapon", "hand_l", "shield", "cape", "draw"]   ## draw у лука: x рука тянет тетиву, y стрела в руке, z держит её как нож. У двуручного: x руки перехватили клинок, z левая ушла вперёд по клинку
const P_STRING := Vector3(0.135, 0.19, 0.0)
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

var style := ""               ## стойка оружия, что в руках: shield, spear, dual, great, bow, staff, fists
var look: Dictionary = {}     ## из чего собран: лицо, одежда, оружие
var pose := PackedVector3Array()
var vel := PackedVector3Array()
var goal := PackedVector3Array()
var stiff := 260.0
var damp := 22.0
var phase := 0.0
var clock := 0.0
var mat := ShaderMaterial.new()
var length := 0.0             ## длина клинка от кисти
var gone := 0                 ## отрубленные кости, по биту на кость
var _rows := PackedVector4Array()
var _keys: Dictionary = {}
static var _books: Dictionary = {}   ## движения каждого вида оружия, одни на всех


static func create(look: Dictionary, st: String) -> HeroRig:
	var r := HeroRig.new()
	r.mat.shader = preload("res://shaders/hero.gdshader")
	r.material_override = r.mat
	r._rows.resize(48)
	r.look = look
	r.hold(String(look.weapon), st)
	r.goal = rest(st)
	r.pose = r.goal.duplicate()
	r.vel.resize(N)
	r.clock = randf() * 10.0
	return r


## Берёт в руки другое оружие: меняются и сетка, и стойка. Пусто: голые руки.
func hold(weapon: String, st: String) -> void:
	look = look.duplicate()
	look.weapon = weapon
	mesh = HeroLook.build(look)
	length = HeroLook.reach(look)
	style = st
	if not _books.has(st):
		_books[st] = _bake(st)
	_keys = _books[st]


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
		"fists":
			p[CHEST] = Vector3(0.16, -0.3, 0)
			p[HAND_R] = Vector3(-0.09, 0.37, 0.1)
			p[ARMS] = Vector3(-0.6, 0.2, 0)
			p[HAND_L] = Vector3(0.09, 0.37, 0.15)
		"staff":
			p[HAND_R] = Vector3(-0.16, 0.33, 0.11)
			p[ARMS] = Vector3(-1.25, 0.1, 0)
			p[HAND_L] = Vector3(0.13, 0.31, 0.13)
	return p


# ---------- движения из assets/content/clips.json ----------
## Ключ: [такт, части тела, отличные от боевой стойки]. Такты 0..1 замах, 1 само попадание, 1..2 возврат,
## поэтому клинок приходит к цели ровно тогда, когда удар считается, как бы ни менялась его длительность.
static func _bake(st: String) -> Dictionary:
	var g := guard(st)
	var book := {}
	for n: String in Content.clips:
		var out: Array = []
		for k: Array in Content.clips[n]:
			var p := g.duplicate()
			for part: String in k[1]:
				var v: Array = k[1][part]
				var i := PARTS.find(part)
				for axis in 3:
					if v[axis] != null:   # null: как в стойке этого оружия
						p[i][axis] = v[axis]
			out.append([float(k[0]), p])
		if out[0][0] > 0.0:
			out.push_front([0.0, g])
		if out[-1][0] < 2.0:
			out.append([2.0, g])
		book[n] = out
	return book


func has_clip(n: String) -> bool:
	return _keys.has(n)


## Поза движения в такте beat. К попаданию тело разгоняется, после него гаснет по инерции.
func clip(n: String, beat: float) -> PackedVector3Array:
	var keys: Array = _keys[n]
	var i := 1
	while i < keys.size() - 1 and beat > float(keys[i][0]):
		i += 1
	var a: Array = keys[i - 1]
	var b: Array = keys[i]
	var t := clampf((beat - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
	if is_equal_approx(b[0], 1.0):
		t = t * t
	elif is_equal_approx(a[0], 1.0):
		t = 1.0 - (1.0 - t) * (1.0 - t)
	else:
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
	var slide := Vector3(0, 0, p[DRAW].x) if style == "great" else Vector3.ZERO
	_bone(12, Transform3D(wr, got - wr * (P_HA[1] + slide)))
	var hl := chest * p[HAND_L]
	var wl := chest.basis * _rot(p[SHIELD])
	if style == "spear" or style == "great":
		# левая держится за древко там, где до него дотягивается
		var to := chest * P_UA[0]
		var along := clampf((to - got).dot(wr.z), 0.06, 0.22) if style == "spear" else p[DRAW].z - 0.055
		if p[HAND_L].x < 0.2:
			hl = got + wr.z * along
			wl = wr
	var arm_l := _limb(chest * P_UA[0], hl, P_UA[0], P_FA[0], P_HA[0], chest.basis * Vector3(0.75, -0.8, -0.5))
	var got_l := arm_l[1] * P_HA[0]
	_bone(6, arm_l[0])
	_bone(7, arm_l[1])
	_bone(13, Transform3D(wl, got_l - wl * P_HA[0]))
	if style == "bow":
		_bone(14, Transform3D(wl, got - wl * P_STRING) if p[DRAW].x > 0.5 else Transform3D(wl, got_l - wl * P_HA[0]))
		var aim := wr if p[DRAW].z > 0.5 else Basis.looking_at(got_l - got, chest.basis.y, true) if p[DRAW].y > 0.5 else Basis.from_scale(Vector3.ONE * 0.001)
		_bone(15, Transform3D(aim, got - aim * P_STRING))
	mat.set_shader_parameter("bones", _rows)
	mat.set_shader_parameter("gone", gone)


## Где сейчас клинок: у кисти и остриё, в координатах мира.
func blade() -> Array[Vector3]:
	var a := _rows[36]
	var b := _rows[37]
	var c := _rows[38]
	var at := func(p: Vector3) -> Vector3:
		var v := Vector4(p.x, p.y, p.z, 1.0)
		return transform * Vector3(a.dot(v), b.dot(v), c.dot(v))
	return [at.call(P_HA[1]), at.call(P_HA[1] + Vector3(0, 0, length))]


## Часть тела отрублена: место -> [кости, которых больше нет, сустав].
const LIMBS := {"head": [[10], P_HEAD], "arm_r": [[9, 12], P_FA[1]], "arm_l": [[7, 13], P_FA[0]], "leg_r": [[5], P_SH[1]], "leg_l": [[3], P_SH[0]]}


static func bits(zone: String) -> int:
	return LIMBS[zone][0].reduce(func(a: int, i: int) -> int: return a | 1 << i, 0)


## Краска для отлетевшей части: та же поза, но от тела остались только эти кости.
func keep_only(which: int) -> ShaderMaterial:
	var m := mat.duplicate() as ShaderMaterial
	var rows := _rows.duplicate()
	for i in 16:
		if not which >> i & 1:
			for k in 3:
				rows[i * 3 + k] = Vector4(0, 0, 0, -50.0 if k == 1 else 0.0)
	m.set_shader_parameter("bones", rows)
	m.set_shader_parameter("gone", 0)
	return m


func _bone(i: int, t: Transform3D) -> void:
	if gone >> i & 1:   # от отрубленного остаётся красный обрубок у сустава
		for zone: String in LIMBS:
			if i == LIMBS[zone][0][0]:
				t = t * Transform3D(Basis.from_scale(Vector3.ONE * 0.3), (LIMBS[zone][1] as Vector3) * 0.7)
			elif i in LIMBS[zone][0]:
				t.basis = Basis.from_scale(Vector3.ONE * 0.001)
	var b := t.basis
	_rows[i * 3] = Vector4(b.x.x, b.y.x, b.z.x, t.origin.x)
	_rows[i * 3 + 1] = Vector4(b.x.y, b.y.y, b.z.y, t.origin.y)
	_rows[i * 3 + 2] = Vector4(b.x.z, b.y.z, b.z.z, t.origin.z)
