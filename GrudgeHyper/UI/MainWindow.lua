-- GrudgeHyper UI/MainWindow.lua
-- The main window: frame, title bar, opacity slider and bookmark tabs. Built on first open.
local _, ns = ...

-- Top to bottom. Titles appear as tooltips only.
local BOOKMARKS = {
    { id = "vengeance", title = "Vengeance Hall",
      desc = "Your rank, Blood Debts, rivals and achievements." },
    { id = "guild", title = "Guild Vendetta",
      desc = "The Hunt, rallies, rewards and the race among your guildmates." },
    { id = "bloodbound", title = "Bloodbound",
      desc = "Players near you who warn each other, and your sworn pact." },
    { id = "encounters", title = "PvP History",
      desc = "Enemies you've come across lately, and your kills." },
    { id = "deaths", title = "Death Recaps",
      desc = "Who killed you, who helped, and who was lurking nearby." },
    { id = "grudge", title = "Grudge List",
      desc = "The players you haven't forgiven, and why." },
    { id = "config", title = "Settings",
      desc = "Alerts, sounds, ruleset and your saved data." },
}
local WIDTH, HEIGHT, BOOKMARK_WIDTH = 868, 566, 48
local GOLD, BRONZE = { 0.98, 0.78, 0.34, 1.0 }, { 0.66, 0.48, 0.20, 1.0 }
local TAB_LINE_IDLE = { 0.85, 0.85, 0.85, 0.14 } -- barely visible
local TAB_OVERLAP = 6 -- how far the side tabs reach over the window's edge

