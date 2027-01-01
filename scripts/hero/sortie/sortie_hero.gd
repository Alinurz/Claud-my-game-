class_name SortieHero
extends RefCounted
## Что делает свой боец с тем, что решил Mind: идёт, дерётся, носит раненых, применяет приём ремесла.
## Состояние вылазки лежит в Sortie (so), здесь только правила.


static var SHOT: Dictionary = Content.combat.shooter   ## стрелок, волшебник и целитель издалека
static var AIM: Dictionary = Content.mind.target   ## чем один враг важнее другого


## Кого бить: ближнего, раненого, того, кто насел на товарища. Втроём на одного не лезут.
static func pick(so: Sortie, b: Body, around: Vector2, r: float) -> Body:
	var best: Body = null
	var best_v := -INF
	for f in Sight.seen(so, b):
		if f.y < -0.2:
			continue
		var far := f.pos.distance_to(around)
		if far > r:
			continue
		var d := f.pos.distance_to(b.pos)
		var v := -d
		if d > 1.3 and not so.shunned(b, f.pos).is_empty():
			v -= float(AIM.shun)   # туда лезут, только если больше некого бить
		v += b.soul.big if Content.foe(f.cls, "big") else 0.0
		v += float(AIM.same) if f == b.foe else 0.0
		v += (1.0 - f.hp / f.max_hp) * b.soul.finish
		if f.foe == b and f.turn_t > 0.0 and d < float(AIM.coming):   # мастер поворачивается к тому, кто выходит на него сейчас
			v += float(SortieFoe.TURNS["switch"]) * b.craft
		if f.foe and f.foe != b:
			v += float(AIM.saves if f.foe.hp < f.foe.max_hp * float(AIM.weak) else AIM.helps)
			v += float(AIM.down) if f.foe.down else 0.0
			v += float(AIM.prey) if Content.job(f.foe.trade, "prey") else 0.0   # стрелка и целителя прикрывают
		if Bind.on(f) and f.tied != b:   # свой связал его: самое время ударить
			v += float(Bind.T.help)
		if f.lying > 0.0:
			v += float(AIM.lying)
		if Content.foe(f.cls, "archer") and Content.job(b.trade, "hunts_archers"):
			v += float(AIM.archer)
		var busy := 0
		for q in so.heroes:
			if q != b and q.up() and q.foe == f:
				busy += 1
		v -= busy * b.soul.crowd * (float(AIM.gang) if Content.foe(f.cls, "big") or busy < 3 and Crew.astray(so, f) else 1.0)
		if v > best_v:
			best_v = v
			best = f
	return best


## Куда отойти: к целителю, к своим за спину, подальше от врагов.
static func haven(so: Sortie, b: Body) -> Vector2:
	if so.boat_in:
		return so.pier
	var best := so.camp + Vector2(1.0, 1.3)
	var best_v := -INF
	for p: Vector2 in [so.camp + Vector2(1.0, 1.3), so.pier + Vector2(0, -0.6), so.camp + Vector2(5, 1.5), so.camp + Vector2(-6, 2), so.camp + Vector2(0, -3)]:
		var v := -p.distance_to(b.pos) * 0.4
		var f := so.nearest(so.foes, p, 30.0)
		v += minf(8.0, f.pos.distance_to(p)) if f else 8.0
		if v > best_v:
			best_v = v
			best = p
	for o in so.heroes:
		if o != b and Content.job(o.trade, "heals") and o.up() and best_v < 9.0:
			return o.pos + (o.pos - (so.nearest(so.foes, o.pos, 30.0).pos if so.nearest(so.foes, o.pos, 30.0) else o.pos)).normalized() * 0.8
	return best


