# GrudgeHyper

A World of Warcraft addon for WoW Forever. It remembers who killed you in world PvP, and keeps score until you get even.

- **Death and Kill Recaps** with abilities, damage and everybody involved
- **Grudge List** with notes, a dossier for every enemy and alerts when one shows up
- **Vengeance Hall** with Blood Debts, ranks, achievements and challenges
- **Kindred, pacts and Guild Vendetta** to hunt killers together (experimental)

English, German, French, Spanish, Portuguese, Russian and Korean.

[How to install and use it](GrudgeHyper/README.md) · [What is shared with other players](GrudgeHyper/README.md#what-is-shared) · [Changes](GrudgeHyper/CHANGELOG.md)

## Status

This is a beta. The features between players have not been tried by many players yet, so testers are very welcome. If something doesn't
work, type `/ghyper record` in the game, and add the text to an issue here. Read it first: the names of players are replaced, except
those you type into the note.

## In this repository

| Folder | Content |
|---|---|
| `GrudgeHyper` | The addon. This is the only folder that belongs into `Interface\AddOns` |
| `tests` | Tests that run without the game: `lua5.1 tests/run.lua` |
| `docs/Public/Guidelines` | [How the code is built](docs/Public/Guidelines/Architecture.md), and the plans for the [guild](docs/Public/Guidelines/GuildBlueprint.md) and [pact](docs/Public/Guidelines/BloodboundBlueprint.md) features |
| `art-originals` | Pictures before they were made smaller |

GrudgeHyper only watches and takes notes. It never targets, attacks, casts or moves for you, and it pauses in battlegrounds and arenas.

## License

[MIT](LICENSE)
