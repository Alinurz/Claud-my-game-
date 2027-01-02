# Окружение

## Облако (Linux, Ubuntu 24.04)
1. Godot 4.8-stable и шаблоны экспорта с github.com/godotengine/godot/releases, сверить SHA512. Из шаблонов нужны только android_*.apk и version.txt, папка `~/.local/share/godot/export_templates/4.8.stable/`.
2. `apt-get install apksigner zipalign aapt adb mesa-vulkan-drivers` и JDK 21. Android SDK от Google не требуется: tools/build_apk.sh раскладывает эти программы так, как их ищет Godot.
3. Python 3.13: `uv venv -p 3.13 /opt/bpy && uv pip install --python /opt/bpy/bin/python bpy pillow numpy scipy scikit-image shapely`.
4. Ключ подписи и пароль лежат вне репозитория, в файлах проекта: `tide/keys/`. Без того же ключа телефон не обновит игру поверх старой версии.

Видеокарты в облаке нет, кадры рисует процессор: снимки верны, скорость нет.

## Windows и iPhone
Собирает GitHub (`.github/workflows/devices.yml`), когда меняется `project.godot` или `export_presets.cfg`: файлы лежат внизу страницы запуска. Windows там же запускается в двух рендерах и падает с ошибкой, если экран пуст. Версию править в `project.godot` и во всех четырёх разделах `export_presets.cfg`. `priliv.ipa` без подписи: ставить через Sideloadly или AltStore со своим Apple ID, подпись живёт 7 дней. В Godot на Linux Windows собирается так же: `--export-release Windows build/priliv.exe`, в шаблонах нужны `windows_*x86_64*`. Wine 9 в облаке не запускается.

## ПК с Windows 10 (по желанию)
Скачать Godot 4.8 (один файл, установка не нужна) и открыть project.godot. Если видеокарта не поддерживает Vulkan, запускать с ключом `--rendering-method gl_compatibility`; с 0.9.9 цвета там те же.

Godot в окне падает с `signal 4` до первого кадра: контейнер переехал на другой процессор, а шейдеры Mesa собраны под старый. Убрать `~/.cache/mesa_shader_cache`.
