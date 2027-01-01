class_name Posture
extends RefCounted
## Осанка и позы бойца по его состоянию: дух, раны, падение, лежит. Только вид, расчёт ничего об этом не знает.


## Каким движением показать дело бойца: защита выше или ниже, смотря откуда удар.
static func clip_of(b: Body) -> String:
	match b.act:
		"parry":
			if b.aim in ["head", "neck"]:
				return "parry_high"
			return "parry_low" if b.aim in Flesh.LEGS else "parry"
		"work":
			return "chop"
		"absorb":
			return "absorb" if Flesh.shielded(b) else "yield"
	return String(Duel.MOVES.get(b.act, {}).get("clip", b.act))


## Раны видно по телу: хромает на раненую ногу, рука висит, корпус скрючен, обрубок зажат ладонью.
static func ailing(b: Body, g: PackedVector3Array, near: bool, clock: float) -> void:
	for side: Array in [["leg_l", 0.0, 1.0], ["leg_r", PI, -1.0]]:
		var k := Flesh.bad(b, side[0])
		if k > 0.25:
			var on := maxf(0.0, sin(b.walk + float(side[1]))) * minf(b.amp * 2.0, 1.0)   # миг, когда тело стоит на больной ноге
			g[HeroRig.ROOT].y -= k * (0.012 + 0.04 * on)
			g[HeroRig.CHEST] += Vector3(0.1, 0.0, -0.2 * float(side[2]) * on) * k
	var belly := Flesh.bad(b, "torso")
	if belly > 0.4:
		g[HeroRig.CHEST].x += 0.24 * belly + 0.03 * sin(clock * 4.0)
		if not near and b.style != "bow":
			g[HeroRig.HAND_L] = Vector3(0.04, 0.27, 0.1)
	var arm := Flesh.bad(b, "arm_r")
	if arm > 0.4:
		g[HeroRig.HAND_R] += Vector3(-0.01, -0.07, -0.03) * arm
		g[HeroRig.ARMS].x += 0.5 * arm
	if "arm_r" in b.lost:
		g[HeroRig.HAND_L] = Vector3(-0.09, 0.3, 0.09)
	elif "arm_l" in b.lost:
		g[HeroRig.HAND_R] = Vector3(0.08, 0.3, 0.1)


## Осанка по духу: испуганный сжался и дрожит, храбрый расправил плечи, разъярённый подался вперёд.
static func bearing(b: Body, g: PackedVector3Array, clock: float) -> void:
	match b.spirit:
		"fear", "panic":
			var shake := Vector3(sin(clock * 47.0 + b.id), cos(clock * 53.0), 0) * (0.007 if b.spirit == "fear" else 0.012)
			g[HeroRig.ROOT].y -= 0.025
			g[HeroRig.CHEST].x += 0.2
			g[HeroRig.HEAD] += Vector3(-0.12, 0.25 * sin(clock * 3.1 + b.id), 0)
			g[HeroRig.HAND_R] += shake
			g[HeroRig.HAND_L] += Vector3(-0.02, 0.04, -0.02) - shake
		"brave":
			g[HeroRig.CHEST].x -= 0.14
			g[HeroRig.HEAD].x -= 0.04
			g[HeroRig.HAND_R].y += 0.02
		"rage":
			g[HeroRig.CHEST].x += 0.16 + 0.05 * sin(clock * 9.0)
			g[HeroRig.HEAD].x -= 0.1


## Держит врага перед собой: рука поперёк его шеи, оружие наготове сбоку.
static func gripping(g: PackedVector3Array, clock: float) -> void:
	g[HeroRig.ROOT].y -= 0.02
	g[HeroRig.CHEST] = Vector3(-0.12, 0.25 + 0.05 * sin(clock * 8.0), 0)
	g[HeroRig.HAND_L] = Vector3(0.0, 0.41, 0.19)
	g[HeroRig.SHIELD] = Vector3(0, -1.5, 0)


