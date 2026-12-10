# EXPLORATION SYSTEM (PROMPT 03)

Сводка, как связаны системы. Подробности: [[WORLD_EXPANSION]], [[SECRETS_AND_TREASURES]], [[BOSSES]], [[AGGRESSIVE_CREATURES]].

## Данные игрока (`PlayerData`, миграция v3 → v4)
```
exploration = { chests = {[id]=os.time}, secrets = {[id]=true}, relics = {[id]=true},
                rites = {[riteId]={[stepId]=true}}, ritesDone = {[riteId]=true},
                bosses = {[id]={wins, last}}, zoneBonus = {[zone]=true} }
materials   = { [materialId] = count }
```

## Петля
исследовать участок → секреты и сундуки → Sparks + **материалы** + реликвии → Gear-улучшения (Seeker Lens, Thistle Guard, Kiln Nozzle) → новые сундуки (Veiled) и бои проще → боссы → эксклюзивные скины и ключ к следующей арене.

## Материалы (`Config/Materials`)

| Материал | Откуда | Куда |
|---|---|---|
| Glimmer Ore | сундуки, повторные бои | Seeker Lens (4), Thistle Guard (3) |
| Ancient Gear | Gilded/Starlit, боссы | Kiln Nozzle (2) |
| Thistle Heart | Thistlehide | Thistle Guard |
| Mire Pearl | Mirebell | запас (коллекция) |
| Slag Core | Slagback | Kiln Nozzle |
| Matriarch Glass | Матриарх | запас (коллекция) |
| Kiln Ember | Kilnmother | запас (коллекция) |

Цена улучшения показывается в карточке магазина («3/4 Glimmer Ore»). Списание делает только сервер (`Shop.check` → `ShopService`).

## Gear-улучшения
- **Seeker Lens** — 600 Sparks + 4 Glimmer: видны Veiled-сундуки и маяки над ближайшими сундуками.
- **Thistle Guard** — 900 + Thistle Heart + 3 Glimmer: отбрасывание ×0.5, +1 удар до нокаута.
- **Kiln Nozzle** — 3000 + Slag Core + 2 Ancient Gear: урон выстрелом ×1.5.

## Сеть
- `ExploreEvent`: `chest`, `secret`, `rite`, `boss`, `denied`.
- `CombatEvent`: `hit`, `ko`, `boss`, `bossHp`, `bossLine`, `bossEnd`.
- `CombatFx` (unreliable): метки атак и эффекты.

Клиент ничего не выдаёт. Все награды идут через `RewardService:Grant`, и запись о состоянии делается **до** выдачи.

## Dev-команды (Studio, `workspace:SetAttribute("DevCommand", …)` в серверном Command Bar)
- `tp <areaId>` — к участку (в пещере — в зал);
- `boss <id>` — разбудить;
- `bossdmg <id> <n>` — урон;
- `hostile` — Gnashling перед игроком;
- `mats` — +10 каждого материала;
- `explore_reset` — забыть сундуки, секреты, реликвии и победы.
