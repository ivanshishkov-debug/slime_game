# DEVELOPER PRODUCTS

Повторные покупки. Конфиг — `Config/Store.luau` (`products`, `offers`, `donation`). Выдача — только `ProcessReceipt` (`PurchaseService`). См. [[SHOP_SYSTEM]].

| id | Название | Цена | Награда | Примечание |
|---|---|---:|---|---|
| `sparks_small` | Pouch of Sparks | 49 R$ | 1 500 Sparks | ~10–15 мин игры в середине |
| `sparks_medium` | Crate of Sparks | 99 R$ | 3 500 Sparks | +17 % к цене за Robux |
| `sparks_large` | Vault of Sparks | 249 R$ | 10 000 Sparks | +33 %, «BEST VALUE» |
| `temp_bag` | Bag Booster (1 h) | 29 R$ | сумка +12 на 60 мин | повтор добавляет время, максимум 4 ч |
| `starter_bundle` | Starter Bundle | 79 R$ | 2 500 Sparks + скин Meadow Bloom | `limit = 1` на аккаунт |
| `donate_10/25/50/100` | Support | 10/25/50/100 R$ | только «спасибо» | никаких игровых наград |

## Обработка чека
1. Игрок не на сервере или профиль не загружен → `NotProcessedYet`.
2. `PurchaseId` уже в `data.store.receipts` → `PurchaseGranted`, ничего не выдаётся.
3. Считаем изменения (`StoreRules.rewardUpdates`) + новую историю чеков; ошибка → `NotProcessedYet`.
4. Применяем всё разом, `DataService:Save`, `StoreEvent "granted"`, `PurchaseGranted`.

## Временная сумка
`data.store.tempBagUntil` (os.time). Когда время кончилось, слаймы сверх лимита **остаются** в сумке, просто новые не влезают. Таймер — плашка BOOST над кнопкой сумки и строка во вкладке Store.

## Известное ограничение
ProfileStore сохраняет в фоне. Если сервер упадёт между `PurchaseGranted` и записью, награда может пропасть (обычный риск всех игр на DataStore). Внеочередной `Save` сокращает это окно.
