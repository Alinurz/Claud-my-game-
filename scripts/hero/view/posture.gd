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
			return "absorb" if b.style == "shield" and not "arm_l" in b.lost else "yield"
	return String(Duel.MOVES.get(b.act, {}).get("clip", b.act))


## Раны видно по телу: хромает на раненую ногу, рука висит, корпус скрючен, обрубок зажат ладонью.
static func ailing(b: Body, g: PackedVector3Array, near: bool, clock: float) -> void:
	for side: Array in [["leg_l", 0.0, 1.0], ["leg_r", PI, -1.0]]:
		var k := Flesh.bad(b, side[0])
		if k > 0.25:
			var on := maxf(0.0, -cos(b.walk + float(side[1]))) * minf(b.amp * 2.0, 1.0)   # миг, когда тело стоит на больной ноге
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
