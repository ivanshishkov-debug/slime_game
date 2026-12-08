# CURRENT STATE

**Дата:** 2026-12-08
**Фаза:** 4 Creature System — ✅ завершена. **Следующая:** Phase 5 Capture System (T5.1–T5.5 в [[TASKS]]).

## Что есть
- Vault `SlimeWorld/`: GDD, архитектура, ADR 001–009.
- Код (`src/`, Rojo): загрузчик модулей, `Net` (Remotes + валидация + rate-limit), `Signal`/`Guard`/`RateLimiter`/`PathUtil`, `Types`, `Config/*`, `DataService` (ProfileStore) + `DataController`.
- Игрок: ввод (ПК/геймпад/тач), бег с выносливостью, камера через плечо + прицел, подсветка цели, палочка в руке, серверная проверка скорости.
- Существа и предметы: модели из примитивов, реестры, AI-цикл (прыжки, голод, еда, производство ресурса), спавн по зонам `ZoneVolume`, клиентская squash-анимация.
- Тесты: `ServerScriptService.Tests` — 102/102 в Studio; `selene src` — чисто. Раннер ждёт атрибут `Server.ServicesReady`.
- Проверено в Studio: загрузка профиля, дельта sparks сервер → клиент, сохранение между сессиями.

## Окружение
| Инструмент | Состояние |
|---|---|
| Git | ✅ ветка `phase-2-core` (фазы 1–4), `main` — исходный |
| Roblox Studio | ✅; тестовое место «SlimeWorld Test», **Place ID 106098551313782**, личный аккаунт, Team Create вкл., API-доступ вкл. |
| Rokit 1.2.0 · Rojo 7.7.1 · Wally 0.3.2 · Selene 0.33.0 | ✅ (`~/.rokit/bin`); плагин Rojo в Studio |
| StyLua 2.6.0 | ⚠️ блокируется Windows Smart App Control — не используется |
| ProfileStore 1.0.3 | ✅ `ServerPackages/` (в .gitignore → после клонирования `wally install`) |
| Obsidian | ✅ vault открыт |
| Figma | ❓ нет доступа → UI по [[UI_DESIGN]] кодом, Figma к Ф10 |
| 3D-модели | ✅ примитивы → Studio AI → внешние ([[ADR-008-3d-pipeline-without-waspes]]) |

## Как запустить
1. `rojo serve` в корне репозитория → Studio: Plugins → Rojo → Connect.
2. Play (F5): Output — `[TEST] done: N passed, 0 failed`, `[DataService] loaded ...`.

## Известные особенности
- Command Bar имеет отдельный кэш модулей — для ручных проверок использовать `DevCommand` (см. [[TESTING]]).
- В Play курсор зафиксирован (режим прицела): **Ctrl** — свободный курсор, чтобы кликать по интерфейсу Studio. Вкладки Client/Server иногда требуют двойного клика; прокрутка Output работает только после Stop.
- Карты ещё нет: для существ нужна зона — `workspace:SetAttribute("DevCommand", "zone mossmeadow")` на вкладке Server.
- В Output постоянное предупреждение `rbxassetid://203785492 ... Asset type does not match` — не наше (встроенный ассет места/Studio), игнорировать.

## Открытые вопросы
- Финальное название игры (рабочее: *Mellow Drift*).
- Владелец игры: личный аккаунт или группа (M3) — решить до загрузки анимаций.
- Способ закрытия врат зоны — Ф11.

## Следующий шаг
T5.1 `CaptureService` → T5.3 `WandController` → T5.2 выпуск → T5.4 пузыри → T5.5 HUD слотов.
