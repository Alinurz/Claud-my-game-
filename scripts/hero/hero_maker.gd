class_name HeroMaker
extends RefCounted
## Кого приводит призыв: имя, ремесло, звёзды, нрав, внешность и короткая жизнь до Прилива.

const TRADES := {
	"farmer": {"title": "Крестьянин", "fem": "Крестьянка", "stars": 1, "weight": 24, "style": "spear", "weapon": "fork", "hp": 95, "dmg": 15, "skill": "Держит вилами на расстоянии", "cloth": ["b8764a", "8f9a55", "c39a52", "7d8f9e"], "trim": ["d9574a", "e8d9b0"]},
	"thief": {"title": "Вор", "fem": "Воровка", "stars": 1, "weight": 20, "style": "dual", "weapon": "daggers", "hp": 80, "dmg": 12, "skill": "Перекатывается и бьёт в спину", "cloth": ["6a5a86", "4d6f73", "8a4a5a", "4a5f86", "7a6a44"], "trim": ["b8484a", "8a8398"]},
	"fisher": {"title": "Рыбак", "fem": "Рыбачка", "stars": 1, "weight": 16, "style": "spear", "weapon": "harpoon", "hp": 95, "dmg": 16, "skill": "Гарпуном подтягивает врага", "cloth": ["3f7f97", "4c6fa0", "5a9488"], "trim": ["f0e4c8"]},
	"cook": {"title": "Повар", "fem": "Повариха", "stars": 1, "weight": 12, "style": "shield", "weapon": "cleaver", "off": "pan", "hp": 110, "dmg": 14, "skill": "Оглушает сковородой", "cloth": ["d98a6a", "8fb0b8", "c9a24e"], "trim": ["d9574a"]},
	"woodcutter": {"title": "Дровосек", "fem": "Дровосек", "stars": 1, "weight": 12, "style": "great", "weapon": "bigaxe", "hp": 125, "dmg": 24, "skill": "Разбрасывает врагов топором", "cloth": ["b84a3f", "4f7d5c", "8f5a3a"], "trim": ["3d3a44", "e0c27a"]},
	"hunter": {"title": "Охотник", "fem": "Охотница", "stars": 2, "weight": 9, "style": "bow", "weapon": "bow", "hp": 80, "dmg": 17, "skill": "Стреляет без промаха издалека", "cloth": ["5f8a55", "7d8a4a", "4f7f74"], "trim": ["b5653a"]},
	"smith": {"title": "Кузнец", "fem": "Кузнец", "stars": 2, "weight": 8, "style": "great", "weapon": "hammer", "hp": 140, "dmg": 26, "skill": "Удар молотом о землю валит с ног", "cloth": ["c9b69a", "8a8f9c", "b5653a"], "trim": ["b84a3f"]},
	"healer": {"title": "Травник", "fem": "Травница", "stars": 2, "weight": 8, "style": "staff", "weapon": "staff", "hp": 75, "dmg": 9, "skill": "Лечит и поднимает раненых", "cloth": ["6f9f7f", "a08fb8", "d6c9a8"], "trim": ["e9dfc6", "4f7a62"]},
	"militia": {"title": "Ополченец", "fem": "Ополченка", "stars": 2, "weight": 10, "style": "shield", "weapon": "sword", "off": "round", "hp": 125, "dmg": 16, "skill": "Отбивает удары щитом", "cloth": ["4f79ab", "a94f45", "c79a3e"], "trim": ["e8d9b0"]},
	"mercenary": {"title": "Наёмник", "fem": "Наёмница", "stars": 3, "weight": 4, "style": "great", "weapon": "great", "hp": 145, "dmg": 27, "skill": "Раскручивает двуручный меч", "cloth": ["7a3f4d", "3f5a6e", "5d5a4a"], "trim": ["d08a3c", "b8484a"]},
	"knight": {"title": "Рыцарь", "fem": "Рыцарь", "stars": 4, "weight": 1, "style": "shield", "weapon": "sword", "off": "tower", "hp": 200, "dmg": 22, "skill": "Прикрывает товарищей собой", "cloth": ["3f6fb0", "b03f48", "4f8a6a"], "trim": ["e3b84f"]},
	"mage": {"title": "Огненный маг", "fem": "Огненная ведьма", "stars": 3, "weight": 2, "style": "staff", "weapon": "fire", "hp": 75, "dmg": 26, "skill": "Бросает огонь в самую гущу", "cloth": ["b5423a", "5a4a8f", "3f4a6e"], "trim": ["e3b84f"]},
}
## Нрав: как ведёт себя в бою и что о нём видно со стороны.
const TEMPERS := {
	"brave": {"name": "Смелый", "fem": "Смелая", "brow": 1, "about": "Лезет вперёд, отступать не любит."},
	"careful": {"name": "Осторожный", "fem": "Осторожная", "brow": -1, "about": "Бережёт себя, рано отходит перевести дух."},
	"kind": {"name": "Добрый", "fem": "Добрая", "brow": -1, "about": "Бросает всё, если рядом упал свой."},
	"greedy": {"name": "Жадный", "fem": "Жадная", "brow": 1, "about": "Добивает раненых врагов, лишь бы награда досталась ему одному.", "about_f": "Добивает раненых врагов, лишь бы награда досталась ей одной."},
	"calm": {"name": "Спокойный", "fem": "Спокойная", "brow": 0, "about": "Не паникует, бьёт редко и точно."},
	"hot": {"name": "Вспыльчивый", "fem": "Вспыльчивая", "brow": 1, "about": "Свирепеет от ран, может ослушаться."},
	"loner": {"name": "Одиночка", "fem": "Одиночка", "brow": 0, "about": "Держится в стороне, выбирает себе врага сам.", "about_f": "Держится в стороне, выбирает себе врага сама."},
	"joker": {"name": "Весельчак", "fem": "Хохотушка", "brow": 0, "about": "Рядом с ним остальным не так страшно.", "about_f": "Рядом с ней остальным не так страшно."},
}
const NAMES_M: Array[String] = ["Тобиас", "Ральф", "Одо", "Йорис", "Мартин", "Бертран", "Эймер", "Кнут", "Гюнтер", "Лукас", "Освальд", "Рене", "Томас", "Вильям", "Хуго", "Деррик", "Арно", "Феликс", "Якоб", "Стефан", "Гуннар", "Рихард", "Пепин", "Конрад", "Эрик", "Матис", "Норберт", "Седрик", "Бруно", "Леон"]
const NAMES_F: Array[String] = ["Марта", "Ильза", "Берта", "Агнес", "Хельга", "Эльза", "Рената", "Инга", "Клара", "Тильда", "Грета", "Маргит", "Ханна", "Изольда", "Роза", "Фрида", "Сигрид", "Адель", "Лотта", "Урсула", "Вильма", "Нора", "Астрид", "Катрин", "Юта"]
const PAST := {
	"farmer": ["Продал корову за неделю до Прилива и всё жалел о цене.", "Каждую осень прятал мешок зерна от сборщика, а зимой раздавал соседям.", "Мечтал увидеть столицу. Увидел, когда бежал из неё."],
	"thief": ["Обокрал церковь и вернул всё через день, чего никому не рассказывал.", "Знал каждый замок на Рыбной улице, кроме своего.", "Последнее, что стащил перед Приливом, был детский башмак. Не помнит зачем."],
	"fisher": ["Первым увидел, что вода отступила дальше обычного. Ему не поверили.", "Ловил с братом. Брат остался в лодке.", "Говорил с морем вслух. Раньше оно хотя бы не отвечало."],
	"cook": ["Кормил целую казарму и помнил, кто не ест лук.", "Держал трактир у пристани, долги прощал после третьей кружки.", "Однажды накормил короля и не узнал его."],
	"woodcutter": ["Срубил старый дуб, под которым сам когда-то женился.", "Жил один за лесом и неделю не знал, что королевства больше нет.", "Строил плоты, когда все строили стены."],
	"hunter": ["Отпустил белого оленя и считал, что удача с тех пор ему должна.", "Знал лес лучше людей и ничуть об этом не жалел.", "Кормил деревню три зимы подряд."],
	"smith": ["Ковал замок на ворота Каменного Рога. Замок выдержал, стены нет.", "Подмастерьем обжёг руку и с тех пор не боялся огня.", "Не брал денег за детские коньки."],
	"healer": ["В последнюю ночь лечила всех подряд, не спрашивая, свой или чужой.", "Собирала травы по чужим огородам, за что была дважды бита.", "Знала средство от всего, кроме тоски."],
	"militia": ["Стоял на стене, когда не зажёгся сигнальный огонь.", "Записался в ополчение ради сапог.", "Обещал дочери вернуться к ужину."],
	"mercenary": ["Получил плату за оборону моста и единственный не сбежал с ней.", "Воевал за трёх королей и ни одного не видел.", "Меч достался от человека, которого он не смог спасти."],
	"knight": ["Вывел из города сорок человек и вернулся за сорок первым.", "Присягнул королю, который уже был мёртв.", "Носил чужой герб, чтобы хозяин герба мог сбежать."],
	"mage": ["Один раз зажёг свечу взглядом и полжизни боялся сделать это снова.", "Сожгла собственную книгу, чтобы согреть чужих детей.", "Знала, что огонь помнит всех, кого согрел."],
}
const PAST_F := {
	"Продал корову": "Продала корову", "жалел о": "жалела о", "прятал мешок": "прятала мешок", "раздавал": "раздавала", "Мечтал увидеть столицу. Увидел, когда бежал": "Мечтала увидеть столицу. Увидела, когда бежала",
	"Обокрал церковь и вернул всё через день, чего никому не рассказывал": "Обокрала церковь и вернула всё через день, чего никому не рассказывала", "Знал ": "Знала ", "стащил ": "стащила ", "Первым увидел": "Первой увидела", "Ему не поверили": "Ей не поверили", "Ловил ": "Ловила ", "Говорил ": "Говорила ",
	"Кормил ": "Кормила ", "помнил,": "помнила,", "Держал ": "Держала ", "прощал ": "прощала ", "накормил короля и не узнал": "накормила короля и не узнала", "Срубил ": "Срубила ", "под которым сам когда-то женился": "под которым сама когда-то венчалась", "Жил один": "Жила одна", "не знал,": "не знала,", "Строил плоты": "Строила плоты",
	"Отпустил белого оленя и считал, что удача с тех пор ему": "Отпустила белого оленя и считала, что удача с тех пор ей", "жалел.": "жалела.", "Ковал ": "Ковала ", "Подмастерьем обжёг": "Подмастерьем обожгла", "не боялся": "не боялась", "Не брал ": "Не брала ", "Стоял ": "Стояла ", "Записался ": "Записалась ", "Обещал ": "Обещала ",
	"Получил плату за оборону моста и единственный не сбежал": "Получила плату за оборону моста и единственная не сбежала", "Воевал ": "Воевала ", "не видел": "не видела", "которого он не смог": "которого она не смогла", "Вывел ": "Вывела ", "вернулся ": "вернулась ", "Присягнул ": "Присягнула ", "Носил ": "Носила ", "зажёг свечу взглядом и полжизни боялся": "зажгла свечу взглядом и полжизни боялась",
}
const PAST_M := {"лечила ": "лечил ", "Собирала ": "Собирал ", "была дважды бита": "был дважды бит", "Знала ": "Знал ", "Сожгла ": "Сжёг "}


