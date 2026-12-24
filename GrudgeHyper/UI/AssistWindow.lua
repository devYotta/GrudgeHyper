-- GrudgeHyper UI/AssistWindow.lua
-- The cards for rallies of the guild and the pact. They open by themselves when the user may call for help, for every
-- member on the same map who needs help, and while the user is calling or helping. One click hides a card.
local _, ns = ...

local L = ns.L
local AssistText, Icons = ns.AssistText, ns.Icons
local GOLD, RED, GREEN = { 0.96, 0.72, 0.26 }, { 0.94, 0.34, 0.24 }, { 0.52, 0.82, 0.30 }
local SHARED = L("They see who killed you and where.")

--- deps: notices, assist, pactRally, calendar, settings, bus
function ns.CreateAssistWindow(deps)
    local calendar, settings = deps.calendar, deps.settings
    local guild, pact = deps.assist, deps.pactRally
    local hidden = {} -- states the user closed: key -> true
    local window, notice = {}, nil

    -- After a death the user may be able to call the guild, the pact, or both.
    local function FromOffers(guildOffer, pactOffer)
        local offer, actions, hasBoth = guildOffer or pactOffer, {}, guildOffer ~= nil and pactOffer ~= nil
        if guildOffer then
            actions[1] = { label = hasBoth and L("Rally Guild") or L("Rally Now"), icon = Icons.ACTIONS.rallyGuild, run = guild.CallForHelp,
                isWanted = true, tip = L("Calls guildmates who use GrudgeHyper. %s", SHARED) }
        end
        if pactOffer then
            actions[#actions + 1] = { label = hasBoth and L("Rally Pact") or L("Rally Now"), icon = Icons.ACTIONS.rallyPact, run = pact.CallForHelp,
                isWanted = true, tip = L("Calls the members of your pact. %s", SHARED) }
        end
        local function Dismiss()
            if guildOffer then guild.DismissOffer() end
            if pactOffer then pact.DismissOffer() end
        end
        actions[#actions + 1] = { label = L("Hide"), run = Dismiss, tip = L("You don't need help this time.") }
        return {
            id = "offer", key = "offer", rgb = RED, icon = Icons.EVENTS.death, left = offer.left, actions = actions, isFirst = true, isSilent = true,
            title = hasBoth and L("Call for Help?") or guildOffer and L("Rally Your Guild?") or L("Rally Your Pact?"),
            line = AssistText.Enemy(offer.killer, offer.others), detail = L("Killed you just now."),
            closeLabel = L("Hide"), onClose = Dismiss,
        }
    end

    local function FromCall(assist, call)
        local role, now = assist.Role(call), calendar.Now()
        local key = role .. call.id
        local coming = #assist.Helpers(call)
        local title = role == "own" and L("Your Rally%s", coming > 0 and L(" (%d coming)", coming) or "") or role == "helping" and L("Helping %s", call.caller) or L("%s Needs Help", call.caller)
        local status = AssistText.Status(assist, call)
        -- Answers and the time to join come first, then where the enemy is.
        local needsStatus = role == "own" and (coming == 0 or not call.sighting) or role == "helping" and assist.JoinTimeLeft(call) ~= nil
        local actions = AssistText.Actions(assist, call)
        local function HideCard()
            hidden[key] = true
            window.Refresh()
        end
        actions[#actions + 1] = { label = L("Hide"), run = HideCard, tip = L("Only puts this away. You still find it on the Rally page.") }
        return {
            id = (assist == pact and "pact " or "guild ") .. call.id, key = key, rgb = role == "open" and RED or role == "helping" and GREEN or GOLD,
            icon = assist == pact and Icons.ACTIONS.rallyPact or Icons.ACTIONS.rallyGuild,
            title = title, line = AssistText.EnemyOf(call), detail = needsStatus and status or AssistText.Spot(call, now),
            left = call.endsAt - now, actions = actions, isUrgent = role == "open", isSilent = role ~= "open",
            tip = { title, L("Enemy: %s", AssistText.EnemyOf(call)), AssistText.Death(call, now), AssistText.Sighting(call, now), status },
            closeLabel = L("Hide"), onClose = HideCard,
        }
    end

    -- Everything the user has not hidden. New calls wait while the user is helping, because one can only help one member.
    local function States()
        local states, guildOffer, pactOffer = {}, guild.Offer(), pact.Offer()
        if settings.Get("assistWindow") ~= true then return states end
        local function Add(state) if not hidden[state.key] then states[#states + 1] = state end end
        if guildOffer or pactOffer then Add(FromOffers(guildOffer, pactOffer)) end
        for _, role in ipairs({ "own", "helping", "open" }) do
            for _, assist in ipairs({ guild, pact }) do
                for _, call in ipairs(assist.Calls()) do
                    if assist.Role(call) == role and (role ~= "open" or assist.IsOnSameMap(call) and not assist.Helping()) then Add(FromCall(assist, call)) end
                end
            end
        end
        return states
    end

    function window.Refresh() notice.Sync(States()) end

    notice = deps.notices.Create({
        group = "action", label = L("Rally"), frameName = "AssistFrame", sound = "rally", soundSetting = "rallySound", onTick = window.Refresh,
        Sample = function()
            return { rgb = RED, icon = Icons.ACTIONS.rallyGuild, title = L("%s Needs Help", "Mira Dawnfield"), left = 272,
                line = AssistText.Enemy({ name = "Skarn Bloodeye", class = "HUNTER", level = 60 }, 0), detail = L("Seen at %s, %s", "42.5, 61.0", ns.Theme.Ago(20)),
                actions = { { label = L("I'm Coming"), icon = Icons.ACTIONS.help, isWanted = true }, { label = L("Hide") } } }
        end,
    })

    local E = ns.Events
    deps.bus.SubscribeMany({ E.ASSIST_CHANGED, E.PACT_RALLY_CHANGED }, function(call, isNew)
        if isNew and not call then hidden.offer = nil end -- another death
        window.Refresh()
    end)
    deps.bus.Subscribe(E.WORLD_ENTERED, window.Refresh)
    deps.bus.Subscribe(E.SETTING_CHANGED, function(setting)
        if setting == "assistWindow" then window.Refresh() end
    end)

    return window
end
