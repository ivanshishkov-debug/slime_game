# CURRENT STATE

**Дата:** 2026-12-08
**Фаза:** 5 Capture System — ✅ завершена. **Следующая:** Phase 6 Farming (T6.1–T6.6 в [[TASKS]]).

## Что есть
- Vault `SlimeWorld/`: GDD, архитектура, ADR 001–009.
- Код (`src/`, Rojo): загрузчик модулей, `Net` (Remotes + валидация + rate-limit), `Signal`/`Guard`/`RateLimiter`/`PathUtil`, `Types`, `Config/*`, `DataService` (ProfileStore) + `DataController`.
- Игрок: ввод (ПК/геймпад/тач), бег с выносливостью, камера через плечо + прицел, подсветка цели, палочка в руке, серверная проверка скорости.
- Существа и предметы: модели из примитивов, реестры, AI-цикл (прыжки, голод, еда, производство ресурса), спавн по зонам `ZoneVolume`, клиентская squash-анимация.
- Захват: палочка ловит существ/предметы в пузыри (стеки, сохранение), выпуск броском; пузыри у плеча; временный HUD (Sparks, слоты, тосты).
- Тесты: `ServerScriptService.Tests` — 116/116 в Studio; `selene src` — чисто. Раннер ждёт атрибут `Server.ServicesReady`.
- Проверено в Studio: загрузка профиля, дельта sparks сервер → клиент, сохранение между сессиями.

## Окружение
| Инструмент | Состояние |
|---|---|
| Git | ✅ ветка `phase-2-core` (фазы 1–5), `main` — исходный |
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
T6.1 `RanchService` → T6.2 загон → T6.4 Harmony → T6.3 кормушка → T6.5 Chord Gems → T6.6 побег.

## Не проверено
- Удержание захвата с реальным прицеливанием мышью (серверный путь проверен через FireServer), тач/геймпад на устройстве.
- Глиф «✦» не отображается шрифтом FredokaOne (косметика, Ф10).
