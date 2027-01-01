class_name Gait
extends RefCounted
## Походка одного тела: шаг, трусца, рывок, шаг вбок и спиной, наклон при разгоне, занос, взгляд и привычки стоя.
## Стопа на земле едет назад ровно со скоростью тела, поэтому ноги не скользят. Числа в assets/content/gait.json.

static var MODES: Array = Content.gait.modes
static var HABITS: Dictionary = Content.gait.habits
static var REST: Dictionary = Content.gait.rest

var size := 1.0
var long := 1.0
var _with: Dictionary = {}         ## сумма манер этого человека
var _was := Vector2.ZERO
var _acc := Vector2.ZERO           ## разгон в осях тела, сглаженный
var _yaw := 0.0                    ## куда повёрнута голова
var _seed := 0


static func of(names: Array[String], seed_value: int, size_ := 1.0) -> Gait:
	var g := Gait.new()
	g.size = size_
	g._seed = seed_value
	for n in names:
		for k: String in Content.gait.manners[n]:
			g._with[k] = float(g._with.get(k, 0.0)) + float(Content.gait.manners[n][k])
	g.long += g.trait_("long")
	return g


func trait_(k: String) -> float:
	return _with.get(k, 0.0)


static func _mode(s: float) -> Dictionary:
	var i := 1
	while i < MODES.size() - 1 and s > float(MODES[i][0]):
		i += 1
	var k := clampf(inverse_lerp(MODES[i - 1][0], MODES[i][0], s), 0.0, 1.0)
	var out := {}
	for n: String in MODES[i][1]:
		out[n] = lerpf(MODES[i - 1][1][n], MODES[i][1][n], k)
	return out


## Двигает позу p. v: скорость тела по земле, phase: шаги, ready: руки заняты боевой стойкой.
func move(r: HeroRig, p: PackedVector3Array, v: Vector2, face: float, phase: float, ready: bool, dt: float) -> void:
	if dt > 0.0:
		_acc = _acc.lerp(Stride.local((v - _was) / dt, face).limit_length(14.0), 1.0 - exp(-dt * 9.0))
		_was = v
	var s := v.length()
	if s < 0.04:
		_breathe(r, p)
		return
	var way := Stride.local(v, face) / s
	var m := _mode(s / size)
	var step := Stride.length(s, way, size, long) / size
	var rate := PI * s / (step * size)
	r.stiff = lerpf(300.0, 1000.0, minf(s / size / 1.6, 1.0))   # быстрым ногам нужны тугие пружины
	r.damp = sqrt(r.stiff) * 1.55
	phase += rate * r.damp / r.stiff   # пружина запаздывает ровно на столько
	var k := minf(s / size / 0.3, 1.0)
	var f: float = m.stance
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var at := _foot(fposmod(phase / TAU + 0.5 * i, 1.0), f, m)
		var x := side * (float(m.wide) + trait_("wide"))
		var foot := Vector3(x + way.x * at.x * step * f, 0.045 + at.y, way.y * at.x * step * f - 0.006)
		p[HeroRig.FOOT_L + i] = p[HeroRig.FOOT_L + i].lerp(foot, k)
	var c := cos(phase)
	var mid := cos(phase - PI * f)
	var sway := (1.0 + trait_("sway")) * k
	p[HeroRig.ROOT] += Vector3(float(m.sway) * mid * sway, float(m.bounce) * cos(2.0 * (phase - PI * f)) * (1.0 + trait_("bounce")) * k - float(m.low) - trait_("low"), 0)
	p[HeroRig.PELV] += Vector3(0, -float(m.twist) * c * way.y * k, float(m.roll) * mid * sway)
	var twist := float(m.twist) * (1.0 + trait_("twist")) * c * k * (0.35 if ready else 1.0)
	var lean := (float(m.lean) + trait_("lean")) * (0.4 if ready else 1.0)
	p[HeroRig.CHEST] += Vector3(lean * way.y, twist * way.y, -float(m.roll) * 0.6 * mid * sway - lean * 0.5 * way.x)
	p[HeroRig.HEAD] += Vector3(-lean * 0.75 * way.y, -twist * 0.8 * way.y, 0)
	p[HeroRig.CAPE].x += float(m.cape) + 0.1 * sin(phase * 2.0)
	if not ready:
		var arms := maxf(0.0, 1.0 + trait_("arms")) * float(m.arms) * k
		p[HeroRig.HAND_R] += Vector3(0.1 * float(m.raise), float(m.raise), c * arms + 0.3 * float(m.raise))
		p[HeroRig.HAND_L] += Vector3(-0.1 * float(m.raise), float(m.raise), -c * arms + 0.3 * float(m.raise))
	_weigh(p, s)


