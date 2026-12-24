# GrudgeHyper: Bloodbound Blueprint

Status: all four steps are built and pass the automated tests, but nothing was tested in the game yet. Date: 2026-12-24.

**Part 1** is the recap: what players see and the rules. **Part 2** is the blueprint: how it is built.

Items marked **(S)** are suggestions that have not been confirmed yet. Everything else was decided.

---

# Part 1: Recap

**Bloodbound** is a main tab for help beyond the guild. It has three pages: **Overview**, **Kindred**, players near you, found
automatically, and **Pact**, a sworn group you choose. The overview is built like those of the Vengeance Hall and Guild Vendetta:
a banner, four cards, the newest pact targets, the latest events, and one box with the user's own numbers.

## 1.1 Principles

- **Players decide, the addon informs.** It never targets, attacks, moves, invites or writes in chat by itself.
- **Only hidden addon messages, each to one player.** No public channel, so nobody can listen in.
- **Open world only.** Everything pauses in dungeons, raids, battlegrounds, arenas and restricted maps.
- **Notes, kill history and the Grudge List stay private.**
- **Same faction only.**

## 1.2 Kindred

| Rule | Value |
|---|---|
| Who is added | Players of your faction whom you see, who also use GrudgeHyper and have Kindred on |
| How | Automatic and on both sides: the question and the answer add each player to the other's list |
| Size | Up to 15 players |
| Not added | In cities and inns |
| Leaves the list | 60 minutes after they were last seen, or when they turn Kindred off |
| Setting | On by default, with a notice the first time. While it is off, nobody can add you |

When the list is full, a new player replaces the one who was not seen for the longest time, but only after 10 minutes without
seeing them (S). Otherwise a crowd would push each other out all the time.

A right click on a player opens a menu: invite to the group, invite to the pact, whisper, or view their GrudgeHyper profile. The
profile is asked for when they are added and kept while they are on the list, if both share theirs.

## 1.3 Death warnings

1. An enemy player kills you. The death recap must name them.
2. Your Kindred get the killer's name, class and level, and the zone. The **exact place** goes only to those you know: your own
   game showed them to you (nameplate, target or mouse), or they are in your group, guild or pact. The others were only told to
   your addon, and could be anywhere. The most recently seen Kindred are told first.
3. One player gets at most one warning from you every **5 minutes**.
4. The receiver's addon shows a warning from the same map, or from the same zone when it has no place. Others are dropped, and
   **nothing is sent back**, because an answer would tell on which map the receiver is.

The layer is not sent, so a warning can also come from another layer.

**Killer near the corpse:** while you are a ghost, a Kindred who sees your killer within 100 yards of the place of your death tells
you. This also only happens between players who know each other as in step 2.

A shown warning is a chat line, a small window for 30 seconds (S), a sound, and a pin on the world map for 5 minutes (S).
Window and sound can be turned off separately (S).

A click on a warning in the list opens the world map there and highlights the place for a minute, also when its marker is gone.
The game does not allow this in combat.

## 1.4 Pact: creating and joining

| Rule | Value |
|---|---|
| Needed to create one | 3 players: a founder and 2 co-founders. Both must accept within 10 minutes |
| Size | 3 to 15 players of one faction. Guilds do not matter |
| Name | The founder chooses it, 3 to 24 letters, and can change it. Only members ever learn it, so an invitation does not tell it |
| Joining | By invitation only, and the invited player must accept |
| Inviting | By name in a window. It suggests Kindred nearby, players of recent whispers, and the names the game's mailbox would |
| Pacts per player | 1 |
| Fewer than 3 players | The pact disbands immediately. The confirm window warns the player who leaves |

**The name cannot be checked for uniqueness.** There is no list of all pacts, and asking other players would tell them the secret.
Instead every pact has an ID that is practically unique, and a tag of four letters made from it, as in "Night Oath #7KQ2". Two
pacts with the same name never mix.

**Members page:** each member's rank and Vengeance Points, slain pact targets, and answered rallies with the percentage, for the
last 30 days. Everybody's addon counts for itself. Points are only shown by players who share their profile. A rally that was
canceled before the member answered does not count against them.

## 1.5 Pact: roles

| | Founder | Co-founder | Member |
|---|---|---|---|
| Rally the pact, get alerts, use target slots | Yes | Yes | Yes |
| Invite and remove members | Yes | Yes | No |
| Replace a co-founder | Yes | No | No |
| Disband | With one co-founder | Must agree | No |

