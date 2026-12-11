# TEXTURES

Минимум текстур: цвет через `Color` у MeshPart. Атласы 1024² на биом для пропсов. Глаза существ — Decal 256² (общий атлас вариантов эмоций: happy/content/grumpy). Terrain — встроенные материалы Roblox с `MaterialService`-вариантами (пост-MVP).

## Рельеф: свои мультяшные текстуры (MaterialVariant)

- Картинки рисует `tools/textures/generate.py` (бесшовные 1024², цвет + карта нормалей для камня) → `assets/textures/`, превью `_preview.png`.
- Список материалов и ID загруженных картинок — `assets/textures/materials.json`.
- Загрузка: `tools/textures/upload.py` (Open Cloud, ключ в `ROBLOX_API_KEY`, `--user-id` или `--group-id`) — сам пишет ID и вызывает `sync_project.py`.
- `sync_project.py` собирает раздел `MaterialService` в `default.project.json`: MaterialVariant + подмена `<Material>Name`. Скриптом в игре это сделать нельзя (свойства только для плагинов), локальные `rbxasset://` рельеф не грузит — нужны настоящие ID.
- После обновления проекта: Studio → Rojo → Disconnect → Connect.
