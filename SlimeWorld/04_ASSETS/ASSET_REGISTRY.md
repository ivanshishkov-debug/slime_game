# ASSET REGISTRY

Статусы: `planned` → `generated` → `imported` → `optimized` → `in-game`. Статус меняется только после подтверждения.

| Id | Назначение | Размер (studs) | Формат | Tris | Текстуры | Анимации | Путь | Статус |
|---|---|---|---|---|---|---|---|---|
| `mdl_mossbun` | существо | 3×3×3 | Primitive | ≤1500 | цвет | hop, idle, eat | assets/creatures/mossbun | planned |
| `mdl_fizzpip` | существо | 2.5×3×2.5 | Primitive | ≤1500 | цвет + неон-частицы | hop, idle, eat | assets/creatures/fizzpip | planned |
| `mdl_puddlepuff` | существо | 3×3×3 | Primitive | ≤1500 | Glass-материал | float, idle, eat | assets/creatures/puddlepuff | planned |
| `mdl_thornback` | существо | 3.5×3×3.5 | Primitive | ≤1500 | цвет | hop, idle, eat, grumpy | assets/creatures/thornback | planned |
| `mdl_food_*` (4) | еда | ~1 | Primitive | ≤400 | цвет | — | assets/foods | planned |
| `mdl_res_*` (6) | ресурсы/Chord | ~1 | Primitive | ≤400 | цвет/неон | spin (код) | assets/resources | planned |
| `mdl_corral` | загон (L1/L2/HighWalls) | 24×24 | Primitive | ≤3000 | атлас | — | assets/ranch | planned |
| `mdl_exchange_bin` | продажа | 6×6×6 | Primitive | ≤2000 | атлас | — | assets/ranch | planned |
| `mdl_wand` | Tool | 0.4×3 | Primitive | ≤800 | цвет | — | assets/tools | planned |

> До готовности ассетов используются **плейсхолдеры** из примитивов Studio (сферы нужного цвета) — разработка не блокируется.

## Кандидаты из Creator Store (2026-12-09, бесплатные, скрипты удаляются при загрузке)
| Вариант | Asset ID | Пак | Что внутри | Статус |
|---|---|---|---|---|
| A | 109637424937405 | Nature stylized Pack | мягкие «пухлые» деревья (лиственные, ели, осенние, берёза), заснеженные версии, пальмы, кактусы, кусты, камни, гора | **ВЫБРАН** (2026-12-09). 22 модели в `ServerStorage.NatureAssets`: OakTree, AutumnTree, BirchTree, TallPine, Bush, BerryBush, FloweringBush, DryBush, DesertBush, GrassTuft, MossyBoulder, MediumRock, SmallRocks, Log, Stump, Sunflower, SteppingStones, WaterLily, Cactus, SecondCactus, CoconutPalm, FanPalm |
| B | 96193157220829 | Stylized Colorful Tree Pack – 30 | лиственные деревья с текстурой листьев, много цветов (зелёные, синие, фиолетовые, красные) | превью `previews/pack1_leafy.jpg` |
| C | 96229262258050 | Low Poly Stylized Nature Pack | угловатый low-poly: деревья, ели, кусты, камни, водопад, островки | превью `previews/pack6_lowpoly.jpg` |
| — | 127417777485561 | Yasu's Stylized Tree Pack | содержал 8 скриптов — отклонён | — |
| — | 108483796735743, 125453768808979 | — | слабые модели | отклонены |

Как загружено: Edit-режим, Command Bar, `game:GetObjects("rbxassetid://ID")`, удаление всех LuaSourceContainer. Превью лежат в `workspace.AssetPreview` (временная папка, удалить после выбора).

**Важно:** `ServerStorage.NatureAssets` хранится в самом месте Studio (Rojo его не трогает). Если папка пропадёт — карта вернётся к старому декору из эллипсоидов; восстановить: Command Bar в Edit, `game:GetObjects("rbxassetid://109637424937405")`, удалить скрипты, скопировать модели из списка выше в `ServerStorage.NatureAssets`. Листва — MeshPart `Foliage`/`Canopy` с текстурой (Color её не красит), для перекраски текстура снимается.

