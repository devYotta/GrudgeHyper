-- GrudgeHyper UI/AssistText.lua
-- How a call for assistance reads, and which buttons belong to it. Shared by the window and the Guild Vendetta tab.
local _, ns = ...

local Theme, AssistCall = ns.Theme, ns.AssistCall

local AssistText = {}
ns.AssistText = AssistText

--- 272 -> "4:32"
function AssistText.Timer(seconds)
    seconds = math.max(0, math.floor(seconds))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

--- 5400 -> "1 hour 30 minutes", rounded up
function AssistText.Duration(seconds)
    local minutes = math.max(1, math.ceil(seconds / 60))
    local hours, rest = math.floor(minutes / 60), minutes % 60
    if hours == 0 then return ns.Util.CountOf(rest, "minute") end
    return ns.Util.CountOf(hours, "hour") .. (rest > 0 and " " .. ns.Util.CountOf(rest, "minute") or "")
end

--- "Skarn Bloodeye, Level 60 Hunter, and 1 other". enemy: { name, class, level }
function AssistText.Enemy(enemy, others)
    local class = enemy.class ~= "UNKNOWN" and enemy.class or nil
    return string.format("|cffffc864%s|r, %s%s", enemy.name, Theme.LevelAndClass(enemy.level > 0 and enemy.level or nil, class),
        others > 0 and ", and " .. ns.Util.CountOf(others, "other") or "")
end

function AssistText.EnemyOf(call)
    return AssistText.Enemy({ name = call.enemy, class = call.class, level = call.level }, call.others)
end

--- Where the caller died.
function AssistText.Death(call, now)
    local where = Theme.ZoneName(call.zone) .. (call.position and " (" .. AssistCall.Coordinates(call.position) .. ")" or "")
    return string.format("Died in %s, %s", where, Theme.Ago(now - call.at))
end

--- Where the enemy was seen last.
function AssistText.Sighting(call, now)
    if not call.sighting then return "The enemy hasn't been seen since." end
    return string.format("Enemy last seen near %s, %s by %s", AssistCall.Coordinates(call.sighting.position),
        Theme.Ago(now - call.sighting.at), call.sighting.by)
end

--- What matters for the user right now.
function AssistText.Status(assist, call)
    local role, helpers = assist.Role(call), assist.Helpers(call)
    if role == "helping" then
        local left = assist.JoinTimeLeft(call)
        return left and string.format("Join their group within |cffff9955%s|r.", AssistText.Timer(left)) or "|cffa3e635You're ready to help.|r"
    end
    if #helpers == 0 then
        return role == "own" and "Waiting for guildmates to answer..." or "Nobody is helping yet."
    end
    local names = {}
    for i = 1, math.min(3, #helpers) do names[i] = helpers[i].name end
    local more = #helpers > 3 and string.format(" and %d more", #helpers - 3) or ""
    return "Helping: " .. table.concat(names, ", ") .. more
end

--- Up to three buttons: { label, run }
function AssistText.Actions(assist, call)
    local role, actions = assist.Role(call), {}
    local function Add(label, run) actions[#actions + 1] = { label = label, run = run } end
    if role == "open" then
        Add("I'm Coming", function() assist.Accept(call) end)
    elseif role == "helping" and assist.JoinTimeLeft(call) then
        Add("Ask to Join", function() assist.AskToJoin(call) end)
    elseif role == "own" then
        for _, helper in ipairs(assist.Helpers(call)) do
            if not helper.isGrouped then
                Add("Invite " .. ns.Util.Truncate(helper.name:match("^%S+"), 12), function() assist.Invite(helper.name) end)
                break
            end
        end
    end
    if role ~= "own" and assist.Place(call) then
        Add("Set Marker", function() assist.SetMarker(call) end)
    end
    if role == "helping" then Add("Stop Helping", assist.Stop) end
    if role == "own" then Add("Cancel Call", assist.Cancel) end
    return actions
end