## Один человек. need: звёзд не меньше (гарантия после неудач). taken: занятые имена.
static func make(rng: RandomNumberGenerator, need := 1, taken: Array[String] = [], trade := "") -> Dictionary:
	if trade == "":
		var pool: Array[String] = []
		var sum := 0
		for t: String in TRADES:
			if int(TRADES[t].stars) >= need:
				pool.append(t)
				sum += int(TRADES[t].weight)
		var r := rng.randi_range(1, sum)
		for t in pool:
			r -= int(TRADES[t].weight)
			if r <= 0:
				trade = t
				break
	var info: Dictionary = TRADES[trade]
	var fem := rng.randf() < (0.7 if trade == "healer" else 0.2 if trade in ["smith", "woodcutter", "knight"] else 0.45)
	var free: Array[String] = []
	for n: String in (NAMES_F if fem else NAMES_M):
		if not taken.has(n):
			free.append(n)
	var who: String = free[rng.randi() % free.size()] if not free.is_empty() else (NAMES_F if fem else NAMES_M)[0] + " II"
	var temper: String = TEMPERS.keys()[rng.randi() % TEMPERS.size()]
	var age := rng.randi_range(17, 62)
	var story: String = PAST[trade][rng.randi() % PAST[trade].size()]
	var swap: Dictionary = PAST_F if fem else PAST_M
	for k: String in swap:
		story = story.replace(k, swap[k])
	var brow: int = TEMPERS[temper].brow
	var face := "f" if fem else "m"
	face += "_old" if age > 50 else "_a" if brow > 0 else "_k" if brow < 0 else ""
	var hairs: Array = ["long", "braid", "bun", "bob", "tail"] if fem else (["grey", "short", "tail"] if age > 50 else ["short", "messy", "messy", "long", "tail"])
	var tone := HeroLook.HAIRS[rng.randi_range(6, 7) if age > 50 else rng.randi_range(0, 5)]
	var beards: Array = ["", "", "stubble", "moustache", "goatee", "full"] if age > 24 else ["", "", "", "stubble"]
	if trade in ["smith", "woodcutter"]:
		beards = ["full", "full", "moustache"]
	var hair: String = hairs[rng.randi() % hairs.size()]
	# под глубокими шапками пышная причёска торчит насквозь
	if trade in ["thief", "knight", "cook", "woodcutter", "fisher", "militia", "mage", "farmer", "hunter"] and hair in ["messy", "bun"]:
		hair = "short" if not fem else "braid"
	if trade in ["thief", "knight"]:
		hair = "short"
	var look := {"trade": trade, "sex": "f" if fem else "m", "face": face, "hair": hair, "beard": "" if fem or trade in ["knight", "thief"] else String(beards[rng.randi() % beards.size()]),
		"weapon": info.weapon, "off": info.get("off", ""), "skin": HeroLook.SKINS[mini(rng.randi() % 7, 4) if rng.randf() < 0.5 else rng.randi() % 2], "hair_color": tone,
		"cloth": info.cloth[rng.randi() % info.cloth.size()], "trim": info.trim[rng.randi() % info.trim.size()]}
	return {"id": rng.randi(), "name": who, "trade": trade, "fem": fem, "age": age, "temper": temper, "stars": int(info.stars), "story": story, "look": look, "level": 1, "exp": 0, "kills": 0, "runs": 0, "saved": 0, "bonds": {}}


static func title(h: Dictionary) -> String:
	var t: Dictionary = TRADES[h.trade]
	return t.fem if h.fem else t.title


static func temper_name(h: Dictionary) -> String:
	var t: Dictionary = TEMPERS[h.temper]
	return t.fem if h.fem else t.name


static func about(h: Dictionary) -> String:
	var t: Dictionary = TEMPERS[h.temper]
	return t.get("about_f", t.about) if h.fem else t.about
