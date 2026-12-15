# TESTING

## Уровни
1. **Логика** — чистые модули тестируются раннером `ServerScriptService.Tests.RunTests` (только в Studio). Новый набор = ModuleScript `Tests/Specs/<Name>.spec.luau`, возвращающий `function(t)` с `t.check(name, condition, details?)`.
2. **Studio Play Solo** — сценарии фичи.
3. **Studio Local Server, 2–4 клиента** — сеть, владение, гонки.
4. **Опубликованное тестовое место** — DataStore, реальные устройства (телефон).

## Обязательные сценарии перед закрытием фазы
- Повторный вход: данные совпадают. Выход во время покупки: нет дюпа/потерь.
- Подделанные аргументы Remote (неверные типы, NaN, чужие id) — отклонены.
- 6 игроков × полные загоны — сервер держит ≥ 55 FPS (heartbeat).

Результаты — в [[CURRENT_STATE]] со статусом проверки.

## Dev-команды (только Studio)
Command Bar требует модули в отдельном кэше, поэтому команды идут через атрибут (переключиться на вкладку **Server** в Play):
`workspace:SetAttribute("DevCommand", "sparks 25")` — +25 Sparks первому игроку. Новые команды — в `src/tests/DevCommands.server.luau`.

## Команды PROMPT 08
Запуск цепочкой в Edit: `workspace:SetAttribute("DevAutorun", "time 11;wait 5;ranchcheck")`, затем Play. После проверки атрибут очистить.

| Команда | Что делает |
|---|---|
| `ranchcheck` | сборник, табличка, «To bag», чужой слайм, сбор |
| `goalcheck` | выплаты достижений |
| `pvecheck` | 4 агрессивных вида: удар, высасывание, награда |
| `labcheck` | 5 боссов: все атаки, победа, награда, повтор |
| `goalsui <вкладка>`, `ranchui <n>`, `shopui <раздел>` | открыть окно (без аргумента закрыть) |
| `parade slimes/vacuums/skins <n>` | витрина моделей |
| `profile fresh` / `profile live` | профиль Studio: новичок или копия живого, со следующего Play |

Телефон: эмулятор Studio. Тач-кнопки появляются после нажатия мышью внутри экрана телефона, клавиатура их прячет.
