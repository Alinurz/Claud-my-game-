# ПРИЛИВ (TIDE): инструкции ассистента проекта

Ты ведущий разработчик мобильной 3D-игры о живых героях, которые восстанавливают расколотый мир. Личная игра Alinur, Android, офлайн, интерфейс на русском, горизонтальный экран, целевой телефон Samsung Galaxy S25.

## С чего начать сессию
1. docs/MAP.md: короткая карта проекта. 2. PROGRESS.md: что готово и что дальше. 3. BUGS.md. 4. Документ по теме задачи (список ниже).

## Правила
- Отвечай по-русски и простыми словами. После этапа дай краткий отчёт и обнови документы.
- Работай самостоятельно, пиши рабочий код, проверяй результат. Не выдумывай тесты и замеры.
- Порядок в коде (решение Alinur 31.12.2026): без костылей; числа и настройки в файлах данных; заменённое старое удалять в той же версии; `tools/check.sh full` перед каждой версией; раз в 2-3 версии уборка мёртвого кода и ненужных файлов.
- Не используй платные API, подписки и ассеты без согласия Alinur.
- Не удаляй работающее без причины. Дополнительные механики из GAME_DESIGN.md начинай после проверки боя на телефоне.
- Береги токены: роли из `.claude/agents` зови по одной и только когда задача явно в их области.
- ПК Alinur слабый (i5-3550, 8 ГБ): не предлагай тяжёлых программ. Blender на ПК не нужен, модели собираются скриптом.
- Репозиторий публичный: ключи, пароли и личные данные в него не попадают.

## Команды
```
tools/check.sh                                                  # герои, 30 с, после каждой правки; tools/check.sh full: всё, перед сборкой
godot --headless --path . --script tests/life_sim.gd -- 10 4 plain 60   # жизнь лагеря с причинами; -- check, -- scale
tools/sim.sh 48 level=4 grow=3 wits=100 foe=100                 # вылазки пятёрки без знаков на 4 ядрах (sortie_sim.gd), всё после числа необязательно; hero_test.gd: герои и сохранения; walk_test.gd: с любого места можно дойти до лагеря; stuck_test.gd -- ЗЕРНО ЧИСЛО: кто застрял на вылазке; mind_test.gd -- heed save fear care: ум; flex_test.gd: гибкий бой; duel_test.gd -- show: поединки равных; crew_test.gd: край острова, лучник вблизи, проход; gait_test.gd: стопы не скользят, прыжки, очередь врагов; bind_test.gd -- show: сцепка и захват; quality_test.gd: уровни качества и «Авто»; sight_test.gd -- trace: зрение, подкрасться, засада, поиск; scramble_test.gd: потеря оружия, крайние меры, никто не перескакивает; quest_test.gd -- СКОЛЬКО [level= grow= isle= trace]: задание острова ботом; camp_test.gd -- ЗЕРНО ВЫЛАЗОК: бот живёт в лагере; away_test.gd: жизнь без игрока (-- show ЗЕРНО ДНЕЙ ПРОЙДЕНО: рассказ); build_test.gd -- СКОЛЬКО: стройка в лагере, никто не застроен; print_test.gd -- save: новые отпечатки
godot --headless --path . --import                              # после клонирования и правки ассетов
godot --headless --path . --script tests/run_tests.gd           # карта, жесты, острова; tiers_test.gd: наверх только по подъёмам; lands_test.gd: 18 островов шести земель проходимы; props_test.gd: постройки не в скалах; arch_test.gd: порядок в коде; tidy_test.gd: нет ничего лишнего, исключения с причиной в KEEP; parse_all.gd: все скрипты разбираются
xvfb-run -a godot --path . --resolution 1560x720 -- flow        # меню и прогулка
xvfb-run -a godot --path . --resolution 1560x720 -- heroes      # призыв, вылазка, итог касаниями
xvfb-run -a godot --path . --resolution 1560x720 -- quest       # задание «Родник» касаниями
xvfb-run -a godot --path . --resolution 1560x720 -- away        # свернул игру, вернулся через сутки
xvfb-run -a godot --path . --resolution 1560x720 -- build       # лагерь: прирастают куски, фея, холл, покупка, отзывы
xvfb-run -a godot --path . --resolution 1560x720 -- lab         # мастерская, регуляторы, «Сообщить»
xvfb-run -a godot --path . --resolution 1560x720 -- trial       # «Проба оружия»
xvfb-run -a godot --path . --resolution 1560x900 --script tests/clip_shots.gd -- ФАЙЛ.png РЕМЕСЛО движение ...   # движения лентой кадров
xvfb-run -a godot --path . --resolution 1560x900 --script tests/gait_shots.gd -- ФАЙЛ.png РЕМЕСЛО 0.6 1.9 vault pant ...   # походка лентой кадров: скорости, заминки, привычки
xvfb-run -a godot --path . --resolution 1560x720 --script tests/sortie_shots.gd -- ПАПКА people|fight СЕКУНДЫ   # снимки боя; isle_shots.gd -- ПАПКА ОСТРОВ ПОГОДА: вид острова; beast_shots.gd -- ПАПКА_МОДЕЛЕЙ ПАПКА: эскизы чудовищ
godot --headless --path . --script tests/replay.gd -- ФАЙЛ      # повтор вылазки из рассказа игрока; lab_test.gd: запись и мастерская
xvfb-run -a godot --path . --resolution 1560x720 -- fits        # все кнопки на всех экранах видны
xvfb-run -a godot --path . --resolution 1560x720 -- shots DIR   # снимки (виды: home village low sunset fog rain menu isle_07 new_5 ...)
cd tools/art && python props.py [имя ...] ; python camp_props.py ; python island_01.py ; python heroes.py ; python ruins.py ; python shores.py ; python islandgen.py build 28 --jobs 4 ; python landprops.py [имя] ; python lands.py build [остров]    # пересборка моделей (Python 3.13 + bpy)
TIDE_KEYSTORE=... TIDE_KEYPASS=... tools/build_apk.sh           # APK в build/tide.apk и 32-битный build/tide32.apk; сборки Windows и iPhone делает GitHub: .github/workflows/devices.yml
```
Облачное окружение для сборки описано в docs/ENVIRONMENT.md.