- **Removing many:** after 2 removals within an hour, the founder needs a co-founder's yes for each further one.
- **The founder leaves:** the co-founder who joined first becomes founder.
- **A co-founder's place is empty:** the founder promotes a member. After 7 days without a choice, the member who joined first
  gets it. In a pact of exactly 3, the third player gets it right away.
- **Disbanding:** the founder asks the co-founders who are online. The pact ends as soon as one of them agrees.
- A player who stopped playing still counts until a leader removes them. The page shows when each member was last online.

## 1.6 Pact: targets

| Rule | Value |
|---|---|
| Slots | 5 per member, without waiting time |
| Change or remove | Any time, only your own. Unlike The Hunt, a nomination is not final |
| Reason | One of four fixed reasons, or none. Players write no text that others see, except the pact's name |
| Same enemy twice | Not possible. The first nomination wins |
| A kill that did not happen | The owner of the target clicks it in the list of cooldowns and takes it back. The target returns to its slot, and the cooldown ends |
| Target is killed by any member | The slot is free, and the enemy has a 24-hour cooldown for the whole pact |
| The enemy kills a member during the cooldown | The cooldown ends at once. Only deaths after the kill count |
| Removing a target | No cooldown. It does not end one either |
| Member leaves | Their targets leave with them |
| Rewards | None. Pact kills give no guild points |

The slots look like those of The Hunt. A click on an empty one opens the Grudge List to pick an enemy, a click on a filled one changes it. An X
appears while the mouse is over a filled slot and removes the target after a question.
Each of your own slots shows **"Received by 9 of 14"**: how many members' addons have this target. You are not counted. Another
enemy starts the count again, another reason does not. Hovering shows who has it and who does not.

## 1.7 Pact: alerts

- **Sighting:** a member sees a pact target. The pact learns who, where and when. At most one alert every 3 minutes for each enemy. The
  place is where the member stands, not the enemy. It is a pin on the world map for 5 minutes.
- **Rally:** a killed member calls the pact, as with the guild's Rally, but without points. A player with both chooses whom to call.
  One rally every **15 minutes**; the guild's is every hour. Members on the caller's map get the window and a chat line,
  members on other maps only the chat line.
- **Rally history:** every rally the player was told about in the last 30 days, with enemy, place, helpers and how it ended.
  Rallies that happened while the player was offline are missing.
- **Marker look:** each kind has its own shape and color: a red pin with a skull whose tip is on the place of a death, an orange
  eye in a spiked ring for a rally's enemy, a violet diamond with a dagger for a pact target. A new marker drops onto the map
  with quick rings, then one calm ring every 3 seconds. This repeats whenever the map is opened.
- **Map markers:** deaths of rallies and Kindred, enemies seen during a rally, and sightings of pact targets are marked on the
  world map without a click. Hovering a marker shows how long it stays: a sighting or Kindred death 5 minutes, a rally's death until
  the rally ends. A right click removes it. The size is set in Settings (60 to 200%). Where the game tells how maps lie on each
  other, markers also appear on the continent map.
- **Target badge:** "PACT TARGET", violet, below The Hunt and above Arch-Nemesis. For an enemy on both lists, The Hunt is shown
  with "Also a pact target".
- **Kill banner:** "PACT TARGET SLAIN", violet, spoken "Bloodbound!", directly below the Hunt banner. Only the killer sees it; the
  others get a chat line.

---

# Part 2: Blueprint

The rules in 2.1 and the platform facts in 2.2 of the [guild blueprint](GuildBlueprint.md) apply here as well.

## 2.1 Messages

Whispers only. Each kind has its own handler and ignores senders who are not on the list or roster it belongs to.

| Kind | Fields | Step |
|---|---|---|
| `KIN` | question or answer, class, level | 1 |
| `KINBYE` | none: the sender removed you | 1 |
| `WARN` | time, enemy, class, level, other attackers, zone, and map, x, y for those who may know the place | 1 |
| `KINSAW` | enemy, map, x, y: your killer is near your corpse | 1 |
| `PACTINV`, `PACTYES`, `PACTNO` | pact, found or join, players / pact, class / pact, reason | 2 |
| `PACTHI` | pact, number of the records, number of the targets, answer wanted, slot versions held, points, slain targets, rallies told:answered | 2 |
| `PACTNAME` | pact, name, time. To members only | 2 |
| `PACTGET`, `PACTMEN` | records, targets or who is online (`O`) / pact, part, parts, records | 2 |
| `PACTON` | the members who are online | 2 |
| `PACTASK`, `PACTEND`, `PACTOUT` | disband, or remove this player (`K`)? / it is over / I am not in it any more | 2 |
| `PACTCALL`, `HELP`, `LEAVE`, `FULL`, `SEEN`, `DONE` | as in the guild's Rally, with `PACT` in front | 3 |
| `PACTTGT`, `PACTACK` | owner, slot, version, since, enemy, class, level, number of the reason / versions held | 4 |
| `PACTVER`, `PACTNEED` | owner, number of their slots / owner | 4 |
| `PACTKILL`, `PACTDIED` | enemy, class, level, time, killer, end of cooldown / enemy | 4 |
| `PACTSAW` | enemy, zone, map, x, y | 4 |

