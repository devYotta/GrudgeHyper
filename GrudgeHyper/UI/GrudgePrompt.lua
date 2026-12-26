-- GrudgeHyper UI/GrudgePrompt.lua
-- After a death: asks whether the killer should go on the Grudge List, with a card for each killer. Only for a killer the death recap named, who is a
-- known enemy player and not on the list yet.
local _, ns = ...

local L = ns.L
local Theme, Icons = ns.Theme, ns.Icons
local RED = { 1.00, 0.36, 0.28 }
local SECONDS = 60          -- how long the question stays
local MAX_AGE_SECONDS = 180 -- attackers of older deaths can still become known, but nobody is asked about them

--- deps: notices, grudges, identity, settings, clock, bus, log
function ns.CreateGrudgePrompt(deps)
    local grudges, identity = deps.grudges, deps.identity
    local denied = {}       -- canonical name -> true, until the next login
    local askedDeaths = {}  -- death ID -> true
    local asked = {}        -- canonical name -> the killer of an open question
    local prompt, notice = {}, nil

    local function IsListed(player) return grudges.Find(identity.DisplayKey(player), player.name, player.realm) ~= nil end
    local function Canonical(player) return identity.Canonical(identity.DisplayKey(player), player.name, player.realm) end
    local function Name(player) return identity.Display(identity.DisplayKey(player), player.name, player.realm) end

    local function Close(id)
        asked[id] = nil
        notice.Hide(id)
    end

    local function CloseAll()
        asked = {}
        notice.Hide()
    end

    -- answer(isYes) is called once, for a click on one of the two buttons.
    local function Content(id, key, player, spell, answer)
        local function Dismiss() Close(id) end
        local name = identity.Spaced(Name(player))
        return {
            id = id, key = key, rgb = RED, icon = Icons.RECAPS.grudge, seconds = SECONDS, title = L("Add to Your Grudge List?"),
            line = "|cffffc864" .. name .. "|r, " .. Theme.LevelAndClass(player.level, player.class),
            detail = spell and L("Killed you with %s", spell) or L("Killed you"),
            tip = { L("Add to Your Grudge List?"), L("%s isn't on your Grudge List yet.", name), L("You can also add them later, in the Death Recaps.") },
            actions = {
                { label = L("Accept"), icon = Icons.ACTIONS.accept, isWanted = true, tip = L("Puts %s on your Grudge List.", name), run = function() answer(true) end },
                { label = L("Deny"), icon = Icons.ACTIONS.decline, tip = L("You won't be asked about %s again until you log in the next time.", name),
                    run = function() answer(false) end },
            },
            closeLabel = L("Close"), onClose = Dismiss, onExpire = Dismiss,
        }
    end

    local function OnDeath(death)
        if deps.settings.Get("grudgePrompt") ~= true or askedDeaths[death.id]
            or deps.clock.Now() - (tonumber(death.timestamp) or 0) > MAX_AGE_SECONDS then
            return
        end
        local killer, blow = ns.RecapSummary.Killer(death, identity)
        local id = killer and Canonical(killer)
        local reason = not killer and "the recap names no killer" or denied[id] and "the user said no before" or IsListed(killer) and "already on the Grudge List"
            or not grudges.CanAdd(killer) and "cannot be added" or nil
        if reason then return deps.log.Trace("question about the killer: not asked, %s", reason) end
        askedDeaths[death.id], asked[id] = true, killer
        notice.Show(Content(id, death.id, killer, blow.spellName, function(isYes)
            Close(id)
            if isYes then grudges.Add(killer, "") else denied[id] = true end
        end))
    end

    notice = deps.notices.Create({
        group = "action", label = L("Killer for the Grudge List"), frameName = "KillerFrame", sound = "invitation", soundSetting = "popupSound",
        isCalm = true, Sample = function()
            return Content("example", "example", { displayKey = "Skarn-Bloodeye", name = "Skarn", realm = "Bloodeye", class = "ROGUE", level = 60 }, "Ambush")
        end,
    })

    local E = ns.Events
    deps.bus.SubscribeMany({ E.DEATH_RECORDED, E.DEATH_IDENTIFIED }, OnDeath)
    -- Listed in another way in the meantime.
    deps.bus.Subscribe(E.GRUDGE_CHANGED, function()
        for id, killer in pairs(asked) do
            if IsListed(killer) then Close(id) end
        end
    end)
    deps.bus.SubscribeMany({ E.LOGS_CLEARED, E.DATA_RESET, E.RULESET_CHANGED }, CloseAll)

    return prompt
end
