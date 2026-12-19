-- GrudgeHyper Domain/KillRules.lua
-- Reading a victim's name out of Blizzard's own localized kill messages, and deciding when two
-- signals describe the same kill. Pure: text and tables in, values out.
local _, ns = ...

local KillRules = { DUPLICATE_WINDOW_SECONDS = 3 }
ns.KillRules = KillRules

-- Enemies whose level shows as a skull are at least this many levels higher.
KillRules.SKULL_LEVEL_GAP = 10

--- Matches `message` against a client format string ("%s dies, honorable kill Rank: %s (%d ...)") and
--- returns the text of its FIRST argument. Locales that reorder arguments ("%2$s ... %1$s") work too.
function KillRules.MatchFirstArgument(message, template)
    if type(message) ~= "string" or type(template) ~= "string" or template == "" then
        return nil
    end
    local pattern, captures = "^", {}
    local position, nextArgument = 1, 1
    while true do
        local first, last, index, kind = template:find("%%(%d*)%$?([sd])", position)
        local literal = template:sub(position, first and first - 1 or nil)
        pattern = pattern .. literal:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        if not first then
            break
        end
        if kind == "s" then
            pattern = pattern .. "(.+)"
            captures[#captures + 1] = tonumber(index) or nextArgument
        else
            pattern = pattern .. "%d+"
        end
        nextArgument = nextArgument + 1
        position = last + 1
    end
    local ok, results = pcall(function() return { message:match(pattern .. "$") } end)
    if ok then
        for i, argument in ipairs(captures) do
            if argument == 1 then
                return results[i]
            end
        end
    end
    return nil
end

--- Victim named by an honor-gain line. Falls back to the English wording.
function KillRules.HonorVictim(message, template)
    if type(message) ~= "string" then
        return nil
    end
    return KillRules.MatchFirstArgument(message, template)
        or message:match("^([^%s,]+)%s+dies")
        or message:match("honorable kill on ([^%.!]+)")
        or message:match("^(.-)%s+dies,%s+honorable kill")
end

--- Victim named by "You have slain X!" (your own killing blow; may be an NPC).
function KillRules.SlainVictim(message, template)
    if type(message) ~= "string" then
        return nil
    end
    return KillRules.MatchFirstArgument(message, template) or message:match("^You have slain (.+)!$")
end

--- One kill can be reported by up to four signals in any order. Returns the stored kill that already
--- covers this victim, or nil. Two different GUIDs are always two different players; otherwise the
--- same GUID or a (loosely) equal name inside the window is the same kill.
function KillRules.FindDuplicate(kills, victimCanonical, victimGuid, now, identity)
    for i = #kills, 1, -1 do
        local previous = kills[i]
        if type(previous) == "table" then
            local age = now - (tonumber(previous.timestamp) or 0)
            if age > KillRules.DUPLICATE_WINDOW_SECONDS then
                return nil -- records are chronological: everything before this one is older still
            end
            if age >= 0 then
                if victimGuid and previous.victimGuid then
                    if previous.victimGuid == victimGuid then return previous end
                elseif identity.LooselySame(identity.Canonical(previous.victim), victimCanonical) then
                    return previous
                end
            end
        end
    end
    return nil
end
