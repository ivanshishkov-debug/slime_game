# ROBLOX PURCHASE SETUP

Как подключить настоящие покупки. Код готов, но **пока все `robloxId = 0`**: в опубликованной игре товары показывают «Coming soon», в Studio работает песочница. Покупки в живой игре ещё **не проверены**.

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