### Meeting

```
Hero sees Mira                     Mira's addon
--------------                     ------------
KIN question  ----- whisper ---->  on, not in a city, has a place? adds Hero
adds Mira     <---- whisper -----  KIN answer
```

- Nobody is asked again for 10 minutes. This also renews the 60 minutes on the other side. Players who do not answer are asked
  again after 1 hour, and then not any more in this session.
- An answer counts only within 2 minutes after a question. An answer nobody asked for is ignored.
- Questions wait while the user fights or while 5 messages are waiting.
- Players seen lately as enemies are refused.

### Speed

The addon sends 5 messages at once and then 1 per second. 15 Kindred are warned in about 10 seconds. Warnings, rallies, sightings,
kills and invitations go before everything else.

## 2.2 The layer

WoW has no function for it. `Platform/LayerTracker.lua` reads the number from the ID of an NPC that is targeted, hovered or
has a nameplate. Without one for 2 minutes the layer is unknown. It is only shown to the user and never sent.

## 2.3 Trust limits

- **The game names the sender**, so nobody can write in another player's name.
- **Anyone can claim to be near you.** They only learn who killed you and in which zone. They get a place on the list only while one is free, and a player you have seen yourself
  is not replaced by one you have not.
- **A listed player can send a false warning.** Every warning shows who sent it, and one player gets through once in 5 minutes.
- **A real pact member can lie** about a sighting or a kill. Alerts show the sender, owners take false kills back, and leaders can
  remove a member. A kill of somebody who is not a target needs the word of a second member.
- **A stranger can claim that you belong to their pact.** The question to return only opens with invitations on, and when a
  guildmate, Kindred or other known player asks, or two different members do.

## 2.4 Pact data

Every member keeps a copy in the saved data of the server.

- **Records:** one for each player with role, joining time and time of the last change. The later change wins. Roles, successors
  and the end of the pact follow from the records, so every addon reaches the same result. Players who left are kept for 30 days.
- **Who may change them:** the founder everything, co-founders plain members, everybody their own leaving.
- **Name:** has its own time. The number of the records includes it, so members who were away notice a new one.
- **Passed on:** what the founder says counts at once, except the removal of more than 2 players within an hour. That and anything
  else counts when two members say the same.
- **Targets:** each member owns 5 slots with a version that grows with each change. Only the owner's changes count.
- **Kills and cooldowns:** kept with their time, so a late message cannot undo a newer one.
- **Received:** each addon answers with the numbers it holds. The answers are stored by the owner of the slot.
- **Catching up:** the game may write a line in the chat for every whisper to an offline player. So after logging in, the addon
  greets only members who are probably online: heard within 15 minutes, or online in the guild or friends list. The first one who
  answers is asked who else is there (`PACTGET O`, `PACTON`). Only while nobody answers, the others are tried one by one, every 10
  seconds and once. After that it only writes to members heard from in the last 11 minutes and greets them every 5 minutes. Whoever misses something asks for it. Old rallies and sightings are not sent
  again.
- **Speed:** a change reaches 14 members in about 10 seconds.
- **Lost saved data:** a member's addon notices it, and the player is asked whether they want to return.

## 2.5 Check in the game first

1. Does a hidden message to an offline player print "No player named ... is currently playing"? Test with `/ghyper net offline`.
   If it does, a player who logs in while the whole pact is offline sees that line once per member, spread over about 2 minutes.
2. Do nameplates of friendly players show up as units, so that Kindred are found without hovering?
3. Do friend and guild lists show in time after logging in who is online?

## 2.6 Files

