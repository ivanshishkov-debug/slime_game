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

## Phase 5 — Capture System (следующая)
| Id | Задача | Критерий приёмки | Статус |
|---|---|---|---|
| T5.1 | `CaptureService`: `WandCapture` — проверки (дальность от серверной позиции, кулдаун, слот, чужой загон), сериализация существа/предмета в слот | спецификация правил слотов; подделанные запросы отклоняются | todo |
| T5.2 | `WandRelease`: выпуск из активного слота, бросок по направлению, защита от перехвата 1 с | выпущенное существо снова живёт в мире | todo |
| T5.3 | `WandSelect` + `WandController` (клиент): удержание захвата 0.4 с, выбор слота, отправка запросов | ПК/геймпад/тач | todo |
| T5.4 | `BubbleVisualController`: пузыри «гусеницей» за персонажем, мини-модели для своего, упрощённые для чужих | 4 пузыря видны и следуют | todo |
| T5.5 | Минимальный HUD слотов (временный, до Ф10) | активный слот подсвечен, содержимое видно | todo |

## Phase 6+ (крупно)
- T6: Ранчо и загоны, кормушки, Harmony, Grumpy, Chord Gems.

## Ручные задачи (для владельца проекта)
| Id | Задача | Статус |
|---|---|---|
| M1 | Открыть `SlimeWorld/` как vault в Obsidian | done |
| M2 | Создать тестовое место в Roblox, включить *Enable Studio Access to API Services* | done (Place ID 106098551313782) |
| M3 | Решить: создать группу Roblox (для владения игрой и ассетами) | todo |
| M4 | ~~Waspes~~ → заменён, см. ADR-008 | done |
| M5 | Figma: создать файл или подключить доступ | todo |
