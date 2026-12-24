-- GrudgeHyper Domain/ChronicleText.lua
-- Deterministic sentences for stored ledger events. Only recorded facts are used; nothing is inferred.
local _, ns = ...

local L = ns.L
local CountOf = ns.Util.CountOf
local ChronicleText = {}
ns.ChronicleText = ChronicleText

local UNRESOLVED_TEXT = {
    none = L("The death recap named no player you know."),
    ambiguous = L("Several players had a hand in it, and none of them stood out."),
    minor = L("Players got a few hits in, but something else did most of the work."),
}

function ChronicleText.IsKnownZone(zone)
    return type(zone) == "string" and zone ~= "" and zone ~= "Unknown zone"
end

-- How the game calls the kind of zone.
local ZONE_KINDS = {
    contested = L("contested"), friendly = L("friendly"), hostile = L("hostile"), sanctuary = L("sanctuary"), arena = L("arena"),
    combat = L("combat zone"),
}

-- " in Duskwood (contested, War Mode)"
local function Place(event)
    local text = ChronicleText.IsKnownZone(event.zone) and (L(" in %s", event.zone)) or ""
    local context = {}
    if type(event.pvpZone) == "string" and event.pvpZone ~= "" then
        context[#context + 1] = ZONE_KINDS[event.pvpZone] or event.pvpZone
    end
    if event.warMode == true then
        context[#context + 1] = L("War Mode")
    end
    if #context > 0 then
        text = text .. " (" .. table.concat(context, ", ") .. ")"
    end
    return text
end

local function Points(vp)
    if type(vp) == "number" and vp ~= 0 then
        return L(" (%+d VP)", vp)
    end
    return ""
end

local function Record(event)
    local kills, deaths = tonumber(event.kills) or 0, tonumber(event.deaths) or 0
    return L("That makes it %s and %s.", CountOf(kills, "win"), CountOf(deaths, "loss", "losses"))
end

local FORMATTERS = {}

function FORMATTERS.HONORABLE_KILL(event, who)
    if event.revenge then
        local settled = tonumber(event.settled) or 1
        return L("You settled %s with %s%s. %s%s",
            settled > 1 and CountOf(settled, "Blood Debt") or L("a Blood Debt"), who, Place(event), Record(event), Points(event.vp))
    elseif event.first then
        return L("You won your first fight against %s%s.%s", who, Place(event), Points(event.vp))
    end
    return L("You killed %s%s. %s%s", who, Place(event), Record(event), Points(event.vp))
end

function FORMATTERS.CONFIRMED_PVP_DEATH(event, who)
    if event.first then
        return L("You lost your first fight against %s%s. They owe you a Blood Debt.%s",
            who, Place(event), Points(event.vp))
    end
    local deaths = tonumber(event.deaths) or 1
    return L("%s killed you%s.%s They owe you a Blood Debt.%s",
        who, Place(event), deaths > 1 and L(" That's %d times now.", deaths) or "", Points(event.vp))
end

function FORMATTERS.BLOOD_DEBT_PARDONED(event, who)
    local count = tonumber(event.count) or 1
    if count > 1 then
        return L("You let %s walk and forgave %d Blood Debts.", who, count)
    end
    return L("You let %s walk and forgave their Blood Debt.", who)
end

-- The title in the user's language, even when it was saved in another one.
local function Title(list, id, field, saved)
    for _, definition in ipairs(list) do
        if definition.id == id then return definition[field] end
    end
    return tostring(saved or id or "?")
end

function FORMATTERS.ACHIEVEMENT_UNLOCKED(event)
    return L("Achievement unlocked: %s.", Title(ns.VengeanceRules.ACHIEVEMENTS, event.ach, "title", event.name))
end

function FORMATTERS.RANK_REACHED(event)
    return L("You rose to the rank of %s.", Title(ns.VengeanceRules.RANKS, event.rank, "label", event.name))
end

function FORMATTERS.UNRESOLVED_DEATH(event)
    return L("You died%s. %s", Place(event), UNRESOLVED_TEXT[event.reason] or UNRESOLVED_TEXT.none)
end

--- Sentence for one event, or nil for data-only events (BLOOD_DEBT_CREATED / BLOOD_DEBT_SETTLED).
function ChronicleText.Format(event)
    local formatter = FORMATTERS[event.type]
    return formatter and formatter(event, event.name or L("an unknown player")) or nil
end
