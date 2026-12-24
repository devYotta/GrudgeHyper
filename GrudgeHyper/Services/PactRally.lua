-- GrudgeHyper Services/PactRally.lua
-- Rallies among the members of a pact. They work like those of a guild (Services/AssistService.lua), but go to the pact
-- and give no points.
local _, ns = ...

local L = ns.L

--- deps: pactRepo, pactSync, pact, calendar, identity, units, worldMap, groupActions, environment, clock, bus, log
function ns.CreatePactRally(deps)
    local repo, sync, pact = deps.pactRepo, deps.pactSync, deps.pact
    return ns.CreateAssistService({
        guildSync = {
            HandleLive = sync.Handle,
            OnArrival = sync.OnArrival,
            Broadcast = sync.Broadcast,
            IsSharing = function() return repo.Pact() ~= nil end,
            Available = sync.OnlineCount,
        },
        guildRepo = {
            IsDemo = repo.IsDemo,
            Store = repo.Pact,
            GuildName = function() return repo.Pact() and repo.Pact().id end,
        },
        wanted = {
            ToggleDemo = function()
                if repo.IsDemo() then pact.ToggleDemo() end
                return pact.ToggleDemo()
            end,
        },
        terms = {
            rallied = L("You rallied your pact."), unheard = L("You rallied your pact, but no member with GrudgeHyper seems to be online."),
            heard = function(count) return L.Count(count, "%d member with GrudgeHyper can see it.", "%d members with GrudgeHyper can see it.") end,
            again = L("You can rally your pact again in %s."), tooLate = L("You can rally your pact during the 5 minutes after an enemy player killed you."),
            paused = L("Pact messages are paused right now."), command = "/ghyper pact rally",
            event = ns.Events.PACT_RALLY_CHANGED, resetOn = { ns.Events.PACT_CHANGED },
            pause = ns.AssistCall.PACT_PAUSE_SECONDS, label = L("|cffb880ffPact rally:|r "),
        },
        calendar = deps.calendar, identity = deps.identity, units = deps.units, worldMap = deps.worldMap,
        groupActions = deps.groupActions, environment = deps.environment, clock = deps.clock, bus = deps.bus, log = deps.log,
    })
end
