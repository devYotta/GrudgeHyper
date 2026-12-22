-- GrudgeHyper UI/AssistWindow.lua
-- Small window for rallies of the guild and the pact. It opens by itself when the user may call for help, when a member on
-- the same map needs help, and while the user is calling or helping. One click hides it.
local _, ns = ...

local AssistText = ns.AssistText
local WIDTH, HEIGHT, MARGIN, BUTTONS = 400, 172, 16, 3
local REDRAW_SECONDS = 1

--- deps: widgets, assist, pactRally, calendar, settings, bus
function ns.CreateAssistWindow(deps)
    local widgets, calendar, settings = deps.widgets, deps.calendar, deps.settings
    local guild, pact = deps.assist, deps.pactRally
    local frame, title, timer, lines, buttons
    local hidden = {} -- states the user closed: key -> true
    local current     -- { key, title, left, lines, actions }
    local window = {}

    -- After a death the user may be able to call the guild, the pact, or both.
    local function FromOffers(guildOffer, pactOffer)
        local offer, actions, hasBoth = guildOffer or pactOffer, {}, guildOffer ~= nil and pactOffer ~= nil
        if guildOffer then actions[1] = { label = hasBoth and "Rally Guild" or "Rally Now", run = guild.CallForHelp } end
        if pactOffer then actions[#actions + 1] = { label = hasBoth and "Rally Pact" or "Rally Now", run = pact.CallForHelp } end
        actions[#actions + 1] = { label = "Not Now", run = function()
            if guildOffer then guild.DismissOffer() end
            if pactOffer then pact.DismissOffer() end
        end }
        return {
            key = "offer", title = hasBoth and "Call for Help?" or guildOffer and "Rally Your Guild?" or "Rally Your Pact?", left = offer.left,
            lines = { "Killed by " .. AssistText.Enemy(offer.killer, offer.others),
                (hasBoth and "Those you call" or guildOffer and "Guildmates with GrudgeHyper" or "Members of your pact") .. " will see who killed you and where." },
            actions = actions,
        }
    end

    local function FromCall(assist, call)
        local role, now = assist.Role(call), calendar.Now()
        local state = {
            key = role .. call.id, left = call.endsAt - now, actions = AssistText.Actions(assist, call),
            title = role == "own" and "Your Rally" or role == "helping" and "Helping " .. call.caller or call.caller .. " Needs Help",
            lines = { "Enemy: " .. AssistText.EnemyOf(call), call.sighting and AssistText.Sighting(call, now) or AssistText.Death(call, now),
                AssistText.Status(assist, call) },
        }
        if role == "open" then
            state.actions[#state.actions + 1] = { label = "Not Now", run = function()
                hidden[state.key] = true
                window.Refresh()
            end }
        end
        return state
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

    local function Build()
        frame = CreateFrame("Frame", ns.FRAME_PREFIX .. "AssistFrame", UIParent, "BackdropTemplate")
        frame:SetSize(WIDTH, HEIGHT)
        frame:SetPoint("TOP", UIParent, "TOP", 0, -140)
        frame:SetFrameStrata("HIGH")
        frame:SetClampedToScreen(true)
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4, bg = { 0.09, 0.065, 0.045, 0.96 }, border = { 0.78, 0.58, 0.22, 0.95 } })
        widgets.MakeDraggable(frame)
        frame:Hide()
        title = widgets.CreateText(frame, "GameFontNormalLarge", "TOPLEFT", frame, "TOPLEFT", MARGIN, -15, WIDTH - 110)
        timer = widgets.CreateText(frame, "GameFontHighlightSmall", "TOPRIGHT", frame, "TOPRIGHT", -36, -18, 50)
        timer:SetJustifyH("RIGHT")
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
        close:SetScript("OnClick", function()
            if current then hidden[current.key] = true end
            window.Refresh()
        end)
        lines, buttons = {}, {}
        for i = 1, 3 do
            lines[i] = widgets.CreateWrappedText(frame, i == 1 and "GameFontHighlight" or "GameFontHighlightSmall", MARGIN, -22 - i * 22,
                WIDTH - 2 * MARGIN)
            lines[i]:SetWordWrap(false)
        end
        for i = 1, BUTTONS do
            buttons[i] = widgets.CreateButton(frame, 116, "", function()
                local action = current and current.actions[i]
                if action then action.run() end
            end)
            buttons[i]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", MARGIN + (i - 1) * 126, 16)
        end
        local elapsed = 0
        frame:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= REDRAW_SECONDS then
                elapsed = 0
                window.Refresh()
            end
        end)
    end

    function window.Refresh()
        current = Pick()
        if not current then
            if frame then frame:Hide() end
            return
        end
        if not frame then Build() end
        title:SetText("|cfff0d394" .. current.title .. "|r")
        timer:SetText(AssistText.Timer(current.left))
        for i, line in ipairs(lines) do line:SetText(current.lines[i] or "") end
        for i, button in ipairs(buttons) do
            local action = current.actions[i]
            button:SetShown(action ~= nil)
            if action then button:SetText(action.label) end
        end
        frame:Show()
    end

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
