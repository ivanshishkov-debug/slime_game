# TASKS

Статусы: `todo` · `doing` · `written` · `tested-in-studio` · `done`.

## Phase 2 — Core Architecture ✅ (2026-12-08)
| Id | Задача | Результат | Статус |
|---|---|---|---|
| T2.1 | Rokit + rojo, wally, selene, stylua | версии в `rokit.toml` | done (StyLua заблокирован Windows Smart App Control) |
| T2.2 | `default.project.json` + каркас `src/` | синхронизация в Studio | tested-in-studio ✅ |
| T2.3 | Загрузчик `Shared/Util/ModuleLoader` (Init → Start) | спецификация ModuleLoader | tested-in-studio ✅ |
| T2.4 | `Signal`, `Guard`, `RateLimiter`, `PathUtil` | спецификации | tested-in-studio ✅ |
| T2.5 | `Net` + каталог `Net/Remotes` (валидация, rate-limit, все Remotes создаются сервером при старте) | спецификация Net | tested-in-studio ✅ |
| T2.6 | ProfileStore `lm-loleris/profilestore@1.0.3` → `ServerScriptService.ServerPackages` | `wally install` | done |
| T2.7 | `DataService` + `Data/Template` + `Data/Migrations` | загрузка, дельты, сохранение между сессиями (sparks 0 → 25 → 25 после перезапуска) | tested-in-studio ✅ |
| T2.8 | `DataController` (кэш, `Observe`, `Changed`) | клиент получил `sparks = 25` | tested-in-studio ✅ |
| T2.9 | `Types` + `Config/*` (Species, Items, Upgrades, Zones, Harmony, Gameplay) | спецификация целостности конфигов | tested-in-studio ✅ |
| T2.10 | `selene.toml` (std roblox) | `selene src`: 0 ошибок, 0 предупреждений | done |

Итог тестов в Studio: **63 passed, 0 failed**. Dev-команды: `workspace:SetAttribute("DevCommand", "sparks 25")` (см. [[TESTING]]).

## Phase 3 — Player System ✅ (2026-12-08)
| Id | Задача | Результат | Статус |
|---|---|---|---|
| T3.1 | `MovementController` + `Logic/Stamina` | бег 18 → 28, выносливость, блок после истощения до 25% | written (логика 9/9 в тестах; бег вживую не замерялся) |
| T3.2 | `PlayerService`: проверка скорости | рывки 74 studs/s → лог `limit 36` | tested-in-studio ✅ |
| T3.3 | `InputController` (ПК/геймпад/тач, Ctrl — свободный курсор) | 4 контроллера стартуют без ошибок | tested-in-studio ✅ |
| T3.4 | `AimController` + `Logic/AimMath` | прицел-точка, камера через плечо, ближайшая цель подсвечена, дальняя/за стеной — нет | tested-in-studio ✅ (мобильный режим — не проверен на устройстве) |
| T3.5 | Bubble Wand `Assets/WandTool` (примитивы), выдаётся при спавне | палочка в руке, смотрит вперёд | tested-in-studio ✅ |

Тесты Studio: **80 passed, 0 failed**. Dev: `workspace:SetAttribute("DevCommand", "targets")`. Решение по камере — [[ADR-009-shoulder-camera-aim]].

## Phase 4 — Creature System ✅ (2026-12-08)
| Id | Задача | Результат | Статус |
|---|---|---|---|
| T4.1 | `Assets/CreatureModels`, `Assets/ItemModels` (примитивы) | 4 вида: тело-шар + глаза + черты вида; еда — шары, ресурсы — светящиеся кристаллы | tested-in-studio ✅ |
| T4.2 | `CreatureService` + `ItemService` (реестры, атрибуты, теги, лимиты 260/400) | спецификация реестров | tested-in-studio ✅ |
| T4.3 | `CreatureAI` (единый цикл 5 Гц, прыжки `Logic/Hop`, возврат к дому) | 30 существ: тик avg 0.18 мс, max 1.05 мс | tested-in-studio ✅ |
| T4.4 | Голод → поиск еды (`Logic/Diet`) → поедание → ресурс через 5 с (любимая еда ×2) | после `hungry` появились Moss Dew / Tide Pearl / Fizz Crystal | tested-in-studio ✅ |
| T4.5 | `SpawnService`: зоны `ZoneVolume`, бюджеты, досоздание < 70%, респавн еды 45–90 с | 30 существ + 40 еды в тестовой зоне | tested-in-studio ✅ (досоздание и респавн еды — по коду, отдельно не замерялись) |
| T4.6 | `CreatureVisualController`: squash & stretch через локальный SpecialMesh, ≤ 80 studs | — | written (визуально не оценено крупным планом) |

