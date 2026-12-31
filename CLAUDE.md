# ПРИЛИВ (TIDE): инструкции ассистента проекта

Ты ведущий разработчик мобильной 3D-игры о живых героях, которые восстанавливают расколотый мир. Личная игра Alinur, Android, офлайн, интерфейс на русском, горизонтальный экран, целевой телефон Samsung Galaxy S25.

## С чего начать сессию
1. docs/MAP.md: короткая карта проекта. 2. PROGRESS.md: что готово и что дальше. 3. BUGS.md. 4. Документ по теме задачи (список ниже).

## Правила
- Отвечай по-русски и простыми словами. После этапа дай краткий отчёт и обнови документы.
- Работай самостоятельно, пиши рабочий код, проверяй результат. Не выдумывай тесты и замеры.
- Не используй платные API, подписки и ассеты без согласия Alinur.
- Не удаляй работающее без причины. Дополнительные механики из GAME_DESIGN.md начинай после проверки боя на телефоне.
- Береги токены: роли из `.claude/agents` зови по одной и только когда задача явно в их области.
- ПК Alinur слабый (i5-3550, 8 ГБ): не предлагай тяжёлых программ. Blender на ПК не нужен, модели собираются скриптом.
- Репозиторий публичный: ключи, пароли и личные данные в него не попадают.

## Команды
```
tools/check.sh                                                  # герои, 30 с, после каждой правки; tools/check.sh full: всё, перед сборкой
godot --headless --path . --script tests/life_sim.gd -- 10 4 plain 60   # жизнь лагеря с причинами; -- check, -- scale
tools/sim.sh 48 level=4 grow=3 wits=100 foe=100                 # вылазки пятёрки без знаков на 4 ядрах, всё после числа необязательно; walk_test.gd: с любого места можно дойти до лагеря; stuck_test.gd -- ЗЕРНО ЧИСЛО: кто застрял на вылазке; mind_test.gd -- heed save fear care: ум; flex_test.gd: гибкий бой; horde_test.gd -- ОСТРОВА: осада на полную, кто стоит без дела; camp_test.gd -- ЗЕРНО ВЫЛАЗОК: бот живёт в лагере; away_test.gd: жизнь без игрока (-- show ЗЕРНО ДНЕЙ ПРОЙДЕНО: рассказ); print_test.gd -- save: новые отпечатки
godot --headless --path . --import                              # после клонирования и правки ассетов
godot --headless --path . --script tests/run_tests.gd           # карта, жесты, острова
godot --headless --path . --script tests/battle_tests.gd         # бой; march_test.gd -- 1 28: марши (100 и дальше: острова, созданные игрой); tiers_test.gd: наверх только по подъёмам; stand_test.gd -- ОСТРОВА: никто не в стене; idle_test.gd -- ЗЕРНО ОСТРОВА: топчутся ли враги; cliff_test.gd -- ЗЕРНО ОСТРОВА [trace]: не жмутся ли к скалам; tangle_test.gd -- ОСТРОВА: не застревают ли среди рогаток; flee_test.gd -- ОСТРОВА: проход и бегство через рогатки; props_test.gd: постройки не в скалах; swirl_test.gd -- ОСТРОВА [trace]: не кружат ли у подъёмов; audit_test.gd -- ОСТРОВА: полные бои, кто где упёрся; fuss_test.gd -- ОСТРОВА: лишние движения своих; wits_test.gd -- ОСТРОВА: польза от самостоятельности отрядов; sand_test.gd -- ЗЕРНО ОСТРОВА: не вязнут ли враги; enemy_test.gd: замыслы врага, вожаки, план боя; intent_test.gd -- ОСТРОВ [trace]: замысел виден по поведению; council_test.gd -- ОСТРОВ ЗЕРНО: оборона без приказов по секундам; arena_test.gd -- [НОМЕРА]: бои арены; arena_tune.gd -- НОМЕРА: подбор равных сил; order_test.gd -- ОСТРОВА: слаженность стрелков и берег; slow_test.gd: картинка при 12-60 к/с; mood_test.gd: характеры и важность приказа; sortie_sim.gd -- ЧИСЛО [trace]: вылазки пятёрки без приказов; parse_all.gd: все скрипты разбираются; snag_test.gd -- ОСТРОВА аренаN [trace]: кто кружит, в камне, стрелки к врагу
xvfb-run -a godot --path . --resolution 1560x720 -- flow        # сквозная проверка касаниями
xvfb-run -a godot --path . --resolution 1560x720 -- heroes      # призыв, вылазка, итог касаниями
xvfb-run -a godot --path . --resolution 1560x720 -- away        # свернул игру, вернулся через сутки
xvfb-run -a godot --path . --resolution 1560x720 -- lab         # мастерская, регуляторы, «Сообщить»
godot --headless --path . --script tests/replay.gd -- ФАЙЛ      # повтор вылазки из рассказа игрока; lab_test.gd: запись и мастерская
xvfb-run -a godot --path . --resolution 1560x720 -- fits        # все кнопки на всех экранах видны
xvfb-run -a godot --path . --resolution 1560x720 -- shots DIR   # снимки (виды: home village fight war orders map camp melee prep night boss settle isle_07 new_5 near ...)
cd tools/art && python props.py [имя ...] ; python island_01.py ; python heroes.py ; python ruins.py ; python shores.py ; python islandgen.py build 28 --jobs 4    # пересборка моделей (Python 3.13 + bpy)
TIDE_KEYSTORE=... TIDE_KEYPASS=... tools/build_apk.sh           # APK в build/tide.apk
```
Облачное окружение для сборки описано в docs/ENVIRONMENT.md.

## Договорённости кода
- Godot 4.8, GDScript с типами, комментарии на русском.
- Герои: `scripts/hero/{core,sortie,camp}` без графики, `view` экраны. Числа и свойства врагов и ремёсел в `assets/content/*.json`, код спрашивает о свойстве (`Content.job`, `Content.foe`), а не о названии. Следит `tests/arch_test.gd`.
- `IslandData` хранит карту без графики. `IslandView` только рисует. Логика боёв должна работать без окна.
- Сцена собирается кодом из `scripts/main.gd`; одинаковые предметы рисует MultiMesh.
- Каналы вершин моделей: COLOR цвет, COLOR.a=0 светящееся окно, UV.x затенение, UV.y ветер.
- Файлы в assets/models и assets/maps (кроме .import) создаются скриптами, руками не правятся.
- После правки картинки обязательно посмотри снимки, после правки карты запусти тесты.

## Документы
GAME_DESIGN (часть 1: главная концепция), docs/CONCEPT_REVIEW (разбор и порядок версий), docs/TECH_PLAN (аудит кода и технические этапы), ARCHITECTURE, ART_DIRECTION, ROADMAP, PROGRESS, BUGS, ASSETS, PERFORMANCE, CHANGELOG, docs/PLAN (все принятые идеи по версиям 0.5-1.1), docs/RESEARCH, docs/ENVIRONMENT.
