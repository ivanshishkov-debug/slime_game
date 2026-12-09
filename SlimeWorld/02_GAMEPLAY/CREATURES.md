# CREATURES — Mellows

Источник истины для чисел — `Shared/Config/Species.luau` (после Ф4). Здесь — дизайн.

## Общая модель
| Параметр | Значение по умолчанию |
|---|---|
| Голод | 0 (сыт) → 100; рост +100 за 120 с |
| Голоден | ≥ 60 → ищет еду в радиусе 12 studs |
| Приём пищи | голод → 0, через 5 с производит Drop (любимая еда — 2 Drops) |
| Состояния | `Wild`, `Bubbled`, `Penned`, `Escaped` |
| Настроение (в загоне) | `Grumpy` (H<30 или голод=100 дольше 30 с) · `Content` (30–69) · `Happy` (≥70) |
| Движение | прыжки-хопы (серверный AI 5 Гц), параметры вида: высота, частота, скорость |

## Виды MVP
| Вид | Внешность | Биом | Диета / любимое | Ресурс (база Sparks) | Темперамент | Любит | Не любит | Особенность |
|---|---|---|---|---|---|---|---|---|
| **Mossbun** | круглый зелёный, моховая «шубка», уши-листья | Mossmeadow | Veggie / Rootbulb | Moss Dew (8) | Calm, Social | свой вид, Fizzpip, Puddlepuff | — | Самый простой, стартовый |
| **Fizzpip** | оранжевая капля с пузырьками газа внутри | Mossmeadow | Fruit / Sunberry | Fizz Crystal (12) | Energetic | Mossbun | Puddlepuff | Высокие быстрые прыжки, «шипит» при радости |
| **Puddlepuff** | полупрозрачный голубой, парит над землёй | Mossmeadow (Tidepool) | Critter / Glowmite | Tide Pearl (18) | Shy | Mossbun | Fizzpip, Thornback | Убегает от игрока при приближении бегом |
| **Thornback** | фиолетовый, кристальные шипы на спине | Gloomwood | Omnivore / Crunchcap | Thorn Shard (28) | Grumpy, Loner | — (≤3 своих — норм) | Fizzpip | Перепрыгивает обычные стены в Grumpy-состоянии; нужны High Walls |

## Ночной вид (v0.0.4)
| **Glimmerwisp** | прозрачный сиреневый, светящееся ядро, кристаллики-ушки, холодный свет | Critter / Glowmite | Lumen Drop (30) | Shy, пугливый (flee 18) | Puddlepuff, Mossbun | Thornback | Только ночью в Mossmeadow; дикие тают на рассвете, пойманные остаются |

## Ember Reach (v0.0.4)
| Вид | Внешность | Диета / любимое | Ресурс | Темперамент | Любит | Не любит | Особенность |
|---|---|---|---|---|---|---|---|
| **Emberkin** | тёмно-рыжее глянцевое желе, светящиеся трещинки, огонёк-хохолок | Critter / Ashmoth | Ember Opal (40) | Energetic, держит дистанцию (flee 13) | Boulderbub, Mossbun | Puddlepuff | Светится в темноте |
| **Boulderbub** | крупный каменный, камешки и мох на спине, сонные глаза | Fruit / Cinder Plum | Magma Pebble (34) | Calm | Emberkin, свой вид | Fizzpip | В Grumpy перелезает обычный забор — нужны High Walls |
Chord: Emberkin + Boulderbub → **Hearthstone Chord** (110).

## Редкость и появление (2026-12-09)
У каждого вида есть `rarity` (Config/Rarity) и `resist` (нужная сила пылесоса). Дикие выбираются с весом `Rarity.spawnWeight`: Common 40, Uncommon 24, Rare 14, Epic 7, Legendary 3, Mythic 1.

| Вид | Редкость | Сила |
|---|---|---|
| Mossbun, Sproutling, Pebblet | Common | 1 |
| Honeyblob, Petalpuff, Puddlepuff | Uncommon | 2 |
| Mushmallow, Fizzpip | Rare | 3 |
| Hopskip | Rare | 4 |
| Dandelune | Epic | 4 |
| Buzzlet | Epic | 5 |
| Glimmerwisp (ночь) | Legendary | 5 |
| Thornback, Boulderbub (Gloomwood) | Rare | 6 |
| Emberkin (Ember) | Epic | 7 |

Редкие варианты (Giant/Swift/Rainbow) добавляют +1 к силе, в пределах потолка зоны.

## Настроение и анимации (2026-12-09)
Сервер (CreatureAI, `Logic/Mood`) ставит атрибут `Mood`, клиент (CreatureVisualController) анимирует. Приоритет: scared > eat > happy > curious > hungry > sleep > idle.

| Mood | Когда | Анимация |
|---|---|---|
| scared | убегает от игрока | частая дрожь, сжался, глаза шире, красный «!» трясётся |
| eat | 1.4 с после еды | быстрое «жевание», глаза полуприкрыты, «nom» |
| happy | 2.5 с после выдачи ресурса | пружинит и покачивается, глаза-прищур, розовое сердце |
| curious | подходит к игроку | тянется вверх, глаза шире, «?» |
| hungry | голод ≥ 60 | поник, медленное дыхание, «...» |
| sleep | ночь, сыт, вид не ночной | глаза закрыты, глубокое дыхание, распластался, «z Z» уплывает вверх; не бродит, испуг будит |
| idle | остальное | дыхание, моргание |

Плюс постоянные: растяжение в прыжке, дрожь при приземлении, тяга к пылесосу (Attract) и упор (Resist), полёт в сопло при поимке. Значки видны ближе 70 studs.

## Mellowdex
Карточка: рамка и плашка цвета редкости (и у непойманных), описание, «Caught xN · needs {пылесос}+», характер и поведение, зона, еда и любимая еда, ресурс, друзья/недруги, найденные варианты. Непойманный — «???», зона и нужный пылесос.

## Пост-MVP (идеи)
Glimmerwisp (ночной, кристальный, только у фонарей) · Boulderbub (тяжёлый, ломает слабые загоны) · Cloudmop (улетает без крыши) · Emberkin (греет соседей) · Chimecap (гриб-усилитель гармонии) · **Gilded**-вариант любого вида (шанс 1/250, x5 ресурса).

## Требования к моделям
Low-poly, ≤ 1.5k треугольников, 1 материал + цвет через `Color`, «глаза» — Decal/SurfaceAppearance-free для экономии. Подробно: [[3D_MODELS]], [[ANIMATIONS]].