# ---------- исполнение ----------
static func do_turn(so: Sortie, b: Body, dt: float) -> void:
	if b.sneak and b.plan != "hide" and Sight.freezes(so, b, dt):
		Stride.stand(so, b, dt)
		return
	# помощь лежачему
	if b.plan == "save" and b.mend and b.mend.down and not b.mend.dead and (b.mend.carrier == null or b.mend.carrier == b):
		var o := b.mend
		if b.pos.distance_to(o.pos) > 0.55:
			SortieMove.walk(so, b, o.pos, dt, 1.25)
			return
		var danger := so.count(so.foes, o.pos, 3.2)
		if danger > 0 and not Content.job(b.trade, "heals") or danger > 1:
			lift(so, b, o)
		else:
			SortieStrike.begin(b, "mend", SortieHurt.W.mend.healer if Content.job(b.trade, "heals") else SortieHurt.W.mend.other)
		return
	if b.carried:
		var to := b.goal if b.goal != Vector2.INF else haven(so, b)
		if b.ordered == "go":
			to = b.order_at
		if b.pos.distance_to(to) > (0.6 if so.boat_in else 1.0):
			SortieMove.walk(so, b, to, dt, 0.72)
			return
		if so.boat_in and b.pos.distance_to(so.pier) < 0.9:
			board(so, b, dt)
			return
		if so.count(so.foes, b.pos, 3.0) == 0 or b.ordered == "go":
			drop(so, b)
			b.plan = "save"
		return
	if b.plan in ["boat", "flee"] and so.boat_in and b.pos.distance_to(so.pier) < 0.75:
		board(so, b, dt)
		return
	if b.foe and not b.foe.dead and b.plan in ["fight", "boat", "flee", "rest"]:
		duel(so, b, dt)
		return
	if b.plan in ["idle", "rest"] and Stride.tired(so, b):
		return
	if b.goal != Vector2.INF and b.pos.distance_to(b.goal) > 0.35:
		SortieMove.walk(so, b, b.goal, dt, {"idle": 0.45 if so.foes.is_empty() else 0.9, "rest": 1.1, "flee": 1.3, "go": 1.2, "hide": 0.9}.get(b.plan, 1.0))
		return
	if Quest.toil(so, b):
		return
	if b.plan == "rest" and b.hp < b.max_hp * 0.5:
		b.hp += dt * 1.6
	var f := Sight.nearest(so, b, b.pos, Sight.K.far)
	if f:
		SortieMove.turn(b, f.pos, dt)
	elif b.plan == "idle" and b.talk_t <= 0.0 and so.rng.randf() < dt * 0.3:
		b.face += so.rng.randf_range(-0.8, 0.8)
	Stride.stand(so, b, dt)


static func lift(so: Sortie, b: Body, o: Body) -> void:
	b.carried = o
	o.carrier = b
	b.plan = "carry"
	b.think = 0.0
	so.event.emit("lift", o.v3(), b)
	so.say(b, "help", "%s уносит на себе: %s" % [b.hero.name, o.hero.name])


static func drop(so: Sortie, b: Body) -> void:
	if b.carried:
		b.carried.carrier = null
		b.carried.pos = so.data.nearest_stand(b.pos + b.dir() * 0.3, b.y)
		b.carried.y = so.data.floor_at(b.carried.pos, b.y + 0.3)
		b.mend = b.carried
		b.carried = null


static func board(so: Sortie, b: Body, dt: float) -> void:
	b.board += dt * 0.42
	b.face = lerp_angle(b.face, 0.0, dt * 8.0)
	b.pos = so.pier.lerp(so.pier_end, minf(b.board, 1.0))
	b.y = lerpf(b.y, 0.56, dt * 8.0)
	b.run = Vector2(0, (so.pier_end - so.pier).length() * 0.42)
	b.amp = 0.7
	Stride.tread(b, b.run, dt)
	if b.board >= 1.0:
		b.aboard = true
		b.foe = null
		if b.agreed and b.last_sign == "boat":
			b.trust_d += 0.03
		so.event.emit("aboard", b.v3(), b)
		if b.carried:
			var o := b.carried
			o.aboard = true
			o.carrier = null
			b.carried = null
			b.saves += 1
			so.deed("saved", b, o)
			o.pos = b.pos
			o.y = b.y
			SortieHurt.bond(b, o, 3)
			so.event.emit("aboard", o.v3(), o)


