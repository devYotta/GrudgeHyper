# GrudgeHyper: Architecture

How the code is built, for WoW Forever (Interface 16001 and 16002). GrudgeHyper only reads the game. It saves in `GrudgeHyperDB`, and
sends hidden addon messages only for what the user chose to share.

## Layers

| Folder | Responsibility | May use |
| --- | --- | --- |
| `Core` | Namespace, event bus, DI container | nothing |
| `Platform` | Every read of game state, secret-value guards, timers, chat output | Core, Domain, settings |
| `Domain` | Pure rules: identity, titles, kill matching, scoring, attribution | nothing |
| `Data` | SavedVariables, schema, repositories | Domain, Platform |
| `Services` | Use cases; publish what happened | all of the above |
| `UI` | Windows, tabs, badges, banner, toast, minimap button | Services, Data (reads) |
| `App` | Wiring, game events, slash commands | everything |

Files define factories (`ns.CreateXxx(deps)`). `App/Bootstrap.lua` is the only place that builds and
connects them.

## Rules for changes

- Pass every value returned by the client through `safeApi` before testing, comparing or storing it.
- Listen to game events only in `App/GameEvents.lua`. Everything else subscribes to the internal bus.
- Add new bus events to `ns.Events` (`Core/EventBus.lua`) and new files to the `.toc`.
- Read and write saved data only through a repository or `settings`.

## Tests

From the project root, with Lua 5.1 and no game client: `lua5.1 tests/run.lua`.
It also compares saved data, chat and screen text with results recorded from CamelGrudge 1.8.0 (`tests/expected_1.8.0.lua`).