--- deps: widgets, dialogs, view, settings, servers, bus, log, vengeanceTab, encountersTab, deathsTab, grudgeTab, guildTab, bloodboundTab, configTab
function ns.CreateMainWindow(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local settings, servers, bus, log = deps.settings, deps.servers, deps.bus, deps.log
    local tabs = {}
    for _, name in ipairs({ "vengeanceTab", "encountersTab", "deathsTab", "grudgeTab", "guildTab", "bloodboundTab", "configTab" }) do
        tabs[deps[name].id] = deps[name]
    end
    local frame, rulesetText, opacityValue
    local panels, bookmarks = {}, {}
    local window = {}

    function window.IsShown()
        return frame ~= nil and frame:IsShown()
    end

    function window.RefreshTitle()
        rulesetText:SetText(string.format("|cffe8b85a%s|r ruleset", servers.ActiveKey()))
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
        for _, bookmark in pairs(bookmarks) do bookmark.fill:SetAlpha(alpha) end
        local low, high = ns.DEFAULTS.minUiAlpha, ns.DEFAULTS.maxUiAlpha
        ns.Fading.Set(ns.Util.Clamp((alpha - low) / (high - low), 0, 1))
        dialogs.ApplyOpacity()
        opacityValue:SetText(string.format("%d%%", ns.Util.Round(alpha * 100)))
    end

    -- Size -----------------------------------------------------------------------------------------

    -- The chosen size, or the largest one that fits on the screen together with the bookmark tabs.
    local function Scale()
        local scale = ns.Util.Clamp(settings.Number("windowSize"), ns.DEFAULTS.minWindowSize, ns.DEFAULTS.maxWindowSize) / 100
        local width, height = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
        if width > 0 and height > 0 then
            scale = math.min(scale, width / (WIDTH + 2 * BOOKMARK_WIDTH), height / HEIGHT)
        end
        return scale
    end

    -- The middle of the window stays where it is.
    local function ApplySize()
        local scale = Scale()
        dialogs.SetScale(scale)
        if not frame then return end
        local old = frame:GetScale()
        if math.abs(old - scale) < 0.001 then return end
        local x, y = frame:GetCenter()
        frame:SetScale(scale)
        if x and y then
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * old / scale, y * old / scale)
        end
    end

    --- percent, or nil to only tell the size.
    function window.SetSize(percent)
        local low, high = ns.DEFAULTS.minWindowSize, ns.DEFAULTS.maxWindowSize
        if percent then settings.Set("windowSize", ns.Util.Clamp(percent, low, high)) end
        log.Printf("Window size: %d%%. Type /ghyper size and a number from %d to %d to change it.", settings.Number("windowSize"), low, high)
    end

    bus.Subscribe(ns.Events.SETTING_CHANGED, function(key)
        if key == "windowSize" then ApplySize() end
    end)

    -- Bookmark tabs --------------------------------------------------------------------------------

    local function StyleBookmark(id)
        local button, isSelected = bookmarks[id], id == view.tab
        button.selected:SetShown(isSelected)
        if isSelected then
            button.icon:SetVertexColor(1, 1, 1, 1)
        else
            button.icon:SetVertexColor(0.78, 0.74, 0.66, 0.95)
        end
        button.border:SetVertexColor(unpack(isSelected and GOLD or BRONZE))
        button.line:SetColorTexture(unpack(isSelected and GOLD or TAB_LINE_IDLE))
    end

    local function ApplyTab()
        for id, panel in pairs(panels) do
            panel:SetShown(id == view.tab)
            StyleBookmark(id)
        end
        window.RefreshTab()
    end

    local function CreateBookmark(index, bookmark)
        local button = CreateFrame("Button", ns.FRAME_PREFIX .. "Bookmark_" .. bookmark.id, frame)
        button:SetSize(BOOKMARK_WIDTH, 44)
        -- The open left side covers the window's border, so tab and window look like one piece.
        button:SetPoint("TOPLEFT", frame, "TOPRIGHT", -TAB_OVERLAP, -52 - (index - 1) * 50)
        button:RegisterForClicks("LeftButtonUp")
        local function AddShape(layer, subLevel, path, r, g, b, a)
            local texture = button:CreateTexture(nil, layer, nil, subLevel)
            texture:SetAllPoints()
            texture:SetTexture(path)
            texture:SetTexCoord(0, 96 / 128, 0, 88 / 128)
            texture:SetVertexColor(r, g, b, a)
            return texture
        end
        button.fill = AddShape("BACKGROUND", 0, ns.Assets.TAB_FILL, 0.11, 0.08, 0.05, 1)
        button.selected = AddShape("BACKGROUND", 1, ns.Assets.TAB_FILL, 0.78, 0.56, 0.18, 0.30)
        AddShape("HIGHLIGHT", 0, ns.Assets.TAB_FILL, 0.95, 0.76, 0.34, 0.16)
        button.border = AddShape("BORDER", 0, ns.Assets.TAB_BORDER, unpack(BRONZE))
        button.line = button:CreateTexture(nil, "ARTWORK")
        button.line:SetSize(3, 28)
        button.line:SetPoint("LEFT", button, "LEFT", 5, 0) -- between the window's edge and the icon
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(28, 28)
        button.icon:SetPoint("CENTER", button, "CENTER", 1, 0) -- the middle between the window's edge and the border
        ns.Icons.Apply(button.icon, ns.Icons.TABS[bookmark.id])
        button:SetScript("OnClick", function() window.ShowTab(bookmark.id) end)
        widgets.AddTooltip(button, "ANCHOR_RIGHT", function(self, tooltip)
            self.border:SetVertexColor(unpack(GOLD))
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
        label:SetText("Opacity")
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

    -- The emblem stands over the window's corner; title and version share one line above the rule, the ruleset
    -- is below it.
    local function CreateTitle()
        local glow = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        glow:SetSize(104, 104)
        glow:SetShown(glow:SetTexture(ns.Assets.VH_RANK_GLOW) ~= false)
        glow:SetVertexColor(1.0, 0.45, 0.16, 0.55)
        glow:SetBlendMode("ADD")
        local icon = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        icon:SetSize(64, 64)
        icon:SetPoint("CENTER", frame, "TOPLEFT", 42, -28)
        ns.Icons.Apply(icon, ns.Assets.ADDON_ICON)
        glow:SetPoint("CENTER", icon, "CENTER", 0, 0)
        local hugeFont = _G.GameFontNormalHuge and "GameFontNormalHuge" or "GameFontNormalLarge"
        local title = widgets.CreateText(frame, hugeFont, "LEFT", frame, "TOPLEFT", 80, -21)
        -- Crimson and amber, like the two letters of the emblem.
        title:SetText((ns.DISPLAY_NAME:gsub("^(%u%l+)(.*)$", "|cffe8304a%1|r|cffffa030%2|r")))
        local version = widgets.CreateText(frame, "GameFontDisableSmall", "BOTTOMLEFT", title, "BOTTOMRIGHT", 7, 2)
        version:SetText("v" .. ns.VERSION)
        rulesetText = widgets.CreateText(frame, "GameFontDisableSmall", "TOPLEFT", frame, "TOPLEFT", 80, -45, 200)
    end

    local function CreateHeader()
        local page = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        page:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -38)
        page:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 10)
        page:SetColorTexture(0.16, 0.12, 0.08, 0.55)
        ns.Fading.Add(page)
        local rule = frame:CreateTexture(nil, "ARTWORK")
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -38)
        rule:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -38)
        rule:SetColorTexture(0.78, 0.58, 0.22, 0.65)
        CreateTitle()
        CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
        local hint = widgets.CreateText(frame, "GameFontDisableSmall", "TOPRIGHT", frame, "TOPRIGHT", -18, -45, 460)
        hint:SetJustifyH("RIGHT")
        hint:SetText(ns.ADD_COMMAND .. " \"note\" marks your target  |  /ghyper help lists all commands")
    end

    local function CreateWindow()
        local name = ns.FRAME_PREFIX .. "Frame"
        frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        frame:SetSize(WIDTH, HEIGHT)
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
            ApplySize() -- the screen may have changed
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

    view.ShowTab = window.ShowTab
    function view.HideWindow() if frame then frame:Hide() end end

    function window.Toggle()
        if window.IsShown() then
            frame:Hide()
        else
            window.ShowTab()
        end
    end

    return window
end
