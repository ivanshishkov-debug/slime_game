# FOLDER STRUCTURE

## Репозиторий
```
game_project/
├── SlimeWorld/                 # Obsidian vault (документация)
├── default.project.json        # Rojo project
├── rokit.toml                  # версии инструментов (rojo, wally, selene, stylua)
├── wally.toml                  # зависимости (ProfileStore)
├── selene.toml / stylua.toml   # линтер и форматтер
├── place/SlimeWorld.rbxl       # place-файл с картой (world geometry)
├── assets/                     # исходники моделей (.fbx/.obj) и экспорт .rbxm
└── src/
    ├── shared/                 → ReplicatedStorage.Shared
    │   ├── Config/  (Species, Foods, Resources, Economy, Upgrades, Zones, Harmony)
    │   ├── Net/     (Remotes.luau)
    │   ├── Util/    (ModuleLoader, Signal, RateLimiter, Guard, TableUtil)
    │   └── Types.luau
    ├── server/                 → ServerScriptService.Server (загрузчик — Shared/Util/ModuleLoader)
    │   ├── Main.server.luau
    │   └── Services/ (DataService, PlotService, CreatureService, ...)
    ├── client/                 → StarterPlayer.StarterPlayerScripts.Client
    │   ├── Main.client.luau
    │   ├── Controllers/
    │   └── UI/ (Theme, Components/, Screens/)
    └── tests/                  → ServerScriptService.Tests (запускаются только в Studio)
```

## Roblox DataModel
| Место | Содержимое |
|---|---|
| `ReplicatedStorage.Shared` | общий код (Rojo) |
| `ReplicatedStorage.Packages` | Wally-пакеты |
| `ReplicatedStorage.Assets.Creatures/Foods/Resources/Bubbles` | шаблоны моделей (в place-файле) |
| `ServerScriptService.Server` | серверный код (Rojo) |
| `StarterPlayer.StarterPlayerScripts.Client` | клиентский код (Rojo) |
| `Workspace.Map` | геометрия мира (place-файл) |
| `Workspace.Plots/Plot_1..6` | участки ранчо с якорями загонов |
| `Workspace.Runtime.Creatures/Items` | создаются сервером во время игры |

Rojo управляет **только кодом** (partially managed); карта и шаблоны ассетов — в place-файле. См. [[ADR-001-rojo-workflow]].
