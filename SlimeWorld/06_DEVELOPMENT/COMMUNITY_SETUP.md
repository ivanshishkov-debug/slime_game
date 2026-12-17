# COMMUNITY SETUP

Проверено 2026-12-17: у аккаунта владельца сообществ нет. Имя `slimeworld` уже занято чужим сообществом (42 участника), поэтому наше называется **SlimeWorld Keepers**. Если сайт скажет, что и оно занято, взять другое и поменять `NAME` в `Config/Community.luau`.

## Что сделать владельцу
1. [ ] roblox.com, Communities, Create. Создание платное: посмотри цену на странице. На счету сейчас 34 Robux.
2. [ ] Name, Description, Icon (`art/promo/community_icon.png`), Cover (`art/promo/community_cover.png`).
3. [ ] Вступление: Anyone can join. Иначе игроки застрянут на заявке.
4. [ ] Роли и приветствие из таблиц ниже.
5. [ ] Скопировать число из ссылки `roblox.com/communities/ЧИСЛО/...` в `src/shared/Config/Community.luau`, поле `GROUP_ID`.
6. [ ] Проверить на опубликованной закрытой игре: войти без вступления, ввести WELCOME, вступить через Join, ввести ещё раз.
7. [ ] Решить, переносить ли саму игру в сообщество. Делать это до релиза: потом сложнее.

## Name
SlimeWorld Keepers

## Description (EN)
> The home of SlimeWorld, a cozy adventure about catching, raising and spoiling Mellows.
>
> Join to redeem codes in the game, hear about updates first and vote on what we make next.
>
> Be kind. Share your ranch. Feed your Mellows.

## Описание (RU)
> Дом игры SlimeWorld: уютное приключение про ловлю слаймов и заботу о них.
>
> Вступай, чтобы вводить промокоды, первым узнавать об обновлениях и голосовать, что делать дальше.

## Роли
| Роль | Кому | Права |
|---|---|---|
| Owner | владелец | все |
| Developer | команда | публикации, игра |
| Moderator | проверенные люди | стена, удаление сообщений |
| Tester | кто помогает проверять | без прав |
| Keeper | все участники | читать и писать |

## Приветствие (закрепить)
> Welcome, Keeper! Button saved you a seat. Try the code KEEPERS in the game: Menu, Codes. Found a bug? Tell us where you were standing and what you did. Screenshots help a lot.

## Правила
1. Be kind. No insults, no hate.
2. No spam, no selling, no links to other sites.
3. Never share or ask for personal information.
4. No scams: we never ask for your password or Robux.
5. Report bugs, do not abuse them.

## Что даёт вступление
- Промокоды работают только для участников.
- Новости и опросы раньше остальных.

Ничего другого не обещать: других наград в игре нет.

## Как устроено в игре
`GroupService:PromptJoinAsync` открывает вступление прямо в игре. Сервер перепроверяет сам (`Player:IsInGroupAsync`, затем `GroupService:GetGroupsAsync`). Ответу клиента не верит.
