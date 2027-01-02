# Карта проекта (читать первой, 1 минута)

Одна игра: герои, их лагерь и вылазки. Битвы отрядами (осада, арена, походы) удалены после 0.8.4; последний код с ними в истории git: коммит b240fd5.

| Часть | Где |
|---|---|
| Герои: призыв, лагерь, вылазка пятёрки | `scripts/hero/` |
| Общая основа: остров, камера, погода, звук, кнопки, замер | `scripts/island/`, `camera/`, `weather.gd`, `world.gd`, `sfx.gd`, `ui/`, `perf/` |
| Модели и острова | `tools/art/*.py` создают `assets/`, руками не править |

Пока без дела, ждут 0.9: 28 морских островов `isle_*` (около 54 МБ, в APK не попадают) и генератор `island_plan.gd`, `island_maker.gd`.

## Герои: четыре папки в `scripts/hero`
| Папка | Что внутри | Знает о картинке |
|---|---|---|
| `core/` | `Content` таблицы, `HeroMaker` придумывает человека, `HeroStore` хранит, `HeroRules` регуляторы, `Lab` мастерская, `Trial` проба оружия | нет |
| `sortie/` | расчёт вылазки: `Sortie` состояние и ход времени, `SortieHero`, `SortieFoe`, `Duel` поединок, `Bind` сцепка и захват, `SortieStrike`, `Scramble` оружие на земле, `Despair` крайние меры, `Flesh` раны, `Spirit` дух, `Sight` зрение и скрытность, `SortieHurt`, `SortieMove`, `Mind`, `Body`, `Trails`, `SortieSave`, `Report` | нет |
| `camp/` | жизнь между вылазками: `Camp`, `Life`, `Person`, `Routine`, `Absence`, стройка: `Build`, `Site` (двор и фея), `Opinion`, родной остров из кусков: `Homeland` | нет |
| `view/` | экраны и модели: `HeroesScreen` с `CampScene` и вкладками `Tab*`, `SortieScreen`, `SortieView`, `HeroRig`, `Posture` осанка, `StrikeFx`, `MoodIcon`, `BodyIcon`, `HeroLook`, `TrialScreen` | это она и есть |

Порядок людей: `HeroMaker` → `HeroStore` (`user://heroes.json`) → `HeroesScreen` → `Sortie` → `SortieView`. Переходы между экранами: `main.gd`, функции `heroes` и `sortie`.
`tests/arch_test.gd` следит: расчёт не обращается к картинке, названий врагов и ремёсел в коде нет, файлы не длиннее 600 строк. `tests/tidy_test.gd`: нет функций, событий, ударов и чисел, которыми никто не пользуется; исключения с причиной в `KEEP`.

