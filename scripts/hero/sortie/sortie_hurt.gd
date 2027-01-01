class_name SortieHurt
extends RefCounted
## Раны: падение, кровотечение, перевязка, смерть, дружба спасённых.
## Состояние вылазки лежит в Sortie (so), здесь только правила.


static var W: Dictionary = Content.combat.wound


static func wound(so: Sortie, o: Body, a: Body, pow: float, by: String) -> void:
	if o.dead or o.aboard:
		return
	if o.down:
		o.bleed -= pow * float(W.finish)
		o.last_foe = by
		if o.bleed <= 0.0:
			SortieHurt.die(so, o)
		return
	o.hp -= pow
	if o.team == 0:
		o.hurt_sum += pow
		if o.soul.wrath > 0.5 and o.hp < o.max_hp * float(W.fury.hp) and o.rage <= 0.0 and so.rng.randf() < float(W.fury.chance):
			o.rage = W.fury.time
			so.say(o, "angry", "%s в ярости" % o.hero.name)
	if o.hp > 0.0:
		return
	if o.team == 1:
		o.dead = true
		o.act = ""
		o.way = so.rng.randi() % 4
		so.kills += 1
		if a and a.team == 0:
			if Content.foe(o.cls, "big"):
				so.deed("giant", a)
			a.kills += 1
			a.heart = W.heart
			a.fear = maxf(0.0, a.fear - float(W.proud))
		so.event.emit("kill", o.v3(), [a, o])
		return
	# свой падает: ещё жив, но истекает кровью
	o.hp = 0.0
	o.down = true
	o.falls += 1
	o.bleed = Sortie.BLEED / (1.0 + float(W.again) * (o.falls - 1))
	o.act = ""
	o.stun = 0.0
	o.lying = 0.0
	o.foe = null
	o.ordered = ""
	o.last_foe = by
	if o.carried:
		SortieHero.drop(so, o)
		o.mend = null
	if so.time - o.sign_t < float(W.trust.time):
		# послушал и упал: доверие падает. Не послушал и упал: Голос был прав
		o.trust_d += -float(W.trust.lied) if o.agreed else float(W.trust.right)
	so.event.emit("down", o.v3(), o)
	so.say(o, "pain", ("%s падает. Ещё можно вытащить" if so.heroes.any(func(h: Body) -> bool: return h.up()) else "%s падает") % o.hero.name)
	for h in so.heroes:
		if h.up():
			h.think = minf(h.think, 0.3)
			h.fear += h.soul.alarm * so.comfort(h)


static func bleed(so: Sortie, b: Body, dt: float) -> void:
	if b.carrier:
		var c := b.carrier
		if c.dead or c.down:
			b.carrier = null
		else:
			b.pos = c.pos
			b.y = c.y
			b.bleed -= dt * float(W.carried)
			b.face = c.face
	else:
		b.bleed -= dt
		SortieMove.body(so, b, Vector2.ZERO, dt)
	if b.bleed <= 0.0:
		SortieHurt.die(so, b)


static func die(so: Sortie, b: Body) -> void:
	if b.dead:
		return
	b.dead = true
	b.down = true
	b.dead_t = 0.0
	if b.carrier:
		b.carrier.carried = null
		b.carrier.think = 0.0
		b.pos = so.data.nearest_stand(b.pos, b.y)
		b.carrier = null
	so.event.emit("death", b.v3(), b)
	for h in so.heroes:
		if h.up():
			var bond: float = h.hero.bonds.get(str(b.hero.id), 0)
			h.fear += h.soul.grief * so.comfort(h)
			if h.soul.avenge > 0.5 or bond >= 4:
				h.rage = W.avenge
	var near := so.nearest(so.heroes.filter(func(h: Body) -> bool: return h.up()), b.pos, 14.0)
	if near:
		so.say(near, "sad", "%s видит, как умирает %s" % [near.hero.name, b.hero.name])


static func revive(so: Sortie, b: Body, o: Body) -> void:
	o.down = false
	o.hp = o.max_hp * float(W.raise.healer if Content.job(b.trade, "heals") else W.raise.other)
	Flesh.dress(o, 0.5)
	o.fear = 0.0
	o.lying = 0.5
	o.think = 0.8
	b.saves += 1
	b.mend = null
	b.plan = "idle"
	SortieHurt.bond(b, o, 3)
	so.event.emit("raise", o.v3(), o)
	so.deed("saved", b, o)
	if b.ordered == "save" and b.order_foe == o:
		b.trust_d += float(W.trust.saved[0])
		o.trust_d += float(W.trust.saved[1])
	so.say(o, "joy", "%s снова на ногах. Помог%s %s" % [o.hero.name, "ла" if b.hero.fem else "", b.hero.name])


static func bond(a: Body, b: Body, n: int) -> void:
	if a == b or n == 0:
		return
	for p: Array in [[a, b], [b, a]]:
		var k := str(p[1].hero.id)
		p[0].hero.bonds[k] = clampf(float(p[0].hero.bonds.get(k, 0)) + n, -10.0, 10.0)