Тесты Studio: **102 passed, 0 failed**. Dev: `zone mossmeadow`, `hungry`, `food <itemId> <n>`.

## Phase 5 — Capture System ✅
| Id | Задача | Критерий приёмки | Статус |
|---|---|---|---|
| T5.1 | `CaptureService`: `WandCapture` — дальность от серверной позиции (+4 допуск), кулдаун 0.2 с, свободный/стековый слот, чужой загон, защита предмета | подделанные запросы отклоняются | done (Studio: неверный id, слот 99 — отклонены) |
| T5.2 | `WandRelease`: выпуск из слота, бросок по направлению, предмет защищён 1 с | выпущенное существо снова в мире | done (Studio: существ 3 → 4) |
| T5.3 | `WandController`: удержание 0.4 с, слоты 1–4/колесо (активный слот — клиентский, `WandSelect` убран) | ПК/геймпад/тач | written (серверный путь проверен через FireServer; реальное прицеливание мышью и тач не проверены) |
| T5.4 | `BubbleVisualController`: «гусеница» от левого плеча, атрибут `Bubbles` для чужих (≤ 120 studs) | пузыри видны и следуют | done (свой персонаж) |
| T5.5 | Временный HUD: Sparks сверху по центру, слоты снизу, тосты | активный слот подсвечен | done |

Чистая логика `Logic/Bubbles` + спецификация. Тесты Studio: **116 passed, 0 failed**. Dev: `shelf` (полка предметов перед игроком).
Проверено: захват предметов со стаком, сохранение пузырей между сессиями, захват существа (mellowdex, stats.caught), тост «пузыри заполнены», выпуск.

## Phase 6 — Farming (базово реализовано, ждёт плейтеста — см. [[PLAYTEST_CHECKLIST]])
| Id | Задача | Критерий приёмки | Статус |
|---|---|---|---|
| T6.1 | `RanchService`: участок ранчо на игрока, слоты построек, сохранение в профиле | участок выдаётся и восстанавливается | todo |
| T6.2 | `CorralService`: загон (вместимость 6/10, лимит 12), существа в загоне `penned` за владельцем | чужой не может захватить | todo |
| T6.3 | Кормушка: предметы из пузыря → кормление существ загона | существа едят без ручной подачи | todo |
| T6.4 | `Logic/Harmony` (0–100, пересчёт 2 с), настроения Grumpy/Content/Happy, множитель Drops | спецификация | todo |
| T6.5 | Chord Gems: пары видов в загоне → редкий ресурс | спецификация + Studio | todo |
| T6.6 | Побег Grumpy (15% / 20 с без High Walls) | спецификация | todo |

## PROMPT 03 — мир и исследование (2026-12-10, код готов, ждёт плейтеста)
| Id | Задача | Статус |
|---|---|---|
| P3.1 | Авто-всасывание: переключатель, сохранение, без спама, защита от повторов | done (Studio: HUD), плейтест |
| P3.2 | 11 участков, 3 пещеры, декор, стенки, зоны | done (Studio: снимки) |
| P3.3 | Сундуки 4 ярусов, секреты, реликвии, ритуалы, Атлас | done (тесты), плейтест |
| P3.4 | Боссы и мини-боссы, метки атак, нокаут, награды | done (тесты логики), плейтест |
| P3.5 | Gnashling: модель, поведение, спавн по землям | done (тесты конфига), плейтест |
| P3.6 | Материалы → Seeker Lens / Thistle Guard / Kiln Nozzle | done (тесты) |
| P3.7 | UI-аудит: эмодзи убраны, новые окна в теме | частично — старые окна не перерисовывались |
| P3.8 | Баланс боссов и Gnashling по итогам плейтеста | todo |
| P3.9 | Замер при 6 игроках и бое с боссом; телефон | todo |
| P4.1 | Figma: токены, стили, Button 4×4, бейджи, HP-бары, 14 иконок, 3 экрана | done (снимок страницы) |
| P4.2 | Удалить стан; drain удержанием (сервер: дальность, LOS, урон), Vigor | done (тесты, pvecheck) |
| P4.3 | 4 агрессивных вида со своими стилями атак | done (pvecheck 4/4), плейтест |
| P4.4 | Доступ к боссам: стены, рельеф, Show way; Boss Lab | done (pathaudit 10/10, labcheck 5/5) |
| P4.5 | Перенос Figma в игру: иконки, окно наград, HUD-монета, Атлас | done (снимок Play), плейтест |
| P4.6 | Плейтест 7h; баланс Zipling/Thudmaw | todo |