## Схваченный запрокинут и цепляется за чужую руку.
static func gripped(g: PackedVector3Array, clock: float) -> void:
	var kick := sin(clock * 11.0)
	g[HeroRig.CHEST] = Vector3(-0.35 + 0.06 * kick, 0.1 * kick, 0.12 * kick)
	g[HeroRig.HEAD] = Vector3(-0.4, 0.2 * kick, 0)
	g[HeroRig.HAND_L] = Vector3(0.06, 0.43, 0.07)
	g[HeroRig.HAND_R] = Vector3(-0.2, 0.3 + 0.03 * kick, 0.05)
	g[HeroRig.FOOT_L] = Vector3(0.05, 0.05 + maxf(0.0, kick) * 0.06, 0.05)
	g[HeroRig.FOOT_R] = Vector3(-0.05, 0.05 + maxf(0.0, -kick) * 0.06, 0.05)


## Сцепились: кто давит, нависает, кого пересиливают, прогибается назад. При захвате левая рука лежит на чужой кисти.
static func locked(b: Body, r: HeroRig, his: HeroRig, clock: float) -> PackedVector3Array:
	var g := HeroRig.guard(r.style)
	var p := clampf(b.grip_p, -1.0, 1.0)
	var shake := Vector3(sin(clock * 41.0 + b.id), cos(clock * 37.0 + b.id), 0) * 0.006
	g[HeroRig.ROOT] = Vector3(0, -0.055 - 0.03 * maxf(0.0, -p), 0.03 * p)
	g[HeroRig.PELV] = Vector3(0, -0.15, 0)
	g[HeroRig.CHEST] = Vector3(0.24 + 0.3 * p, -0.15, 0.05 * sin(clock * 5.0 + b.id))
	g[HeroRig.HEAD] = Vector3(-0.15 - 0.15 * p, 0.1, 0)
	g[HeroRig.FOOT_L] = Vector3(0.07, 0.045, 0.11)
	g[HeroRig.FOOT_R] = Vector3(-0.08, 0.045, -0.15)
	match b.act:
		"bind":
			g[HeroRig.HAND_R] = Vector3(-0.05, 0.4 - 0.02 * p, 0.15 + 0.04 * p) + shake
			g[HeroRig.ARMS] = Vector3(-0.95, 0.75, 0)
			if b.off == "" and b.style != "dual":   # вторая рука помогает давить
				g[HeroRig.HAND_L] = Vector3(0.03, 0.4, 0.17) + shake
		"grip":
			g[HeroRig.HAND_L] = _reach(g, r, his.blade()[0]) + shake
			g[HeroRig.HAND_R] = Vector3(-0.2, 0.36, -0.02)
			g[HeroRig.CHEST].y = -0.45
		"pinned":   # руку с оружием тянут на себя, он упирается
			g[HeroRig.HAND_R] = Vector3(-0.1, 0.42, 0.19) + shake
			g[HeroRig.ARMS] = Vector3(-1.5, -0.5, 0)
			g[HeroRig.CHEST].y = 0.35
			g[HeroRig.HAND_L] = Vector3(0.12, 0.34, 0.19) + shake
	r.stiff = 700.0
	r.damp = 40.0
	return g


## Точка мира в осях корпуса: так кисти задают в позе.
static func _reach(g: PackedVector3Array, r: HeroRig, at: Vector3) -> Vector3:
	var chest := Transform3D(Basis(), g[HeroRig.ROOT]) * HeroRig._at(HeroRig._rot(g[HeroRig.CHEST]), HeroRig.P_CHEST)
	return chest.affine_inverse() * (r.transform.affine_inverse() * at)


## Бежит с тяжёлым оружием: оно волочится сзади и чертит землю остриём.
static func hauling(g: PackedVector3Array, b: Body, clock: float) -> void:
	g[HeroRig.HAND_R] = Vector3(-0.19, 0.24, -0.06)
	g[HeroRig.ARMS] = Vector3(0.33 + 0.03 * sin(b.walk), PI - 0.35 + 0.05 * sin(clock * 9.0), 0)
	g[HeroRig.CHEST] += Vector3(0.14, 0.3, 0)
	g[HeroRig.HAND_L] = Vector3(0.2, 0.3, 0.1)


