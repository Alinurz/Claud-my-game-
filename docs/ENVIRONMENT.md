# Окружение

## Облако (Linux, Ubuntu 24.04)
1. Godot 4.8-stable и шаблоны экспорта с github.com/godotengine/godot/releases, сверить SHA512. Из шаблонов нужны только android_*.apk и version.txt, папка `~/.local/share/godot/export_templates/4.8.stable/`.
2. `apt-get install apksigner zipalign aapt adb mesa-vulkan-drivers` и JDK 21. Android SDK от Google не требуется: tools/build_apk.sh раскладывает эти программы так, как их ищет Godot.
3. Python 3.13: `uv venv -p 3.13 /opt/bpy && uv pip install --python /opt/bpy/bin/python bpy pillow numpy scipy scikit-image shapely`.
4. Ключ подписи и пароль лежат вне репозитория, в файлах проекта: `tide/keys/`. Без того же ключа телефон не обновит игру поверх старой версии.

Видеокарты в облаке нет, кадры рисует процессор: снимки верны, скорость нет.

## ПК с Windows 10 (по желанию)
Скачать Godot 4.8 (один файл, установка не нужна) и открыть project.godot. Если видеокарта не поддерживает Vulkan, запускать с ключом `--rendering-method gl_compatibility`; вид в этом режиме не проверялся.

Godot в окне падает с `signal 4` до первого кадра: контейнер переехал на другой процессор, а шейдеры Mesa собраны под старый. Убрать `~/.cache/mesa_shader_cache`.
