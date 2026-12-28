# Конвейер моделей

Нужен Python 3.13 с пакетами bpy, numpy, scipy, scikit-image, shapely, pillow.

- `props.py [имя ...]` модели предметов
- `island.py` рельеф, карты и расстановка
- `extras.py` шум и звук моря (нужен ffmpeg)

После запуска: `godot --headless --path . --import`.
