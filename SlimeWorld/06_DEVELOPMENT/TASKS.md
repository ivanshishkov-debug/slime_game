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

## Phase 3 — Player System (следующая)
| Id | Задача | Критерий приёмки | Статус |
|---|---|---|---|
| T3.1 | `MovementController`: спринт + выносливость (ПК Shift, геймпад L3, мобильная кнопка) | скорость 18 → 28, выносливость тратится/восстанавливается по `Config.Gameplay.Player` | todo |
| T3.2 | `PlayerService` (сервер): мягкая проверка скорости, лог превышения 1.3× | лог при телепорте-спидхаке в Studio | todo |
| T3.3 | `InputController`: абстракция действий (Capture, Release, Sprint, SelectSlot) для ПК/геймпада/тача | одно действие — одно событие независимо от устройства | todo |
| T3.4 | `AimController`: цель под курсором (ПК) / ближайшая в конусе (мобильный), подсветка цели | тестовые цели с тегом подсвечиваются | todo |
| T3.5 | Bubble Wand как `Tool` (плейсхолдер из примитивов), выдаётся при спавне | палочка в руке после спавна/респавна | todo |

## Phase 4+ (крупно)
- T4: CreatureService, CreatureAI, SpawnService + плейсхолдер-модели.
- T5: CaptureService, WandController, BubbleVisualController, минимальный HUD слотов.

## Ручные задачи (для владельца проекта)
| Id | Задача | Статус |
|---|---|---|
| M1 | Открыть `SlimeWorld/` как vault в Obsidian | done |
| M2 | Создать тестовое место в Roblox, включить *Enable Studio Access to API Services* | done (Place ID 106098551313782) |
| M3 | Решить: создать группу Roblox (для владения игрой и ассетами) | todo |
| M4 | ~~Waspes~~ → заменён, см. ADR-008 | done |
| M5 | Figma: создать файл или подключить доступ | todo |