## Лезет через край острова: снизу вдоль обрыва, руки перехватывают по очереди, потом шаг на землю.
static func climbing(b: Body, r: HeroRig) -> Transform3D:
	var k := clampf(1.0 - b.climb / float(SortieFoe.K.climb), 0.0, 1.0)
	var out := -b.dir()
	var top := b.v3()
	var low := top + Vector3(out.x, 0, out.y) * 0.85
	var up := minf(k / 0.7, 1.0)
	var reach := sin(up * 14.0) * 0.12
	var g := HeroRig.rest(r.style)
	if k < 0.7:
		g[HeroRig.HAND_R] = Vector3(-0.13, 0.55 + reach, 0.2)
		g[HeroRig.HAND_L] = Vector3(0.13, 0.55 - reach, 0.2)
		g[HeroRig.FOOT_R] = Vector3(-0.08, 0.12 - reach * 0.8, 0.12)
		g[HeroRig.FOOT_L] = Vector3(0.08, 0.12 + reach * 0.8, 0.12)
	else:   # перевалился: корпус вперёд, нога на земле
		g[HeroRig.ROOT] = Vector3(0, -0.08, 0)
		g[HeroRig.CHEST] = Vector3(0.6, 0, 0)
		g[HeroRig.FOOT_L] = Vector3(0.06, 0.05, 0.15)
	r.goal = g
	var at := low + Vector3(0, -2.0 * (1.0 - up), 0)
	return Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), at.lerp(top, smoothstep(0.7, 1.0, k)))


static func spin(xf: Transform3D, a: float, h := 0.26) -> Transform3D:
	var pivot := Vector3(0, h, 0)
	var rot := Basis(Vector3.RIGHT, a)
	return xf * Transform3D(rot, pivot - rot * pivot)


static func lying(b: Body, clock: float) -> PackedVector3Array:
	var live := 0.0 if b.dead else sin(clock * 2.4 + b.id)
	var g := HeroRig.rest("sword")
	g[HeroRig.HAND_R] = Vector3(-0.28, 0.36, 0.0)
	g[HeroRig.HAND_L] = Vector3(0.1, 0.27, 0.1) if not b.dead else Vector3(0.26, 0.3, 0.0)
	g[HeroRig.FOOT_L] = Vector3(0.09, 0.06, 0.03)
	g[HeroRig.FOOT_R] = Vector3(-0.08, 0.11 + 0.01 * live, 0.07)
	g[HeroRig.CHEST] = Vector3(0.05 * live, 0, 0)
	g[HeroRig.HEAD] = Vector3(0.1 * live, 0.5 if b.dead else 0.35 * live, 0)
	return g


## В прыжке: руки разведены для равновесия, колени поджаты, к земле ноги выпрямляются.
static func jumping(b: Body, r: HeroRig) -> PackedVector3Array:
	var g := HeroRig.rest(r.style)
	var tuck := clampf(0.6 + b.vy * 0.2, 0.0, 1.0)
	g[HeroRig.CHEST] = Vector3(0.35, 0, 0)
	g[HeroRig.HAND_R] = Vector3(-0.36, 0.52, -0.02)
	g[HeroRig.HAND_L] = Vector3(0.36, 0.54, 0.04)
	g[HeroRig.FOOT_R] = Vector3(-0.09, 0.05 + 0.13 * tuck, 0.12 * tuck)
	g[HeroRig.FOOT_L] = Vector3(0.09, 0.02 + 0.1 * tuck, -0.1 * tuck)
	return g


