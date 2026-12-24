-- GrudgeHyper UI/Tabs/KillRecaps.lua
-- The Kill Recaps page of the PvP History: how each kill was won, and who helped or got in the way. Layout: RecapPage.lua.
local _, ns = ...

local Theme, RecapText = ns.Theme, ns.RecapText

local ROLES = {
    VICTIM = { label = "KILLED", color = "|cffa3e635", rgb = { 0.64, 0.90, 0.21 }, tint = 0.14 },
    HELPED = { label = "HELPED YOU", color = "|cff73c7ff", rgb = { 0.45, 0.78, 1.00 }, tint = 0.10 },
    FOUGHT = { label = "FOUGHT YOU", color = "|cffffa640", rgb = { 1.00, 0.62, 0.20 }, tint = 0.11 },
    NEARBY = { label = "SEEN NEARBY", color = "|cff9c907a", rgb = { 0.55, 0.50, 0.42 }, tint = 0 },
}

--- deps: widgets, dialogs, view, players, queries, grudges, rivals, killRecaps, servers, identity, units, assistMapPins, log, clock
function ns.CreateKillRecaps(deps)
    local players, queries, grudges, identity = deps.players, deps.queries, deps.grudges, deps.identity
    local servers, killRecaps = deps.servers, deps.killRecaps
    local page
    local events = {} -- what each kill was worth, by the ID in the kill

    local function Records() -- newest first
        local items, kills = {}, killRecaps.List()
        events = deps.rivals.KillEvents()
        for i = #kills, 1, -1 do
            local kill = kills[i]
            if type(kill) == "table" and kill.isPlayer ~= false and (killRecaps.IsDemo() or page.IsOfCharacter(kill)) then items[#items + 1] = kill end
        end
        return items
    end

    local function VictimName(kill) return identity.Display(kill.victim, kill.victim) end
    local function EventOf(kill) return kill.vhEventId and events[kill.vhEventId] or nil end

    local function Remark(event)
        if not event then return "" end
        local label = event.revenge and "|cffff6655Revenge|r" or event.comeback and "|cffa3e635Comeback|r" or ""
        local points = (tonumber(event.vp) or 0) > 0 and "|cffe8b85a+" .. event.vp .. " VP|r" or ""
        return label .. (label ~= "" and points ~= "" and "  " or "") .. points
    end

    local function LevelGap(kill)
        local gap = tonumber(kill.levelGap)
        if not gap or gap == 0 then return nil end
        return string.format("%s%s %s you", gap >= ns.KillRules.SKULL_LEVEL_GAP and "at least " or "",
            ns.Util.CountOf(math.abs(gap), "level"), gap > 0 and "above" or "below")
    end

    local function Share(person, total)
        return string.format("%s damage (%d%%)", Theme.Number(person.damage), total > 0 and ns.Util.Round(person.damage / total * 100) or 0)
    end

    local function DescribeBlow(kill, summary)
        local blow = summary.blow
        if blow then
            return string.format("Killing blow: |cffa3e635%s|r (%s, %s overkill)", blow.person.name, blow.spell, Theme.Number(blow.overkill))
        end
        return (kill.source == "Party Kill" or kill.source == "Killing Blow") and "Killing blow: |cffa3e635You|r" or "Killing blow not recorded"
    end

    local function DescribeFight(kill, summary)
        local layer = "Layer ID: " .. tostring(kill.layerId or "unknown")
        if not summary.hasFight then return "No damage details for this kill  |  " .. layer end
        return string.format("%s damage by %s%s  |  %s", Theme.Number(summary.total),
            summary.helpers == 0 and "you alone" or "you and " .. ns.Util.CountOf(summary.helpers, "other player"),
            summary.seconds and string.format("  |  Fight: %ds", ns.Util.Round(summary.seconds)) or "", layer)
    end

    -- What the kill was worth, and who else had a part in it.
    local function DescribeWorth(kill, summary)
        local event, parts = EventOf(kill), {}
        if event then
            if Remark(event) ~= "" then parts[1] = Remark(event) end
            local settled = tonumber(event.settled) or 0
            if settled > 0 then parts[#parts + 1] = "Settled " .. ns.Util.CountOf(settled, "Blood Debt") end
        end
        if #summary.others > 0 then parts[#parts + 1] = "Also damaged by: " .. RecapText.Names(summary.others) end
        return table.concat(parts, "  |  ")
    end

    local function IsEnemy(item) return item.role ~= ROLES.HELPED end
    local function IsListed(player) return grudges.Find(identity.DisplayKey(player), player.name, player.realm) ~= nil end

    -- The victim and the enemies who damaged the user, as far as they can still be put on the Grudge List.
    local function NewEnemies(people)
        local list = {}
        for _, item in ipairs(people) do
            if (item.role == ROLES.VICTIM or item.role == ROLES.FOUGHT) and not IsListed(item.player) and grudges.CanAdd(item.player) then
                list[#list + 1] = item.player
            end
        end
        return list
    end

    local function Actions(kill, people)
        local enemies, isDemo = NewEnemies(people), killRecaps.IsDemo()
        local place = kill and type(kill.place) == "table" and tonumber(kill.place.mapId) and tonumber(kill.place.x) and tonumber(kill.place.y)
            and kill.place or nil
        return {
            page.LogAction(kill, "Show Players", "Back to the players of this fight.", "Every ability that hit in this fight, and how much damage it did."),
            { text = "Grudge All", icon = ns.Icons.RECAPS.grudge, isEnabled = #enemies > 0 and not isDemo, onClick = function()
                for _, player in ipairs(enemies) do grudges.Add(player, "") end
                page.Refresh()
            end, hint = isDemo and "This is an example. Its players don't exist."
                or #enemies > 0 and "Puts " .. ns.Util.CountOf(#enemies, "player") .. " you fought here on your Grudge List."
                or "Everybody you fought here is already on your Grudge List." },
            { text = "Show on Map", icon = ns.Icons.RECAPS.map, isEnabled = place ~= nil, onClick = function()
                deps.assistMapPins.ShowDeath({
                    id = "kill" .. tostring(kill.timestamp), caller = identity.Spaced(kill.victim), enemy = "you", at = kill.timestamp, position = place,
                })
            end, hint = place and "Opens the map and highlights the place of this kill for a minute."
                or "The exact place of this kill wasn't recorded." },
        }
    end

    local function Log(summary)
        local hits = {}
        for i, hit in ipairs(summary.log) do
            local isBlow = summary.blow ~= nil and not hit.isTaken and hit.person == summary.blow.person and hit.spell == summary.blow.spell
            hits[i] = {
                isMarked = isBlow, when = hit.isTaken and "|cffff6655You took|r" or "Dealt",
                text = string.format("%s  |cffc4b28e%s|r", hit.person.name, hit.spell),
                amount = (hit.isTaken and "|cffff6655" or "|cffa3e635") .. Theme.Number(hit.damage) .. "|r"
                    .. (isBlow and " |cff9c907a(" .. Theme.Number(hit.overkill) .. " over)|r" or ""),
            }
        end
        return hits
    end

    local function DescribeRole(item, kill, summary)
        local event = EventOf(kill)
        if item.role == ROLES.VICTIM then
            return item.taken and "Did " .. Theme.Number(item.taken.damage) .. " damage to you before going down"
                or summary.hasFight and "Didn't get a single hit on you" or event and event.revenge and "You took your revenge" or "Killed by you"
        elseif item.role == ROLES.HELPED then
            return "Did " .. Share(item.dealt, summary.total) .. " to " .. identity.Spaced(kill.victim)
        elseif item.role == ROLES.FOUGHT then
            return "Did " .. Theme.Number(item.taken.damage) .. " damage to you in this fight"
        end
        return "Didn't damage you, " .. RecapText.Seen(item.player, kill)
    end

    local function Describe(kill)
        if not kill then
            return {
                overview = { title = "No PvP kills yet", facts = { "Your first one will show up here." } }, actions = Actions(nil, {}), people = {},
                Details = function() return { "Nobody selected" } end, log = {},
            }
        end
        local summary, counts = ns.KillSummary.Build(kill, identity), players.DeathCounts()
        local people = {}
        for i, person in ipairs(summary.people) do
            local item, player = person, person.player
            item.role = ROLES[person.role]
            people[i] = item
            local key = identity.DisplayKey(player)
            local name = identity.Display(key, player.name, player.realm)
            if IsEnemy(item) then
                local tier = queries.Title(key, counts)
                item.title = string.format("%s%s %s[%s]|r", name, IsListed(player) and " |cffff6655[GRUDGE]|r" or "", tier.color, tier.label)
                item.info = RecapText.Profile(player)
            else
                item.title = name
                item.info = Theme.ClassColor(player.class) .. (Theme.ClassName(player.class) or "(class unknown)") .. "|r"
            end
            item.effect = item.dealt and Share(item.dealt, summary.total) or item.taken and "hit you for " .. Theme.Number(item.taken.damage)
                or item.role == ROLES.NEARBY and RecapText.Seen(player, kill) or ""
        end
        local function Details(item)
            if not item then return { "Nobody selected" } end
            local player, isEnemy = item.player, IsEnemy(item)
            local gap = item.role == ROLES.VICTIM and LevelGap(kill)
            local lines = {
                isEnemy and queries.Line(identity.DisplayKey(player), counts) or item.title,
                item.role.color .. item.role.label .. "|r  " .. DescribeRole(item, kill, summary),
                item.info .. (gap and "  |  " .. gap or "") .. (isEnemy and RecapText.Faction(deps.units, player.faction) or ""),
            }
            if item.role == ROLES.VICTIM and summary.you then
                lines[#lines + 1] = "You did " .. Share(summary.you, summary.total) .. ": " .. RecapText.Names(summary.you.spells)
            end
            if item.dealt then lines[#lines + 1] = "They used: " .. RecapText.Names(item.dealt.spells) end
            if item.taken then lines[#lines + 1] = "Hit you with: " .. RecapText.Names(item.taken.spells) end
            return lines, isEnemy and not killRecaps.IsDemo() and not IsListed(player)
        end
        return {
            overview = { title = Theme.ZoneName(kill.zone), facts = { DescribeBlow(kill, summary), DescribeFight(kill, summary), DescribeWorth(kill, summary) } },
            actions = Actions(kill, people), people = people, Details = Details, log = Log(summary),
        }
    end

    page = ns.CreateRecapPage(deps, {
        id = "kills", scroll = "Kill", listTitle = "YOUR PVP KILLS", itemTitle = "THIS KILL", peopleTitle = "PLAYERS IN THIS FIGHT",
        logTitle = "DAMAGE LOG", logEmpty = "There are no damage details for this kill.",
        Records = Records, Describe = Describe,
        IdOf = function(kill) return kill end,
        OnAdd = function(item) deps.dialogs.GrudgeNote(item.player) end,
        RowTip = function(kill) return "Killed on " .. Theme.Clock(kill.timestamp) end,
        FillRow = function(kill)
            local tally = players.Tally(VictimName(kill))
            return string.format("|cffa3e635%s|r  |cffe8b85a%dK / %dD|r", VictimName(kill), tally.kills, tally.deaths), Theme.ZoneName(kill.zone),
                RecapText.Profile(kill), Remark(EventOf(kill))
        end,
    })

    --- Two lines about all kills in the list.
    function page.Summary()
        local victims = {}
        for i, kill in ipairs(page.shown) do victims[i] = VictimName(kill) end
        local victim, count = RecapText.MostFrequent(victims)
        return RecapText.Totals(page.shown, deps.clock, "Best zone"),
            count > 1 and string.format("Most killed: %s (%d)", victim, count) or #page.shown > 0 and "Nobody killed twice yet" or ""
    end

    function page.StatusLine()
        if killRecaps.IsDemo() then return "This is an example. Nothing here is saved." end
        return string.format("Ruleset: %s  |  Kills: %d (%s)  |  Damage details come from the game's damage meter a few seconds after the fight.",
            servers.ActiveKey(), #page.shown, page.CharacterLabel())
    end

    return page
end
