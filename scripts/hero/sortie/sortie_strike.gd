class_name SortieStrike
extends RefCounted
## Исполнение ударов, рывков и снарядов: одинаково для своих и врагов. Чем бить и как ответить, решает Duel.
## Состояние вылазки лежит в Sortie (so), здесь только правила.


# ---------- действия ----------
static func begin(b: Body, what: String, len: float) -> void:
	b.act = what
	b.act_t = 0.0
	b.act_len = len
	b.struck = false
	b.guard_t = 0.0
	b.edge = 1.0


static func roll(so: Sortie, b: Body, to: Vector2, k := 1.0) -> void:
	begin(b, "roll", 0.46)
	b.run = to.normalized() * 3.6 * k
	b.breath -= 0.22
	so.event.emit("roll", b.v3(), b)


static func act(so: Sortie, b: Body, dt: float) -> void:
	b.act_t += dt
	var k := b.act_t / b.act_len
	match b.act:
		"roll", "back", "aside", "lean", "stumble":   # пока не пора, стоит в стойке
			var to := b.run   # начальная скорость рывка, body её перепишет
			SortieMove.body(so, b, to * maxf(0.0, 1.0 - k) if b.act_t > 0.0 else Vector2.ZERO, dt)
			b.run = to
		"mend":
			if b.mend == null or not b.mend.down or b.mend.dead or b.pos.distance_to(b.mend.pos) > 1.0:
				b.act = ""
				return
			b.mend.bleed += dt  # пока перевязывают, кровь не уходит
			SortieMove.turn(b, b.mend.pos, dt)
			SortieMove.body(so, b, Vector2.ZERO, dt)
			if k >= 1.0:
				SortieHurt.revive(so, b, b.mend)
		"work":
			Quest.stroke(so, b, dt)
		"block", "parry", "absorb", "recoil", "tug":
			SortieMove.body(so, b, Vector2.ZERO, dt)
		"bind", "grip", "pinned":
			Bind.live(so, b, dt)
		"feint":   # полшага вперёд и обратно
			SortieMove.body(so, b, b.dir() * (1.6 * cos(k * PI)), dt)
		"stoop":
			SortieMove.body(so, b, Vector2.ZERO, dt)
			if k >= 1.0:
				Scramble.take(so, b)
		_:
			_swing(so, b, k, dt)
	if b.act_t >= b.act_len and b.act != "":
		b.chain = 0
		b.act = ""
		b.think = minf(b.think, 0.05)


## Удар: замах, шаг в удар, попадание, и тяжёлое оружие ведёт хозяина за собой.
static func _swing(so: Sortie, b: Body, k: float, dt: float) -> void:
	var m: Dictionary = Duel.MOVES[b.act]
	var at: float = m.at
	if k < at:
		if b.foe and not b.foe.dead and k < at * 0.65:   # дальше направление уже не поправить
			SortieMove.turn(b, b.foe.pos, dt)
		var gap := 9.0 if b.foe == null else b.foe.pos.distance_to(b.pos) - b.foe.radius - b.radius
		SortieMove.body(so, b, b.dir() * (float(m.step) / (b.act_len * at * 0.55)) if k > at * 0.45 and gap > 0.12 else Vector2.ZERO, dt)
		return
	if not b.struck:
		b.struck = true
		land_blow(so, b, m)
		return
	var rest := (k - at) / (1.0 - at)
	if b.then != "" and rest > 0.4 and Duel.follow(so, b):   # клинок ещё не остановился, а уже идёт обратно
		return
	SortieMove.body(so, b, b.dir().rotated(0.7) * (2.0 * float(m.get("carry", 0.0)) / (b.act_len * (1.0 - at))) * maxf(0.0, 1.0 - rest), dt)


