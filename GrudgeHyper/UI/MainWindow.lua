-- GrudgeHyper UI/MainWindow.lua
-- The grimoire window: frame, title bar, opacity slider and bookmark tabs. Built on first open.
local _, ns = ...

local Theme = ns.Theme

-- Top to bottom. Titles appear as tooltips only.
local BOOKMARKS = {
    { id = "vengeance", title = "Vengeance Hall", icon = "INV_Misc_Bone_HumanSkull_01",
      desc = "Blood Debts, revenge ranks, nemeses, achievements, and your PvP chronicle" },
    { id = "encounters", title = "PvP History", icon = "icon_scenarios",
      desc = "Inspected players, verified PvP kills, and combat sessions" },
    { id = "deaths", title = "Death Recaps", icon = "inv_faction_zandalariempire_round",
      desc = "Death chronicles and deduplicated player candidate review" },
    { id = "grudge", title = "Grudge List", icon = "ability_warrior_revenge",
      desc = "Tracked players, grudge notes, titles, and filters" },
    { id = "config", title = "Grimoire Config", icon = "inv_10_engineering_manufacturedparts_gear_firey",
      desc = "Server ruleset, alerts, retention, and reset/purge options" },
}
local GOLD, BRONZE = { 0.98, 0.78, 0.34, 1.0 }, { 0.66, 0.48, 0.20, 0.85 }

