-- GrudgeHyper UI/KindredWindow.lua
-- Small window for a death warning of a nearby player. It closes by itself, and a newer warning takes its place.
local _, ns = ...

local AssistText = ns.AssistText
local WIDTH, HEIGHT, MARGIN = 380, 150, 16
local SHOW_SECONDS = 30

--- deps: widgets, calendar, settings, bus
function ns.CreateKindredWindow(deps)
    local widgets, calendar, settings = deps.widgets, deps.calendar, deps.settings
    local frame, title, timer, lines
    local current, left -- the shown warning, and the seconds until the window closes
    local window = {}

    local function Draw()
        timer:SetText(AssistText.Timer(left))
        lines[2]:SetText(AssistText.Death(current, calendar.Now()))
    end

    local function Hide()
        current = nil
        if frame then frame:Hide() end
    end

    local function Build()
        frame = CreateFrame("Frame", ns.FRAME_PREFIX .. "KindredFrame", UIParent, "BackdropTemplate")
        frame:SetSize(WIDTH, HEIGHT)
        frame:SetPoint("TOP", UIParent, "TOP", 0, -322)
        frame:SetFrameStrata("HIGH")
        frame:SetClampedToScreen(true)
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4, bg = { 0.09, 0.065, 0.045, 0.96 }, border = { 0.78, 0.30, 0.22, 0.95 } })
        widgets.MakeDraggable(frame)
        title = widgets.CreateText(frame, "GameFontNormalLarge", "TOPLEFT", frame, "TOPLEFT", MARGIN, -15, WIDTH - 110)
        timer = widgets.CreateText(frame, "GameFontHighlightSmall", "TOPRIGHT", frame, "TOPRIGHT", -36, -18, 50)
        timer:SetJustifyH("RIGHT")
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
        close:SetScript("OnClick", Hide)
        lines = {}
        for i = 1, 3 do
            lines[i] = widgets.CreateWrappedText(frame, i == 1 and "GameFontHighlight" or "GameFontHighlightSmall", MARGIN, -22 - i * 20,
                WIDTH - 2 * MARGIN)
            lines[i]:SetWordWrap(false)
        end
        widgets.CreateButton(frame, 116, "Dismiss", Hide):SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", MARGIN, 14)
        local elapsed = 0
        frame:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed < 1 then return end
            left, elapsed = left - elapsed, 0
            if left <= 0 then Hide() else Draw() end
        end)
    end

    --- Opens the window for a warning.
    function window.Show(warning)
        if settings.Get("kindredWindow") ~= true then return end
        if not frame then Build() end
        current, left = warning, SHOW_SECONDS
        title:SetText("|cffff7a66" .. warning.caller .. " Was Killed|r")
        lines[1]:SetText("By " .. AssistText.EnemyOf(warning))
        lines[3]:SetText(warning.isGrudge and "|cffffc864This enemy is on your Grudge List.|r"
            or warning.isUnsure and "|cff9c907aThis might be on another layer.|r" or "")
        Draw()
        frame:Show()
    end

    local E = ns.Events
    deps.bus.Subscribe(E.KINDRED_WARNING, window.Show)
    deps.bus.Subscribe(E.DATA_RESET, Hide)
    deps.bus.Subscribe(E.SETTING_CHANGED, function(setting)
        if setting == "kindredWindow" or setting == "shareKindred" then Hide() end
    end)

    return window
end