| File | Content | Step |
|---|---|---|
| `Domain/DeathWarning.lua` | Fields, checks and limits of a warning. No game functions | 1 |
| `Services/KindredService.lua` | The list, meeting players, sending and receiving warnings, the demo | 1 |
| `UI/KindredWindow.lua` | The small warning window | 1 |
| `UI/Tabs/BloodboundKindred.lua` | The Kindred page | 1 |
| `UI/Tabs/BloodboundTab.lua` | The tab and its page buttons | 1 |
| `Domain/PactBoard.lua` | Records, roles, targets, cooldowns. No game functions | 2, 4 |
| `Domain/PactDemo.lua` | The example pact | 2, 4 |
| `Data/PactRepository.lua` | Saved pact data | 2 |
| `Services/PactSyncService.lua` | Sending, storing, catching up | 2 |
| `Services/PactService.lua` | Founding, invitations, roles, leaving, disbanding | 2 |
| `Services/PactRally.lua` | The pact's Rally | 3 |
| `Services/PactTargetService.lua` | Slots, received counts, kills, cooldowns, sightings | 4 |
| `Services/RallyHistory.lua` | Rally history, for the guild as well | 3 |
| `Services/PactRecord.lua` | The numbers of each member | 3 |
| `Services/NameSuggestions.lua`, `UI/PactInvite.lua` | The invitation window and its suggestions | 2 |
| `Services/BloodboundSummary.lua`, `UI/Tabs/BloodboundOverview.lua` | The overview | all |
| `UI/Tabs/OverviewParts.lua` | Building blocks shared with the Guild Vendetta overview | all |
| `UI/PactWindow.lua` | The window for invitations and other questions | 2 |
| `UI/Tabs/PactStart.lua`, `PactMembers.lua`, `PactTargets.lua` | The pages of a pact | 2, 4 |

Reused: `AssistService`, `AssistWindow` and the Rally page, each with its own words for a pact, `AddonMessages`, `LayerTracker`, `WorldMap`, `AssistCall.KillerOf`, the map pins of Rally, and `units.VisibleFriends`.

## 2.7 Saved data

Kindred and warnings live only during the session. Pacts are saved per ruleset and character: `pacts` (records, targets, kills,
sightings, received versions, name, members' numbers, rallies) and `pastPacts` (the last 10 pacts that ended for this player). Settings: `shareKindred`,
`kindredWindow`, `kindredSound`, `kindredNoticeShown`, `pactInvites`, `pactSound`, `mapPinSize`.

## 2.8 Artwork

| Asset | Size | Step |
|---|---|---|
| Tab icon: two hands clasped at the wrist, teal | 64 x 64 | 1 |
| Page icons: Kindred and Pact | 64 x 64 | 1 |
| Page icons `Bloodbound/Targets` and `Bloodbound/Members` | 64 x 64 | 2 |
| Page icon `Bloodbound/Overview` | 64 x 64 | all |
| Card icons `Bloodbound/Icons/Kindred`, `Members`, `Targets`, `Slain`, transparent | 128 x 128 | all |
| Overview banner `Bloodbound/Surfaces/Banner` | 1024 x 256 | all |
| Map markers `Map/PinDeath`, `PinEnemy`, `PinTarget`, `Ring`, transparent | 128 x 128 | all |
| Pact target emblem `TargetBadge/Emblems/Pact`, violet | 128 x 128 | 4 |
| Pact kill banner emblem `KillBanner/Emblems/Pact`, violet | 256 x 256 | 4 |
| Voice "Bloodbound!" `Sounds/Voice/Bloodbound.ogg` | up to 2 seconds | 4 |

The descriptions are in `UI/Assets.lua`. Until a file exists, a similar image takes its place.

## 2.9 Build order

1. **The tab and Kindred** with death warnings, demo and the offline test.
2. **Pact:** creating, roster, invitations, roles, catching up.
3. **Pact Rally.**
4. **Pact targets:** slots, received counts, cooldowns, sightings, badge, banner.

Each step has its own demo, because one player alone cannot test it with others:

| Command | Shows |
|---|---|
| `/ghyper bloodbound demo` | The overview with both examples |
| `/ghyper kindred demo`, `kindred death` | Kindred, a warning |
| `/ghyper pact demo` | A pact with 7 players and 5 targets, again to close it |
| `/ghyper pact found` | Founding: two made-up players accept after a few seconds |
| `/ghyper pact invitation` | Being invited |
| `/ghyper pact rally demo`, `pact death` | A member's rally, your own rally |
| `/ghyper pact sighting` | A member sees a target |
| `/ghyper badge 2`, `/ghyper banner 4` | Badge and kill banner of a pact target |

## 2.10 Automated tests

- Two and more simulated players meet, warn each other, change map, turn the feature off, and fill the list.
- Up to five players found a pact, change roles, leave, disband, name the same enemy, kill targets, and catch up after being away.
- Nonsense, strangers, repeated and late messages change nothing.
- False kills, mass removal, and a stranger's claim to a pact have no lasting effect.
- The demo sends and saves nothing.
- Cities, pauses and combat send no questions.