## Поединок: держит дистанцию своего оружия, ждёт ошибки или своей очереди и бьёт.
static func duel(so: Sortie, b: Body, dt: float) -> void:
	var f := b.foe
	var d := f.pos - b.pos
	var l := d.length()
	if b.sneak and _stalk(so, b, f, l, dt):
		return
	if (b.style == "bow" or Content.job(b.trade, "support")) and Flesh.armed(b):
		if not pressed(so, b, f, l):
			shooter(so, b, f, l, dt)
			return
		if b.last_move in ["shoot", "cast"]:   # тетиву ещё не натянул, но ударить луком это не мешает
			b.cool = minf(b.cool, 0.2)
	SortieMove.turn(b, f.pos, dt)
	if b.cool <= 0.0 and skill(so, b, f, l):
		return
	var span := Duel.span(b, f)
	var level_ := absf(f.y - b.y) < 0.6
	var pause: float = b.soul.pause * lerpf(1.3, 0.6, b.craft) * (0.85 if b.spirit == "brave" else 1.0) + 0.3 * (1.0 - b.craft) * so.rng.randf()
	# открылся: умелый замечает почти сразу, новичок зевает
	if level_ and b.cool < 0.5 and l < span + 0.4 and Duel.open(f, b.pos) and so.rng.randf() < dt * (2.0 + 12.0 * b.craft):
		b.cool = 0.0
	if b.cool <= 0.0 and level_ and l < Duel.dare(b, f):
		Duel.strike(so, b, f, Duel.choose(so, b, f, l), pause)
		return
	if b.cool <= 0.0 and l > 1.3 and l < 2.1 and f.lying <= 0.0 and f.mass < 4.0 and absf(f.y - b.y) < 0.3 and so.rng.randf() < dt * daring(b):
		# издалека: умелый прыгает с ударом, неумелый просто налетает всем телом
		Duel.strike(so, b, f, "leap" if b.craft > 0.45 or b.craft > 0.3 and so.rng.randf() < 0.4 else "tackle", 0.5)
		return
	var stand := maxf(float(Duel.ARMS[b.style].stand), span + 0.1)
	var side := 1.0 if b.id % 2 == 0 else -1.0
	var crush := Crew.squeeze(so.heroes, b, f)
	if absf(crush) > 0.15:   # двое на одного: расходятся по сторонам
		side = -signf(crush) * 1.6
	if l > stand + 0.35 or SortieMove.apart_by_cliff(b, f) or b.cool <= 0.0 and l > span:
		# к врагу подходят не строем, а каждый со своей стороны
		SortieMove.walk(so, b, f.pos + d.orthogonal().normalized() * (0.55 * side if l > 1.4 else 0.0) - d.normalized() * span * 0.85, dt, 1.15)
	else:
		# между ударами переступает и держит дистанцию оружия
		SortieMove.body(so, b, d.orthogonal().normalized() * 0.5 * side + d.normalized() * clampf((l - stand) * 2.0, -0.8, 0.5), dt)


## Подкрадывается со спины. Стрелок ждёт с натянутой тетивой, пока свои не подойдут. false: пора бить.
static func _stalk(so: Sortie, b: Body, f: Body, l: float, dt: float) -> bool:
	if b.style == "bow" or Content.job(b.trade, "support"):
		if l < 6.5 and so.sight(b, f):
			SortieMove.turn(b, f.pos, dt)
			Stride.stand(so, b, dt)
			return l > 1.8 and so.heroes.any(func(h: Body) -> bool: return h != b and h.up() and h.foe == f and h.sneak and h.pos.distance_to(f.pos) > 1.6)
		SortieMove.walk(so, b, f.pos, dt, 1.0)
		return true
	if l < Duel.span(b, f) + (0.6 if b.veil > 0.0 else 0.0):   # из куста выскакивает сразу
		b.cool = 0.0
		return false
	var back := f.pos - f.dir() * (0.6 if Duel.facing(f, b.pos, 1.9) == false or l < 1.4 else 1.6)
	if Duel.facing(f, b.pos, 1.3) and l > 1.4:   # сперва заходит сбоку, а не лезет на глаза
		back += f.dir().orthogonal() * (1.4 if f.dir().orthogonal().dot(b.pos - f.pos) > 0.0 else -1.4)
	back = so.data.nearest_stand(back, f.y + 0.1)
	SortieMove.walk(so, b, back if absf(so.data.height_at(back) - f.y) < 0.4 and back.distance_to(b.pos) > 0.3 else f.pos, dt, 1.0)
	return true


## Как часто решается на прыжок или таран.
static func daring(b: Body) -> float:
	if b.breath < 0.45 or b.fear > 0.6 or not Duel.ARMS[b.style].get("daring", true):
		return 0.0
	return 0.9 if b.rage > 0.0 or b.spirit == "brave" else 0.45 if b.team == 0 else 0.3 * b.nerve


