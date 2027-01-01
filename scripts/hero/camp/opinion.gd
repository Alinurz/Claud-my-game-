class_name Opinion
extends RefCounted
## Что человек думает о новой постройке. Выбор из желаний с причинами, как в Life.choose: один дом радует одного и пугает другого.

static var O: Dictionary = Content.camp.opinions


## made: что построено за эту стройку. Возвращает {id, name, build, kind, mood, act, text, why} и меняет чувства человека.
static func of(p: Person, made: Array[String], life: Life, builds: Build) -> Dictionary:
	var work: Dictionary = Content.camp.work[p.hero.trade]
	var about: String = made[life.rng.randi() % made.size()]
	var need := ""
	if p.hurt > 0 and made.has("hospital"):
		need = "hospital"
	elif p.m.stress > 0.45 and made.has("tents"):
		need = "tents"
	var own := made.has(work.fond)
	var loss := p.last("friend_died")
	var c := life.choose({
		"own": [[0.95 if own else -9.0, "это ближе всего [его|её] ремеслу"]],
		"need": [[0.6 + p.m.stress * 0.5 + (0.5 if p.hurt > 0 else 0.0) if need != "" else -9.0, "рана ещё не зажила" if need == "hospital" else "[измотан|измотана]"]],
		"trust": [[p.m.trust * 0.7, "доверяет Голосу"], [p.m.gratitude * 0.4, "[благодарен|благодарна]"], [p.m.faith * 0.25, ""]],
		"fear": [[p.q.anxiety * 0.6, "тревожная душа"], [p.m.fear * 1.2, "боится Голоса"], [(1.0 - p.m.trust) * 0.3, "не доверяет Голосу"], [-p.q.courage * 0.4, ""]],
		"angry": [[p.m.hatred * 2.2, "не простил[|а] Голосу старого"], [-0.1, ""]],
		"want": [[0.85 if p.hurt > 0 and builds.at("hospital") == 0 else -9.0, "рана ещё не зажила"]],
		"grief": [[0.5 + float(loss.w) * 0.6 if not loss.is_empty() else -9.0, "ещё не отпустило горе по имени %s" % loss.get("who", "")]],
		"fun": [[p.q.grit * 0.5 + (1.0 - p.q.anxiety) * 0.5, "умеет радоваться"], [-p.m.stress * 0.6, ""]],
		"plain": [[0.42, ""], [(1.0 - p.q.attach) * 0.2, "держится в стороне"]]})
	match c.what:
		"own": about = work.fond
		"need": about = need
	var o: Dictionary = O[c.what]
	var lines: Array = o.say.get(about, o.say.get("", []))
	var text: String = lines[life.rng.randi() % lines.size()]
	if "|" in text:
		text = text.get_slice("|", 1 if p.hero.fem else 0)
	var b: String = (Content.camp.builds[about].name as String).to_lower()
	text = text.format({"b": b, "c": loss.get("who", "")})
	text = text[0].to_upper() + text.substr(1)
	if o.event != "":
		p.feel(o.event)
	return {"id": p.id(), "name": p.name(), "build": about, "kind": c.what, "mood": o.mood, "act": o.act, "event": o.event, "text": text, "why": life._why(p, c)}
