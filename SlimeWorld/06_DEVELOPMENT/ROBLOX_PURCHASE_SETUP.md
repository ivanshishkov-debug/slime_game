# ROBLOX PURCHASE SETUP

Как подключить настоящие покупки. **2026-12-11: все 15 товаров созданы и вписаны в `Config/Store`** (опыт GameId 10782400637). В Studio открывается настоящее тестовое окно Roblox (Robux не списываются). Покупки в опубликованной игре ещё **не проверены**.

## Что создать в Creator Dashboard
Creator Dashboard → твой опыт → **Monetization**.

### Passes (6 штук)
| id в Config/Store | Название | Цена |
|---|---|---:|
| `expanded_bag` | Expanded Bag | 99 |
| `big_bag` | Big Bag | 199 |
| `vip` | VIP | 249 |
| `extra_storage` | Extra Storage | 149 |
| `extra_loadout` | Extra Vacuum Loadout | 99 |
| `collector_pack` | Collector Pack | 149 |

### Developer Products (9 штук)
| id в Config/Store | Название | Цена |
|---|---|---:|
| `sparks_small` | Pouch of Sparks | 49 |
| `sparks_medium` | Crate of Sparks | 99 |
| `sparks_large` | Vault of Sparks | 249 |
| `temp_bag` | Bag Booster (1 h) | 29 |
| `starter_bundle` | Starter Bundle | 79 |
| `donate_10` | Support 10 | 10 |
| `donate_25` | Support 25 | 25 |
| `donate_50` | Support 50 | 50 |
| `donate_100` | Support 100 | 100 |

## Шаги
1. Создать pass: Monetization → Passes → Create a Pass, загрузить иконку 512×512 (готовые: `art/store/dashboard/<id>.png`), имя и описание, затем Sale → On sale, цена.
2. Создать product: Monetization → Developer Products → Create, имя, цена, иконка.
3. Скопировать ID (число из ссылки или в таблице) в `robloxId` нужного товара в `src/shared/Config/Store.luau`.
4. Цена в Dashboard должна совпадать с `price` в конфиге (Roblox списывает свою, `price` — только подпись).
5. Иконку можно вписать в `icon = "rbxassetid://…"` — карточка покажет картинку вместо glyph.
6. В Studio: Game Settings → Security → **Enable Studio Access to API Services** (уже включено, M2).
7. Проверить в Studio: с настоящим ID Roblox показывает тестовое окно покупки (Robux не списываются). Пройти [[PLAYTEST_CHECKLIST]] 7l.
8. Опубликовать и купить самый дешёвый product со своего аккаунта, проверить, что Sparks пришли один раз.

## Студийная песочница
- Товар с `robloxId = 0` в Studio выдаётся сразу, через тот же обработчик (для products — `ProcessReceipt` с PurchaseId `studio-…`).
- Выключить: `STUDIO_SANDBOX = false` в `Config/Store`.
- Dev-команды: `store buy <id>`, `store replay <id> <purchaseId>`, `store offline <id>`, `store state`, `store snapshot` / `store restore` / `store reset` (только Studio).

## Созданные ID (2026-12-11)
| id | Roblox ID | Цена |
|---|---|---:|
| expanded_bag | 2118037331 | 99 |
| big_bag | 2116969458 | 199 |
| vip | 2117209468 | 249 |
| extra_storage | 2117605530 | 149 |
| extra_loadout | 2117281471 | 99 |
| collector_pack | 2116855522 | 149 |
| sparks_small | 3743205651 | 49 |
| sparks_medium | 3743205909 | 99 |
| sparks_large | 3743206168 | 249 |
| temp_bag | 3743206675 | 10 (в Dashboard 10, было 29 — конфиг выровнен) |
| starter_bundle | 3743207071 | 79 |
| donate_10 / 25 / 50 / 100 | 3743208065 / 3743208278 / 3743208749 / 3743208997 | 10 / 25 / 50 / 100 |

Заметки:
- Создатель опыта сам владеет своими gamepasses: в Studio под своим аккаунтом все 6 passes показываются как Owned, окно покупки pass не откроется. Проверить покупку pass можно только со второго аккаунта (в опубликованной игре).
- Песочница (`robloxId = 0`) больше не используется: у всех товаров настоящие ID.
