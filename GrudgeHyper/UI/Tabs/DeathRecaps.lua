-- GrudgeHyper UI/Tabs/DeathRecaps.lua
-- The Death Recaps page of the PvP History: who killed the user, who helped, and who was around. Layout: RecapPage.lua.
local _, ns = ...

local Theme, RecapText = ns.Theme, ns.RecapText

-- How a candidate relates to the death, strongest first.
local ROLES = {
    KILLER = { order = 1, label = "KILLER", color = "|cffff5544", rgb = { 1.00, 0.30, 0.24 }, tint = 0.20 },
    DAMAGE = { order = 2, label = "DAMAGED YOU", color = "|cffffa640", rgb = { 1.00, 0.62, 0.20 }, tint = 0.11 },
    NEARBY = { order = 3, label = "SEEN NEARBY", color = "|cff9c907a", rgb = { 0.55, 0.50, 0.42 }, tint = 0 },
}

--- deps: widgets, dialogs, view, players, queries, grudges, journal, servers, identity, units, log, clock, deathRecap
function ns.CreateDeathRecaps(deps)
    local players, queries, grudges, identity = deps.players, deps.queries, deps.grudges, deps.identity
    local servers, recap = deps.servers, deps.deathRecap
    local page

    local function Events(death) return death and type(death.recapEvents) == "table" and death.recapEvents or {} end

    local function KillingBlow(death)
        for _, event in ipairs(Events(death)) do
            if type(event) == "table" and event.killingBlow == true and event.sourceName then return event end
        end
    end

    local function Records() -- newest first
        local items, deaths = {}, deps.journal.Deaths()
        for i = #deaths, 1, -1 do
            if type(deaths[i]) == "table" and page.IsOfCharacter(deaths[i]) then items[#items + 1] = deaths[i] end
        end
        return items
    end

    -- Players named by the recap that can still be put on the Grudge List.
    local function NewAttackers(death)
        local list = {}
        for _, candidate in ipairs(death and death.players or {}) do
            if candidate.recapConfirmed and grudges.CanAdd(candidate)
                and not grudges.Find(identity.DisplayKey(candidate), candidate.name, candidate.realm) then
                list[#list + 1] = candidate
            end
        end
        return list
    end

    -- Whether the user only saw a nameplate of this player.
    local function IsPlateOnly(candidate) return Theme.Source(candidate.source) == "nameplate" end

    -- Killer first, then by damage dealt, then those the user targeted or hovered, then the most recently seen.
    local function Suspects(death, summary)
        local items = {}
        for _, candidate in ipairs(death and death.players or {}) do
            local stats = candidate.recapConfirmed and summary.players[identity.Canonical(
                identity.DisplayKey(candidate), candidate.name, candidate.realm)] or nil
            items[#items + 1] = {
                candidate = candidate, stats = stats, position = #items,
                role = stats and stats.killingBlow and ROLES.KILLER or candidate.recapConfirmed and ROLES.DAMAGE or ROLES.NEARBY,
            }
        end
        table.sort(items, function(a, b)
            if a.role ~= b.role then return a.role.order < b.role.order end
            local damageA, damageB = a.stats and a.stats.damage or 0, b.stats and b.stats.damage or 0
            if damageA ~= damageB then return damageA > damageB end
            local plateA, plateB = IsPlateOnly(a.candidate), IsPlateOnly(b.candidate)
            if plateA ~= plateB then return plateB end
            local seenA, seenB = a.candidate.lastSeen or 0, b.candidate.lastSeen or 0
            if seenA ~= seenB then return seenA > seenB end
            return a.position < b.position
        end)
        return items
    end

    local function DescribeSources(candidate)
        if type(candidate.sources) ~= "table" or #candidate.sources == 0 then return Theme.Source(candidate.source or "Recap") end
        local labels, seen = {}, {}
        for _, source in ipairs(candidate.sources) do
            local label = Theme.Source(source)
            if not seen[label] then
                seen[label] = true
                labels[#labels + 1] = label
            end
        end
        return table.concat(labels, ", ")
    end

    local function DescribeDamage(stats, total)
        if stats.damage <= 0 then return ns.Util.CountOf(stats.hits, "hit") end
        return string.format("%s damage (%d%%)", Theme.Number(stats.damage), ns.Util.Round(stats.damage / total * 100))
    end

    local function DescribeBlow(event)
        return string.format("%s%s%s", event.spellName or "Attack",
            tonumber(event.amount) and (", " .. Theme.Number(event.amount)) or "",
            tonumber(event.overkill) and (", " .. Theme.Number(event.overkill) .. " overkill") or "")
    end

    local function DescribeRole(item, death)
        local stats = item.stats
        if item.role == ROLES.KILLER then return "Landed the killing blow (" .. DescribeBlow(stats.killingBlow) .. ")" end
        if item.role == ROLES.NEARBY then return "Not in the death recap, " .. RecapText.Seen(item.candidate, death) end
        return stats and stats.lastHit and string.format("Last hit %.1fs before you died", stats.lastHit) or "Hit you just before you died"
    end

    local function Overview(death, summary)
        if not death then return { title = "No deaths yet", facts = { "You haven't died yet. Keep it up." } } end
        local attackers, blow = #summary.others + ns.Util.Count(summary.players), KillingBlow(death)
        return { title = Theme.ZoneName(death.zone), facts = {
            blow and string.format("Killing blow: |cffff5544%s|r (%s)", tostring(blow.sourceName), DescribeBlow(blow)) or "Killing blow not recorded",
            string.format("%s damage from %s  |  Layer ID: %s", Theme.Number(summary.total), ns.Util.CountOf(attackers, "attacker"),
                tostring(death.layerId or "unknown")),
            #summary.others > 0 and ("Also damaged by: " .. RecapText.Names(summary.others)) or "",
        } }
    end

    local function Actions(death)
        local attackersLeft = NewAttackers(death)
        local hasRecap = death ~= nil and recap.Find(death)
        return {
            page.LogAction(death, "Show Suspects", "Back to the suspects of this death.", "Every hit that led to this death, the last one first."),
            { text = "Grudge All", icon = ns.Icons.RECAPS.grudge, isEnabled = #attackersLeft > 0, onClick = function()
                for _, candidate in ipairs(attackersLeft) do grudges.Add(candidate, "") end
                page.Refresh()
            end, hint = #attackersLeft > 0
                and "Puts " .. ns.Util.CountOf(#attackersLeft, "player") .. " who damaged you on your Grudge List."
                or "Every player who damaged you here is already on your Grudge List, or nobody was identified." },
            { text = "Blizzard's Recap", icon = ns.Icons.RECAPS.recap, isEnabled = hasRecap, onClick = function()
                if not recap.Open(death) then deps.log.Print("The game couldn't open its recap of this death.") end
            end, hint = hasRecap and "Opens the game's own recap of this death."
                or "The game no longer has a recap of this death. It only keeps the recent ones. The Damage Log always works." },
        }
    end

    local function Log(death)
        local hits = {}
        for i, event in ipairs(Events(death)) do
            local isBlow = event.killingBlow == true
            hits[i] = {
                isMarked = isBlow, when = isBlow and "|cffff5544Death|r" or event.secondsBefore and string.format("-%.1fs", event.secondsBefore) or "",
                text = string.format("%s  |cffc4b28e%s|r", tostring(event.sourceName), event.spellName or "Attack"),
                amount = tonumber(event.amount) and "|cffff6655" .. Theme.Number(event.amount) .. "|r"
                    .. (tonumber(event.overkill) and " |cff9c907a(" .. Theme.Number(event.overkill) .. " over)|r" or "") or "?",
            }
        end
        return hits
    end

    local function Describe(death)
        local summary, counts = ns.RecapSummary.Build(death or {}, identity), players.DeathCounts()
        local people = Suspects(death, summary)
        for _, item in ipairs(people) do
            local candidate = item.candidate
            local key = identity.DisplayKey(candidate)
            local tier = queries.Title(key, counts)
            item.title = string.format("%s%s %s[%s]|r", identity.Display(key, candidate.name, candidate.realm),
                grudges.Find(key, candidate.name, candidate.realm) and " |cffff6655[GRUDGE]|r" or "", tier.color, tier.label)
            item.info = RecapText.Profile(candidate)
            item.effect = item.stats and DescribeDamage(item.stats, summary.total) or RecapText.Seen(candidate, death)
        end
        local function Details(item)
            if not item then
                return death and { "No suspects", "No known player was around when you died." } or { "Nobody selected" }
            end
            local candidate, stats = item.candidate, item.stats
            local sawOtherLayer = death.layerId and candidate.layerId and candidate.layerId ~= death.layerId
            return {
                queries.Line(identity.DisplayKey(candidate), counts),
                item.role.color .. item.role.label .. "|r  " .. DescribeRole(item, death),
                RecapText.Profile(candidate) .. RecapText.Faction(deps.units, candidate.faction),
                stats and string.format("Hit you with: %s  |  %s%s", RecapText.Names(stats.spells), DescribeDamage(stats, summary.total),
                    stats.damage > 0 and " in " .. ns.Util.CountOf(stats.hits, "hit") or "") or "No damage from them in the death recap",
                "Evidence: " .. DescribeSources(candidate) .. (sawOtherLayer and "  |  Last seen on layer " .. candidate.layerId or ""),
            }, not grudges.Find(identity.DisplayKey(candidate), candidate.name, candidate.realm) -- nothing to add for those on the list
        end
        return { overview = Overview(death, summary), actions = Actions(death), people = people, Details = Details, log = Log(death) }
    end

    page = ns.CreateRecapPage(deps, {
        id = "deaths", scroll = "Death", listTitle = "YOUR DEATHS", itemTitle = "THIS DEATH", peopleTitle = "SUSPECTS",
        logTitle = "DAMAGE LOG", logEmpty = "The game gave no damage details for this death.",
        Records = Records, Describe = Describe,
        IdOf = function(death) return death.id end,
        OnAdd = function(item) deps.dialogs.GrudgeNote(item.candidate) end,
        RowTip = function(death) return "Died on " .. Theme.Clock(death.timestamp) end,
        FillRow = function(death)
            local blow = KillingBlow(death)
            return string.format("%s  |cff9c907a%s|r", servers.CharacterLabel(death.characterFullName), death.server or servers.ActiveKey()),
                Theme.ZoneName(death.zone), blow and "Killing blow: " .. tostring(blow.sourceName) or "Killing blow not recorded",
                ns.Util.CountOf(#(death.players or {}), "suspect")
        end,
    })

    --- Two lines about all deaths in the list.
    function page.Summary()
        local killers = {}
        for _, death in ipairs(page.shown) do 
            local player = ns.RecapSummary.Killer(death, identity)
            if player then killers[#killers + 1] = identity.Display(identity.DisplayKey(player), player.name, player.realm) end
        end
        local killer, count = RecapText.MostFrequent(killers)
        return RecapText.Totals(page.shown, deps.clock, "Worst zone"),
            count > 1 and string.format("Killed you most: %s (%d)", killer, count) or #page.shown > 0 and "Nobody killed you twice yet" or ""
    end

    function page.StatusLine()
        return string.format("Ruleset: %s  |  Deaths: %d (%s)  |  Suspects in this death: %d", servers.ActiveKey(), #page.shown,
            page.CharacterLabel(), #page.model.people)
    end

    return page
end