## Кандидаты построек (2026-12-09, бесплатные, вставлены через Toolbox, скрипты удалены)
Новые бесплатные модели `game:GetObjects` не отдаёт («User is not authorized») — их нужно вставлять через Toolbox (фильтр Price: Free). Платные (например «Stylized Farmyard» $12.99) не покупаем.
| № | Пак | Что внутри | Превью |
|---|---|---|---|
| 1 | Free Farm Props Starter Pack | мельница, колодец, лоток с навесом, арка из цветов, будка, тюк сена, корыто, яблоня, подсолнухи, скамейки | `previews/build1_farm_starter.jpg` |
| 2 | Cozy_Farm_Production_Props_Lite_6 | забор, ящик, лоток с овощами, лейка, морковь | `previews/build2_cozy_farm.jpg` |
| 3 | Village & Tycoon Props Expansion | дозорная вышка, бочки, ковёр, гирлянда фонариков, указатели, лестница | `previews/build3_village_props.jpg` |
| 4 | Fountain Spawnpoints / Fountain (park) / Low poly farm / Barn (by Batlicia) | 2 фонтана, 2 простых амбара (в двух было 2 и 6 скриптов — удалены) | `previews/build4_fountains_barns.jpg` |
Лежат во временной `workspace.AssetPreview`.

## Реквизит построек — ВЫБРАНО (2026-12-09): `ServerStorage.PropAssets` (30 моделей)
Из паков 1–3 и фонтана (park): Windpump, Well, FarmStand, ProduceCart, PumpkinDisplay, AppleCrate, MilkChurns, Doghouse, RockingChair, FlowerArch, Sunflowers, HayBale, Trough, HangingLantern, Beehives, HoneyStand, PottingBench, FarmFence, Crate, MarketStand, Pumpkin, WateringCan, StringLights, StoneBench, Barrels, CratePile, ShopSign, Bucket, Cart, Fountain. Скрипты удалены, все части Anchored. Амбар участка — собран кодом (`MapService.barn`), не из пака. Восстановление: Toolbox (Price: Free) → вставить пак → удалить скрипты → скопировать модели с этими именами в `ServerStorage.PropAssets`.

## Модели из места теперь в репозитории (2026-12-10)
`ServerStorage.NatureAssets`, `PropAssets` и `FoodMeshes` выгружены в `assets/place/*.rbxm` и подключены в `default.project.json` (ServerStorage, `$ignoreUnknownInstances`). Rojo создаёт их при подключении — у любого, кто сделал `git pull`.
- Чтобы обновить модели: поправить папку в Studio → ПКМ → Save / Export → Save to File… → перезаписать файл в `assets/place/` → закоммитить. Иначе Rojo при следующем подключении вернёт версию из файла.
- Проверено: Rojo создаёт копию, идентичную оригиналу (88 / 414 / 45 объектов, MeshId, размеры и текстуры совпали), в Play деревья и реквизит на месте.

## Магазин (PROMPT 06b, 2026-12-10)
| Файл | Asset ID | Что |
|---|---|---|
| `art/store/store_sheet.png` | 70950260537851 | 16 иконок магазина 4×4 (Figma AI, фон вырезан), `UI/ImageAtlas` `st_*`, `up_bag_stitch_*` |
| `art/store/burst.png` | 97077084506115 | белые лучи с альфой для праздничного окна (`UI/PurchaseFx`) |
Исходники: `art/store/store_sheet_white.png` (до вырезки), `art/store/burst_raw.png`.
| `art/store/shop_sheet.png` | 130911836597064 | 16 иконок разделов магазина 4×4 (вкладки, капсула, перерождение, закрытый скин, загон, категории, буст) |
Исходники: `art/store/shop_sheet_white.png` (от Figma), `art/store/shop_sheet_keyed.png` (фон вырезан, до выравнивания).

## PROMPT 09
| Файл | Asset ID | Что |
|---|---|---|
| `art/icons/atlas3.*` | 85958525866787 | 11 иконок: предметы Everwinter, Auto-Collector, Backpacks, Button |
| `art/blender/world_models.fbx` | 91299491363541 | 19 мешей, ID каждого в `Visual/MeshLibrary` |

## PROMPT 10
| Файл | Asset ID | Что |
|---|---|---|
| `art/icons/atlas4.png` | 72864889019768 | 6 иконок тач-кнопок, 4×2 по 256 |
| `art/promo/*.png` | не загружены | страница игры, [[THUMBNAIL_DESIGN]] |