--- deps: widgets, dialogs, view, settings, servers, log, vengeanceTab, encountersTab, deathsTab, grudgeTab, configTab
function ns.CreateMainWindow(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local settings, servers, log = deps.settings, deps.servers, deps.log
    local tabs = {}
    for _, name in ipairs({ "vengeanceTab", "encountersTab", "deathsTab", "grudgeTab", "configTab" }) do
        tabs[deps[name].id] = deps[name]
    end
    local frame, title, opacityValue
    local panels, bookmarks = {}, {}
    local window = {}

    function window.IsShown()
        return frame ~= nil and frame:IsShown()
    end

    function window.RefreshTitle()
        title:SetText(string.format("|cfff2d597%s Grimoire|r |cffb59b6d v%s|r |cffe8b85a[%s]|r",
            ns.DISPLAY_NAME, ns.VERSION, servers.ActiveKey()))
    end

    --- Redraws the visible tab. A failing tab is reported and leaves the window usable.
    function window.RefreshTab()
        local ok, err = pcall(tabs[view.tab].Refresh)
        if not ok then
            log.ReportError("Tab " .. view.tab, err)
        end
    end

    local function ApplyOpacity()
        local alpha = settings.UiAlpha()
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4,
            bg = { 0.11, 0.08, 0.05, alpha }, border = { 0.78, 0.58, 0.22, math.min(1, alpha + 0.05) } })
        dialogs.ApplyOpacity()
        opacityValue:SetText(string.format("%d%%", ns.Util.Round(alpha * 100)))
    end

    -- Bookmark tabs --------------------------------------------------------------------------------

    local function StyleBookmark(id)
        local button, isSelected = bookmarks[id], id == view.tab
        button.selected:SetShown(isSelected)
        button.bar:SetShown(isSelected)
        if isSelected then
            button.icon:SetVertexColor(1, 1, 1, 1)
        else
            button.icon:SetVertexColor(0.78, 0.74, 0.66, 0.95)
        end
        widgets.SetBorderColor(button, isSelected and GOLD or BRONZE)
    end

    local function ApplyTab()
        for id, panel in pairs(panels) do
            panel:SetShown(id == view.tab)
            StyleBookmark(id)
        end
        window.RefreshTab()
    end

    local function CreateBookmark(index, bookmark)
        local button = CreateFrame("Button", ns.FRAME_PREFIX .. "Bookmark_" .. bookmark.id, frame, "BackdropTemplate")
        button:SetSize(44, 44)
        button:SetPoint("TOPLEFT", frame, "TOPRIGHT", -2, -52 - (index - 1) * 50)
        button:RegisterForClicks("LeftButtonUp")
        widgets.ApplyBackdrop(button, { bg = { 0.10, 0.07, 0.04, 0.94 }, border = BRONZE })
        local function Fill(layer, r, g, b, a)
            local texture = button:CreateTexture(nil, layer)
            texture:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
            texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
            texture:SetColorTexture(r, g, b, a)
            return texture
        end
        button.selected = Fill("BACKGROUND", 0.78, 0.56, 0.18, 0.28)
        Fill("HIGHLIGHT", 0.95, 0.76, 0.34, 0.16)
        button.bar = button:CreateTexture(nil, "OVERLAY")
        button.bar:SetSize(3, 30)
        button.bar:SetPoint("LEFT", button, "LEFT", 3, 0)
        button.bar:SetColorTexture(0.98, 0.78, 0.34, 0.98)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(28, 28)
        button.icon:SetPoint("CENTER", button, "CENTER", 1, 0)
        if not pcall(button.icon.SetTexture, button.icon, "Interface\\Icons\\" .. bookmark.icon) then
            button.icon:SetTexture(Theme.FALLBACK_ICON)
        end
        button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        button:SetScript("OnClick", function() window.ShowTab(bookmark.id) end)
        widgets.AddTooltip(button, "ANCHOR_RIGHT", function(self, tooltip)
            widgets.SetBorderColor(self, GOLD)
            tooltip:SetText("|cfff0d394" .. bookmark.title .. "|r")
            tooltip:AddLine(bookmark.desc, 0.88, 0.84, 0.76, true)
        end, function() StyleBookmark(bookmark.id) end)
        return button
    end

    -- Window ---------------------------------------------------------------------------------------

    local function CreateOpacitySlider()
        local name = ns.FRAME_PREFIX .. "OpacitySlider"
        local label = widgets.CreateText(frame, "GameFontDisableSmall", "TOPRIGHT", frame, "TOPRIGHT", -208, -17, 55)
        label:SetJustifyH("RIGHT")
        label:SetText("Vellum")
        local slider = CreateFrame("Slider", name, frame, "OptionsSliderTemplate")
        slider:SetSize(130, 16)
        slider:SetPoint("LEFT", label, "RIGHT", 8, 0)
        slider:SetMinMaxValues(ns.DEFAULTS.minUiAlpha, ns.DEFAULTS.maxUiAlpha)
        slider:SetValueStep(0.05)
        if type(slider.SetObeyStepOnDrag) == "function" then slider:SetObeyStepOnDrag(true) end
        for _, part in ipairs({ "Low", "High", "Text" }) do
            if _G[name .. part] then _G[name .. part]:SetText("") end
        end
        opacityValue = widgets.CreateText(frame, "GameFontHighlightSmall", "LEFT", slider, "RIGHT", 8, 0, 38)
        slider:SetValue(settings.UiAlpha())
        slider:SetScript("OnValueChanged", function(_, value)
            settings.SetUiAlpha(value)
            ApplyOpacity()
        end)
        return slider
    end

    local function CreateHeader()
        local page = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        page:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -38)
        page:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 10)
        page:SetColorTexture(0.16, 0.12, 0.08, 0.55)
        local rule = frame:CreateTexture(nil, "ARTWORK")
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -38)
        rule:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -38)
        rule:SetColorTexture(0.78, 0.58, 0.22, 0.65)
        local icon = frame:CreateTexture(nil, "ARTWORK")
        icon:SetSize(24, 24)
        icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -11)
        icon:SetTexture(Theme.ADDON_ICON)
        title = widgets.CreateText(frame, "GameFontNormalLarge", "LEFT", icon, "RIGHT", 8, 0, 440)
        CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
        local hint = widgets.CreateText(frame, "GameFontDisableSmall", "TOPRIGHT", frame, "TOPRIGHT", -18, -45, 460)
        hint:SetJustifyH("RIGHT")
        hint:SetText("/ghyper  |  /ghyper stats  |  /grudge \"note\"  |  /ghyper clear confirm")
    end

    local function CreateWindow()
        local name = ns.FRAME_PREFIX .. "Frame"
        frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        frame:SetSize(868, 566)
        frame:SetPoint("CENTER")
        widgets.MakeDraggable(frame)
        frame:SetClampedToScreen(true)
        frame:Hide()
        if type(UISpecialFrames) == "table" then
            UISpecialFrames[#UISpecialFrames + 1] = name -- closes with Escape
        end
        CreateHeader()
        local slider = CreateOpacitySlider()

        local host = CreateFrame("Frame", nil, frame)
        host:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -64)
        host:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 14)
        for index, bookmark in ipairs(BOOKMARKS) do
            bookmarks[bookmark.id] = CreateBookmark(index, bookmark)
            panels[bookmark.id] = tabs[bookmark.id].Build(host)
        end
        frame:SetScript("OnShow", function()
            window.RefreshTitle()
            slider:SetValue(settings.UiAlpha())
            ApplyOpacity()
            ApplyTab()
        end)
    end

    --- Opens the window on a tab; without an id, on the tab shown last.
    function window.ShowTab(id)
        view.tab = id or view.tab
        if not frame then
            CreateWindow()
        end
        if frame:IsShown() then
            ApplyTab()
        else
            frame:Show()
        end
    end

    function window.Toggle()
        if window.IsShown() then
            frame:Hide()
        else
            window.ShowTab()
        end
    end

    return window
end
