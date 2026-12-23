-- GrudgeHyper UI/NoticeEditor.lua
-- Edit mode: shows an example of every alert, which the user drags to where they want it. It has its own small panel,
-- and also opens together with the game's Edit Mode.
local _, ns = ...

local BLUE = { 0.30, 0.66, 1.00 }

--- deps: widgets, notices, sounds, safeApi, view
function ns.CreateNoticeEditor(deps)
    local widgets, notices, sounds = deps.widgets, deps.notices, deps.sounds
    local editor = {}
    local covers = {} -- spot ID -> the blue frame over its example
    local panel, backdrop
    local isOpen, returnTab = false, nil

    local function CreateCover(spot)
        local cover = CreateFrame("Button", nil, UIParent)
        cover:SetFrameStrata("DIALOG")
        cover:SetAllPoints(spot.Frame())
        cover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local tint = cover:CreateTexture(nil, "BACKGROUND")
        tint:SetAllPoints()
        tint:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.14)
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local line, isFlat = cover:CreateTexture(nil, "BORDER"), side == "TOP" or side == "BOTTOM"
            line:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.9)
            if isFlat then line:SetHeight(1) else line:SetWidth(1) end
            line:SetPoint(isFlat and side .. "LEFT" or "TOP" .. side, cover, isFlat and side .. "LEFT" or "TOP" .. side, 0, 0)
            line:SetPoint(isFlat and side .. "RIGHT" or "BOTTOM" .. side, cover, isFlat and side .. "RIGHT" or "BOTTOM" .. side, 0, 0)
        end
        local label = widgets.CreateText(cover, "GameFontHighlightSmall", "BOTTOMLEFT", cover, "TOPLEFT", 2, 2)
        label:SetText("|cff8cc8ff" .. spot.label .. "|r")
        cover:SetScript("OnClick", function(_, button)
            if button == "RightButton" then notices.ResetPlace(spot.id) else sounds.Alert(spot.sound) end
        end)
        widgets.AddTooltip(cover, "ANCHOR_BOTTOM", function(_, tooltip)
            tooltip:SetText(spot.label, 1.00, 0.78, 0.39)
            tooltip:AddLine("Drag to move it", 0.9, 0.9, 0.9)
            tooltip:AddLine("Click to hear its sound", 0.9, 0.9, 0.9)
            tooltip:AddLine("Right-click to put it back", 0.9, 0.9, 0.9)
        end, function() tint:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.14) end)
        cover:HookScript("OnEnter", function() tint:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.30) end)
        notices.MakeMovable(spot.Frame(), cover, spot.id)
        return cover
    end

    local function BuildPanel()
        backdrop = CreateFrame("Frame", nil, UIParent)
        backdrop:SetAllPoints()
        backdrop:SetFrameStrata("BACKGROUND")
        local shade = backdrop:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        shade:SetColorTexture(0, 0, 0, 0.35)
        local middle = backdrop:CreateTexture(nil, "ARTWORK")
        middle:SetWidth(1)
        middle:SetPoint("TOP", backdrop, "TOP", 0, 0)
        middle:SetPoint("BOTTOM", backdrop, "BOTTOM", 0, 0)
        middle:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.35)

        local name = ns.FRAME_PREFIX .. "EditMode"
        panel = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        panel:SetSize(340, 118)
        panel:SetPoint("CENTER", UIParent, "CENTER", 0, -110)
        panel:SetFrameStrata("DIALOG")
        panel:SetClampedToScreen(true)
        panel:Hide()
        widgets.ApplyBackdrop(panel, { edge = 14, inset = 4, bg = { 0.05, 0.045, 0.04, 0.96 }, border = { BLUE[1], BLUE[2], BLUE[3], 0.9 } })
        widgets.MakeDraggable(panel)
        if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = name end -- closes with Escape
        widgets.CreateText(panel, "GameFontNormalLarge", "TOPLEFT", panel, "TOPLEFT", 16, -14, 300):SetText("Move Your Alerts")
        widgets.CreateWrappedText(panel, "GameFontHighlightSmall", 16, -38, 308)
            :SetText("Drag each one to its place. It is saved when you let go. Click one to hear it, right-click to put it back.")
        widgets.CreateButton(panel, 140, "Reset All", function() notices.ResetPlace() end):SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 14)
        widgets.CreateButton(panel, 140, "Done", function() panel:Hide() end):SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 14)
        panel:SetScript("OnHide", function() editor.Close() end)
    end

    local function ShowExamples()
        isOpen = true
        for _, spot in ipairs(notices.Spots()) do
            local ok = pcall(spot.SetEditing, true) -- one that can't be drawn doesn't stop the others
            if ok and spot.Frame() then
                covers[spot.id] = covers[spot.id] or CreateCover(spot)
                covers[spot.id]:Show()
            end
        end
    end

    --- tab: of the main window, which opens again at the end.
    function editor.Open(tab)
        if not panel then BuildPanel() end
        returnTab = tab
        deps.view.HideWindow()
        ShowExamples()
        backdrop:Show()
        panel:Show()
    end

    function editor.Close()
        if not isOpen then return end
        isOpen = false
        for _, spot in ipairs(notices.Spots()) do
            if covers[spot.id] then covers[spot.id]:Hide() end
            pcall(spot.SetEditing, false)
        end
        sounds.Stop()
        if not panel then return end
        backdrop:Hide()
        panel:Hide()
        local tab = returnTab
        returnTab = nil
        if tab then deps.view.ShowTab(tab) end
    end

    -- The game's own Edit Mode has its own panel, so only the examples are shown.
    if type(EventRegistry) == "table" then
        deps.safeApi.Call(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Enter", function() if not isOpen then ShowExamples() end end, editor)
        deps.safeApi.Call(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Exit", function() editor.Close() end, editor)
    end

    return editor
end
