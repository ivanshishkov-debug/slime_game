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
