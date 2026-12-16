# DATABASE (DataStore)

## Технология
**ProfileStore 1.0.3** (`lm-loleris/profilestore`, server-realm) через Wally → `ServerScriptService.ServerPackages`. Сессионная блокировка, авто-сохранение (300 с), BindToClose и mock без API — внутри ProfileStore. См. [[ADR-003-profilestore]].

- Store: `PlayerData_v1` (суффикс меняется только при несовместимом сбросе — не планируется).
- Ключ: `Player_<UserId>`.
- В Studio без API-доступа — mock-store (ProfileStore поддерживает) — и предупреждение в Output.

## Схема v1
```luau
export type PlayerData = {
	schemaVersion: number,          -- 1
	sparks: number,                 -- мягкая валюта, ≥ 0, целое
	bubbles: { BubbleSlot },        -- длина = wandCapacity
	wandCapacity: number,           -- 4 → 6 → 8
	upgrades: { [string]: number }, -- upgradeId → уровень
	unlockedZones: { [string]: boolean },
	ranch: {
		corrals: { CorralData },    -- индекс = якорь на участке
	},
	mellowdex: { [string]: { seen: boolean, caught: boolean } },
	lanterns: { [string]: boolean },
	guideStep: number,
	stats: { caught: number, sold: number, earned: number },
	settings: { music: number, sfx: number },
}
export type BubbleSlot = { kind: "empty" } | { kind: "creature", speciesId: string, hunger: number }
	| { kind: "item", itemId: string, count: number }
export type CorralData = {
	level: number, feeder: number, highWalls: boolean,
	feederStock: { itemId: string?, count: number },
	creatures: { { speciesId: string, hunger: number } },
	drops: { [string]: number },    -- несобранные ресурсы (лимит)
}
```

## Схема v2 (2026-12-09)
- `vacuums = { owned: { [id]: true }, equipped: string }` — старт `breeze`.
- `skins = { owned: { [id]: true }, equipped: string, opened: number }` — старт `graphite`.
- `mellowdex[id].count` — сколько раз пойман.
- Убраны улучшения `wand_capacity_6`, `wand_capacity_8`, `wand_range`. `wandCapacity` теперь всегда равен вместимости модели.
- Миграция 1→2: вместимость ≥ 6 → выдаётся Gust Hauler (и надет), ≥ 8 → ещё Cyclone Pro; скины по умолчанию.
- Перерождение сохраняет `skins`, пылесосы сбрасываются.

## Миграции
`DataService` содержит таблицу `MIGRATIONS[n] = function(data) ... end`; при загрузке последовательно применяются до текущей `schemaVersion`. ProfileStore `Reconcile()` добавляет недостающие поля из шаблона.

## Правила
- Изменения данных — только через `DataService:Update(player, path, fn)` → автоматически шлёт `DataDelta` владельцу.
- Существа на ранчо хранятся как данные; модели пересоздаются при входе.
- Лимиты против раздувания: ≤ 3 загона × ≤ 12 существ, drops ≤ 50 на загон.
- При выходе игрока: модели участка удаляются, профиль завершается (`EndSession`). `BindToClose` — ожидание сохранения всех профилей.

## Схема v3 (2026-12-09)
- `settings` — полный набор из `Config/Settings` (громкости шести групп, graphics, particles, screenEffects, motion, sensitivity, fov, uiScale, language). Сервер принимает только значения, прошедшие `Settings.validate`.
- `redeemedCodes: { [codeId]: true }` — использованные промокоды.
- `newsSeen: number` — id последней прочитанной новости.
- Миграция `STEPS[2]` (v2 → v3) переносит прежние `music`/`sfx` в новые настройки. Перерождение сохраняет все три поля.

## v6 (PROMPT 06, 2026-12-10)
- `store = { passes, receipts, receiptOrder, bought, tempBagUntil, donated }` — покупки за Robux ([[SHOP_SYSTEM]]). `receipts` — обработанные PurchaseId (последние 200), обновляются целиком (ключи-строки не идут в путь PathUtil).
- `loadouts = { { vacuum, skin } }` — наборы пылесоса.
- Миграция `[5]` только добавляет поля. `Rebirth.KEEP` сохраняет `store` и `loadouts`.

## v7 (PROMPT 08, 2026-12-15)
- `achievements = { [id]: забранная ступень }`, `lastSeen` (секунды UTC, обновляется раз в 30 с и при выходе).
- `stats.defeated`, `stats.chests`, `stats.bosses`: миграция `[6]` восстанавливает их по сундукам и победам.
- `ranch.corrals[i].collector`, `.drops`: сборник. `settings.graphics`: High → Auto.

## Проверка при загрузке
`server/Data/Sanitize.run(data, template)` идёт после миграций и Reconcile. Чинит NaN и отрицательные числа, убирает неизвестные виды, предметы, пылесосы и скины, битые слоты и загоны. Каждая правка пишется в лог. Тесты: `Data.spec`.

## Хранилище Studio
Studio пишет в `PlayerData_v1_studio`. При первом входе профиль копируется из `PlayerData_v1` только чтением, дальше они независимы. Живой прогресс из Studio не меняется. Команды: `profile fresh` (новичок) и `profile live` (снова копия), действуют со следующего Play. [[ADR-011-studio-store]]

## v8 (PROMPT 09, 2026-12-16)
- `backpacks = { owned, equipped }`, у всех есть `explorer`. Перерождение сохраняет.
- `tutorial`: текущий шаг, пройден ли тур, выдана ли награда. Игрокам со старым прогрессом миграция ставит «пройден». Перерождение сохраняет.
- `unlockedZones.everwinter` открывается при первом Rebirth. У тех, кто уже перерождался, доступ даёт миграция.
- `profile live` в Studio теперь прогоняет копию через Reconcile, Migrate, Sanitize.
