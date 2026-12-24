-- GrudgeHyper UI/NoticeEditor.lua
-- Edit mode: shows examples of every group of alerts, which the user drags to where they want them. It has its own small
-- panel, and also opens together with the game's Edit Mode.
local _, ns = ...

local L = ns.L
local BLUE = { 0.30, 0.66, 1.00 }

--- deps: widgets, noticeGroups, sounds, safeApi, view
function ns.CreateNoticeEditor(deps)
    local widgets, groups, sounds = deps.widgets, deps.noticeGroups, deps.sounds
    local editor = {}
    local covers = {} -- group ID -> the blue frame over its examples
    local panel, backdrop
    local isOpen, returnTab = false, nil

    local function CreateCover(group)
        local heard = 0 -- number of the example whose sound was played last
        local cover = CreateFrame("Button", nil, UIParent)
        cover:SetFrameStrata("DIALOG")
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
        label:SetText("|cff8cc8ff" .. group.label .. "|r")
        cover:SetScript("OnClick", function(_, button)
            if button == "RightButton" then return groups.ResetPlace(group.id) end
            heard = heard % #group.examples + 1
            sounds.Alert(group.examples[heard].sound)
        end)
        widgets.AddTooltip(cover, "ANCHOR_BOTTOM", function(_, tooltip)
            tooltip:SetText(group.label, 1.00, 0.78, 0.39)
            tooltip:AddLine(group.text, 1, 1, 1, true)
            tooltip:AddLine(group.isSingle and L("When there are several, they appear one after the other.") or L("When there are several, they appear below each other."), 1, 1, 1, true)
            tooltip:AddLine(L("Drag to move"), 0.9, 0.9, 0.9)
            tooltip:AddLine(#group.examples > 1 and L("Click to hear the sounds, a different one each time") or L("Click to hear the sound"), 0.9, 0.9, 0.9)
            tooltip:AddLine(L("Right-click to put back"), 0.9, 0.9, 0.9)
        end, function() tint:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.14) end)
        cover:HookScript("OnEnter", function() tint:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.30) end)
        groups.MakeMovable(cover, group.id)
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
        panel:SetSize(360, 132)
        panel:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 110)
        panel:SetFrameStrata("DIALOG")
        panel:SetClampedToScreen(true)
        panel:Hide()
        widgets.ApplyBackdrop(panel, { edge = 14, inset = 4, bg = { 0.05, 0.045, 0.04, 0.96 }, border = { BLUE[1], BLUE[2], BLUE[3], 0.9 } })
        widgets.MakeDraggable(panel)
        if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = name end -- closes with Escape
        widgets.CreateText(panel, "GameFontNormalLarge", "TOPLEFT", panel, "TOPLEFT", 16, -14, 300):SetText(L("Move Your Alerts"))
        widgets.CreateWrappedText(panel, "GameFontHighlightSmall", 16, -38, 328)
            :SetText(L("Drag each group to its place. Several answers or warnings appear below each other, achievements and kill banners one after the other. Click a group to hear it, right-click to put it back."))
        widgets.CreateButton(panel, 140, L("Reset All"), function() groups.ResetPlace() end):SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 14)
        widgets.CreateButton(panel, 140, L("Done"), function() panel:Hide() end):SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 14)
        panel:SetScript("OnHide", function() editor.Close() end)
    end

    local function ShowExamples()
        isOpen = true
        for _, group in ipairs(groups.List()) do
            covers[group.id] = covers[group.id] or CreateCover(group)
            groups.SetEditing(group.id, true, covers[group.id])
            covers[group.id]:Show()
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
        for _, group in ipairs(groups.List()) do
            covers[group.id]:Hide()
            groups.SetEditing(group.id, false)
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
