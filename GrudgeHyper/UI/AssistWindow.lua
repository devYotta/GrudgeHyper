-- GrudgeHyper UI/AssistWindow.lua
-- The card for rallies of the guild and the pact. It opens by itself when the user may call for help, when a member on
-- the same map needs help, and while the user is calling or helping. One click hides it.
local _, ns = ...

local AssistText, Icons = ns.AssistText, ns.Icons
local GOLD, RED, GREEN = { 0.96, 0.72, 0.26 }, { 0.94, 0.34, 0.24 }, { 0.52, 0.82, 0.30 }
local SHARED = "They see who killed you and where."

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
            actions[1] = { label = hasBoth and "Rally Guild" or "Rally Now", icon = Icons.ACTIONS.rallyGuild, run = guild.CallForHelp,
                tip = "Calls guildmates who use GrudgeHyper. " .. SHARED }
        end
        if pactOffer then
            actions[#actions + 1] = { label = hasBoth and "Rally Pact" or "Rally Now", icon = Icons.ACTIONS.rallyPact, run = pact.CallForHelp,
                tip = "Calls the members of your pact. " .. SHARED }
        end
        return {
            key = "offer", rgb = RED, icon = Icons.EVENTS.death, left = offer.left, actions = actions, isSilent = true,
            title = hasBoth and "Call for Help?" or guildOffer and "Rally Your Guild?" or "Rally Your Pact?",
            line = AssistText.Enemy(offer.killer, offer.others), detail = "Killed you just now.",
            closeLabel = "Not Now", onClose = function()
                if guildOffer then guild.DismissOffer() end
                if pactOffer then pact.DismissOffer() end
            end,
        }
    end

    local function FromCall(assist, call)
        local role, now = assist.Role(call), calendar.Now()
        local key = role .. call.id
        local coming = #assist.Helpers(call)
        local title = role == "own" and "Your Rally" .. (coming > 0 and string.format(" (%d coming)", coming) or "") or role == "helping" and "Helping " .. call.caller or call.caller .. " Needs Help"
        local status = AssistText.Status(assist, call)
        -- Answers and the time to join come first, then where the enemy is.
        local needsStatus = role == "own" and (coming == 0 or not call.sighting) or role == "helping" and assist.JoinTimeLeft(call) ~= nil
        return {
            key = key, rgb = role == "open" and RED or role == "helping" and GREEN or GOLD,
            icon = assist == pact and Icons.ACTIONS.rallyPact or Icons.ACTIONS.rallyGuild,
            title = title, line = AssistText.EnemyOf(call), detail = needsStatus and status or AssistText.Spot(call, now),
            left = call.endsAt - now, actions = AssistText.Actions(assist, call), isUrgent = role == "open", isSilent = role ~= "open",
            tip = { title, "Enemy: " .. AssistText.EnemyOf(call), AssistText.Death(call, now), AssistText.Sighting(call, now), status },
            closeLabel = role == "open" and "Not Now" or "Hide", onClose = function()
                hidden[key] = true
                window.Refresh()
            end,
        }
    end

    -- The most important state that the user has not closed, or nil.
    local function Pick()
        if settings.Get("assistWindow") ~= true then return nil end
        local states, guildOffer, pactOffer = {}, guild.Offer(), pact.Offer()
        if guildOffer or pactOffer then states[1] = FromOffers(guildOffer, pactOffer) end
        for _, role in ipairs({ "own", "helping", "open" }) do
            for _, assist in ipairs({ guild, pact }) do
                for _, call in ipairs(assist.Calls()) do
                    if assist.Role(call) == role and (role ~= "open" or assist.IsOnSameMap(call)) then states[#states + 1] = FromCall(assist, call) end
                end
            end
        end
        for _, state in ipairs(states) do
            if not hidden[state.key] then return state end
        end
        return nil
    end

    function window.Refresh()
        local state = Pick()
        if state then notice.Show(state) else notice.Hide() end
    end

    notice = deps.notices.Create({
        id = "rally", label = "Rally", frameName = "AssistFrame", sound = "rally", soundSetting = "rallySound", onTick = window.Refresh,
        Sample = function()
            return { rgb = RED, icon = Icons.ACTIONS.rallyGuild, title = "Mira Dawnfield Needs Help", left = 272,
                line = AssistText.Enemy({ name = "Skarn Bloodeye", class = "HUNTER", level = 60 }, 0), detail = "Seen at 42.5, 61.0, 20s ago",
                actions = { { label = "I'm Coming", icon = Icons.ACTIONS.help } } }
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
