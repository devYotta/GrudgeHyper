-- GrudgeHyper UI/GrudgePrompt.lua
-- After a death: asks whether the killer should go on the Grudge List. Only for a killer the death recap named, who is a
-- known enemy player and not on the list yet.
local _, ns = ...

local Theme, Icons = ns.Theme, ns.Icons
local RED = { 1.00, 0.36, 0.28 }
local SECONDS = 60          -- how long the question stays
local MAX_AGE_SECONDS = 180 -- attackers of older deaths can still become known, but nobody is asked about them

--- deps: notices, grudges, identity, settings, clock, bus, log
function ns.CreateGrudgePrompt(deps)
    local grudges, identity = deps.grudges, deps.identity
    local denied = {}       -- canonical name -> true, until the next login
    local askedDeath, asked -- ID of the last death with a question, and the killer it is about
    local prompt, notice = {}, nil

    local function IsListed(player) return grudges.Find(identity.DisplayKey(player), player.name, player.realm) ~= nil end
    local function Canonical(player) return identity.Canonical(identity.DisplayKey(player), player.name, player.realm) end
    local function Name(player) return identity.Display(identity.DisplayKey(player), player.name, player.realm) end

    local function Close()
        asked = nil
        notice.Hide()
    end

    -- answer(isYes) is called once, for a click on one of the two buttons.
    local function Content(key, player, spell, answer)
        local name = identity.Spaced(Name(player))
        return {
            key = key, rgb = RED, icon = Icons.RECAPS.grudge, seconds = SECONDS, title = "Add to Your Grudge List?",
            line = "|cffffc864" .. name .. "|r, " .. Theme.LevelAndClass(player.level, player.class),
            detail = spell and "Killed you with " .. spell or "Killed you",
            tip = { "Add to Your Grudge List?", name .. " isn't on your Grudge List yet.", "You can also add them later, in the Death Recaps." },
            actions = {
                { label = "Accept", icon = Icons.ACTIONS.accept, tip = "Puts " .. name .. " on your Grudge List.", run = function() answer(true) end },
                { label = "Deny", icon = Icons.ACTIONS.decline, tip = "You won't be asked about " .. name .. " again until you log in the next time.",
                    run = function() answer(false) end },
            },
            closeLabel = "Close", onClose = Close, onExpire = Close,
        }
    end

    local function OnDeath(death)
        if deps.settings.Get("grudgePrompt") ~= true or askedDeath == death.id
            or deps.clock.Now() - (tonumber(death.timestamp) or 0) > MAX_AGE_SECONDS then
            return
        end
        local killer, blow = ns.RecapSummary.Killer(death, identity)
        if not killer or denied[Canonical(killer)] or IsListed(killer) or not grudges.CanAdd(killer) then return end
        askedDeath, asked = death.id, killer
        notice.Show(Content(death.id, killer, blow.spellName, function(isYes)
            Close()
            if isYes then grudges.Add(killer, "") else denied[Canonical(killer)] = true end
        end))
    end

    local function Example(answer)
        return Content("example", { displayKey = "Skarn-Bloodeye", name = "Skarn", realm = "Bloodeye", class = "ROGUE", level = 60 }, "Ambush", answer)
    end

    --- Shows the question about a made-up killer. Nothing is saved.
    function prompt.RunDemo()
        notice.Show(Example(function(isYes)
            Close()
            deps.log.Print("This was an example. " .. (isYes and "The killer would be on your Grudge List now." or "You wouldn't be asked about them again."))
        end))
    end

    notice = deps.notices.Create({
        id = "killer", label = "Killer for the Grudge List", frameName = "KillerFrame", sound = "invitation", soundSetting = "popupSound",
        isCalm = true, Sample = function() return Example(Close) end,
    })

    local E = ns.Events
    deps.bus.SubscribeMany({ E.DEATH_RECORDED, E.DEATH_IDENTIFIED }, OnDeath)
    -- Listed in another way in the meantime.
    deps.bus.Subscribe(E.GRUDGE_CHANGED, function() if asked and IsListed(asked) then Close() end end)
    deps.bus.SubscribeMany({ E.LOGS_CLEARED, E.DATA_RESET, E.RULESET_CHANGED }, Close)

    return prompt
end
