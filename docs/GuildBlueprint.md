# GrudgeHyper: Guild Features Blueprint

Status: steps 1 to 4 are built and pass the automated tests, but have not been tried in the game. Step 5 is design. Date: 2026-12-20.

**Part 1** is the recap: what players see and the rules. **Part 2** is the blueprint: how it is built.

Items marked **(S)** are suggestions that have not been confirmed yet. Everything else was decided.

---

# Part 1: Recap

## 1.1 Principles

- **Players decide, the addon informs.** It never invites, joins, leaves, targets, mails or trades by itself.
- **No gold handling.** The addon shows who won and asks whether they were paid. Nothing more.
- **Guild points are separate** from Vengeance Points and never change them.
- **Open world only.** Everything pauses in dungeons, raids, battlegrounds and arenas.
- **Sharing is a choice.** Guild sharing is off until the player turns it on (S).

## 1.2 Most Wanted

| Rule | Value |
|---|---|
| Nominations per player | 3 per week, 1 active at a time |
| Who can be nominated | Players of the enemy faction |
| Same enemy twice on the list | Never. The first nomination wins |
| Target was killed | The bounty pays once. Nobody can nominate that enemy again until next month |
| Target was not killed | The nomination ends at the weekly reset. The enemy can be nominated again |
| Killing your own target | No points, for the whole month, even if someone else nominates the enemy later |
| Withdrawing a nomination | Allowed, but it still uses one of the three (S) |

If two members nominate the same enemy at the same moment, the earlier one stays. The other member gets the nomination
back, with a short message.

## 1.3 Call for Assistance

1. A player dies to enemy players and can call for help during the next **5 minutes**.
2. Every guild member with the addon sees a chat notice. Members **on the same map** also get a window: Accept or Decline.
3. The helper has **5 minutes to join the caller's group**. Otherwise the acceptance is canceled, and both are told.
   - The helper has an "Ask to Join" button, the caller an "Invite" button. Both use the game's normal group system.
   - The limit does not apply when the caller's group is full, or when the helper can already see the caller (S).
   - If both are grouped but in different copies of the world, the helper is reminded to accept the game's refresh prompt (S).
4. The map shows where the caller died and where the enemies were last seen, with the age of each sighting.
5. The call ends when the enemy who killed the caller is killed, or **20 minutes** after it was made. A helper can cancel
   their own help at any time.

One active call per player, and one call every 10 minutes (S). Nobody is removed from the group when a call ends.

As built:

- Only the killer named by the death recap can be the enemy of a call. Without one, no call is offered.
- Ending a call by a kill, and earning points for it, needs the caller or a helper who accepted.
- The map shows places only to the caller and the helpers.
- Calls live only during the session: a member who reloads or logs in later does not see a call that was already made.

A sighting is the position of the **member who saw the enemy**. The game does not give addons the position of enemies.

## 1.4 Points and leaderboard

| Action | Points (S) |
|---|---|
| Kill a Most Wanted target | 10 |
| In the killer's group during that kill | 5 |
| Kill the caller's enemy after accepting an assistance call | 8 |
| In the killer's group during that kill | 4 |

- **Level gap:** 50% when the target is more than 5 levels lower. Nothing beyond 10 levels (S).
- A kill that fits both types pays only the higher value (S).
- The caller earns nothing from their own call (S).
- **Reset:** the 1st of each month, by server time. Past months stay visible.
- **Ties:** whoever reached the score first is placed higher (S).

## 1.5 Hunting status

A kill or nomination counts only if **3 other members with the addon store it right away**. Solo kills count and no witness
is needed.

| Status | When | Text |
|---|---|---|
| Hunt Open | 3 or more others available | "5 guildmates can record your kills." |
| Hunt Closed | Fewer than 3 | "1 of 3 guildmates online. Kills won't earn guild points." |

When a kill is not stored, the player sees why, and the bounty stays open:
"Not enough guildmates online to record this kill (1 of 3). No guild points awarded."

Personal kills, Vengeance Points and achievements always count as they do today.

## 1.6 Rewards

- Available once **10 guild members** have been active with the addon in the last 30 days, the guild master included.
  Before that, the guild master sees the progress: "6 of 10 so far."
- The guild master turns rewards on and sets an amount for 1st, 2nd and 3rd place.
- Changes apply from the next month (S). If the guild drops below 10, the running month keeps its rewards and the next has none (S).
- After the month ends, the guild master reviews the kills and approves the result (S). A winner needs at least 30 points (S).
- Winners see: "You finished 2nd in December and won 30g. Your guild master pays this reward."
- They are then asked: "Have you been paid?" **Yes, I Was Paid** is final. **Not Yet** asks again, at most every 3 days.

