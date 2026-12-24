-- GrudgeHyper UI/Tabs/VengeanceTab.lua
-- The Vengeance Hall tab: section navigation bar, the five sections, and the status line.
local _, ns = ...

local L = ns.L
local Shared = ns.VengeanceUI

local SECTIONS = {
    { id = "overview", label = L("Overview"),
      tip = L("Where you stand right now.") },
    { id = "debts", label = L("Blood Debts"),
      tip = L("Players who killed you and still have it coming.") },
    { id = "nemeses", label = L("Hall of Nemeses"),
      tip = L("Your worst enemies, ranked.") },
    { id = "achievements", label = L("Achievements"),
      tip = L("What you've pulled off so far, and what's left.") },
    { id = "chronicle", label = L("Chronicle"),
      tip = L("The story of your feuds, written as it happens.") },
}
local BUTTON_WIDTH = 156

--- deps: widgets, dialogs, view, vengeance, progress, rivals, settings, servers, identity, grudges, wanted, nominations, pactTargets,
--- pactNaming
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
            page:SetShown(isActive)
            Shared.StyleNavButton(widgets, buttons[id], isActive)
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
        local item = { label = section.label, tip = section.tip, icon = ns.Icons.SECTIONS[section.id] }
        local button = Shared.CreateNavButton(widgets, bar, BUTTON_WIDTH, item, function() nav.ShowSection(section.id) end,
            function() return view.vengeanceSection == section.id end)
        button:SetPoint("LEFT", bar, "LEFT", x, 0)
        return button
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        local bar = Shared.CreatePanel(widgets, panel, 0, 0, 828, Shared.NAV_HEIGHT)
        local x = 8
        for _, section in ipairs(SECTIONS) do
            buttons[section.id] = CreateSectionButton(bar, section, x)
            x = x + BUTTON_WIDTH + Shared.NAV_GAP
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
        panel.statusText:SetText(L(
            "Ruleset: %s  |  Rank: %s, %d VP  |  Open Blood Debts: %d  |  Ranks and points only exist in GrudgeHyper.",
            servers.ActiveKey(), ns.VengeanceRules.RankFor(points).label, points, rivals.CountActiveDebts()))
    end
    nav.Refresh = tab.Refresh

    return tab
end