## PROMPT 05 — Frostveil, виды, UI (2026-12-10, код готов, ждёт плейтеста)
- [x] Меню из Figma AI, атласы иконок, новый магазин
- [x] Еда — Blender-меши
- [x] Frostveil: рельеф, декор, 7 видов, погода, атмосфера, сундуки и секреты
- [x] Cloverkin, Lumiwick, Geyserling
- [ ] Плейтест [[PLAYTEST_CHECKLIST]] 7i
- [x] Blender-меши слаймов (тело и детали)

## Phase 7+ (крупно)
- См. [[MASTER_PLAN]].

## Ручные задачи (для владельца проекта)
| Id | Задача | Статус |
|---|---|---|
| M1 | Открыть `SlimeWorld/` как vault в Obsidian | done |
| M2 | Создать тестовое место в Roblox, включить *Enable Studio Access to API Services* | done (Place ID 106098551313782) |
| M3 | Решить: создать группу Roblox (для владения игрой и ассетами) | todo |
| M4 | ~~Waspes~~ → заменён, см. ADR-008 | done |
| M5 | Figma: создать файл или подключить доступ | done (MCP) |

## PROMPT 06 — Магазин, экономика, монетизация (2026-12-10)
| Id | Задача | Результат | Статус |
|---|---|---|---|
| T6.1 | Каталог `Config/Store` (7 категорий, поля товара, вкл/выкл) | `Store.spec` | tested-in-studio ✅ |
| T6.2 | `Logic/Capacity`: сумка, стопка, пузыри, наборы | `Store.spec` | tested-in-studio ✅ |
| T6.3 | `PurchaseService`: ProcessReceipt, PurchaseId, gamepasses, песочница | dev `store …` в Play | tested-in-studio ✅ (песочница) |
| T6.4 | `StoreController` — API для UI из Figma | вкладка Store | tested-in-studio ✅ |
| T6.5 | VIP / Collector косметика (титул, чат, искры, рамки Dex) | — | written (визуально не проверено) |
| T6.6 | Наборы пылесоса `LoadoutAction` | — | written |
| T6.7 | Bag Stitching I/II за Sparks | `Store.spec` | tested-in-studio ✅ |
| T6.8 | Схема v6, перерождение сохраняет покупки | `Store.spec` | tested-in-studio ✅ |

## Ручные задачи PROMPT 06
| Id | Задача | Статус |
|---|---|---|
| M6 | Создать 6 passes и 9 products, вписать ID в `Config/Store` ([[ROBLOX_PURCHASE_SETUP]]) | done (живая покупка не проверена) |
| M7 | Иконки товаров 512×512 (можно в Figma) | done |

## PROMPT 08 — аудит и улучшения (2026-12-15)
| Id | Задача | Статус |
|---|---|---|
| T8.1 | Сохранения: v7, Sanitize, хранилище Studio, перерождение | tested-in-studio ✅ |
| T8.2 | Goals: путь и достижения | tested-in-studio ✅ |
| T8.3 | Окно загона, Auto-Collector, защита от чужих | tested-in-studio ✅ (`ranchcheck`) |
| T8.4 | Офлайн-ранчо | tested-in-studio (логика в тестах); реальный выход на время не проверен |
| T8.5 | Детали скинов | tested-in-studio ✅ (осмотр) |
| T8.6 | Компактный HUD и тач-кнопки | tested-in-studio ✅ (эмулятор), нужен телефон |
| T8.7 | Геймпад: фокус, B, без конфликтов | written |
| T8.8 | Graphics Auto | written (на слабом устройстве не проверено) |
| T8.9 | Плейтест 7n | todo (владелец) |

## PROMPT 09 (2026-12-16)
| Задача | Результат | Статус |
|---|---|---|
| Everwinter, Rebirth, ThawService | `pathaudit`, `thawcheck` | tested-in-studio |
| Hoarhorn и анимации шести боссов | `labcheck` | tested-in-studio |
| Button, обучение | шаги 1–4 пройдены с клавиатуры, окно на эмуляторе телефона | written, шаги 5–15 не пройдены |
| Рюкзаки | окно, часть рюкзаков на спине | written, покупка мышью и 11 видов не проверены |
| Живой мир | код и команды | written, кит и часть событий не видели |
| Звуки | из прежних ID | written, не прослушаны |
| Геймпад, два игрока, настоящий телефон, FPS | | todo |
