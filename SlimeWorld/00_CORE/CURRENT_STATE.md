# CURRENT STATE

**Дата:** 2026-12-08
**Фаза:** 3 Player System — ✅ завершена. **Следующая:** Phase 4 Creature System (T4.1–T4.6 в [[TASKS]]).

## Что есть
- Vault `SlimeWorld/`: GDD, архитектура, ADR 001–009.
- Код (`src/`, Rojo): загрузчик модулей, `Net` (Remotes + валидация + rate-limit), `Signal`/`Guard`/`RateLimiter`/`PathUtil`, `Types`, `Config/*`, `DataService` (ProfileStore) + `DataController`.
- Игрок: ввод (ПК/геймпад/тач), бег с выносливостью, камера через плечо + прицел, подсветка цели, палочка в руке, серверная проверка скорости.
- Тесты: `ServerScriptService.Tests` — 80/80 в Studio; `selene src` — чисто.
- Проверено в Studio: загрузка профиля, дельта sparks сервер → клиент, сохранение между сессиями.

## Окружение
| Инструмент | Состояние |
|---|---|
| Git | ✅ ветка `phase-2-core` (фазы 1–3), `main` — исходный |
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
- В Play курсор зафиксирован (режим прицела): **Ctrl** — свободный курсор, чтобы кликать по интерфейсу Studio.
- В Output постоянное предупреждение `rbxassetid://203785492 ... Asset type does not match` — не наше (встроенный ассет места/Studio), игнорировать.

## Открытые вопросы
- Финальное название игры (рабочее: *Mellow Drift*).
- Владелец игры: личный аккаунт или группа (M3) — решить до загрузки анимаций.
- Способ закрытия врат зоны — Ф11.

## Следующий шаг
T4.1 модели существ → T4.2 `CreatureService` → T4.3 `CreatureAI` → T4.5 `SpawnService` → T4.4 голод и еда → T4.6 визуал.