static func land_blow(so: Sortie, b: Body, m: Dictionary) -> void:
	if m.kind == "shot":
		var arm := b.might * float(Scramble.TOOLS.stone.might) if m.shot == "stone" else b.dmg
		shoot(so, b, m, arm * float(m.hurt) * (0.55 if b.act == "cast" and Content.job(b.trade, "casts") else 1.0))
		if Scramble.TOOLS[b.tool].get("throw", "") == b.act:
			Scramble.wield(b, "")
		return
	if b.act == "sand":
		Despair.sand(so, b)
		return
	if m.kind == "aid":
		if b.mend and b.mend.up():
			var o := b.mend
			o.hp = minf(o.max_hp, o.hp + 26.0 + 4.0 * int(b.hero.level))
			o.fear = maxf(0.0, o.fear - 0.4)
			Flesh.dress(o, 0.4)
			so.event.emit("heal", o.v3(), o)
			SortieHurt.bond(b, o, 0)
		b.mend = null
		return
	var foe_list := so.foes if b.team == 0 else so.heroes
	var most: int = m.most
	var push: float = m.push
	var lift: float = m.lift
	var r: float = m.get("span", b.reach)
	if b.act == "slam":
		so.event.emit("slam", b.v3(), b)
	if b.team == 1 and Content.foe(b.cls, "big"):   # великан сметает нескольких сразу
		most = 3
		push *= 1.3
		lift = 2.2
	so.event.emit("swing", b.v3(0.4), b)
	var hits := 0
	var landed := 0
	var list := foe_list.filter(func(o: Body) -> bool: return not o.dead and not o.aboard and absf(o.y - b.y) < 0.7 and o.pos.distance_to(b.pos) < r + o.radius + 0.22)
	list.sort_custom(func(p: Body, q: Body) -> bool: return (p == b.foe) or q != b.foe and p.pos.distance_squared_to(b.pos) < q.pos.distance_squared_to(b.pos))
	for o: Body in list:
		if hits >= most:
			break
		var to := o.pos - b.pos
		if absf(angle_difference(b.face, atan2(to.x, to.y))) > float(m.arc):
			continue
		if o.down and o != b.foe:
			continue
		hits += 1
		var bare := Duel.open(o, b.pos) or Sight.unaware(so, o, b)
		var pow := b.dmg * float(m.hurt) * (1.0 - 0.3 * Flesh.bad(b, "arm_r")) * so.rng.randf_range(0.92, 1.08) * (1.3 if b.rage > 0.0 else 1.0) * (float(Content.combat.open_hurt) if bare else 1.0)
		var behind := absf(angle_difference(b.face, o.face)) < 1.0
		if behind and Content.job(b.trade, "backstab"):
			pow *= float(Content.trades[b.trade].backstab)
			so.event.emit("back", o.v3(), b)
		var way := to.normalized() * push
		if b.act == "toss":   # бросает через себя: тот перелетает над головой
			way = -way
		if not hit(so, b, o, pow, way, lift, m, b.aim if o == b.foe and b.aim != "" else Flesh.aim(so, b, o, m)):
			b.then = ""
			break   # щит остановил клинок
		landed += 1
		b.then = m.get("next", "")
	if b.act == "tackle" and hits > 0 and b.craft < 0.45:
		b.lying = 0.4   # повалились оба
	if landed >= 3 and b.team == 0:
		so.event.emit("many", b.v3(), b)
	if hits == 0:
		_missed(so, b, m)
	else:   # тихо только одно: снять одним ударом того, кто не ждал
		Sight.noise(so, b.pos, "body" if b.foe and b.foe.dead and b.sneak else "blow")


## Удар ушёл в пустоту: тяжёлое оружие и неумелые руки возвращаются в стойку дольше.
static func _missed(so: Sortie, b: Body, m: Dictionary) -> void:
	so.event.emit("miss", b.v3(0.35), b)
	if b.foe and m.kind in Bind.T.blades:
		Bind.catch(so, b, b.foe)
		if Bind.on(b):
			return
	var late := 0.3 * (1.0 - b.craft) + (0.2 if m.has("carry") else 0.0)
	b.act_len += late
	b.act_t += late * float(m.at)
	b.cool += late
	if m.kind == "chop" and not m.has("bare") and not so.data.on_deck(b.pos, b.y) and Scramble.slips(so, b, "stuck", 1.3 - b.craft):
		begin(b, "tug", float(Scramble.LOSS.tug))   # лезвие ушло в землю: дёргает, а бросит, если ударят
	elif m.kind != "stab" and b.craft < 0.3 and so.rng.randf() < 0.5:
		trip_over(so, b)


