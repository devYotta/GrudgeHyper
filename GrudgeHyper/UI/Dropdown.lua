-- GrudgeHyper UI/Dropdown.lua
-- Single-choice field: a dark panel with a caption, the current value and an arrow button. Every menu of
-- choices uses it, so a push button (widgets.CreateButton) always means "do something now".
local _, ns = ...

local L = ns.L
local ARROW = "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-"
local FIELD_HEIGHT, PADDING, ARROW_INSET = 24, 8, 3
local MENU_ROW, MENU_MAX_ROWS, MENU_PADDING = 22, 12, 5
local BACKGROUND = { 0.05, 0.04, 0.03, 0.92 }
local BORDER, BORDER_ACTIVE = { 0.50, 0.38, 0.18, 0.85 }, { 0.98, 0.78, 0.34, 1.00 }

--- Adds widgets.CreateDropdown to the widget library.
function ns.InstallDropdown(widgets)
    -- The list of choices below a field, or without one at the mouse. Clicking anywhere else closes it. It is as large as
    -- its owner, the field or the frame that was clicked.
    local function CreateMenu(owner, field, width, onChoose, onClose)
        local menu, rows, options, current, offset = {}, {}, {}, nil, 0
        local catcher = CreateFrame("Frame", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("FULLSCREEN_DIALOG")
        catcher:EnableMouse(true)
        catcher:Hide()
        local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        frame:SetFrameStrata("TOOLTIP")
        frame:SetClampedToScreen(true)
        if field then frame:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -1) end
        frame:Hide()
        widgets.ApplyBackdrop(frame, { edge = 10, bg = { 0.08, 0.05, 0.03, 0.97 }, border = BORDER_ACTIVE })
        local more = widgets.CreateText(frame, "GameFontDisableSmall", "BOTTOM", frame, "BOTTOM", 0, 5, width - 10)
        more:SetJustifyH("CENTER")

        function menu.Hide()
            frame:Hide()
        end
        catcher:SetScript("OnMouseDown", menu.Hide)
        frame:SetScript("OnHide", function()
            catcher:Hide()
            onClose()
        end)

        local function Choose(row)
            local option = row.item
            if option.isOff then return end
            menu.Hide()
            onChoose(option)
        end

        local function Draw()
            for i = 1, math.max(#rows, math.min(#options, MENU_MAX_ROWS)) do
                local row = rows[i]
                if not row then
                    row = widgets.CreateSelectButton(frame, width - 2 * MENU_PADDING, MENU_ROW - 2, Choose)
                    row:SetPoint("TOPLEFT", frame, "TOPLEFT", MENU_PADDING, -MENU_PADDING - (i - 1) * MENU_ROW)
                    rows[i] = row
                end
                local option = i <= MENU_MAX_ROWS and options[i + offset] or nil
                row.item = option
                if option then
                    row.text:SetText(option.label)
                    row:SetSelected(option.value == current)
                end
                row:SetShown(option ~= nil)
            end
        end

        frame:EnableMouseWheel(true)
        frame:SetScript("OnMouseWheel", function(_, delta)
            offset = ns.Util.Clamp(offset - delta, 0, math.max(0, #options - MENU_MAX_ROWS))
            Draw()
        end)

        function menu.IsShown()
            return frame:IsShown()
        end

        function menu.Show(newOptions, currentValue)
            options, current, offset = newOptions, currentValue, 0
            local scrolls = #options > MENU_MAX_ROWS
            frame:SetSize(width, math.min(#options, MENU_MAX_ROWS) * MENU_ROW + 2 * MENU_PADDING + (scrolls and 16 or 0))
            more:SetText(scrolls and L("Scroll for more") or "")
            Draw()
            frame:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
            catcher:Show()
            frame:Show()
        end

        function menu.MoveToMouse()
            local x, y = GetCursorPosition()
            local scale = owner:GetEffectiveScale()
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 4, y / scale)
        end

        return menu
    end

    --- A menu that opens at the mouse, for a right click. menu.Open(options), each { label, run }, or { label, isOff } for a
    --- line that cannot be clicked. owner: the menu closes when this frame is hidden.
    function widgets.CreateContextMenu(owner, width)
        local menu = CreateMenu(owner, nil, width, function(option) option.run() end, function() end)
        owner:HookScript("OnHide", menu.Hide)
        function menu.Open(options)
            menu.Hide()
            menu.MoveToMouse()
            menu.Show(options)
        end
        return menu
    end

    --- config: {
    ---   width, height (24), menuWidth (at least the field's width),
    ---   caption   optional text in front of the value, such as "Ruleset:"
    ---   label     value shown until SetLabel or a choice replaces it
    ---   options   list of { value = any, label = text }, or a function returning it
    ---   current   function returning the selected value
    ---   onSelect  function(value, label)
    --- }
    --- Returns the field. Position it with SetPoint; field.SetLabel(text) changes the shown value.
    function widgets.CreateDropdown(parent, config)
        local width, height = config.width, config.height or FIELD_HEIGHT
        local arrowSize = height - 2 * ARROW_INSET
        local field = CreateFrame("Button", nil, parent, "BackdropTemplate")
        field:SetSize(width, height)
        widgets.ApplyBackdrop(field, { edge = 10, bg = BACKGROUND, border = BORDER })

        -- Display only: the whole field is clickable, not just the arrow.
        local arrow = CreateFrame("Button", nil, field)
        arrow:SetSize(arrowSize, arrowSize)
        arrow:SetPoint("RIGHT", field, "RIGHT", -ARROW_INSET, 0)
        arrow:SetNormalTexture(ARROW .. "Up")
        arrow:SetPushedTexture(ARROW .. "Down")
        arrow:EnableMouse(false)
        local divider = field:CreateTexture(nil, "ARTWORK")
        divider:SetSize(1, height - 8)
        divider:SetPoint("RIGHT", arrow, "LEFT", -2, 0)
        divider:SetColorTexture(0.76, 0.58, 0.24, 0.45)

        local value = widgets.CreateText(field, "GameFontHighlightSmall", "RIGHT", divider, "LEFT", -4, 0)
        if config.caption then
            local caption = widgets.CreateText(field, "GameFontNormalSmall", "LEFT", field, "LEFT", PADDING, 0)
            caption:SetText(config.caption)
            value:SetPoint("LEFT", caption, "RIGHT", 4, 0)
        else
            value:SetPoint("LEFT", field, "LEFT", PADDING, 0)
        end

        --- A value that does not fit is cut off with "..." by the client.
        function field.SetLabel(text)
            value:SetText(text)
        end
        field.SetLabel(config.label or "")

        local menu
        local hovered = false
        local function ShowState()
            local open = menu.IsShown()
            widgets.SetBorderColor(field, (open or hovered) and BORDER_ACTIVE or BORDER)
            arrow:SetButtonState(open and "PUSHED" or "NORMAL")
        end
        menu = CreateMenu(field, field, math.max(width, config.menuWidth or 0), function(option)
            field.SetLabel(option.label)
            config.onSelect(option.value, option.label)
        end, ShowState)

        field:SetScript("OnEnter", function() hovered = true ShowState() end)
        field:SetScript("OnLeave", function() hovered = false ShowState() end)
        field:SetScript("OnHide", menu.Hide)
        field:SetScript("OnClick", function()
            if menu.IsShown() then
                menu.Hide()
                return
            end
            local options = type(config.options) == "function" and config.options() or config.options
            menu.Show(options, config.current())
            ShowState()
        end)
        return field
    end
end