## Стрелка прижали: бьёт тем, что в руках. На одного, кто пришёл за ним, идёт и сам, от двоих пятится.
static func pressed(so: Sortie, b: Body, f: Body, l: float) -> bool:
	return l < 1.15 or l < 1.9 and f.foe == b and f.mass < 4.0 and b.style == "bow" and b.fear < 0.6 and so.count(so.foes, b.pos, 2.4) <= 1


static func shooter(so: Sortie, b: Body, f: Body, l: float, dt: float) -> void:
	SortieMove.turn(b, f.pos, dt)
	if Content.job(b.trade, "heals"):
		var o: Body = null
		for q in so.heroes:
			if q.up() and q.hp < q.max_hp * float(SHOT.heal.hp) and q.pos.distance_to(b.pos) < float(SHOT.heal.far) and (o == null or q.hp / q.max_hp < o.hp / o.max_hp):
				o = q
		if o and b.skill_cd <= 0.0:
			b.skill_cd = SHOT.heal.pause
			b.mend = o
			_move(b, "heal")
			return
	if Content.job(b.trade, "casts") and b.skill_cd <= 0.0 and l < float(SHOT.fire.far) and l > float(SHOT.fire.near):
		b.skill_cd = SHOT.fire.pause
		_move(b, "fire")
		return
	var near := so.nearest(so.foes, b.pos, 2.4)
	if near and b.cool > 0.3:
		var away := (b.pos - near.pos).normalized()
		SortieMove.walk(so, b, b.pos + away * 1.2 + away.orthogonal() * 0.5, dt, 1.05)
		SortieMove.turn(b, f.pos, dt * 2.0)
		return
	var r := float(SHOT.bow.far if b.style == "bow" else SHOT.cast.far)
	if l > r or not so.sight(b, f):
		SortieMove.walk(so, b, f.pos, dt, 1.0)
		return
	if b.cool <= 0.0:
		b.cool = SHOT.bow.pause if b.style == "bow" else SHOT.cast.pause
		_move(b, "shoot" if b.style == "bow" else "cast")
		return
	Stride.stand(so, b, dt)


## Приёмы ремёсел: то, чем каждый отличается.
static func skill(so: Sortie, b: Body, f: Body, l: float) -> bool:
	if b.skill_cd > 0.0 or not Flesh.armed(b):
		return false
	var job: Dictionary = Content.trades[b.trade]
	var wait: float = job.get("cooldown", 0.0)
	match job.get("special", ""):
		"harpoon":
			if l > 1.8 and l < 5.0 and f.mass < 4.0 and so.sight(b, f):
				b.skill_cd = wait
				_move(b, "harpoon")
				return true
		"slam":
			if so.count(so.foes, b.pos, 1.5) >= 2:
				b.skill_cd = wait
				Duel.strike(so, b, f, "slam", 0.3)
				return true
		"spin":
			if so.count(so.foes, b.pos, 1.35) >= 2:
				b.skill_cd = wait
				Duel.strike(so, b, f, "spin", 0.3)
				return true
		"roll":
			if l < 1.7 and l > 0.4 and f.foe != b and f.lying <= 0.0:
				b.skill_cd = wait
				SortieStrike.roll(so, b, (f.pos - b.pos).normalized().rotated(0.55), 1.45)
				b.rage = 0.8
				return true
		"bonk":
			if l < 1.0 and f.lying <= 0.0:
				b.skill_cd = wait
				Duel.strike(so, b, f, "bonk", 0.3)
				return true
		"sweep":
			if l < 1.3 and so.count(so.foes, b.pos, 1.5) >= 2:
				b.skill_cd = wait
				Duel.strike(so, b, f, "sweep", 0.3)
				return true
		"taunt":
			var n := 0
			if l < 1.4:
				for q in so.foes:
					if not q.dead and q.foe and q.foe != b and q.pos.distance_to(b.pos) < 3.4 and q.foe.hp < q.foe.max_hp * 0.6:
						q.foe = b
						q.think = 2.5
						n += 1
			if n > 0:
				b.skill_cd = wait
				SortieStrike.begin(b, "block", 1.4)
				b.guard_t = b.act_len
				so.event.emit("taunt", b.v3(), b)
				so.say(b, "angry", "%s вызывает врагов на себя" % b.hero.name)
				return true
	return false


## Движение без противника на той стороне: выстрел, волшба, лечение.
static func _move(b: Body, n: String) -> void:
	b.last_move = n
	SortieStrike.begin(b, n, float(Duel.MOVES[n].len) * (Duel.tempo(b) if n == "shoot" else 1.0))