## Как падает убитый враг: навзничь, ничком, набок или с оборотом. Колени подгибаются раньше.
static func fallen(b: Body, g: PackedVector3Array, r: HeroRig, xf: Transform3D) -> Transform3D:
	var k := clampf(b.dead_t / 0.55, 0.0, 1.0)
	var fall := k * k * (3.0 - 2.0 * k)
	var way := b.way % 4
	if b.air:
		return spin(xf, -minf(b.dead_t * 7.5, 9.0), 0.3)
	g[HeroRig.ROOT] = Vector3(0, -0.12 * sin(k * PI), 0)
	if k < 1.0:
		g[HeroRig.HEAD] = Vector3(-0.5 if way == 1 else 0.6, 0.3, 0)
		g[HeroRig.HAND_R] = Vector3(-0.27, 0.42, 0.06)
		g[HeroRig.HAND_L] = Vector3(0.27, 0.45, 0.04)
	var tilt := Basis(Vector3.RIGHT, -PI * 0.5 * fall)
	match way:
		1: tilt = Basis(Vector3.RIGHT, PI * 0.5 * fall)
		2: tilt = Basis(Vector3.UP, 1.2 * fall) * Basis(Vector3.BACK, PI * 0.5 * fall)
		3: tilt = Basis(Vector3.UP, 3.4 * fall) * Basis(Vector3.RIGHT, -PI * 0.5 * fall)
	r.stiff = 170.0
	r.damp = 15.0
	xf.basis = xf.basis * tilt
	xf.origin.y += (0.085 if way != 2 else 0.12) * b.size * fall - 0.5 * smoothstep(3.6, 4.5, b.dead_t)
	return xf


## Куда смотрит: беглец оглядывается через плечо, остальные следят за врагом, осторожный озирается и без повода.
static func gaze(so: Sortie, b: Body, look: float, clock: float) -> float:
	var f := b.foe if b.team == 1 else Sight.nearest(so, b, b.pos, Sight.K.far)
	if b.plan == "flee":
		var t := fposmod(clock + b.id * 0.7, 1.9)
		return 0.0 if t > 0.65 else 1.9 if b.id % 2 == 0 else -1.9
	if f:
		return angle_difference(b.face, atan2(f.pos.x - b.pos.x, f.pos.y - b.pos.y))
	var scan := sin(clock * 0.9 + b.id * 2.1)
	return scan * absf(scan) * maxf(0.0, 0.35 + look)


## Крадётся: колени согнуты, корпус вперёд, руки прижаты. В засаде сидит на корточках.
static func creeping(b: Body, g: PackedVector3Array) -> void:
	var deep := 1.0 if Sight.lying_low(b) else 0.55
	g[HeroRig.ROOT] += Vector3(0, -0.13 * deep, -0.02)
	g[HeroRig.CHEST] += Vector3(0.62 * deep, 0, 0)
	g[HeroRig.HEAD] += Vector3(-0.5 * deep, 0, 0)
	g[HeroRig.HAND_L] += Vector3(-0.03, -0.05, 0.05) * deep
	g[HeroRig.HAND_R] += Vector3(0.03, -0.07, 0.03) * deep
	if deep > 0.9:
		g[HeroRig.FOOT_L] = Vector3(0.075, 0.045, 0.07)
		g[HeroRig.FOOT_R] = Vector3(-0.07, 0.05, -0.1)


