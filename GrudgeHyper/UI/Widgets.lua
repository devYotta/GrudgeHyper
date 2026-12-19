-- GrudgeHyper UI/Widgets.lua
-- Reusable building blocks for every window: text, panes, buttons, lists, menus. No addon data here.
local _, ns = ...

local TOOLTIP_BACKGROUND = "Interface\\Tooltips\\UI-Tooltip-Background"
local TOOLTIP_BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

function ns.CreateWidgets()
    local widgets = {}

    --- style: { edge = 12, inset = 3, bg = {r,g,b,a}, border = {r,g,b,a} }. Without bg only the border is drawn.
    function widgets.ApplyBackdrop(frame, style)
        if type(frame.SetBackdrop) ~= "function" then
            return
        end
        local inset = style.inset or 3
        frame:SetBackdrop({
            bgFile = style.bg and TOOLTIP_BACKGROUND or nil,
            edgeFile = TOOLTIP_BORDER,
            tile = style.bg ~= nil, tileSize = 16, edgeSize = style.edge or 12,
            insets = { left = inset, right = inset, top = inset, bottom = inset },
        })
        if style.bg then frame:SetBackdropColor(unpack(style.bg)) end
        if style.border then frame:SetBackdropBorderColor(unpack(style.border)) end
    end

    function widgets.SetBorderColor(frame, color)
        if type(frame.SetBackdropBorderColor) == "function" then
            frame:SetBackdropBorderColor(unpack(color))
        end
    end

    function widgets.CreateText(parent, template, point, relativeTo, relativePoint, x, y, width)
        local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
        text:SetPoint(point, relativeTo, relativePoint, x or 0, y or 0)
        if width then
            text:SetWidth(width)
        end
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        return text
    end

    --- Multi-line text anchored to the parent's top left corner.
    function widgets.CreateWrappedText(parent, template, x, y, width, height)
        local text = widgets.CreateText(parent, template, "TOPLEFT", parent, "TOPLEFT", x, y, width)
        text:SetWordWrap(true)
        text:SetJustifyV("TOP")
        if height then text:SetHeight(height) end
        return text
    end

    function widgets.CreateSectionHeader(parent, x, y, width, title)
        local box = CreateFrame("Frame", nil, parent)
        box:SetSize(width, 20)
        box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        local line = box:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
        line:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
        line:SetColorTexture(0.76, 0.58, 0.24, 0.55)
        local pip = box:CreateTexture(nil, "OVERLAY")
        pip:SetSize(6, 6)
        pip:SetPoint("LEFT", box, "LEFT", 0, 1)
        pip:SetTexture(ROUND_MASK)
        pip:SetVertexColor(0.95, 0.76, 0.34, 0.90)
        local label = widgets.CreateText(box, "GameFontNormal", "LEFT", pip, "RIGHT", 6, 1, math.max(40, width - 16))
        label:SetText("|cfff0d394" .. tostring(title) .. "|r")
        return box
    end

    function widgets.CreateInset(parent, x, y, width, height)
        local inset = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        inset:SetSize(width, height)
        inset:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        widgets.ApplyBackdrop(inset, { bg = { 0.06, 0.04, 0.03, 0.84 }, border = { 0.62, 0.45, 0.18, 0.80 } })
        return inset
    end

    --- Full-size tab page with a status line at the bottom (panel.statusText). Starts hidden.
    function widgets.CreateTabPanel(parent)
        local panel = CreateFrame("Frame", nil, parent)
        panel:SetAllPoints()
        panel:Hide()
        panel.statusText = widgets.CreateText(panel, "GameFontDisableSmall", "BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 4, 820)
        return panel
    end

    --- Standard push button. Position it with SetPoint.
    function widgets.CreateButton(parent, width, text, onClick, height)
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(width, height or 24)
        button:SetText(text)
        if onClick then
            button:SetScript("OnClick", onClick)
        end
        return button
    end

    --- Tooltip on hover: fill(frame, GameTooltip). Optional onLeave.
    function widgets.AddTooltip(frame, anchor, fill, onLeave)
        frame:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, anchor)
                fill(self, GameTooltip)
                GameTooltip:Show()
            end
        end)
        frame:SetScript("OnLeave", function(self)
            if GameTooltip then GameTooltip:Hide() end
            if onLeave then onLeave(self) end
        end)
    end

    --- Flat list row with hover, selected background and active bar. onEnter(row, tooltip) is optional.
    function widgets.CreateSelectButton(parent, width, height, onClick, onEnter)
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(width, height)
        local hover = button:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(0.90, 0.70, 0.30, 0.14)
        local selected = button:CreateTexture(nil, "BACKGROUND")
        selected:SetAllPoints()
        selected:SetColorTexture(0.76, 0.54, 0.18, 0.30)
        selected:Hide()
        local bar = button:CreateTexture(nil, "ARTWORK")
        bar:SetSize(3, math.max(12, height - 4))
        bar:SetPoint("LEFT", button, "LEFT", 2, 0)
        bar:SetColorTexture(0.98, 0.78, 0.34, 0.95)
        bar:Hide()
        button.selectedTex, button.activeBar = selected, bar
        button.text = widgets.CreateText(button, "GameFontHighlightSmall", "LEFT", button, "LEFT", 10, 0, width - 18)
        function button:SetSelected(isSelected)
            self.selectedTex:SetShown(isSelected)
            self.activeBar:SetShown(isSelected)
        end
        if onClick then button:SetScript("OnClick", onClick) end
        if onEnter then widgets.AddTooltip(button, "ANCHOR_RIGHT", onEnter) end
        return button
    end

    --- Scrolling list with pooled rows. list.Set(items, fill): fill(row, item, index); row.item is kept
    --- current, so row handlers always see the item that is displayed now.
    function widgets.CreateList(parent, name, x, y, width, height, rowHeight, onClick, onEnter)
        local inset = widgets.CreateInset(parent, x, y, width, height)
        local scroll = CreateFrame("ScrollFrame", ns.FRAME_PREFIX .. name, inset, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -24, 4)
        local rowWidth, step = width - 32, rowHeight + 2
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(rowWidth, 1)
        scroll:SetScrollChild(child)
        local list, rows = { inset = inset }, {}
        function list.Set(items, fill)
            child:SetHeight(math.max(1, #items * step))
            for i = 1, math.max(#rows, #items) do
                local row, item = rows[i], items[i]
                if not row then
                    row = widgets.CreateSelectButton(child, rowWidth, rowHeight, onClick, onEnter)
                    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -((i - 1) * step))
                    rows[i] = row
                end
                row.item = item
                if item then
                    fill(row, item, i)
                    row:Show()
                else
                    row:Hide()
                end
            end
        end
        return list
    end

    --- Search field. onChanged(text) fires on every edit.
    function widgets.CreateSearchBox(parent, width, onChanged)
        local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        box:SetSize(width, 22)
        widgets.ApplyBackdrop(box, { edge = 10, bg = { 0.05, 0.04, 0.03, 0.92 }, border = { 0.66, 0.48, 0.20, 0.85 } })
        local edit = CreateFrame("EditBox", nil, box)
        edit:SetPoint("TOPLEFT", box, "TOPLEFT", 7, 0)
        edit:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -20, 0)
        edit:SetFontObject("GameFontHighlightSmall")
        edit:SetAutoFocus(false)
        edit:SetMaxLetters(80)
        edit:SetTextInsets(0, 0, 0, 0)
        local placeholder = widgets.CreateText(edit, "GameFontDisableSmall", "LEFT", edit, "LEFT", 0, 0, width - 28)
        placeholder:SetText("Search name or note...")
        local clear = CreateFrame("Button", nil, box)
        clear:SetSize(16, 16)
        clear:SetPoint("RIGHT", box, "RIGHT", -2, 0)
        local clearLabel = widgets.CreateText(clear, "GameFontDisableSmall", "CENTER", clear, "CENTER", 0, 0, 14)
        clearLabel:SetJustifyH("CENTER")
        clearLabel:SetText("x")
        clear:Hide()
        edit:SetScript("OnTextChanged", function(self)
            local text = self:GetText() or ""
            placeholder:SetShown(text == "")
            clear:SetShown(text ~= "")
            onChanged(text)
        end)
        local function Reset()
            edit:SetText("")
            edit:ClearFocus()
        end
        edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        edit:SetScript("OnEscapePressed", Reset)
        clear:SetScript("OnClick", Reset)
        box.editBox = edit
        return box
    end

    local MENU_ROW, MENU_MAX_ROWS = 22, 12

    --- Single-choice menu that opens under `anchor`. options = { { value = any, label = text }, ... }.
    --- Long lists show 12 rows and scroll with the mouse wheel. Clicking elsewhere closes it.
    function widgets.CreateDropdown(anchor, menuWidth)
        local dropdown, rows = {}, {}
        local options, current, onSelect, offset = {}, nil, nil, 0
        local width = menuWidth or math.max(160, math.floor(anchor:GetWidth() or 160))

        local catcher = CreateFrame("Frame", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("FULLSCREEN_DIALOG")
        catcher:EnableMouse(true)
        catcher:Hide()
        local menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        menu:SetFrameStrata("TOOLTIP")
        menu:SetClampedToScreen(true)
        menu:Hide()
        widgets.ApplyBackdrop(menu, { bg = { 0.08, 0.05, 0.03, 0.96 }, border = { 0.78, 0.58, 0.22, 0.95 } })
        local more = widgets.CreateText(menu, "GameFontDisableSmall", "BOTTOM", menu, "BOTTOM", 0, 5, width - 10)
        more:SetJustifyH("CENTER")

        function dropdown.Hide()
            menu:Hide()
        end
        catcher:SetScript("OnMouseDown", dropdown.Hide)
        menu:SetScript("OnHide", function() catcher:Hide() end)
        anchor:HookScript("OnHide", dropdown.Hide)

        local function Choose(row)
            dropdown.Hide()
            onSelect(row.item.value, row.item.label)
        end

        local function Draw()
            for i = 1, math.max(#rows, math.min(#options, MENU_MAX_ROWS)) do
                local row = rows[i]
                if not row then
                    row = widgets.CreateSelectButton(menu, width - 10, MENU_ROW - 2, Choose)
                    row:SetPoint("TOPLEFT", menu, "TOPLEFT", 5, -5 - (i - 1) * MENU_ROW)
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

        menu:EnableMouseWheel(true)
        menu:SetScript("OnMouseWheel", function(_, delta)
            offset = ns.Util.Clamp(offset - delta, 0, math.max(0, #options - MENU_MAX_ROWS))
            Draw()
        end)

        function dropdown.Open(newOptions, currentValue, callback)
            if menu:IsShown() then
                dropdown.Hide()
                return
            end
            options, current, onSelect, offset = newOptions, currentValue, callback, 0
            local scrolls = #options > MENU_MAX_ROWS
            menu:SetSize(width, math.min(#options, MENU_MAX_ROWS) * MENU_ROW + (scrolls and 26 or 10))
            more:SetText(scrolls and "Scroll for more" or "")
            Draw()
            menu:ClearAllPoints()
            menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
            catcher:Show()
            menu:Show()
        end

        return dropdown
    end

    --- Trims an icon's border and, where the client supports masks, makes it round.
    function widgets.RoundIcon(parent, icon, size)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if type(icon.AddMaskTexture) == "function" and type(parent.CreateMaskTexture) == "function" then
            local mask = parent:CreateMaskTexture()
            mask:SetSize(size, size)
            mask:SetPoint("CENTER", icon, "CENTER", 0, 0)
            mask:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            pcall(icon.AddMaskTexture, icon, mask)
        end
    end

    --- Lets the user drag a floating window with the left button.
    function widgets.MakeDraggable(frame)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
        frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    end

    return widgets
end
