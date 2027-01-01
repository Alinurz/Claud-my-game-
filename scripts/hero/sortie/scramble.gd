class_name Scramble
extends RefCounted
## Драка чем придётся: как теряют оружие, что валяется на земле и кто за чем кинется.
## Оружие теряют не по жребию, а по причине: рубанули по руке, выкрутили, пробили защиту, древко лопнуло, клинок застрял в земле.
## Виды оружия и числа: assets/content/combat.json, tools и loss. Что лежит на острове, хранит Sortie.litter.

static var TOOLS: Dictionary = Content.combat.tools
static var LOSS: Dictionary = Content.combat.loss
static var FINDS: Dictionary = Content.combat.finds   ## предмет острова -> чем он станет в руках


# ---------- что в руках ----------
## Выдаёт человеку его собственное оружие.
static func arm(b: Body, tool: String, off: String, dmg: float) -> void:
	b.own = tool
	b.off = off
	b.might = dmg / float(TOOLS[tool].might)
	wield(b, tool)


## Берёт в руки другое: от этого зависят стойка, приёмы, дальность и сила удара. Пусто: голые руки.
static func wield(b: Body, tool: String) -> void:
	b.tool = tool
	b.style = TOOLS[tool].style
	b.dmg = b.might * float(TOOLS[tool].might)
	b.reach = Content.combat.reach[b.style]
	b.last_move = ""
	b.then = ""
	b.chain = 0


## Может ли этот человек пользоваться таким оружием.
static func fits(b: Body, tool: String) -> bool:
	var t: Dictionary = TOOLS[tool]
	return tool == b.own or not t.has("trained") and (b.off == "" or t.style in ["shield", "fists"]) and not "arm_r" in b.lost and (not "arm_l" in b.lost or t.style == "shield")


# ---------- что лежит на земле ----------
## Камни, поленья и жерди острова: из них получается оружие.
static func scatter(so: Sortie) -> void:
	for model: String in FINDS:
		for p: Array in so.data.props.get(model, []):
			_lay(so, FINDS[model].tool, Vector2(p[0], p[2]), p[1], int(FINDS[model].count))


static func _lay(so: Sortie, tool: String, pos: Vector2, y: float, count := 0) -> Dictionary:
	so.laid += 1
	var it := {"id": so.laid, "tool": tool, "pos": pos, "y": y, "count": count}   # count больше нуля: часть обстановки, оттуда берут по одному
	so.litter.append(it)
	return it


## Брошенный камень упал.
static func leave_stone(so: Sortie, p: Vector2) -> void:
	_lay(so, "stone", p, so.data.floor_at(p, so.data.height_at(p) + 0.2))


## Оружие вылетело из рук. push: куда. how: почему, см. loss в таблице.
static func lose(so: Sortie, b: Body, how: String, push: Vector2) -> void:
	if b.tool == "" or b.mass >= 4.0 or b.dead:
		return
	var tool := b.tool
	var stuck := how == "stuck"
	var at := b.pos + b.dir() * b.reach * 0.8 if stuck else b.pos + push.normalized().rotated(so.rng.randf_range(-0.7, 0.7)) * so.rng.randf_range(0.6, 1.3)
	at = so.data.nearest_stand(at, b.y)
	var y := so.data.floor_at(at, b.y + 0.3)
	if how == "snapped":   # в руках остался обломок древка
		wield(b, LOSS.stub)
	else:
		wield(b, "")
		_lay(so, tool, at, y)
	b.act = ""
	b.guard_t = 0.0
	b.stun = maxf(b.stun, 0.3)
	b.think = 0.0
	b.want = -1
	so.event.emit("disarm", b.v3(0.35), [b, tool, how, Vector3(at.x, y, at.y)])
	if b.team == 0:
		b.fear += float(LOSS.fear) * so.comfort(b)
		so.say(b, "alarm", String(LOSS.words[how]) % [b.hero.name, TOOLS[tool].name])


## Вырвали из рук. Безоружный тут же бьётся добытым, остальные отбрасывают подальше.
static func wrest(so: Sortie, b: Body, to: Body, push: Vector2) -> void:
	var tool := b.tool
	if to.tool != "" or not fits(to, tool):
		lose(so, b, "yanked", push)
		return
	wield(b, "")
	wield(to, tool)
	so.event.emit("grabbed", to.v3(0.3), to)
	if to.team == 0:
		so.say(to, "joy", String(LOSS.words.wrested) % [to.hero.name, TOOLS[tool].name])
	else:
		so.say(b, "alarm", String(LOSS.words.yanked) % [b.hero.name, TOOLS[tool].name])


## Случается с такой вероятностью, если это оружие вообще можно потерять.
static func slips(so: Sortie, b: Body, how: String, k := 1.0) -> bool:
	return b.tool != "" and b.mass < 4.0 and so.rng.randf() < float(LOSS[how]) * k


## Ценность находки для этого человека: своё лучше чужого, близкое лучше далёкого, под носом у врага не нужно ничего.
static func worth(so: Sortie, b: Body, it: Dictionary) -> float:
	var t: Dictionary = TOOLS[it.tool]
	var v := float(t.might) + (1.2 if it.tool == b.own else 0.0) - 0.4 * b.pos.distance_to(it.pos)
	return v - 0.7 * so.count(so.foes if b.team == 0 else so.heroes, it.pos, 0.9)