## Заминки в пути: прыжок через бревно, спотыкание, равновесие на краю, передышка.
static func stunt(b: Body, g: PackedVector3Array, r: HeroRig, clock: float) -> void:
	var k := clampf(b.stunt_t / b.stunt_len, 0.0, 1.0)
	match b.stunt:
		"vault":   # рука упирается в бревно, ноги проносит сбоку
			var up := sin(k * PI)
			g[HeroRig.ROOT] = Vector3(0.05 * up, float(Stride.S.vault.high) * up - 0.05 * smoothstep(0.75, 1.0, k), 0)
			g[HeroRig.PELV] = Vector3(-0.35 * up, -0.35 * up, -0.55 * up)
			g[HeroRig.CHEST] = Vector3(0.35 + 0.25 * up, -0.3 * up, 0.25 * up)
			g[HeroRig.HEAD] = Vector3(-0.3, 0.2 * up, 0)
			g[HeroRig.HAND_L] = Vector3(0.17, lerpf(0.34, 0.06, up), 0.17 - 0.3 * k)
			g[HeroRig.HAND_R] += Vector3(-0.1, 0.14, 0.0) * up
			g[HeroRig.FOOT_L] = Vector3(-0.02, 0.05 + 0.24 * up, 0.17 - 0.06 * k)
			g[HeroRig.FOOT_R] = Vector3(-0.15, 0.05 + 0.27 * up, lerpf(-0.14, 0.16, k))
			r.stiff = 800.0
			r.damp = 42.0
		"trip":   # летит вперёд, догоняя себя мелкими шагами, руки ловят воздух
			var over := sin(k * PI)
			g[HeroRig.ROOT].y -= 0.05 * over
			g[HeroRig.CHEST] += Vector3(0.75 * over, 0.3 * sin(k * 9.0) * over, 0.2 * sin(k * 7.0) * over)
			g[HeroRig.HEAD].x -= 0.5 * over
			g[HeroRig.HAND_L] = g[HeroRig.HAND_L].lerp(Vector3(0.26, 0.38, 0.14 + 0.05 * sin(clock * 21.0)), over)
			g[HeroRig.HAND_R] = g[HeroRig.HAND_R].lerp(Vector3(-0.27, 0.36, 0.1 - 0.05 * sin(clock * 21.0)), over)
		"teeter":   # на самом краю: руки мельницей, корпус назад
			var a := b.stunt_t * 17.0
			var over := 1.0 - k * k
			g[HeroRig.CHEST] = Vector3(0.3 * sin(b.stunt_t * 9.0), 0.2 * sin(a * 0.5), 0.2 * cos(a * 0.5)) * over
			g[HeroRig.ROOT] = Vector3(0, -0.03, -0.03 * k)
			g[HeroRig.HAND_L] = Vector3(0.25, 0.38 + 0.16 * sin(a), 0.14 * cos(a))
			g[HeroRig.HAND_R] = Vector3(-0.25, 0.38 - 0.16 * sin(a), -0.14 * cos(a))
			g[HeroRig.FOOT_L] = Vector3(0.05, 0.045 + 0.07 * maxf(0.0, sin(a * 0.5)), 0.05)
			g[HeroRig.FOOT_R] = Vector3(-0.05, 0.045, 0.02)
			r.stiff = 700.0
			r.damp = 38.0
		"pant":   # согнулся, ладони на коленях, плечи ходят от дыхания
			var puff := sin(clock * 6.5 + b.id)
			g[HeroRig.ROOT] = Vector3(0, -0.055, -0.03)
			g[HeroRig.CHEST] = Vector3(0.82 + 0.07 * puff, 0, 0)
			g[HeroRig.HEAD] = Vector3(-0.25 + 0.05 * puff, 0, 0)
			g[HeroRig.FOOT_L] = Vector3(0.075, 0.045, 0.03)
			g[HeroRig.FOOT_R] = Vector3(-0.075, 0.045, 0.0)
			g[HeroRig.HAND_L] = Vector3(0.085, 0.165, 0.085)
			if b.style in ["fists", "dual"]:
				g[HeroRig.HAND_R] = Vector3(-0.085, 0.165, 0.085)
			else:   # опирается на оружие
				g[HeroRig.HAND_R] = Vector3(-0.14, 0.26, 0.12)


## Раненый на плече у того, кто его несёт.
static func carried(c: Body) -> Transform3D:
	var cb := Basis(Vector3.UP, c.face)
	return Transform3D(cb * Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, PI * 0.5), Vector3(c.pos.x, c.y, c.pos.y) + cb * Vector3(0.34, 0.5 + 0.02 * sin(c.walk * 2.0), -0.04))
