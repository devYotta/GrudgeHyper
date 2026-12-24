-- GrudgeHyper UI/Tabs/HistoryTab.lua
-- "PvP History": the bar with its three pages. Encounters, Death Recaps and Kill Recaps are in files of their own.
local _, ns = ...

local L = ns.L
local Shared = ns.VengeanceUI

local PAGES = {
    { id = "encounters", label = L("Encounters"), tip = L("Enemies you've come across lately, and the grudges you saw last.") },
    { id = "deaths", label = L("Death Recaps"), tip = L("Who killed you, who helped, and who was lurking nearby.") },
    { id = "kills", label = L("Kill Recaps"), tip = L("How you won each fight, who helped you and who got in the way.") },
}
local BAR_WIDTH, BUTTON_WIDTH = 828, 142
local AGE_SECONDS = 30 -- how often the open page is renewed, for the ages and expired enemies

--- deps: widgets, dialogs, view, players, queries, grudges, rivals, wanted, pactTargets, journal, killRecaps, servers, identity, units,
---       layers, environment, settings, assistMapPins, log, clock, deathRecap
function ns.CreateHistoryTab(deps)
    local widgets, view = deps.widgets, deps.view
    local pages = { encounters = ns.CreateHistoryEncounters(deps), deaths = ns.CreateDeathRecaps(deps), kills = ns.CreateKillRecaps(deps) }
    local tab = { id = "history" }
    local panel, first, second, leaveExample
    local buttons = {}

    local function BuildBar()
        local bar = Shared.CreatePanel(widgets, panel, 0, 0, BAR_WIDTH, Shared.NAV_HEIGHT)
        for i, page in ipairs(PAGES) do
            local item = { label = page.label, tip = page.tip, icon = ns.Icons.HISTORY_PAGES[page.id] }
            local button = Shared.CreateNavButton(widgets, bar, BUTTON_WIDTH, item, function()
                view.historyPage = page.id
                tab.Refresh()
            end, function() return view.historyPage == page.id end)
            button:SetPoint("LEFT", bar, "LEFT", 8 + (i - 1) * (BUTTON_WIDTH + Shared.NAV_GAP), 0)
            buttons[page.id] = button
        end
        local width = BAR_WIDTH - #PAGES * (BUTTON_WIDTH + Shared.NAV_GAP) - 30
        first = widgets.CreateText(bar, "GameFontHighlightSmall", "RIGHT", bar, "RIGHT", -14, 8, width)
        second = widgets.CreateText(bar, "GameFontDisableSmall", "RIGHT", bar, "RIGHT", -14, -8, width)
        first:SetJustifyH("RIGHT")
        second:SetJustifyH("RIGHT")
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        BuildBar()
        local content = CreateFrame("Frame", nil, panel)
        content:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(Shared.NAV_HEIGHT + 8))
        content:SetSize(BAR_WIDTH, 410)
        for _, page in pairs(pages) do page.Build(content) end
        leaveExample = widgets.CreateButton(panel, 120, L("Close Example"), deps.killRecaps.ToggleDemo, 18)
        leaveExample:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
        local elapsed = 0
        panel:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= AGE_SECONDS then
                elapsed = 0
                tab.Refresh()
            end
        end)
        return panel
    end

    function tab.Refresh()
        local open = pages[view.historyPage]
        for id, page in pairs(pages) do
            Shared.StyleNavButton(widgets, buttons[id], page == open)
            page.SetShown(page == open)
        end
        open.Refresh()
        local line, detail = open.Summary()
        first:SetText(line)
        second:SetText(detail)
        leaveExample:SetShown(view.historyPage == "kills" and deps.killRecaps.IsDemo())
        panel.statusText:SetText(open.StatusLine())
    end

    return tab
end
