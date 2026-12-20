-- GrudgeHyper UI/Tabs/VengeanceTab.lua
-- The Vengeance Hall tab: section navigation bar, the five sections, and the status line.
local _, ns = ...

local Shared = ns.VengeanceUI

local SECTIONS = {
    { id = "overview", label = "Overview",
      tip = "Where you stand right now." },
    { id = "debts", label = "Blood Debts",
      tip = "Players who killed you and still have it coming." },
    { id = "nemeses", label = "Hall of Nemeses",
      tip = "Your worst enemies, ranked." },
    { id = "achievements", label = "Achievements",
      tip = "What you've pulled off so far, and what's left." },
    { id = "chronicle", label = "Chronicle",
      tip = "The story of your feuds, written as it happens." },
}
local ACTIVE = {
    bg = { 0.30, 0.16, 0.045, 1 }, border = { 1.0, 0.72, 0.25, 1 },
    text = { 1.0, 0.86, 0.55 }, icon = { 1, 1, 1, 1 },
}
local IDLE = {
    bg = { 0.08, 0.045, 0.025, 0.96 }, border = { 0.48, 0.32, 0.14, 0.9 },
    text = { 0.78, 0.72, 0.62 }, icon = { 0.72, 0.66, 0.56, 0.9 },
}
local BUTTON_WIDTH, BUTTON_HEIGHT, BUTTON_GAP = 156, 38, 8
local HOVER_BORDER = { 0.95, 0.70, 0.28, 1 }

--- deps: widgets, dialogs, view, vengeance, progress, rivals, settings, servers, identity
function ns.CreateVengeanceTab(deps)
    local widgets, view, vengeance, progress = deps.widgets, deps.view, deps.vengeance, deps.progress
    local rivals, servers = deps.rivals, deps.servers
    local tab = { id = "vengeance" }
    local panel
    local buttons, pages = {}, {}

    -- What the sections may ask of the tab; completed below.
    local nav = {}
    local sections = {
        overview = ns.CreateVengeanceOverview(deps, nav),
        debts = ns.CreateVengeanceRivals("debts", deps, nav),
        nemeses = ns.CreateVengeanceRivals("nemeses", deps, nav),
        achievements = ns.CreateVengeanceAchievements(deps),
        chronicle = ns.CreateVengeanceChronicle(deps),
    }

    local function ApplySection()
        for id, page in pairs(pages) do
            local isActive = id == view.vengeanceSection
            local button, style = buttons[id], isActive and ACTIVE or IDLE
            page:SetShown(isActive)
            widgets.ApplyBackdrop(button, { edge = 10, bg = style.bg, border = style.border })
            button.label:SetTextColor(unpack(style.text))
            button.icon:SetVertexColor(unpack(style.icon))
            if button.activeArt then button.activeArt:SetShown(isActive) end
            if button.idleArt then button.idleArt:SetShown(not isActive) end
        end
    end

    function nav.ShowSection(id)
        view.vengeanceSection = id
        ApplySection()
        tab.Refresh()
    end

    function nav.SelectDebt(rivalKey)
        sections.debts.Select(rivalKey)
        nav.ShowSection("debts")
    end

    local function CreateSectionButton(bar, section, x)
        local button = CreateFrame("Button", nil, bar, "BackdropTemplate")
        button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
        button.idleArt = Shared.AddArt(button, ns.Assets.VH_NAV_IDLE)
        button.activeArt = Shared.AddArt(button, ns.Assets.VH_NAV_ACTIVE)
        button:SetPoint("LEFT", bar, "LEFT", x, 0)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(24, 24)
        button.icon:SetPoint("LEFT", button, "LEFT", 9, 0)
        ns.Icons.Apply(button.icon, ns.Icons.SECTIONS[section.id])
        button.label = widgets.CreateText(button, "GameFontNormal", "LEFT", button.icon, "RIGHT", 7, 0, BUTTON_WIDTH - 46)
        button.label:SetText(section.label)
        button:SetScript("OnClick", function() nav.ShowSection(section.id) end)
        widgets.AddTooltip(button, "ANCHOR_TOP", function(self, tooltip)
            widgets.SetBorderColor(self, HOVER_BORDER)
            tooltip:SetText(section.label, 1, 0.82, 0.38)
            tooltip:AddLine(section.tip, 0.85, 0.82, 0.75, true)
        end, function(self)
            widgets.SetBorderColor(self, (view.vengeanceSection == section.id and ACTIVE or IDLE).border)
        end)
        return button
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        local bar = Shared.CreatePanel(widgets, panel, 0, 0, 828, 48)
        local x = 8
        for _, section in ipairs(SECTIONS) do
            buttons[section.id] = CreateSectionButton(bar, section, x)
            x = x + BUTTON_WIDTH + BUTTON_GAP
            local page = CreateFrame("Frame", nil, panel)
            page:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -56)
            page:SetSize(828, 410)
            pages[section.id] = page
            sections[section.id].Build(page)
        end
        ApplySection()
        return panel
    end

    function tab.Refresh()
        local state = vengeance.State()
        if not state then
            return
        end
        progress.EnsurePeriods(state)
        sections[view.vengeanceSection].Refresh(state)
        local points = state.profile.points
        panel.statusText:SetText(string.format(
            "Ruleset: %s  |  Rank: %s, %d VP  |  Open Blood Debts: %d  |  Ranks and points only exist in GrudgeHyper.",
            servers.ActiveKey(), ns.VengeanceRules.RankFor(points).label, points, rivals.CountActiveDebts()))
    end
    nav.Refresh = tab.Refresh

    return tab
end
