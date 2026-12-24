-- GrudgeHyper UI/AssistText.lua
-- How a call for assistance reads, and which buttons belong to it. Shared by the window and the Guild Vendetta tab.
local _, ns = ...

local L = ns.L
local Theme, AssistCall, Icons = ns.Theme, ns.AssistCall, ns.Icons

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
        others > 0 and L(", and %s", ns.Util.CountOf(others, "other")) or "")
end

function AssistText.EnemyOf(call)
    return AssistText.Enemy({ name = call.enemy, class = call.class, level = call.level }, call.others or 0)
end

--- Where the caller died.
function AssistText.Death(call, now)
    local where = Theme.ZoneName(call.zone, call.position) .. (call.position and " (" .. AssistCall.Coordinates(call.position) .. ")" or "")
    return L("Died in %s, %s", where, Theme.Ago(now - call.at))
end

--- Where the enemy was seen last.
function AssistText.Sighting(call, now)
    if not call.sighting then return L("The enemy hasn't been seen since.") end
    return L("Enemy last seen near %s, %s by %s", AssistCall.Coordinates(call.sighting.position),
        Theme.Ago(now - call.sighting.at), call.sighting.by)
end

--- The best known place in a few words: where the enemy was seen last, or where the caller died.
function AssistText.Spot(call, now)
    if call.sighting then
        return L("Seen at %s, %s", AssistCall.Coordinates(call.sighting.position), Theme.Ago(now - call.sighting.at))
    end
    return string.format("%s%s, %s", Theme.ZoneName(call.zone, call.position), call.position and " (" .. AssistCall.Coordinates(call.position) .. ")" or "",
        Theme.Ago(now - call.at))
end

--- What matters for the user right now.
function AssistText.Status(assist, call)
    local role, helpers = assist.Role(call), assist.Helpers(call)
    if role == "helping" then
        local left = assist.JoinTimeLeft(call)
        return left and L("Join their group within |cffff9955%s|r.", AssistText.Timer(left)) or L("|cffa3e635You're ready to help.|r")
    end
    if #helpers == 0 then
        return role == "own" and L("Waiting for answers...") or L("Nobody is helping yet.")
    end
    local names = {}
    for i = 1, math.min(3, #helpers) do names[i] = helpers[i].name end
    local more = #helpers > 3 and L(" and %d more", #helpers - 3) or ""
    return L("Helping: %s%s", table.concat(names, ", "), more)
end

--- Up to two buttons: { label, icon, run, isWanted }. isWanted: the user should press it now.
function AssistText.Actions(assist, call)
    local role, actions = assist.Role(call), {}
    local function Add(label, icon, run, isWanted)
        actions[#actions + 1] = { label = label, icon = Icons.ACTIONS[icon], run = run, isWanted = isWanted }
    end
    if role == "open" then
        Add(L("I'm Coming"), "help", function() assist.Accept(call) end, true)
    elseif role == "helping" and assist.JoinTimeLeft(call) then
        Add(L("Ask to Join"), "join", function() assist.AskToJoin(call) end, true)
    elseif role == "own" then
        for _, helper in ipairs(assist.Helpers(call)) do
            if not helper.isGrouped then
                Add(L("Invite %s", ns.Util.Shorten(helper.name:match("^%S+"), 12)), "invite", function() assist.Invite(helper.name) end, true)
                break
            end
        end
    end
    if role == "helping" then Add(L("Stop Helping"), "decline", assist.Stop) end
    if role == "own" then Add(L("Cancel Call"), "decline", assist.Cancel) end
    return actions
end
