# TUTORIAL: слайм-гид Button (PROMPT 09)

Button встречает новичка, идёт рядом и говорит в окне вверху экрана. Тексты и шаги лежат в `Config/Tutorial`. Чтобы изменить реплику, код трогать не нужно.

## Шаги
hello → move → vacuum → catch → bag → ranch → pen → drop → sell → upgrades → map → dex → rarity → goals → solo → goodbye. Всего 16. У каждого есть `title` для окна.

| Вид цели | Кто засчитывает |
|---|---|
| `talk`, `move`, `near`, `action`, `window`, `resource` | клиент сообщает, сервер принимает только текущий шаг |
| `metric` (поймал, выпустил, продал, 3 вида) | сервер сам, по данным профиля |

Награда одна: 150 Sparks за всё обучение. Повтор тура её не даёт.

## Правила
- Skip the tour доступен с первой реплики. Повтор: Settings, Replay tour.
- Прогресс хранится в `data.tutorial`, после выхода тур продолжается с того же шага.
- Если игрок застрял, Button говорит подсказку шага.
- Подстановки `{capture}`, `{release}`, `{bag}` показывают кнопку текущего устройства.
- Дальше: клавиша T, D-pad вниз или кнопка Next.
- Игроки со старым прогрессом тур не видят (миграция v8).
- После тура Button стоит у Market, с ним можно поговорить.

## Код
Сервер `TutorialService` (Remote `TutorialAction`). Клиент `GuideCompanionController`, `UI/GuidePuppet`, `UI/GuideDialogue`. Команды `tour skip`, `tour restart`.