static func search(so: Sortie, b: Body) -> int:
	var best := -1
	var top := 0.0 if b.tool == "" else float(TOOLS[b.tool].might) + 0.3
	var far := float(LOSS.far) * (1.0 if b.foe else 3.0)
	for it in so.litter:
		if absf(it.y - b.y) > 0.8 or b.pos.distance_to(it.pos) > far or not fits(b, it.tool):
			continue
		if b.tool != "" and it.tool != b.own:   # с оружием в руках бросают его только ради своего
			continue
		var v := worth(so, b, it) + (6.0 if b.foe == null and it.tool == b.own else 0.0)
		if v > top:
			top = v
			best = it.id
	return best


static func item(so: Sortie, id: int) -> Dictionary:
	for it in so.litter:
		if it.id == id:
			return it
	return {}


# ---------- решения ----------
## Зовут в начале хода каждого. true: человек занят оружием и больше ничего сейчас не делает.
static func turn(so: Sortie, b: Body, dt: float) -> bool:
	if b.mass >= 4.0 or b.carried or b.plan in ["save", "carry", "boat", "flee"] or b.ordered == "go" or "arm_r" in b.lost:
		return false
	var foe := b.foe if b.foe and not b.foe.dead else null
	var l := foe.pos.distance_to(b.pos) if foe else INF
	b.want_t -= dt
	if b.tool == b.own:
		return pelt(so, b, foe, l, dt)
	if TOOLS[b.tool].has("throw") and foe and l > 1.4 and l < 4.6 and b.cool <= 0.0 and foe.lying <= 0.0 and so.sight(b, foe):
		b.cool = 1.4
		SortieMove.turn(b, foe.pos, 1.0)
		SortieStrike.begin(b, TOOLS[b.tool].throw, float(Duel.MOVES[TOOLS[b.tool].throw].len))
		return true
	if b.tool != "" and l < 3.0:
		return false
	if b.want_t <= 0.0:
		b.want_t = 0.35
		b.want = search(so, b)
	return _fetch(so, b, l, dt)


## Швыряет камень в того, кто ещё бежит к нему. В затишье неопытный набирает камней под ногами: издалека не так страшно.
static func pelt(so: Sortie, b: Body, foe: Body, l: float, dt: float) -> bool:
	if b.off != "" or TOOLS[b.tool].has("trained") or "arm_l" in b.lost:
		return false
	if b.pocket > 0 and foe and l > 2.0 and l < 4.8 and b.cool <= 0.0 and foe.lying <= 0.0 and so.sight(b, foe):
		b.pocket -= 1
		b.cool = 1.0
		SortieMove.turn(b, foe.pos, 1.0)
		SortieStrike.begin(b, "lob", float(Duel.MOVES.lob.len))
		return true
	if b.team == 1 or b.pocket > 0 or foe or b.plan != "idle" or b.craft > 0.5 or not so.foes.is_empty():
		return false
	if b.want_t <= 0.0:
		b.want_t = 6.0
		b.want = -1
		var near := float(LOSS.stones)
		for it in so.litter:
			var d := b.pos.distance_to(it.pos)
			if it.tool == "stone" and d < near and absf(it.y - b.y) < 0.4:
				near = d
				b.want = it.id
	return _fetch(so, b, l, dt, 0.7)


## Идёт к вещи и нагибается за ней.
static func _fetch(so: Sortie, b: Body, l: float, dt: float, haste := 1.3) -> bool:
	var it := item(so, b.want)
	if it.is_empty():
		return false
	var d := b.pos.distance_to(it.pos)
	if d < 0.5 + (0.45 if it.count > 0 else 0.0):
		SortieStrike.begin(b, "stoop", 0.5)
		SortieMove.turn(b, it.pos, 1.0)
		return true
	# враг вплотную: смелый сперва даёт в зубы, осторожный бежит за оружием сразу
	if l < 1.0 and d > 0.9 and bold(b):
		return false
	SortieMove.walk(so, b, it.pos, dt, haste)
	if b.wedge > 1.2:   # не подойти
		b.want = -1
		b.want_t = 4.0
	return true


static func bold(b: Body) -> bool:
	return b.nerve > 0.5 if b.team == 1 else b.fear < 0.5 and float(b.soul.danger) < 0.1


## Нагнулся и поднял. Если успели раньше, остаётся ни с чем.
static func take(so: Sortie, b: Body) -> void:
	var it := item(so, b.want)
	b.want = -1
	if it.is_empty() or b.pos.distance_to(it.pos) > 1.2:
		return
	var stones: bool = it.tool == "stone" and b.tool != ""
	if stones:
		b.pocket = int(LOSS.pocket)
	else:
		if b.tool != "":
			_lay(so, b.tool, b.pos, b.y)
		wield(b, it.tool)
	if it.count > 1:
		it.count -= 1
	else:
		so.litter.erase(it)
	b.cool = minf(b.cool, 0.1)
	so.event.emit("grabbed", b.v3(0.2), b)
	if stones and b.team == 0:
		so.say(b, "talk", String(LOSS.words.stones) % b.hero.name)
	elif b.team == 0:
		so.say(b, "joy" if b.tool == b.own else "talk", (LOSS.words.own if b.tool == b.own else LOSS.words.found) % [b.hero.name, TOOLS[b.tool].name])
