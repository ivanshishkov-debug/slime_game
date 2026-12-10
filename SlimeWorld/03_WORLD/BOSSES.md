# BOSSES (PROMPT 03)

Код: `shared/Config/Bosses.luau`, `server/Services/BossService.luau`, `server/Services/CombatService.luau`, клиент `CombatController.luau`.
Дизайн оригинальный: процедурные модели из примитивов, без чужих персонажей.

## Как идёт бой
- **Урон:** игрок выстреливает предметом (ПКМ) или существом в босса. Предмет наносит 2, существо 4, с Kiln Nozzle урон ×1.5. Попадание считает CombatService по траектории выпущенного объекта, на сервере. Во время боя у арены каждые 7 с появляется еда-«патроны».
- **Атаки с предупреждением** (на земле рисуется метка; для каждой атаки ≥ 0.9 с, проверяется тестом):
  - slam — круг заполняется к удару, нужно отойти;
  - ring — волна, её нужно перепрыгнуть;
  - rain — несколько кругов-капель;
  - charge — полоса рывка, нужно отойти вбок.
- **По игроку:** отбрасывание и замедление. Третий удар за 12 с — «нокаут»: экран темнеет, игрока переносит к входу арены, 4 с неуязвимости. Без смерти и без потери вещей. Thistle Guard ослабляет отбрасывание и даёт +1 удар запаса.
- **Фазы:** по доле HP. У Матриарха щит из 3 светящихся ядер: по 2 попадания в каждое, пока щит стоит, урона нет.
- **Сброс:** если на арене (радиус × `LEASH`) нет игроков дольше `DISENGAGE` секунд, босс засыпает с полным HP.
- **HP растёт с числом игроков** (`Loot.scaledHp`).

## Стражи

| Id | Имя | Тип | Где | HP | Атаки | Первая награда |
|---|---|---|---|---|---|---|
| thistlehide | Old Thistlehide | мини | Bramble Hollow | 36 | charge, quills (slam) | Thistle Crown, скин Bramble Knight, Thistle Heart, 300 |
| mirebell | Mirebell | мини | Whisperbog | 60 | spit (rain), belly (ring), призыв Gnashling | Mire Pearl, Ancient Gear, 450 |
| matriarch | The Lantern Matriarch | босс | Lantern Hollow | 140 | lanterns, pulse, hush + щит ядер | Matriarch's Veil, скин Lanternlight, Matriarch Glass, 1200 |
| slagback | Slagback | мини | Obsidian Shelf | 80 | charge, quake, slag | **Kiln Key**, Slag Core, Ancient Gear, 600 |
| kilnmother | Kilnmother | босс | Kiln Crown | 200 | magma, shock, press, roll | скин Kilnforged, Kiln Ember, 3 Ancient Gear, 2000 |

Мини-боссы просыпаются, когда игрок подходит. Большие боссы — через алтарь: Матриарх только после победы над Mirebell, Kilnmother только после Kiln Seals.

**Повторные бои** дают Sparks и шанс на материал, с откатом 20–30 мин на игрока. Реликвии и скины выдаются только за первую победу. Запись `exploration.bosses[id] = {wins, last}` делается **до** выдачи награды.

## Связи
- Победа над Mirebell открывает Матриарха.
- Kiln Key от Slagback нужен для Kiln Seals, а они открывают Kilnmother.
- Материалы с боссов идут в Gear-улучшения (`ECONOMY` → Upgrades).