**History**, visible to all members for 12 months (S):

| Month | Place | Player | Reward | Status |
|---|---|---|---|---|
| December | 1st | Jaina | 50g | Paid |
| December | 2nd | Thrall | 30g | Not paid yet |
| December | 3rd | Rexxar | 10g | No answer |

Only the winner can change their status. The text always reads as the player's answer, not as something the addon checked.

As built:

- Amounts are set for **one month, before it begins**. The guild master confirms them again each month and gets a reminder
  in the last 7 days. This is how rewards stop when the guild drops below 10 active members.
- The 10 active members are counted by the guild master's addon.
- The guild master and players who left the guild are skipped, and the next player wins.
- Once a month is approved, its kills can no longer be canceled.
- Plans, approvals, answers and bans need 3 other members online, like kills.

## 1.7 Reports and bans

| Action | Member | Officer | Guild master |
|---|---|---|---|
| Nominate, hunt, call for help, report | Yes | Yes | Yes |
| See reports, cancel a kill (S) | | Yes | Yes |
| Approve results, set rewards, ban, lift a ban | | | Yes |

- A report uses a fixed list of reasons and includes the reporter's name. One report per reported player per month (S).
- A report changes nothing by itself. It marks the player for review, next to their kills with target, zone, time and level.
- A ban lasts this month or until lifted. Points are hidden, not deleted. Rewards pass to the next player (S).
- The banned player is told the reason. Other members only see that the player is not ranked (S).
- Canceling a kill removes its points and reopens the bounty (S).

As built:

- **Officer** means the guild rank directly below the guild master. Lower ranks are members, even if they can read officer chat.
- A ban counts for the month being reviewed, or from that month on until it is lifted.
- A report about an officer is not sent to that officer.
- Closing reports hides them only for the person who closed them.

## 1.8 Player profiles

- **Tooltip:** hovering a player who has the addon adds their title and Vengeance Points.
- **Inspect:** a GrudgeHyper button opens our own panel with rank progress, achievements and guild stats.
- A setting turns profile sharing off (S).

**Never shared with other players:** grudge list, notes, deaths, positions, Most Wanted targets, assistance calls.
(Nominations, calls and sightings are shared inside the guild only.)

## 1.9 Encountered guilds and Find a Guild

- When two players with the addon meet, they exchange profiles, including a guild summary that is saved **with the date**.
  "Meet" means hovering, targeting or being grouped. Addons cannot detect everyone who is standing nearby.
- The list shows: active members, assistance success, reward record, members met, last updated.
- Players without a guild see it as "Find a Guild". They can also start a scan for other addon users.
- "Contact" opens a normal whisper. It appears only if the guild master turned on Recruiting (S).
- Entries turn gray after 30 days and are removed after 90. Up to 200 guilds are kept (S).

## 1.10 Not included

- A ranking between guilds
- Automatic layer switching, invites or disbanding
- Any help with mailing or trading gold

## 1.11 Open question

**Can the guild master win a reward?** Built this way until decided: they appear on the leaderboard, but their reward passes to
the next player, because they also approve the results.

---

# Part 2: Blueprint

## 2.1 Rules the code must follow

1. Works on WoW Forever (Interface 16001) and does not raise errors on missing or restricted functions.
2. Every value from the game is checked for being secret before it is used (`Platform/SafeApi.lua`).
3. Only these actions touch the game, each directly after a player's click: inviting, asking to join a group, opening a
   whisper, setting a map marker.
4. Only addon messages are sent automatically. Nothing is written to visible chat by the addon.
5. Received text is data. It is never run as code, and is cleaned before it is shown.
6. The code stays readable, and messages are not encrypted.
7. Existing features work without a guild, without sharing and without any other addon user.

## 2.2 What each source says about the platform

| Fact | Source | Certainty |
|---|---|---|
| Addon messages: 255 characters, prefix up to 16 | Warcraft Wiki | Documented |
| About 10 messages at once per prefix, then 1 per second. Whispers outside instances are exempt | Warcraft Wiki | Documented |
| Trial and Veteran accounts cannot send | Warcraft Wiki | Documented |
| `InChatMessagingLockdown` tells when messaging is limited | Client files 1.60.1 | Present |
| Inviting, asking to join and leaving are available functions | Client files 1.60.1 | Present |
| Map position only for the player and party members | Client files 1.60.1 | Documented |
| Weekly reset time and server time are available | Client files 1.60.1 | Present |
| Custom channel messages are accepted but not delivered | Another Forever addon's developer | Reported |
| A custom channel can show who is online | Same developer | Reported |
| Group members in another world copy can be recognized (`UnitPhaseReason`) | Client files 1.60.1 | Present, behavior untested |
| Messages to the enemy faction | Nothing found | Assume no |