## Где менять
| Хочу поменять | Файл |
|---|---|
| нового врага вылазки или его нрав, вид, предел в мастерской | `assets/content/foes.json` |
| удары, их время и дальность, набор ударов оружия, ответы на удар, общие числа боя | `assets/content/combat.json` (`moves`, `arms`, `answers`) |
| ум: сила желаний, страх, кого бить, послушание, замыслы врага | `assets/content/mind.json` |
| раны, перевязка, дальность и частота стрельбы | `combat.json` (`wound`, `shooter`) |
| движения тела в ударе и защите | `assets/content/clips.json`; посмотреть лентой: `tests/clip_shots.gd` |
| ремесло: приём, кто лечит, кто жжёт, внешность | `assets/content/trades.json` (`special`, `heals`, `casts`, `prey`, `beards`, `hat`) |
| черты, страхи, мечты, имена, прошлое, цвета кожи и волос | `traits.json`, `people.json` |
| шансы, цены, награды, сила врага по ступеням | `economy.json`, `HeroStore.threat` |
| враги лезут через край острова | `Body.climb`, `sortie_foe.gd` (`land`, `_brink`), поза `Posture.climbing` |
| следы, пыль, вытоптанная земля | `view/ground_fx.gd`, `island/wear.gd`, `shaders/scar.gdshader`; числа `ground` в `look.json` |
| потеря и подбор оружия, камни | `sortie/scramble.gd`, `view/litter_view.gd`; `tools`, `finds`, `loss` в `combat.json` |
| таран, заложник, прыжок, земля в глаза | `sortie/despair.gd`; `despair` в `combat.json` |
| шесть земель и 18 островов: вид, предметы, места под задания | docs/LANDS.md: `lands.json`, `tools/art/plans/*.json`, `lands.py`, `landprops.py` |
| остров, волны, лодка | `isles.json`, `tools/art/shores.py`; лагерь стоит на `camp.json` → `home.isle`, остров вылазки: `HeroStore.isle` |
| задание острова: шаги, шум, завал, вода | docs/LANDS.md «Задание острова»: `isles.json`, `quest.json`, `sortie/quest.gd`, `view/quest_view.gd` |
| цвета, размеры кнопок и надписей, брызги | `look.json`, в коде `Look.color`, `Look.px`, `Look.puff` |
| звук и случай, когда он играет, громкость | `sounds.json`, в коде `Sfx.play("случай")` |
| погода и свет | `weather.json` |
| качество картинки, «Авто», простой рендер | `quality.json`, `perf/quality.gd`; пятна вместо теней `life/spots.gd`; настройки `ui/settings_panel.gd`; свет в обоих рендерах `shaders/tide_light.gdshaderinc` |
| мышь и клавиши на ПК | `main.gd` (`_unhandled_key_input`), `orbit_camera.gd`, признак `Ui.PC` |
| размеры предметов, препятствия, дым | `props.json` (общий для игры и `tools/art/island.py`) |
| краски, высоты ярусов и названия создаваемых островов | `land.json` |
| регуляторы, пределы мастерской | `rules.json` |
| сколько людей на вылазке | `economy.json`, `team` |
| чувства, дружба, горе, отставка | `camp/life.gd`, `person.gd`, `life.json` |
| дела людей, походы без игрока | `camp/routine.gd`, `camp.json` |
| какой кусок прирастает за спасённый остров, где и чем помогает | `camp.json` → `grow`, `camp/homeland.gd`, карты `tools/art/plans/home*.json` |
| постройки, цены, места, слова людей и феи | `camp/build.gd`, `site.gd`, `opinion.gd`, `camp.json`; вид: `view/camp_scene.gd`, `tab_build.gd`, `speech_bubble.gd` |
| решения героя, слушает ли знак | `sortie/mind.gd` (`think`, `heed`, `words`) |
| кого бить, приёмы ремёсел, спасение | `sortie/sortie_hero.gd` |
| поведение врага, замыслы высадки | `sortie/sortie_foe.gd` |
| какой удар и какой ответ выбрать, дистанция | `sortie/duel.gd` |
| попадание, отбив, стрелы | `sortie/sortie_strike.gd` |
| страх, отвага, паника, ярость | `sortie/spirit.gd`, значки `moods` в `look.json` |
| остров и пределы «Пробы оружия» | `rules.json`, раздел `trial`, `core/trial.gd` |
| пятёрка вместе: проход, кольцо | `sortie/crew.gd`; числа `crew` в `combat.json` |
| места тела, латы, что отрубает, кровь | `sortie/flesh.gd`; пределы `zones`, `aim`, `pierce` в `combat.json`; латы `mail` в `trades.json` и `foes.json` |
| падение, перевязка, смерть | `sortie/sortie_hurt.gd` |
| походка, разгон, прыжок через бревно, заминки, манеры и привычки людей | `sortie/stride.gd`, `view/gait.gd`, `Posture.stunt`; `gait.json` |
| очередь врагов вокруг одного героя | `SortieFoe.my_turn`; `turns` в `combat.json` |
| клинки сцепились, захват руки и древка, вырвать оружие | `sortie/bind.gd`, `Scramble.wrest`, `Posture.locked`; `combat.json`, раздел `tie` |
| кто кого видит и слышит, тревога стражи, поиск по следам, кусты, засада, удар врасплох | `sortie/sight.gd`, `view/sight_view.gd`, `Posture.creeping`; `sight.json` |
| приближение камеры на приёмах | `view/closeup.gd`, `OrbitCamera.peek`; `closeup` в `look.json` |
| ходьба, застревание | `sortie/sortie_move.gd`, `trails.gd` |
| перевод движений в кости и след удара | `view/hero_rig.gd`, `view/strike_fx.gd`, модели `tools/art/heroes.py` |
| парящий осколок: рваный край, каменный клин, обломки, туманная бездна | `tools/art/torn.py`, ключ `torn` в `shores.py` (только вид, клетки и высоты не меняет; лодки на высоте `sea`); бездна: `shaders/abyss.gdshader`, `IslandView._abyss` |

## Неочевидное
- Одно зерно даёт одну и ту же вылазку до мелочей: `Sortie` берёт случай только из своего `rng`, шаг всегда 1/60 с. Не ломать, на этом держатся проверки.
- `Sortie` не трогает узлы сцены. Одна вылазка без окна считается примерно за 1 с.
- JSON возвращает все числа дробными, целые надо приводить (`HeroStore.load_saved`).
- Изменение `island_plan.gd` или `island_maker.gd` меняет все острова, созданные по номеру.
- Герои решают сами, знаки игрока только подсказка.

## Проверить и собрать
Герои: `tools/check.sh`, `tools/sim.sh 48` (вылазки на четырёх ядрах), `camp_test.gd -- ЗЕРНО ВЫЛАЗОК` (бот живёт в лагере), `-- heroes`, `-- fits`. Поведение менялось нарочно: `print_test.gd -- save`. Общая основа: ещё `run_tests.gd`, `tiers_test.gd`, `lands_test.gd`, `-- flow`. Все команды: CLAUDE.md. Сборка: docs/ENVIRONMENT.md, `tools/build_apk.sh`.

## Что читать дальше
PROGRESS.md (где мы), GAME_DESIGN.md часть 1 (что хочет Alinur), docs/CONCEPT_REVIEW.md (порядок версий), docs/TECH_PLAN.md (технические этапы), BUGS.md. Остальное по теме.