## Путь стопы за полный круг u. x: от 1 впереди до -1 сзади, y: высота. Первая доля круга на земле.
static func _foot(u: float, f: float, m: Dictionary) -> Vector2:
	if u < f:
		var t := u / f
		return Vector2(1.0 - 2.0 * t, 0.022 * smoothstep(0.65, 1.0, t))
	var t := (u - f) / (1.0 - f)
	return Vector2(-cos(PI * t), float(m.lift) * sin(PI * pow(t, 0.72)) + 0.022 * (1.0 - t))


## Вес: при разгоне подаётся вперёд, при торможении откидывается и упирается ногой, на повороте кренится внутрь.
func _weigh(p: PackedVector3Array, s: float) -> void:
	var lean := float(Stride.F.lean)
	p[HeroRig.CHEST] += Vector3(clampf(_acc.y * lean, -0.5, 0.3), 0, clampf(-_acc.x * lean * 0.7, -0.3, 0.3))
	p[HeroRig.PELV].z += clampf(-_acc.x * lean * 0.5, -0.25, 0.25)
	if skids(s):
		p[HeroRig.ROOT] += Vector3(0, -0.035, -0.045)
		p[HeroRig.FOOT_L] = Vector3(0.05, 0.05, 0.13)
		p[HeroRig.FOOT_R] = Vector3(-0.07, 0.05, -0.02)
		p[HeroRig.HAND_L] += Vector3(0.1, 0.09, -0.03)


## Тормозит юзом: подошвы пашут землю.
func skids(s: float) -> bool:
	return s > 0.7 and _acc.y < -float(Stride.F.skid)


func _breathe(r: HeroRig, p: PackedVector3Array) -> void:
	var br := sin(r.clock * 2.1)
	p[HeroRig.CHEST] += Vector3(0.012 * br + trait_("lean") * 0.5, 0, 0)
	p[HeroRig.ROOT] += Vector3(0.003 * sin(r.clock * 0.7), 0.0025 * br - trait_("low") * 0.6, 0)
	p[HeroRig.HEAD] += Vector3(0.015 * sin(r.clock * 1.3) - trait_("lean") * 0.4, 0.05 * sin(r.clock * 0.43), 0)
	p[HeroRig.HAND_R].y += 0.003 * br
	p[HeroRig.HAND_L].y += 0.003 * br


## Стоит без дела: у каждого свои мелкие привычки, раз в несколько секунд одна из них.
func fidget(r: HeroRig, p: PackedVector3Array) -> void:
	var t := r.clock / float(REST.every) + _seed * 0.37
	var n := hash(Vector2i(floori(t), _seed))
	if (n % 100) / 100.0 > float(REST.often):
		return
	var h: Dictionary = HABITS.values()[(n / 100) % HABITS.size()]
	var at := fposmod(t, 1.0) * float(REST.every)
	var bare := String(r.look.get("off", "")) == "" and r.style != "bow"
	if at < float(h.time) and not (h.has("free") and not (bare and r.style in ["spear", "staff", "fists"]) or h.has("armed") and not (bare and r.look.weapon != "")):
		hold(p, HABITS.find_key(h), at)


## Привычка what в секунду at от начала.
func hold(p: PackedVector3Array, what: String, at: float) -> void:
	var h: Dictionary = HABITS[what]
	var k := smoothstep(0.0, 0.3, at) * smoothstep(float(h.time), float(h.time) - 0.35, at)
	for part: String in h.pose:
		var i := HeroRig.PARTS.find(part)
		p[i] = p[i].lerp(Vector3(h.pose[part][0], h.pose[part][1], h.pose[part][2]), k)
	p[HeroRig.PARTS.find(h.wave[0])][int(h.wave[1])] += float(h.wave[2]) * sin(at * float(h.wave[3])) * k


## Голова ведёт взгляд за целью. yaw: на сколько она в стороне от груди. Дальше плеча поворачивается и корпус.
func look(p: PackedVector3Array, yaw: float, dt: float) -> void:
	_yaw = lerpf(_yaw, clampf(yaw, -2.0, 2.0), 1.0 - exp(-dt * 7.0))
	p[HeroRig.HEAD].y += clampf(_yaw, -1.15, 1.15)
	p[HeroRig.CHEST].y += _yaw - clampf(_yaw, -1.15, 1.15) + clampf(_yaw, -1.15, 1.15) * 0.2
