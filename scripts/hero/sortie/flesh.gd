class_name Flesh
extends RefCounted
## Раны по местам: куда целит удар, что удержали латы, что стало с рукой или ногой. Одинаково для своих и врагов.
## Кровь (Body.hp) одна на всего человека, а рана ложится на место: раненая нога хромает, рука слабеет и роняет оружие,
## чистый удар в голову или шею убивает сразу. Места и пределы: assets/content/combat.json, zones.

static var ZONES: Dictionary = Content.combat.zones
const ARMS: Array[String] = ["arm_r", "arm_l"]
const LEGS: Array[String] = ["leg_l", "leg_r"]


## Насколько испорчено место, 0..1.
static func bad(b: Body, zone: String) -> float:
	return 1.0 if zone in b.lost else clampf(float(b.wounds.get(zone, 0.0)) / float(ZONES[zone].limit), 0.0, 1.0)


## Может ли держать своё оружие.
static func armed(b: Body) -> bool:
	return b.tool != "" and not "arm_r" in b.lost and (b.style in ["shield", "dual", "fists"] or not "arm_l" in b.lost)


## Держит щит в целой руке.
static func shielded(b: Body) -> bool:
	return b.style == "shield" and b.off != "" and not "arm_l" in b.lost


## Режет ли то, что у него в руках: молотом и поленом руку не отрубить.
static func sharp(b: Body) -> bool:
	return b != null and not Scramble.TOOLS[b.tool].has("blunt")


static func pace(b: Body) -> float:
	return 1.0 - 0.3 * bad(b, "leg_l") - 0.3 * bad(b, "leg_r") - 0.1 * bad(b, "torso")


## Во столько раз дольше длятся его движения.
static func slack(b: Body) -> float:
	return 1.0 + 0.3 * bad(b, "arm_r") + (0.0 if b.style in ["shield", "dual", "fists"] else 0.2 * bad(b, "arm_l")) + 0.12 * bad(b, "torso")


## Теряет ли этот человек руки и голову по-настоящему. Герой на вылазке вместо этого падает с тяжёлой раной, его ещё можно спасти.
static func harsh(so: Sortie, b: Body) -> bool:
	return b.team == 1 or so.trial


## Куда целит. Умелый видит открытое и важное, новичок бьёт куда придётся.
static func aim(so: Sortie, a: Body, o: Body, m: Dictionary) -> String:
	var want: Dictionary = m.get("aim", Content.combat.aim.get(m.kind, {}))
	var pierce := float(m.get("pierce", Content.combat.pierce.get(m.kind, 0.0)))
	var shut := Duel.covered(o, a.pos)
	var free := Duel.open(o, a.pos) or o.lying > 0.0
	var list := {}
	var sum := 0.0
	for z: String in want:
		if z in o.lost:
			continue
		var v := float(want[z]) * pow(1.0 - float(o.mail.get(z, 0.0)) * (1.0 - pierce), 2.0 * a.craft)
		if z in ["head", "neck"]:
			v *= lerpf(0.3, 1.1, a.craft) * (1.5 if free else 0.7) * (0.3 if o.mass >= 4.0 else 1.0)
		elif shut and z in ["torso", "arm_l"]:
			v *= 1.0 - 0.7 * a.craft
		list[z] = v
		sum += v
	var k := so.rng.randf() * sum
	for z: String in list:
		k -= list[z]
		if k <= 0.0:
			return z
	return "torso"


## Удар дошёл до тела. Возвращает долю крови, которую он отнял: по ней видно, тяжёлый ли.
static func hurt(so: Sortie, a: Body, o: Body, power: float, m: Dictionary, zone: String) -> float:
	var how: Dictionary = ZONES[zone]
	var held := float(o.mail.get(zone, 0.0)) * (1.0 - float(m.get("pierce", Content.combat.pierce.get(m.kind, 0.0))))
	var deep := power * (1.0 - held) * (lerpf(0.85, 1.2, a.craft) if a else 1.0) / o.max_hp
	var by := a.cls if a else ""
	var loss := deep * float(how.blood)
	o.hit_at = zone
	o.last_foe = by
	o.hit_by = a
	so.event.emit("clank" if held > 0.2 and m.kind != "bash" else "hit", o.v3(float(how.high) * o.size), [a, o, loss > 0.3 or float(m.lift) > 1.0])
	SortieHurt.wound(so, o, a, loss * o.max_hp, by)
	if o.down:
		return loss
	var edge: bool = m.kind in ["cut", "chop"] and not m.has("bare") and sharp(a)
	if deep >= float(how.get("sever", INF)) and edge and harsh(so, o) and o.mass < 4.0:
		sever(so, a, o, zone)
	if o.dead:
		if zone == "neck" and edge and deep >= float(how.behead) and not "head" in o.lost:
			o.lost.append("head")
			so.event.emit("sever", o.v3(0.45 * o.size), [a, o, "head"])
		return loss
	o.wounds[zone] = float(o.wounds.get(zone, 0.0)) + deep
	if m.kind != "bash":
		o.leak += deep * float(how.leak) * o.max_hp * 0.03
	if zone == "arm_r" and deep >= float(Scramble.LOSS.arm) and Scramble.slips(so, o, "wounded"):
		Scramble.lose(so, o, "wounded", o.dir().rotated(-1.2))
	if float(o.wounds[zone]) >= float(how.get("fatal", INF)):
		if zone == "neck" and edge and deep >= float(how.behead) and harsh(so, o):
			o.lost.append("head")
			so.event.emit("sever", o.v3(0.45 * o.size), [a, o, "head"])
		SortieHurt.wound(so, o, a, o.hp + 1.0, by)
		if o.team == 0 and harsh(so, o):
			SortieHurt.die(so, o)
	return loss


static func sever(so: Sortie, a: Body, o: Body, zone: String) -> void:
	o.lost.append(zone)
	so.event.emit("sever", o.v3(float(ZONES[zone].high) * o.size), [a, o, zone])
	if o.dead:
		return
	o.act = ""
	o.guard_t = 0.0
	o.stun = maxf(o.stun, 0.9)
	o.fear += 1.0
	if zone in LEGS:
		if o.team == 0:
			SortieHurt.wound(so, o, a, o.hp + 1.0, a.cls if a else "")
		else:
			o.lying = INF
	elif not armed(o) and o.team == 1:   # без оружия пятится к своим
		o.ran = true
		o.role = "back"
		o.role_t = INF


## Кровь уходит из ран. Обычная рана запекается, отрубленное само не остановится.
static func bleed(so: Sortie, b: Body, dt: float) -> void:
	var out := b.leak
	if b.lost.is_empty():
		b.leak *= exp(-dt / float(Content.combat.clot))
	else:
		out += b.max_hp * float(Content.combat.stump)
	if out * dt > 0.0:
		b.drip += out * dt
		if b.drip > b.max_hp * 0.03:
			b.drip = 0.0
			so.event.emit("drip", b.v3(), b)
		SortieHurt.wound(so, b, b.hit_by, out * dt, b.last_foe)


## Перевязали или вылечили: кровь стоит, раны затянулись на долю k.
static func dress(b: Body, k: float) -> void:
	b.leak = 0.0
	for z: String in b.wounds:
		b.wounds[z] = float(b.wounds[z]) * (1.0 - k)
