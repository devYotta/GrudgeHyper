# GrudgeHyper

GrudgeHyper remembers who killed you in world PvP, and keeps score until you get even. For WoW Forever.

This is a beta. The features for yourself are the most tested part. Everything that connects players (profiles, Kindred, pacts and
Guild Vendetta) is **experimental**.

## Install

1. Close the game.
2. Copy the folder `GrudgeHyper` into `Interface\AddOns` of your WoW Forever folder.
3. Start the game and log in. GrudgeHyper asks once what you want to share. Nothing is shared before you save your answer.

Open it with the minimap button or by typing `/ghyper`.

## What you get

**For yourself**

- **Death and Kill Recaps:** who did it, with which abilities, and who helped.
- **Grudge List:** the enemies you haven't forgiven, with your notes, your record against them and where you met.
- **Alerts:** a sound, a badge or a small window when a grudge shows up, and a warning when enemies wait near your corpse.
- **Vengeance Hall:** every killer owes you a Blood Debt. Settling it earns Vengeance Points, ranks and achievements.

**With others (experimental)**

- **Kindred:** players near you who also use GrudgeHyper. You warn each other when an enemy player kills one of you.
- **Pact:** a sworn group of friends with shared targets and its own rallies. It takes three players to found one.
- **Guild Vendetta:** The Hunt for shared targets, rallies, a monthly leaderboard and rewards.

Both players need GrudgeHyper for these.

## Commands

| Command | What it does |
|---|---|
| `/ghyper` | Opens or closes the window |
| `/grudge "note"` | Puts your target on the Grudge List. If another addon uses this command: `/ghyper add note` |
| `/ghyper deaths`, `/ghyper kills` | Opens the recaps |
| `/ghyper edit` | Moves the alerts to where you want them |
| `/ghyper sharing` | Asks again what you want to share |
| `/ghyper language de` | Changes the language: `en`, `de`, `fr`, `es`, `pt`, `ru`, `ko`, or `auto` |
| `/ghyper record` | Opens the Log Recorder |
| `/ghyper help` | Lists all commands |

## What is shared

You decide at the first login, and can change it in the settings under Guild & Sharing and Bloodbound.

| Choice | What others see |
|---|---|
| Profile | Your rank, points and achievements, for players with GrudgeHyper who hover over you |
| Kindred | Your name, class and level. After a death who killed you, when, and in which zone. Players you met, your guild and your pact also see the exact place, and are told where you see their killer |
| Guild sharing | Your nominations, kills from The Hunt, rallies and guild points, for guildmates who turned it on as well. Always off until you turn it on |

If you join a pact, its members see its targets, rallies and sightings. Your notes are never sent.

Players exchange this with hidden addon messages inside the game. There is no website and no server.

## Fair play

GrudgeHyper only watches and takes notes. It never targets, attacks, casts or moves for you. It pauses in battlegrounds and arenas.

## Something isn't working?

1. Type `/ghyper record` and start a recording.
2. Do what doesn't work, then stop.
3. Read the text, copy it and add it to your report. The names of players are replaced, except those you type into the note.

## Good to know

- Two players who both use GrudgeHyper see more than one alone. Try Kindred with a friend first.
- A guild kill or nomination only counts when three other guildmates with GrudgeHyper are online to confirm it.
- The translations were not checked by native speakers yet. Corrections are welcome.
- If you used CamelGrudge, your data is copied at the first start. The original stays as it is.

## License

MIT, see `LICENSE.txt`.