## 2.3 Check in the game first

These decide details of the design. Two or three testers use `/ghyper net` (questions 1, 2, 3, 5 and 6) and `/ghyper net burst`
(question 4, whispers only). Question 7 is tested with step 5, which is the only one that needs it.

1. What is the sender's name in a guild message and in a whisper: "First Surname", "First-Surname" or "First"?
2. Does that name match the guild roster and `UnitName`?
3. Can a whisper be sent to the name of a hovered player? Does an unknown name print an error in chat?
4. How many messages per second arrive without loss, by guild and by whisper?
5. Do messages arrive during open-world combat?
6. Does `UnitPhaseReason` report a group member in another world copy?
7. Does the presence channel list its members?

If 1 or 2 fails, players cannot be matched safely, and guild features must wait. If 3 fails, profiles work only with
guild and group members. If 7 fails, the scan is dropped, and Encountered Guilds still works.

## 2.4 How an event is stored

Members share **events**, never scores. Each addon calculates the leaderboard from the events it holds.

```
Killer's addon            Guild members' addons
--------------            ---------------------
event  ----- guild ---->  check rules
                          wait 0-3 s (random)
       <---- guild -----  "stored", unless 3 others already answered
3 different answers within 30 s  ->  event counts, for everyone
fewer than 3                     ->  event is dropped, the player is told why
```

- The random wait keeps a large guild from sending dozens of answers.
- Answers go to the guild, so every member sees the same result, even if the killer logs out.
- **Event ID:** author, server time and a counter. It stays unique after a reinstall.

### Event types

| Type | Meaning | Who may send it | Needs 3 stored |
|---|---|---|---|
| `NOMINATE` | Adds an enemy to the list | Any member, for themselves | Yes |
| `WITHDRAW` | Removes the sender's nomination | The nominator | Yes |
| `KILL` | Sender killed an enemy from the list or a call | The killer | Yes |
| `JOINED` | Sender was in the killer's group | That group member, within 90 s | Yes |
| `AID` | A helper killed the enemy of a call | The helper. Others check that they accepted | Yes |
| `CALL` | Asks for assistance | The player who died | No |
| `HELP`, `LEAVE` | Helper starts or stops | The helper | No |
| `FULL` | The caller's group has no room | The caller | No |
| `SEEN` | Enemy seen, with position | Caller and helpers of that call | No |
| `DONE` | Call finished, and how | The caller, or the helper who killed the enemy | No |
| `VOID` | Cancels a kill | Officer or guild master | Yes |
| `PLAN` | Amounts for next month | Guild master | Yes |
| `RESULT` | Approved top 3 of a month | Guild master | Yes |
| `PAID` | "Paid" or "not yet" | The winner | Yes |
| `BAN`, `UNBAN` | Leaderboard ban | Guild master | Yes |
| `REPORT`, `GOT` | Report a player, and its receipt | Any member, by whisper to reviewers | No |

Reports are whispered to online officers and the guild master, not sent to the guild. The reporter's addon keeps the
report and brings it to each of them when they are online.

### Checks on every event

1. The sender's name, set by the game, is the event's author.
2. The sender is in the guild roster, and their rank allows the event.
3. The time is within 2 minutes of server time (live events only).
4. All fields have the expected type, length and range.
5. The rules of Part 1 hold: limits, own target, already killed, level gap.
6. The sender is below the limit of 20 events per minute.

Failed events are ignored and written to the debug log. Rule results depend only on stored events, sorted by time and
then by ID, so every addon reaches the same score.

## 2.5 Catching up

1. After login, wait 5 to 20 seconds and send a summary to the guild: version, month, number of events, checksum.
2. One member with different data answers. Others stay silent once someone has.
3. Both compare a list of event IDs by whisper, and only missing events are sent, at most 5 messages per second.
4. An event passed on later counts only once **two different members** sent the same content, even when it comes from its
   author. Until then it is not shown, not counted and not passed on, so one edited addon cannot add events afterwards.
   The tab shows how many entries are waiting.