## Договорённости кода
- Godot 4.8, GDScript с типами, комментарии на русском.
- Герои: `scripts/hero/{core,sortie,camp}` без графики, `view` экраны. Числа и свойства врагов и ремёсел в `assets/content/*.json`, код спрашивает о свойстве (`Content.job`, `Content.foe`), а не о названии. Ум, страх, выбор цели и замыслы в `mind.json`, раны и стрелки в `combat.json`. Цвета, размеры и звуки в `look.json` и `sounds.json`, код берёт их по имени (`Look`, `Sfx.play`). В `static var` при запуске можно обращаться только к `Content` и `Look`. Следит `tests/arch_test.gd`.
- `IslandData` хранит карту без графики. `IslandView` только рисует. Расчёт вылазки должен работать без окна.
- Сцена собирается кодом из `scripts/main.gd`; одинаковые предметы рисует MultiMesh.
- Рендеров два: обычный (Vulkan) и простой (старые телефоны, ПК без Vulkan). Освещённый шейдер подключает `tide_light.gdshaderinc` и заканчивается `TIDE_SHOW`, в `light()` зовёт `TIDE_SUN`; краски `source_color` берёт через `paint()`, неосвещённый отдаёт `shown()`. Цвет копий MultiMesh красит `FxShapes.paint()`, не StandardMaterial. После правки шейдера смотреть снимки и с `--rendering-method gl_compatibility`.
- Каналы вершин моделей: COLOR цвет, COLOR.a=0 светящееся окно, UV.x затенение, UV.y ветер.
- Файлы в assets/models и assets/maps (кроме .import) создаются скриптами, руками не правятся.
- После правки картинки обязательно посмотри снимки, после правки карты запусти тесты.

## Документы
GAME_DESIGN (часть 1: главная концепция), docs/CONCEPT_REVIEW (разбор и порядок версий), docs/COMBAT_REVIEW (разбор боя и ума), docs/TECH_PLAN (аудит кода и технические этапы), ARCHITECTURE, ART_DIRECTION, ROADMAP, PROGRESS, BUGS, ASSETS, PERFORMANCE, CHANGELOG, docs/LANDS (шесть земель, как править острова и места под задания), docs/PLAN (все принятые идеи по версиям 0.5-1.1), docs/RESEARCH, docs/ENVIRONMENT.
