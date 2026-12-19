-- GrudgeHyper Domain/ChronicleText.lua
-- Deterministic sentences for stored ledger events. Only recorded facts are used; nothing is inferred.
local _, ns = ...

local Plural = ns.Util.Plural
local ChronicleText = {}
ns.ChronicleText = ChronicleText

local UNRESOLVED_TEXT = {
    none = "The recap named no confirmed player.",
    ambiguous = "Several players contributed; no single killer was attributed.",
    minor = "Players contributed, but not enough to attribute a single killer.",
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
    return string.format("Your record against them is now %d %s and %d %s.",
        kills, Plural(kills, "victory", "victories"), deaths, Plural(deaths, "defeat", "defeats"))
end

local FORMATTERS = {}

function FORMATTERS.HONORABLE_KILL(event, who)
    if event.revenge then
        local settled = tonumber(event.settled) or 1
        return string.format("You settled %s against %s%s. %s%s",
            settled > 1 and (settled .. " Blood Debts") or "a Blood Debt", who, Place(event), Record(event), Points(event.vp))
    elseif event.first then
        return string.format("Your first confirmed clash with %s%s ended in victory.%s", who, Place(event), Points(event.vp))
    end
    return string.format("You claimed an honorable kill on %s%s. %s%s", who, Place(event), Record(event), Points(event.vp))
end

function FORMATTERS.CONFIRMED_PVP_DEATH(event, who)
    if event.first then
        return string.format("Your first confirmed clash with %s took place%s and ended in defeat. A Blood Debt was recorded.%s",
            who, Place(event), Points(event.vp))
    end
    return string.format("%s defeated you%s (recap-confirmed). They have defeated you %d times. A Blood Debt was recorded.%s",
        who, Place(event), tonumber(event.deaths) or 1, Points(event.vp))
end

function FORMATTERS.BLOOD_DEBT_PARDONED(event, who)
    local count = tonumber(event.count) or 1
    if count > 1 then
        return string.format("You pardoned %d outstanding Blood Debts against %s.", count, who)
    end
    return string.format("You pardoned your outstanding Blood Debt against %s.", who)
end

function FORMATTERS.ACHIEVEMENT_UNLOCKED(event)
    return "Achievement unlocked: " .. tostring(event.name or event.ach or "?") .. "."
end

function FORMATTERS.RANK_REACHED(event)
    return "You reached the rank of " .. tostring(event.name or event.rank or "?") .. "."
end

function FORMATTERS.UNRESOLVED_DEATH(event)
    return string.format("You fell%s. %s", Place(event), UNRESOLVED_TEXT[event.reason] or UNRESOLVED_TEXT.none)
end

--- Sentence for one event, or nil for data-only events (BLOOD_DEBT_CREATED / BLOOD_DEBT_SETTLED).
function ChronicleText.Format(event)
    local formatter = FORMATTERS[event.type]
    return formatter and formatter(event, event.name or "an unknown rival") or nil
end