5. The same ID with different content is a conflict. The first confirmed version stays.

As built: members compare a checksum every 2 minutes, then the checksums of single days, and send only the days that differ
(about 1 message per second). The "busy" message is not built: a silent member stops counting after about 5 minutes.

Events are kept for the current and the previous month. Reward plans, approved results and payment answers are kept for
12 months, and bans until they are lifted.

**Presence:** each addon sends a short sign of life every 2 minutes, and a "busy" message when it enters an instance.
A member counts as available when heard within 5 minutes, not busy, and online in the roster.

## 2.6 Trust limits

| Protected against | Not protected against |
|---|---|
| Events in another player's name | An edited addon reporting its own fake kill |
| Changing history after it was stored | Several members cheating together |
| Officer or guild master actions by others | One player with several characters in the guild |
| Breaking limits with an edited addon | Edited numbers in a profile or guild summary |

The answers are: review before approval, reports, voided kills and bans. Profile numbers are for display only and never
enter the leaderboard.

## 2.7 Profiles and guild summaries

- On hover, target or group, the addon whispers a request, at most once per player every 10 minutes and 1 per second overall.
- The answer has title, Vengeance Points, rank progress, guild summary and a version number. Achievements are sent only
  when the panel is opened.
- Only players of the same faction are asked. Nobody is asked in combat or while messaging is limited.
- The guild name in a summary must match the guild the game shows for that player. Otherwise it is ignored.
- **Confirmed** means 3 different members sent similar numbers within 7 days (S). Otherwise the list says "Reported".
- Summaries of other guilds are never passed on.

| Guild stat | How it is calculated |
|---|---|
| Active members | Members whose addon was heard in the last 30 days |
| Assistance | Calls that ended with the enemy killed, of all finished calls |
| Rewards | "Paid" answers of all approved rewards, with unanswered ones shown separately |

## 2.8 New files

The structure follows the existing layers. Every new file is added to `GrudgeHyper.toc`, and modules are connected only in
`App/Bootstrap.lua`.

| Layer | File | Responsibility |
|---|---|---|
| Platform | `AddonMessages.lua` (built) | Send queue, speed limits, pausing, receiving |
| Platform | `GuildRoster.lua` (built) | Members and ranks from the guild list |
| Platform | `WorldMap.lua` (built) | Own position, map markers |
| Platform | `GroupActions.lua` (built) | Invite and ask to join, after a click |
| Domain | `AssistCall.lua` (built) | What a call contains, and its time limits |
| Domain | `Profile.lua` (built) | What a profile contains, checks of received ones |
| Domain | `WireFormat.lua` (built) | Event to text and back, strict checks of fields |
| Platform | `GuildCalendar.lua` (built) | Month and week from server time |
| Domain | `GuildBoard.lua` (built) | Which events are allowed, Most Wanted list and leaderboard from events |
| Domain | `GuildDemo.lua` (built) | Example data for `/ghyper guild demo` |
| Data | `GuildRepository.lua` (built) | Events, results, presence |
| Data | `EncounteredGuilds.lua` | Guilds met, with date |
| Services | `GuildSyncService.lua` (built) | Storing, answers, catching up, hunting status |
| Services | `WantedService.lua` (built) | Nominations and kills |
| Services | `AssistService.lua` (built) | Calls, helpers, timers, sightings |
| Services | `RewardService.lua` (built) | Plans, results, payment answers |
| Services | `ModerationService.lua` (built) | Reports, voided kills, bans |
| Services | `ProfileService.lua` (built) | Requests, answers, profiles of this session, later guild summaries |
| Services | `NetworkTestService.lua` (built) | `/ghyper net` |
| UI | `Tabs/GuildTab.lua` (built) | Tab with its pages (2.10) |
| UI | `Tabs/GuildAssistance.lua` (built) | "Calls for Help" page of the tab |
| UI | `Tabs/GuildRewards.lua`, `Tabs/GuildManage.lua` (built) | "Rewards" and "Manage" pages of the tab |
| UI | `RewardWindow.lua` (built) | Asks winners whether they were paid |
| UI | `AssistWindow.lua`, `AssistText.lua` (built) | Accept or decline, timers, buttons |
| UI | `AssistMapPins.lua` (built) | Places of a call on the world map |
| UI | `ProfilePanel.lua` (built) | Panel opened from the inspect window |
| UI | `PlayerTooltip.lua` (built) | Two lines in the tooltip |

### Connections to existing code