static func trip_over(so: Sortie, b: Body) -> void:
	begin(b, "stumble", 0.6)
	b.run = b.dir() * 1.5
	if b.craft < 0.3 and so.rng.randf() < 0.3:
		b.act = ""
		b.lying = 0.55
	so.event.emit("stumble", b.v3(), b)


## Удар дошёл. false: его остановили щит, клинок или перекат.
static func hit(so: Sortie, a: Body, o: Body, pow: float, push: Vector2, lift: float, m: Dictionary, zone: String) -> bool:
	if o.act == "roll" and o.act_t > 0.0:
		so.event.emit("dodge", o.v3(0.3), o)
		return false
	if a and o.held and a != o.held and Duel.facing(o, a.pos):   # прикрылся чужим телом
		o = o.held
		zone = "torso"
	if a and o.foe == a and m.kind in Bind.T.blades and not m.has("bare") and Duel.winding(o) and Duel.MOVES[o.act].kind in Bind.T.blades and Duel.facing(o, a.pos) and Bind.meet(so, a, o, m.kind == "chop", true):   # били навстречу
		so.event.emit("clash", (o.v3(0.42) + a.v3(0.42)) * 0.5, [a, o, false])
		return false
	if a and o.guard_t > 0.0 and not o.down and Duel.facing(o, a.pos):
		if m.kind == "bash":
			o.guard_t = 0.0   # защиту клинком толчок не замечает
			begin(o, "recoil", 0.6)
		elif Duel.hold(so, a, o, m, push):
			return false
		else:
			pow *= 0.5
	if o.act == "tug":
		Scramble.lose(so, o, "stuck", push)
	if m.has("stun") and o.mass < 5.0 and not o.down:
		o.stun = maxf(o.stun, m.stun)
	if float(m.get("stun", 0.0)) > 1.5:
		so.event.emit("bonk", o.v3(0.6), a)
	o.flash = 1.0
	o.jolt = push * 0.12
	o.jolt_t = 0.0
	if a:
		pow *= _caught(so, a, o)
	var loss := Flesh.hurt(so, a, o, pow, m, zone)
	if m.get("push", 0.0) < 0.0 and not o.dead:   # зацепил щит или древко и рванул на себя
		o.guard_t = 0.0
		o.stun = maxf(o.stun, 0.3)
		if a and a.craft > o.craft and Scramble.slips(so, o, "yanked"):
			Scramble.lose(so, o, "yanked", push)
	if loss > float(Bind.T.jar) and Bind.on(o):
		Bind.loose(o)
	var k := 1.0 / maxf(0.6, o.mass)
	o.push += push * k * (1.6 if o.dead else 1.0)
	if o.mass < 4.0 and (lift * k > 1.0 or o.dead and push.length() > 2.0):
		o.air = true
		o.vy = maxf(o.vy, (lift if lift > 0.0 else 1.6) * minf(k, 1.2) + (0.8 if o.dead else 0.0))
		if not o.dead and not o.down:
			o.lying = 0.75
			o.act = ""
			if Scramble.slips(so, o, "tumble"):
				Scramble.lose(so, o, "tumble", push)
	elif not o.dead and not o.down and o.mass < 4.0 and loss > 0.1:
		if o.act == "" or Duel.winding(o) and loss > 0.18:   # сильный удар сбивает замах
			o.act = ""
			o.stun = maxf(o.stun, 0.22)
	if a and a.team == 1 and o.team == 0 and not o.down and not o.dead and o.foe == null and o.ordered != "go":
		o.foe = a
	return true


## Застали врасплох: больнее, страшнее, и теперь он знает, кто его бьёт. Возвращает, во сколько раз больнее.
static func _caught(so: Sortie, a: Body, o: Body) -> float:
	var k := maxf(Sight.surprise(so, o, a), a.edge if o == a.foe else 1.0)
	if k > float(Sight.K.surprise.busy):
		so.event.emit("caught", o.v3(0.4), [a, o])
		if a.team == 0:
			so.say(a, "hide", "%s застаёт врага врасплох" % a.hero.name)
		else:
			o.fear += float(Sight.K.surprise.fear) * so.comfort(o)
			so.say(o, "alarm", Content.say("%s не [заметил|заметила] врага", o.hero.fem) % o.hero.name)
	if not o.down:
		Sight.meet(so, o, a)
	return k


