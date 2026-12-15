# ECONOMY

## Валюта
**Sparks** — единственная валюта MVP. Целые числа, хранится на сервере. Еда не продаётся (защита от бесконечного фарма без существ).

## Ресурсы и базовые цены
| Ресурс | Источник | База |
|---|---|---|
| Moss Dew | Mossbun | 8 |
| Fizz Crystal | Fizzpip | 12 |
| Tide Pearl | Puddlepuff | 18 |
| Thorn Shard | Thornback | 28 |
| Sprout Spark Chord | Mossbun+Fizzpip | 55 |
| Dewdrop Chord | Mossbun+Puddlepuff | 70 |

## Динамический рынок (общий на сервер)
```
price = round(base × demand × dailyMod)
demand ∈ [0.4, 1.2], старт 1.0
продажа 1 шт.:      demand −= 0.006
каждые 10 с:        demand += (1 − demand) × 0.05
dailyMod ∈ [0.85, 1.15] — детерминированно от (UTC-день, resId)
```
Цены рассылаются клиентам каждые 10 с (`MarketPrices`).

## Стоки (цены)
| Покупка | Цена | Условие |
|---|---|---|
| Corral #2 / #3 | 300 / 900 | — |
| Corral Lvl 2 | 400 за загон | — |
| Auto-Feeder | 250 за загон | — |
| High Walls | 350 за загон | — |
| Wand Capacity 6 / 8 | 500 / 1500 | — |
| Wand Range +25% | 400 | — |
| Stamina+ | 300 | — |
| Puffer Pack (планирование) | 800 | — |
| Gloomwood Gate | 1500 | пойманы 3 вида |
Сумма стоков MVP ≈ 8 800 Sparks (при 3 загонах).

## Целевой темп (настроить в плейтесте)
| Время | Доход/мин | Ключевая покупка |
|---|---|---|
| 0–10 мин | ~10–20 | Corral #2 |
| 10–40 мин | ~50–80 | Wand 6, Feeder, Puffer Pack |
| 40–90 мин | ~100–180 | Gloomwood, Thornback, Chords |

## Защиты
Все изменения `sparks` — только `EconomyService:Add/Spend(player, amount, reason)` с логом причины; отрицательный баланс невозможен; покупка атомарна (проверка + списание + выдача в одном `DataService:Update`).

## PROMPT 06 (2026-12-10): магазин за Robux и сумка
- Валюта по-прежнему одна — Sparks. Robux только покупают Sparks-пакеты, удобство и косметику: [[SHOP_SYSTEM]], [[MONETIZATION_BALANCE]].
- Новые траты Sparks: Bag Stitching 2 000 и Bag Stitching II 6 000 (сумка 24 → 28 → 32), [[INVENTORY_SYSTEM]].
- Продажа ресурсов ×1.3 (PROMPT 05c), награды сундуков 40–480, боссов 300–2 000.

## PROMPT 08
- Новая трата: Auto-Collector, 600 за загон.
- Новый доход: Journey и достижения разовые ([[PROGRESSION]]), офлайн-ранчо ограничено едой и местом ([[FARMING]]).
- Баланс посчитан по цифрам конфигов, живым плейтестом не проверен.
