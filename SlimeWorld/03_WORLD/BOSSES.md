# BOSSES (PROMPT 04)

Код: `shared/Config/Bosses.luau`, `server/Services/BossService.luau`, `server/Services/CombatService.luau`, `server/Services/DevBossService.luau` (Boss Lab), клиент `CombatController.luau`, `DevBossController.luau`.
Дизайн оригинальный. Old Thistlehide — модель из Blender-мешей слаймов (`server/Assets/BossModels`) с клиентскими анимациями (`BossVisualController`); остальные пока из примитивов.

## Бой
- Урон — удержание атаки ([[PVE_DRAIN]]): 10 HP/с с 22 studs при прямой видимости. Еды-«патронов» и выстрелов больше нет.
- По боссам урон растёт с силой пылесоса (+30 % за уровень). Пылесос слабее рекомендуемого (`minPower`, колонка «пылесос») — урон ×0.3 и подсказка «Your vacuum is too weak!».
- Атаки с меткой на земле (≥ 0.9 с, тест):
  - slam — круг, удар 30;
  - ring — волна, перепрыгнуть, удар 22;
  - rain — капли, удар 18;
  - charge — полоса, уйти вбок, удар 32.
- Удары отнимают Vigor, ни один не убивает с полного здоровья. При 0 — KO: перенос ко входу арены и 4 с неуязвимости.
- Фазы по доле HP. Щит — 3 ядра по 40 HP: пока стоит хоть одно, босс неуязвим («Shielded! Drain the glowing cores first.»).
- Нет игроков на арене дольше `DISENGAGE` — босс засыпает с полным HP. HP растёт с числом игроков.

## Стражи: где и как дойти
| Id | Имя | HP · пылесос | Где | Как дойти обычной игрой | Условие |
|---|---|---|---|---|---|
| thistlehide | Old Thistlehide (мини) | 480 · Gust | Mossmeadow, Bramble Hollow (запад) | от хаба на запад в лес, кольцо терновника | войти в кольцо |
| mirebell | Mirebell (мини) | 650 · Aether | Gloomwood, Whisperbog | врата Gloomwood (1500 Sparks, 3 вида, Aether), на запад за завесу лиан | подойти |
| matriarch | The Lantern Matriarch | 1300 · Nova | Gloomwood, Lantern Hollow (юг, за Elder Roots) | через Gloomwood на юг | победить Mirebell → алтарь |
| slagback | Slagback (мини) | 950 · Nova | Ember Reach, Obsidian Shelf | врата Ember (gate_gloomwood + 4 вида + Nova), на юг под обсидиановую арку | подойти |
| kilnmother | Kilnmother | 1700 · Singularity | Ember Reach, Kiln Crown (северный проход) | на север по коридору x 588–604 | Kiln Key от Slagback → 3 Kiln Seals → ворота → алтарь |

В Атласе у каждого стража есть строка «как дойти» и кнопка **Show way**: над ареной ставится маркер с расстоянием, он исчезает в 25 studs от цели.

**Исправлено (PROMPT 04):**
- невидимые граничные стены Ember (z = 161) и Mossmeadow (z = 401) перекрывали коридоры к Kiln Crown и Sunset Cove — **до Kilnmother нельзя было дойти пешком**;
- ступени рельефа на входах в арены и в бухту сглажены, в кольце холмов арены есть проём.

Аудит путей (`pathaudit`, PathfindingService от спавна, врата условно открыты): все 10 участков — **Success**.

## Награды
Первая победа — реликвия, скин и материалы. Повторная — Sparks и шанс на материал, откат 20–30 мин. Запись `exploration.bosses[id]` делается до выдачи.

## Boss Lab — тест в Studio
- Доступ только в Studio или владельцу места (`game.CreatorId`) / `DEV_USER_IDS` (пусто). Сервер ставит атрибут `Developer`, а запросы `DevBoss` от остальных отбрасывает. Обычный игрок кнопку не видит.
- В игре: кнопка **LAB** справа. Строка на каждого босса: Go · Start · Attack (по кругу) · 50% · 10% · Kill · Reset · Rewards. Сверху: Unlock (врата, Mirebell, Kiln Key, Kiln Seals), Heal и спавн 4 агрессивных видов.
- Dev-команды (`workspace:SetAttribute("DevCommand", …)` или `DevAutorun`):
  - `lab <action> <boss> [arg]`;
  - `labcheck` — прогон всех боссов;
  - `pvecheck [вид]`;
  - `pathaudit`.

### Результат `labcheck` (2026-12-10)
| Босс | Атаки | Min Vigor | 50 % | Победа | Награда | Повтор |
|---|---|---|---|---|---|---|
| thistlehide | charge, quills ✓ | 68 | 110/220 | wins 0→1 | +700 | ✓ |
| mirebell | belly, spit ✓ | 60 | 150/300 | 0→1 | +450 | ✓ |
| matriarch | hush, lanterns, pulse ✓ | 30 | 310/620 | 0→1 | +1800 | ✓ |
| slagback | charge, quake, slag ✓ | 68 | 180/360 | 0→1 | +600 | ✓ |
| kilnmother | magma, press, roll, shock ✓ | 20 | 410/820 | 0→1 | +2900 | ✓ |