# ---------- снаряды ----------
static func shoot(so: Sortie, b: Body, m: Dictionary, pow: float) -> void:
	var f := b.foe
	if f == null:
		return
	var kind: String = m.shot
	var v: float = m.speed
	var from := b.v3(0.42) + Vector3(b.dir().x, 0, b.dir().y) * 0.3
	var lead := f.run * clampf(from.distance_to(f.v3()) / v, 0.0, 0.8) * 0.7
	var to := f.v3(0.32) + Vector3(lead.x, 0, lead.y)
	var miss := lerpf(0.42, 0.05, b.craft) * (1.4 if b.team == 1 else 1.0)
	to += Vector3(so.rng.randf_range(-miss, miss), 0, so.rng.randf_range(-miss, miss))
	var t := maxf(0.08, from.distance_to(to) / v)
	var g := 5.0 if kind in ["arrow", "fire"] else 1.5
	so.shots.append({"kind": kind, "p": from, "v": (to - from) / t + Vector3(0, g * t * 0.5, 0), "g": g, "team": b.team, "by": b, "move": b.act, "dmg": pow * so.rng.randf_range(0.9, 1.15), "t": 0.0})
	so.event.emit("shot_" + kind, from, b)
	if kind != "fire":
		Duel.answer_shot(so, b, f, t)


static func fly(so: Sortie, dt: float) -> void:
	for i in range(so.shots.size() - 1, -1, -1):
		var s := so.shots[i]
		s.t += dt
		s.v.y -= s.g * dt
		var was: Vector3 = s.p
		s.p += s.v * dt
		var p2 := Vector2(s.p.x, s.p.z)
		var hit: Body = null
		for o: Body in (so.foes if s.team == 0 else so.heroes):
			if o.dead or o.aboard or o.down or o.act == "roll" and o.act_t > 0.0:
				continue
			if o.pos.distance_to(p2) < o.radius + 0.14 and s.p.y > o.y - 0.1 and s.p.y < o.y + 0.75 * o.size:
				hit = o
				break
		var ground := so.data.floor_at(p2, was.y)
		var over: bool = s.p.y < ground or s.p.y < 0.0 or so.data.walled(p2, s.p.y) or s.t > 4.0
		if hit == null and not over:
			continue
		so.shots.remove_at(i)
		if s.kind == "stone" and ground >= 0.0:   # камень остаётся лежать, его можно поднять снова
			var at := so.data.nearest_stand(p2 - Vector2(s.v.x, s.v.z).normalized() * 0.2, ground)
			Scramble.leave_stone(so, at)
		var by: Body = s.by
		var to := Vector2(s.v.x, s.v.z).normalized()
		if s.kind == "fire":
			so.event.emit("blast", s.p, by)
			so.pyres.append({"pos": Vector3(s.p.x, maxf(ground, 0.0), s.p.z), "t": 3.0})
			for o in so.foes:
				var l := o.pos.distance_to(p2)
				if not o.dead and l < 1.45 and absf(o.y - s.p.y) < 1.2:
					hit(so, by, o, s.dmg * (1.0 - l * 0.35), (o.pos - p2).normalized() * 3.6, 2.6, Duel.MOVES.fire, "torso")
					o.burn = 2.0
		elif hit:
			var from := p2 - to
			if s.kind != "spark" and Duel.facing(hit, from) and Flesh.shielded(hit) and (hit.guard_t > 0.0 or Content.foe(hit.cls, "wall") and hit.ready()):
				so.event.emit("block", s.p, [by, hit, false])
				continue
			hit(so, null if by.dead else by, hit, s.dmg, to * 0.9, 0.0, Duel.MOVES[s.move], Flesh.aim(so, by, hit, Duel.MOVES[s.move]))
			if s.kind == "harpoon" and not hit.dead:
				hit.push = (by.pos - hit.pos) * 3.4
				hit.stun = 1.1
				hit.act = ""
				by.foe = hit
				so.event.emit("pull", hit.v3(), by)
		else:
			so.event.emit("stuck", s.p, s)
