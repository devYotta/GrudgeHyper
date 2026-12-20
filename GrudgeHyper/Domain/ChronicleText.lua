-- GrudgeHyper Domain/ChronicleText.lua
-- Deterministic sentences for stored ledger events. Only recorded facts are used; nothing is inferred.
local _, ns = ...

local CountOf = ns.Util.CountOf
local ChronicleText = {}
ns.ChronicleText = ChronicleText

local UNRESOLVED_TEXT = {
    none = "The death recap named no player you know.",
    ambiguous = "Several players had a hand in it, and none of them stood out.",
    minor = "Players got a few hits in, but something else did most of the work.",
}

function ChronicleText.IsKnownZone(zone)
    return type(zone) == "string" and zone ~= "" and zone ~= "Unknown zone"
end

-- " in Duskwood (contested, War Mode)"
local function Place(event)
    local text = ChronicleText.IsKnownZone(event.zone) and (" in " .. event.zone) or ""
    local context = {}
    if type(event.pvpZone) == "string" and event.pvpZone ~= "" then
        context[#context + 1] = event.pvpZone
    end
    if event.warMode == true then
        context[#context + 1] = "War Mode"
    end
    if #context > 0 then
        text = text .. " (" .. table.concat(context, ", ") .. ")"
    end
    return text
end

local function Points(vp)
    if type(vp) == "number" and vp ~= 0 then
        return string.format(" (%+d VP)", vp)
    end
    return ""
end

local function Record(event)
    local kills, deaths = tonumber(event.kills) or 0, tonumber(event.deaths) or 0
    return string.format("That makes it %s and %s.", CountOf(kills, "win"), CountOf(deaths, "loss", "losses"))
end

local FORMATTERS = {}

function FORMATTERS.HONORABLE_KILL(event, who)
    if event.revenge then
        local settled = tonumber(event.settled) or 1
        return string.format("You settled %s with %s%s. %s%s",
            settled > 1 and (settled .. " Blood Debts") or "a Blood Debt", who, Place(event), Record(event), Points(event.vp))
    elseif event.first then
        return string.format("You won your first fight against %s%s.%s", who, Place(event), Points(event.vp))
    end
    return string.format("You killed %s%s. %s%s", who, Place(event), Record(event), Points(event.vp))
end

function FORMATTERS.CONFIRMED_PVP_DEATH(event, who)
    if event.first then
        return string.format("You lost your first fight against %s%s. They owe you a Blood Debt.%s",
            who, Place(event), Points(event.vp))
    end
    local deaths = tonumber(event.deaths) or 1
    return string.format("%s killed you%s.%s They owe you a Blood Debt.%s",
        who, Place(event), deaths > 1 and string.format(" That's %d times now.", deaths) or "", Points(event.vp))
end

function FORMATTERS.BLOOD_DEBT_PARDONED(event, who)
    local count = tonumber(event.count) or 1
    if count > 1 then
        return string.format("You let %s walk and forgave %d Blood Debts.", who, count)
    end
    return string.format("You let %s walk and forgave their Blood Debt.", who)
end

function FORMATTERS.ACHIEVEMENT_UNLOCKED(event)
    return "Achievement unlocked: " .. tostring(event.name or event.ach or "?") .. "."
end

function FORMATTERS.RANK_REACHED(event)
    return "You rose to the rank of " .. tostring(event.name or event.rank or "?") .. "."
end

function FORMATTERS.UNRESOLVED_DEATH(event)
    return string.format("You died%s. %s", Place(event), UNRESOLVED_TEXT[event.reason] or UNRESOLVED_TEXT.none)
end

--- Sentence for one event, or nil for data-only events (BLOOD_DEBT_CREATED / BLOOD_DEBT_SETTLED).
function ChronicleText.Format(event)
    local formatter = FORMATTERS[event.type]
    return formatter and formatter(event, event.name or "an unknown player") or nil
end
