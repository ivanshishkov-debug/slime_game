# 3D MODELS

## Пайплайн
1. Требования (здесь) → 2. Создание по [[ADR-008-3d-pipeline-without-waspes]] (примитивы → Studio-генерация → внешние) → 3. Проверка стиля/топологии → 4. Импорт в Studio (3D Importer, FBX/OBJ) → 5. Оптимизация (CollisionFidelity, RenderFidelity, Anchored для статики) → 6. Шаблон в `ReplicatedStorage.Assets` → 7. Запись в [[ASSET_REGISTRY]].
> Основной способ для MVP — процедурные модели из примитивов.

## Общие требования стиля
Мягкие скруглённые формы, stylized low-poly, чистые плоские цвета/градиенты, без фотореалистичных текстур, крупные выразительные глаза у существ. Pivot — в центре основания. Масштаб: 1 unit = 1 stud.

## Бюджеты
| Тип | Треугольники | Текстура |
|---|---|---|
| Существо | ≤ 1 500 | ≤ 512² или без текстуры (цвет) |
| Еда / ресурс | ≤ 400 | без текстуры |
| Пропс природы | ≤ 2 000 | атлас 1024² на биом |
| Постройки ранчо | ≤ 3 000 | атлас |

## Шаблон промта (существо)
```
Stylized cute low-poly creature for a cozy game, soft rounded jelly body,
[описание вида], big glossy eyes, simple flat colors [палитра],
no texture detail, clean topology, ~1500 triangles, T-pose not needed,
centered pivot at bottom, single mesh, game-ready.
```
Пример (Mossbun): `round green jelly blob covered in soft moss fur, two leaf-shaped ears, tiny stubby feet, palette #8BD17C #5FA55A #FFF4D6`.

## Blender-меши (PROMPT 05)
Скрипты в `art/blender/` запускаются без интерфейса: `blender -b --python <скрипт>`. FBX импортируется через Asset Manager → Import.

**Еда** — `food_models.py` → `food_models.fbx`
- Импорт кладётся в `ServerStorage.FoodMeshes`, затем папка сохраняется в `assets/place/FoodMeshes.rbxm` (Save to File) и коммитится — Rojo синхронизирует её у всех.
- `server/Assets/ItemModels` собирает еду из частей `<itemId>_<Part>` и красит их по таблице `MESH_LOOKS`.

**Слаймы** — `slime_models.py` → `slime_models.fbx`
- Меши: body, crystal, spike, horn, flame, leaf, clover.
- Каждый меш вписан в куб 1×1×1. В ассете это 100 единиц, потому что FBX в сантиметрах.
- `shared/Visual/CreatureModels`: в `MESH_IDS` хранятся id ассетов, в `MESH_BY_PART` — какая часть получает какой меш.
- Части получают SpecialMesh FileMesh со `Scale = размер / 100`. Позиции деталей и мордочки не меняются.
- Сжатие при прыжках работает как раньше: клиент меняет Scale у Shell.

| Меш | Asset ID | Части |
|---|---|---|
| body | 125615928462112 | Shell, Jelly (все виды) |
| crystal | 139710595469969 | Thorn, Crystal, Shard |
| spike | 120394077183537 | Spike, SideSpike, Needle |
| horn | 117482260012307 | Horn, Tusk (кроме Hollowhorn) |
| flame | 130819496177131 | Flame, TailFlame |
| leaf | 120002287474998 | Ear |
| clover | 95799486596855 | Leaf |

## PROMPT 09: 19 мешей мира
Исходник `art/blender/world_models.py`, превью `art/blender/world_preview.png`, модель 91299491363541. ID и пропорции: `Visual/MeshLibrary`.
antler, mitten, star, hat, snail, shroom, basket, satchel, flap, geode, cage, pine, pinesnow, frosttree, fern, icearch, icecluster, rib, drift.

Импорт Roblox поворачивает меш на 180°: +X из Blender смотрит в −X.

Meshy и другие генераторы 3D не использовались: нужен аккаунт владельца. Всё сделано в Blender.
