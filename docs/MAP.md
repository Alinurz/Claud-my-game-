# Карта проекта (читать первой, 1 минута)

В репозитории две игры с общей основой. **Развиваем только «Героев».**

| Часть | Где | Статус |
|---|---|---|
| Герои: призыв, лагерь, вылазка пятёрки | `scripts/hero/` | развиваем |
| Большие битвы отрядами: осада (поход, арена и вторжение удалены в 0.8.3) | `scripts/battle/`, `scripts/meta/`, часть `scripts/ui/` | работает, заморожено, чинить только поломки |
| Общая основа: остров, камера, погода, звук, кнопки | `scripts/island/`, `camera/`, `weather.gd`, `world.gd`, `sfx.gd`, `ui/ui.gd` | трогать осторожно, нужна обеим |
| Модели и острова | `tools/art/*.py` создают `assets/` | руками assets не править |

## Герои: кто за что отвечает
`HeroMaker` придумывает человека → `HeroStore` хранит людей, кристаллы, погибших (`user://heroes.json`) → `HeroesScreen` лагерь и призыв → `Sortie` считает вылазку без окна (`Body` один человек, `Mind` его решения, `SortieSave` снимок посреди вылазки) → `SortieView` рисует, `SortieScreen` принимает касания → `SortieResult` итог → `Camp` вечер в лагере (связывает `HeroStore` и `Life`).
Внешность: `HeroLook` собирает и красит, `HeroRig` ставит позы, `Portrait` лицо для карточек. Переходы между экранами: `main.gd`, функции `heroes` и `sortie`.

## Где менять
| Хочу поменять | Файл |
|---|---|
| ремесло, черты, страхи, мечты, имена, прошлое, шансы, цены, волны | `assets/content/*.json`, читает `content.gd` |
| как собирается человек, перевод старых сохранений | `hero_maker.gd` (`make`, `upgrade`) |
| чувства, дружба, горе, отказы, отставка, Горнило без графики | `life.gd`, `person.gd`, `assets/content/life.json` |
| решения героя | `mind.gd`, `think`; в `sortie.gd` `_pick` (кого бить), `_skill` (приёмы) |
| чем и как бьёт, промахи, уклонение | `sortie.gd`, `MOVES`, `_choose`, `_warn`; умение `craft` в `trades.json`; позы `hero_rig.gd`, `_bake` |
| замыслы высадки | `sortie.gd`, `_scheme`, `_assign`, `_act_role` |
| опасное место | `Mind.wary`, `Sortie._warned` |
| слушает ли герой знак, слова отказа | `mind.gd`, `heed`, `words`; знаки `Sortie.sign_to` |
| события вечера, готовность плыть, просьбы | `camp.gd` |
| регуляторы, мастерская, рассказ для повтора | `hero_rules.gd`, `lab.gd`, `report.gd`, `report_card.gd`, `HeroStore.use` |
| дела людей, стройка, походы без игрока, рассказ о них | `routine.gd`, `assets/content/camp.json` |
| сколько игрока не было | `absence.gd` (user://away.json) |
| награды, цена призыва, сила врага по ступеням опасности | `economy.json`, `HeroStore.threat` |
| поведение врага на вылазке | `sortie.gd`, `_foe_mind`, `_warn` |
| силу врага | `sortie.gd`, `FOE_HP`, `FOE_DMG`; `economy.json` `foe_first`, `foe_per_level` |
| ум врага | `sortie.gd`, `Body.wit`, `_gather`, `_gap`, `_open`, `_foe_do`; регулятор `wits` |
| дороги на вылазке, застревание | `trails.gd`, `Body.wedge` |
| тело врага | `HeroLook.foe`, модели `tools/art/heroes.py` `raider` |
| сохранение, итог вылазки | `hero_store.gd` |
| позы и удары | `hero_rig.gd` |
| остров вылазки | `tools/art/shores.py`; рваный край, слои земли, корни, обломки: `torn.py`, ключ `torn` в плане (только вид, клетки и высоты не меняет; вода на `sea`) |
| остров, создаваемый телефоном | `island_plan.gd` (план), `island_maker.gd` (рельеф) |

## Неочевидное
- Одно зерно даёт одну и ту же вылазку до мелочей: `Sortie` берёт случай только из своего `rng`, шаг всегда 1/60 с. Не ломать, на этом держатся проверки.
- `Sortie` не трогает узлы сцены. Одна вылазка без окна считается примерно за 1 с.
- JSON возвращает все числа дробными, целые надо приводить (`HeroStore.load_saved`).
- Изменение `island_plan.gd` или `island_maker.gd` меняет все острова, созданные по номеру.
- Приказ отрядам в больших битвах важнее всего. Герои по новой концепции решают сами.

## Проверить и собрать
Герои: `tools/check.sh`, `tools/sim.sh 48` (вылазки на четырёх ядрах), `camp_test.gd -- ЗЕРНО ВЫЛАЗОК` (бот живёт в лагере), `-- heroes`, `-- fits`. Поведение менялось нарочно: `print_test.gd -- save`. Общая основа: ещё `run_tests.gd`, `battle_tests.gd`, `-- flow`. Все команды: CLAUDE.md. Сборка: docs/ENVIRONMENT.md, `tools/build_apk.sh`.

## Что читать дальше
PROGRESS.md (где мы), GAME_DESIGN.md часть 1 (что хочет Alinur), docs/CONCEPT_REVIEW.md (порядок версий), docs/TECH_PLAN.md (технические этапы), BUGS.md. Остальное по теме.
