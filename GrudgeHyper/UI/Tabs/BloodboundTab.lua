-- GrudgeHyper UI/Tabs/BloodboundTab.lua
-- "Bloodbound": help beyond the guild. Kindred are players nearby; a Pact is a sworn group with pages of its own.
local _, ns = ...

local Shared = ns.VengeanceUI

local PAGES = {
    { id = "overview", label = "Overview", tip = "Kindred and your pact at a glance." },
    { id = "kindred", label = "Kindred", tip = "Players near you who warn each other about killers." },
    { id = "pact", label = "Pact", tip = "A sworn group of 3 to 15 players, across guilds." },
}
-- Buttons on the right of the same bar, while the pact is open.
local PACT_PAGES = {
    { id = "targets", label = "Targets", tip = "The enemies your pact hunts, and your five slots." },
    { id = "members", label = "Members", tip = "Who belongs to your pact. Leaders invite and remove players here." },
    { id = "rally", label = "Rally", tip = "Members who were killed and want the killer dead." },
}
local BAR_WIDTH, BUTTON_WIDTH, SUB_WIDTH = 828, 134, 114
local RALLY = {
    viewKey = "pactCall", scroll = "PactCallScroll", callLabel = "Rally Your Pact", whom = "your pact",
    windowText = "Open a window after you were killed, and when a member on your map needs help",
    lines = { "When an enemy player kills you, you can rally your pact.", "Members see who killed you and where, and can join your group.",
        "Rallies of a pact give no guild points." },
}

--- deps: widgets, dialogs, view, kindred, pact, pactTargets, pactNaming, pactRally, bloodboundSummary, pactRallies, pactRecord, pactInvite, groupActions,
---       profilePanel, assistMapPins, clock, calendar, settings, log
function ns.CreateBloodboundTab(deps)
    local widgets, view, pact, rally = deps.widgets, deps.view, deps.pact, deps.pactRally
    local kindredPage, startPage = ns.CreateBloodboundKindred(deps), ns.CreatePactStart(deps)
    local pactPages = {
        targets = ns.CreatePactTargets(deps), members = ns.CreatePactMembers(deps),
        rally = ns.CreateGuildAssistance({ widgets = widgets, assist = rally, rallyHistory = deps.pactRallies, calendar = deps.calendar, settings = deps.settings, view = view }, RALLY),
    }
    local tab = { id = "bloodbound" }
    local overview = ns.CreateBloodboundOverview(deps, {
        ShowPage = function(pageId)
            view.bloodboundPage = pageId == "kindred" and "kindred" or "pact"
            if pactPages[pageId] then view.pactPage = pageId end
            tab.Refresh()
        end,
    })
    local panel, content, leaveExample
    local buttons, subButtons, divider = {}, {}, nil

    local function BuildBar()
        local bar = Shared.CreatePanel(widgets, panel, 0, 0, BAR_WIDTH, Shared.NAV_HEIGHT)
        for i, page in ipairs(PAGES) do
            local item = { label = page.label, tip = page.tip, icon = ns.Icons.BLOODBOUND_PAGES[page.id] }
            buttons[page.id] = Shared.CreateNavButton(widgets, bar, BUTTON_WIDTH, item, function()
                view.bloodboundPage = page.id
                tab.Refresh()
            end, function() return view.bloodboundPage == page.id end)
            buttons[page.id]:SetPoint("LEFT", bar, "LEFT", 8 + (i - 1) * (BUTTON_WIDTH + Shared.NAV_GAP), 0)
        end
        for i, page in ipairs(PACT_PAGES) do
            local item = { label = page.label, tip = page.tip, icon = ns.Icons.PACT_PAGES[page.id] }
            subButtons[page.id] = Shared.CreateSubButton(widgets, bar, SUB_WIDTH, item, function()
                view.pactPage = page.id
                tab.Refresh()
            end)
            subButtons[page.id]:SetPoint("RIGHT", bar, "RIGHT", -10 - (#PACT_PAGES - i) * (SUB_WIDTH + Shared.SUB_GAP), 0)
        end
        divider = bar:CreateTexture(nil, "ARTWORK")
        divider:SetSize(1, 26)
        divider:SetPoint("RIGHT", subButtons[PACT_PAGES[1].id], "LEFT", -14, 0)
        divider:SetColorTexture(0.76, 0.58, 0.24, 0.55)
    end

    -- While the user looks at rallies or at a pact being founded, the timers run.
    local function BuildTicker()
        local ticker, elapsed = CreateFrame("Frame", nil, content), 0
        ticker:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed < 1 or view.bloodboundPage ~= "pact" then return end
            elapsed = 0
            if not pact.Has() then startPage.Refresh() elseif view.pactPage == "rally" then pactPages.rally.Refresh() end
        end)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        BuildBar()
        content = CreateFrame("Frame", nil, panel)
        content:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(Shared.NAV_HEIGHT + 8))
        content:SetSize(BAR_WIDTH, 410)
        overview.Build(content)
        kindredPage.Build(content)
        startPage.Build(content)
        for _, page in pairs(pactPages) do page.Build(content) end
        BuildTicker()
        leaveExample = widgets.CreateButton(panel, 120, "Close Example", function() pact.ToggleDemo() end, 18)
        leaveExample:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
        return panel
    end

    function tab.Refresh()
        local isPact, hasPact = view.bloodboundPage == "pact", pact.Has()
        local isKindred, isOverview = view.bloodboundPage == "kindred", view.bloodboundPage == "overview"
        for id, button in pairs(buttons) do Shared.StyleNavButton(widgets, button, id == view.bloodboundPage) end
        overview.SetShown(isOverview)
        kindredPage.SetShown(isKindred)
        startPage.SetShown(isPact and not hasPact)
        if isOverview then overview.Refresh() elseif isKindred then kindredPage.Refresh() elseif not hasPact then startPage.Refresh() end
        divider:SetShown(isPact and hasPact)
        for _, page in ipairs(PACT_PAGES) do
            local isShown = isPact and hasPact and view.pactPage == page.id
            subButtons[page.id]:SetShown(isPact and hasPact)
            Shared.StyleSubButton(subButtons[page.id], view.pactPage == page.id)
            pactPages[page.id].SetShown(isShown)
            if isShown then pactPages[page.id].Refresh() end
        end
        local calls = hasPact and #rally.Calls() or 0
        Shared.SetNavCount(widgets, subButtons.rally, "Rally", calls)
        Shared.SetNavCount(widgets, buttons.pact, "Pact", not isPact and calls or 0)
        leaveExample:SetShown(isPact and pact.IsDemo())
        panel.statusText:SetText(isOverview and overview.StatusLine() or isKindred and kindredPage.StatusLine() or pact.IsDemo() and "This is an example. Nothing here is saved or sent."
            or hasPact and "Only members of your pact can see this." or "You can be in one pact at a time.")
    end

    return tab
end
