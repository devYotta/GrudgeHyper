-- GrudgeHyper UI/RewardWindow.lua
-- Tells a winner about their reward and asks whether they were paid. It comes back every 3 days until they were.
local _, ns = ...

local Theme = ns.Theme
local WIDTH, HEIGHT, MARGIN = 400, 150, 16
local LOGIN_DELAY = 10

--- deps: widgets, rewards, clock, bus
function ns.CreateRewardWindow(deps)
    local widgets, rewards, clock, bus = deps.widgets, deps.rewards, deps.clock, deps.bus
    local frame, body, question
    local window = {}

    local function Build()
        frame = CreateFrame("Frame", ns.FRAME_PREFIX .. "RewardFrame", UIParent, "BackdropTemplate")
        frame:SetSize(WIDTH, HEIGHT)
        frame:SetPoint("TOP", UIParent, "TOP", 0, -330)
        frame:SetFrameStrata("HIGH")
        frame:SetClampedToScreen(true)
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4, bg = { 0.09, 0.065, 0.045, 0.96 }, border = { 0.78, 0.58, 0.22, 0.95 } })
        widgets.MakeDraggable(frame)
        widgets.CreateText(frame, "GameFontNormalLarge", "TOPLEFT", frame, "TOPLEFT", MARGIN, -15, WIDTH - 60)
            :SetText("|cfff0d394Guild Reward|r")
        body = widgets.CreateWrappedText(frame, "GameFontHighlight", MARGIN, -44, WIDTH - 2 * MARGIN)
        local function Choose(isPaid)
            return function()
                frame:Hide()
                if isPaid == nil then rewards.Postpone(question) else rewards.Answer(question, isPaid) end
            end
        end
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
        close:SetScript("OnClick", Choose(nil))
        local yes = widgets.CreateButton(frame, 150, "Yes, I Was Paid", Choose(true))
        yes:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", MARGIN, 16)
        widgets.CreateButton(frame, 110, "Not Yet", Choose(false)):SetPoint("LEFT", yes, "RIGHT", 10, 0)
    end

    function window.Refresh()
        question = rewards.QuestionDue()
        if not question then
            if frame then frame:Hide() end
            return
        end
        if not frame then Build() end
        body:SetText(string.format("You finished %s in %s and won |cffffc864%dg|r.\nYour guild master pays this reward. Have you been paid?",
            Theme.Ordinal(question.place), Theme.MonthName(question.month), question.gold))
        frame:Show()
    end

    bus.Subscribe(ns.Events.GUILD_DATA_CHANGED, window.Refresh)
    bus.Subscribe(ns.Events.WORLD_ENTERED, function() clock.After(LOGIN_DELAY, window.Refresh) end)
    bus.Subscribe(ns.Events.SETTING_CHANGED, function(setting)
        if setting == "shareGuild" then window.Refresh() end
    end)

    return window
end