- `KILL_RECORDED` (bus): starts the check for a Most Wanted or assistance kill. The record already has the victim, GUID,
  level gap and zone. Kill detection itself does not change.
- `DEATH_RECORDED` and `DEATH_IDENTIFIED`: offer the call for assistance, with the attackers.
- `MOUSEOVER_SETTLED` and `TARGET_CHANGED`: profile requests and sightings.
- `LOGGING_STATE_CHANGED` and `environment.PauseReason()`: pausing.
- `Domain/TargetMarks.lua`: a new kind for guild targets. Its name must differ from the existing "Wanted" badge for personal
  Blood Debts, so it is **"GUILD BOUNTY"** (built). It shows a stand-in until its emblem image exists.
- `App/GameEvents.lua`: new game events for messages, roster, group and inspect.

New bus events: `GUILD_DATA_CHANGED`, `HUNT_STATUS_CHANGED`, `ASSIST_CHANGED`, `PROFILE_RECEIVED`.

`Platform/LayerTracker.lua` reads the layer from NPC IDs. Blizzard is reported to be hiding part of them on Forever, so no
guild feature may depend on it.

## 2.9 Saved data

Additions to `GrudgeHyperDB`. Existing data is not changed, so no migration is needed.

```
servers[ruleset].guilds[guildName] = {
    events  = { [eventId] = { type, author, time, fields..., state } },  -- current and previous month
                                                                         -- plans, results, answers: 12 months
    seen    = { [member] = lastHeard },                                  -- active in 30 days
    asked   = { [month] = time },                                        -- last question about payment
    reports, ownReports = { [id] = { month, player, reason, ... } },     -- received by reviewers, sent by the user
}
servers[ruleset].encounteredGuilds[guildName] = { stats, reporters, updated }  -- up to 200
config: shareGuild, shareProfile, guildPromptShown
```

Profiles are remembered for the session only. Reports are stored by officers and the guild master, and by the reporter until
delivered.

## 2.10 Guild tab pages

Built so far: Overview, Most Wanted and Leaderboard share the page "Bounties & Leaderboard". Assistance is the page
"Calls for Help". Rewards and payment history are the page "Rewards". Officers and the guild master also see "Manage".
Guilds follows with step 5.

| Page | Content |
|---|---|
| Overview | Hunting status, active bounties, your points and place, active calls |
| Most Wanted | List with nominator, last seen and time left. Nominate your target. Your nominations this week |
| Leaderboard | Current month, past months, rewards, report button |
| Assistance | Active call, helpers, sightings, timers |
| Guilds | Encountered guilds, sorting, contact |
| Manage | Officers: reports, kills to review. Guild master: also rewards, results, bans, recruiting |

Without a guild, the tab opens on "Find a Guild". With sharing off, it explains what is shared and has a button to turn it on.

Text follows the existing wording rules, and each new image gets a description in `UI/Assets.lua` first.

## 2.11 Build order

Each step is finished, tested and usable before the next one starts.

| Step | Content | Done when |
|---|---|---|
| **1. Messages and profiles** | Test command, send queue, tooltip, inspect panel | The checks in 2.3 are answered, and two players see each other's profile in the game |
| **2. Guild tab** | Events, catching up, Most Wanted, points, leaderboard, hunting status | Four members see the same list and score, also after one was offline |
| **3. Assistance** | Calls, window, group timer, markers, sightings | A call works from death to kill with three players |
| **4. Rewards and moderation** | Plans, approval, payment answers, history, reports, bans | A short test month runs from start to "Paid" |
| **5. Encountered guilds** | Summaries, list, recruiting, scan | Two guilds see each other's stats |

Steps 2 to 4 need at least 4 testers with full accounts, because an event needs 3 other members.

## 2.12 Automated tests

The current tests run one simulated game. The new ones connect several of them with a simulated network that can delay, lose,
repeat and reorder messages.

- Every addon reaches the same score from the same events in any order
- Two nominations of one enemy at the same time: one stays, the other is given back
- 2 of 3 answers: not counted, bounty stays open. 3 of 3: counted everywhere
- Fake author, wrong rank, old time, broken or too long text: ignored, no error
- A member returning after two weeks, or after the month changed
- Reset at month and week borders, and nominations that cross them
- Level gap at 5, 6, 10 and 11 levels
- Rewards at 9 and 10 active members, and dropping below 10 during a month
- A ban and lifting it, a voided kill, a winner who left the guild
- Secret values in every received or read field
- No message in an instance, and never more than the speed limit (except the speed test)
