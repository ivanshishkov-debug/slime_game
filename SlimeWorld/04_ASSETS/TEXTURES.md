# TEXTURES

Минимум текстур: цвет через `Color` у MeshPart. Атласы 1024² на биом для пропсов. Глаза существ — Decal 256² (общий атлас вариантов эмоций: happy/content/grumpy). Terrain — встроенные материалы Roblox с `MaterialService`-вариантами (пост-MVP).

## Рельеф: свои мультяшные текстуры (MaterialVariant)

- Картинки рисует `tools/textures/generate.py` (бесшовные 1024², цвет + карта нормалей для камня) → `assets/textures/`, превью `_preview.png`.
- Список материалов и ID загруженных картинок — `assets/textures/materials.json`.
- Загрузка: `tools/textures/upload.py` (Open Cloud, ключ в `ROBLOX_API_KEY`, `--user-id` или `--group-id`). Open Cloud создаёт **Decal**, а MaterialVariant нужен ID картинки внутри: скрипт печатает команду для Command Bar, её вывод `SWMAP …` → `tools/textures/apply_map.py`.
- Roblox **умножает** текстуру на цвет материала рельефа: у материалов со своей текстурой MapService ставит белый цвет (иначе «кислотно»). Цвет пыли под ногами — таблица в WorldLifeController.
- Подмена действует и на детали (Part) с теми же материалами. Существа и боссы переводятся на «игрушечные» материалы (`CreatureModels.toyMaterials`: камень → SmoothPlastic, трава/снег → Fabric), чтобы текстуры рельефа не ложились на них пятнами.
- Дерево для построек и заборов: `wood`, `woodplanks` — светлые почти нейтральные (Roblox умножает текстуру на цвет детали, оттенок даёт сама деталь). Сгенерированы, ждут загрузки (`upload.py` → `apply_map.py`).
- `sync_project.py` собирает раздел `MaterialService` в `default.project.json`: MaterialVariant + подмена `<Material>Name`. Скриптом в игре это сделать нельзя (свойства только для плагинов), локальные `rbxasset://` рельеф не грузит — нужны настоящие ID.
- После обновления проекта: Studio → Rojo → Disconnect → Connect.
