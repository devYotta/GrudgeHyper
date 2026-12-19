-- GrudgeHyper UI/Tabs/VengeanceTab.lua
-- The Vengeance Hall tab: section navigation bar, the five sections, and the status line.
local _, ns = ...

local SECTIONS = {
    { id = "overview", label = "Overview", width = 120, icon = "INV_Misc_Book_09",
      tip = "Your rank, progress, debts, challenges and latest events at a glance." },
    { id = "debts", label = "Blood Debts", width = 130, icon = "INV_Misc_Note_01",
      tip = "Players who defeated you (recap-confirmed) and what you owe each other." },
    { id = "nemeses", label = "Hall of Nemeses", width = 150, icon = "INV_Sword_27",
      tip = "Your personal rival rankings and dossiers." },
    { id = "achievements", label = "Achievements", width = 136, icon = "INV_Jewelry_Ring_03",
      tip = "Local, cosmetic milestones and their epithets." },
    { id = "chronicle", label = "Chronicle", width = 118, icon = "INV_Misc_Book_11",
      tip = "The story of your rivalries, written from confirmed events only." },
}
local ACTIVE = {
    bg = { 0.30, 0.16, 0.045, 1 }, border = { 1.0, 0.72, 0.25, 1 },
    text = { 1.0, 0.86, 0.55 }, icon = { 1, 1, 1, 1 },
}
local IDLE = {
    bg = { 0.08, 0.045, 0.025, 0.96 }, border = { 0.48, 0.32, 0.14, 0.9 },
    text = { 0.78, 0.72, 0.62 }, icon = { 0.72, 0.66, 0.56, 0.9 },
}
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
        button:SetSize(section.width, 26)
        button:SetPoint("LEFT", bar, "LEFT", x, 0)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(18, 18)
        button.icon:SetPoint("LEFT", button, "LEFT", 7, 0)
        button.icon:SetTexture("Interface\\Icons\\" .. section.icon)
        button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        button.label = widgets.CreateText(button, "GameFontNormalSmall", "LEFT", button.icon, "RIGHT", 5, 0, section.width - 34)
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
        local bar = widgets.CreateInset(panel, 0, 0, 828, 34)
        local x = 8
        for _, section in ipairs(SECTIONS) do
            buttons[section.id] = CreateSectionButton(bar, section, x)
            x = x + section.width + 8
            local page = CreateFrame("Frame", nil, panel)
            page:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -42)
            page:SetSize(828, 424)
            pages[section.id] = page
            sections[section.id].Build(page)
        end
        local note = widgets.CreateText(bar, "GameFontDisableSmall", "RIGHT", bar, "RIGHT", -12, 0, 118)
        note:SetJustifyH("RIGHT")
        note:SetText("|cffc4a66aLocal progression|r")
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
            "Ruleset: %s | Rank: %s | %d VP | Active Blood Debts: %d | Local addon progression - not Blizzard honor, rewards or achievements.",
            servers.ActiveKey(), ns.VengeanceRules.RankFor(points).label, points, rivals.CountActiveDebts()))
    end
    nav.Refresh = tab.Refresh

    return tab
end
