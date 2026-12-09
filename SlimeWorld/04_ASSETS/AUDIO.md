# AUDIO (Ф12)

Нужно: захват «бульк», выпуск «поп», продажа «звяк», голос-«писк» на вид (×4), ворчание Grumpy, шаги, UI-клик, фоновые темы Mossmeadow/Gloomwood/Hub. Источник — лицензионная библиотека Roblox Creator Store (проверять лицензию) или собственные записи. Все звуки — через `SoundGroup` (Music, SFX) для настроек громкости.

## Пылесос и получение (2026-12-09)
Конфиг — `shared/Config/Sounds.luau`, проигрыватель — `client/Audio/Sfx.luau` (SoundGroups SFX / UI / Music / Ambience в SoundService, громкость из настроек, плавные fade, случайная высота тона, защита от наложения одинаковых звуков чаще 50 мс).

Сейчас стоят **временные** встроенные звуки клиента (`rbxasset://sounds/...`) с изменённой высотой — они точно доступны без загрузки. Заменить на лицензированные звуки Creator Store (автор Roblox или свои записи), только ID в `Sounds.luau`:

| Событие | Требование |
|---|---|
| vacuum_on | короткий щелчок + нарастающий вой мотора, 0.3 с |
| vacuum_loop | бесшовный гул мотора/потока воздуха, луп 2–4 с |
| vacuum_strain | низкий надрывный гул (цель слишком сильная), луп |
| vacuum_off | затухающий мотор, 0.4 с |
| suck_item | лёгкий «чпок», 0.2 с |
| suck_small | мягкий «бульк» желе, 0.3 с |
| suck_big | глубокий тяжёлый «бульк», 0.4 с |
| capture_pop | «поп» с искоркой при попадании в бак |
| tank_full | глухой «бум» + короткий сигнал |
| too_strong | отказ «бзз» |
| equip | щелчок крепления |
| ui_click / ui_open | щелчок / «вжух» окна |
| rarity_reveal / rarity_high | фанфара: короткая / эпическая (Epic+) |

Известная ошибка в Output: `rbxassetid://4282172813 not approved` — старый звук, не из этой системы.

## Интерфейс и музыка из Creator Store (2026-12-09)
Подобраны через поиск Creator Store (только проверенные авторы). Звуки — автора **Roblox**, музыка — **DistrokidOfficial** (лицензированная, разрешена в любом опыте).

| Событие | Asset ID | Название |
|---|---|---|
| ui_click | 15675032796 | Roblox_UI_Small_Click |
| ui_open | 15674975792 | Roblox_UI_Whoosh_03 |
| ui_close | 15675081158 | Roblox_UI_Cute_Goodbye |
| coin (рост Sparks) | 127645268874265 | CoinTransfer_01 |
| notify (тосты) | 17208361335 | Roblox GUI - Notification High |
| warning (тост-предупреждение) | 17208372272 | Roblox GUI - Notification Low |
| first_catch (первый улов) | 15675043410 | Roblox_UI_Tonal_Stinger |
| music_meadow (хаб и луг, день) | 116727326488399 | Cozy Acoustic Uke Session |
| music_night (хаб и луг, ночь 19:00–6:00) | 15675069601 | Roblox_UI_Loop_Calm_Music |
| music_gloomwood | 131046029665764 | Mysterious forest |
| music_ember | 100585407454746 | Lava-Level |

ui_hover — пока встроенный щелчок, тихо. Музыку ведёт `MusicController` (зона из `AmbienceController:GetZone()`, плавная смена 2.5 с), громкость — `settings.music`.
