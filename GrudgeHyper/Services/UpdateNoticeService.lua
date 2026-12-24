-- GrudgeHyper Services/UpdateNoticeService.lua
-- Tells the user once per session that a newer version exists. Addons cannot look this up, so it comes from the
-- versions other players send along with their profile. One or two players alone are not believed.
local _, ns = ...

local L = ns.L
local Version = ns.Version
local REPORTERS = 3       -- different players who must have a newer version
local WAIT_SECONDS = 10   -- leaves time for more answers, and for the chat to settle after login
local MAX_REPORTS = 50

--- deps: identity, clock, bus, log
function ns.CreateUpdateNoticeService(deps)
    local identity, clock, bus, log = deps.identity, deps.clock, deps.bus, deps.log
    local own = Version.Read(ns.VERSION)
    local reports, count = {}, 0 -- canonical player name -> newer version
    local isWaiting, isDone = false, false

    -- The newest version that enough players have, or a newer one.
    local function Believed()
        local list = {}
        for _, version in pairs(reports) do list[#list + 1] = version end
        table.sort(list, Version.IsNewer)
        return list[REPORTERS]
    end

    bus.Subscribe(ns.Events.VERSION_HEARD, function(playerName, text)
        local version = not isDone and own and Version.Read(text)
        if not version or not Version.IsNewer(version, own) or not Version.IsPlausible(version, own) then return end
        local key = identity.Canonical(playerName)
        if not reports[key] then
            if count >= MAX_REPORTS then return end
            count = count + 1
        end
        reports[key] = version
        if count < REPORTERS or isWaiting then return end
        isWaiting = true
        clock.After(WAIT_SECONDS, function()
            isDone = true
            log.Print(L("Version %s is available. You have %s. You can update GrudgeHyper where you downloaded it.", Believed().text, ns.VERSION))
        end)
    end)

    return {}
end
