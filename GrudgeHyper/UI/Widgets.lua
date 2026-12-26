-- GrudgeHyper UI/Widgets.lua
-- Reusable building blocks for every window: text, panes, buttons, lists. Dropdowns are in UI/Dropdown.lua.
-- No addon data here.
local _, ns = ...

local L = ns.L
local TOOLTIP_BACKGROUND = "Interface\\Tooltips\\UI-Tooltip-Background"
local TOOLTIP_BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- Backgrounds inside the main window that follow its opacity slider. Text, icons, buttons and fields stay solid.
local Fading = {}
ns.Fading = Fading
local fadingTextures, fadingBackdrops, fade = {}, {}, 1

--- strength: the texture's own alpha while the window is solid.
function Fading.Add(texture, strength)
    fadingTextures[texture] = strength or 1
    texture:SetAlpha(fade * fadingTextures[texture])
end

local function FadeBackdrop(frame, bg)
    if type(frame.SetBackdropColor) == "function" then frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] * fade) end
end

--- bg: { r, g, b, a } of a frame's backdrop.
function Fading.AddBackdrop(frame, bg)
    fadingBackdrops[frame] = bg
    FadeBackdrop(frame, bg)
end

--- progress: 0 at the lowest opacity, 1 when solid. Several of these lie on top of each other, so they fade faster than
--- the window itself; otherwise the sum of them would still look solid.
function Fading.Set(progress)
    fade = 0.12 + 0.88 * progress * progress
    for texture, strength in pairs(fadingTextures) do texture:SetAlpha(fade * strength) end
    for frame, bg in pairs(fadingBackdrops) do FadeBackdrop(frame, bg) end
end

-- Translations can be longer than the English text. A single line that does not fit is drawn smaller, down to this size,
-- and only what still does not fit is cut off.
local SMALLEST_TEXT = 0.8

local function Fit(text, room)
    if ns.language == "enUS" or room <= 0 or type(text.SetTextScale) ~= "function" then return end
    pcall(function()
        text:SetTextScale(1)
        local width = (text.GetUnboundedStringWidth or text.GetStringWidth)(text)
        if width > room then text:SetTextScale(math.max(SMALLEST_TEXT, room / width)) end
    end)
end

--- deps: log
function ns.CreateWidgets(deps)
    local log = deps.log
    local widgets = {}

    -- What a button says.
    local function LabelOf(button)
        local label = button.label or button.text or button
        if type(label) == "table" then label = type(label.GetText) == "function" and label:GetText() or nil end
        return type(label) == "string" and label ~= "" and log.Text(label) or "without a label"
    end

    --- Runs onClick(button, ...) with every click. The log tells what was clicked, and an error is reported.
    function widgets.OnClick(button, onClick)
        button:SetScript("OnClick", function(...)
            log.Trace("click: %s", LabelOf(button))
            local ok, err = ns.Try(onClick, ...)
            if not ok then log.ReportError("Button", err) end
        end)
    end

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
        if width and ns.language ~= "enUS" then
            local SetText = text.SetText
            function text:SetText(value)
                SetText(self, value)
                if not (self.CanWordWrap and self:CanWordWrap()) then Fit(self, self:GetWidth()) end
            end
        end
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

    function widgets.CreateInset(parent, x, y, width, height)
        local inset = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        inset:SetSize(width, height)
        inset:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        local bg = { 0.06, 0.04, 0.03, 0.84 }
        widgets.ApplyBackdrop(inset, { bg = bg, border = { 0.62, 0.45, 0.18, 0.80 } })
        Fading.AddBackdrop(inset, bg)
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
        if ns.language ~= "enUS" then
            local SetText = button.SetText
            function button:SetText(value)
                SetText(self, value)
                local label = self:GetFontString()
                if label then Fit(label, self:GetWidth() - 12) end
            end
        end
        button:SetText(text)
        if onClick then widgets.OnClick(button, onClick) end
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
        if onClick then widgets.OnClick(button, onClick) end
        if onEnter then widgets.AddTooltip(button, "ANCHOR_RIGHT", onEnter) end
        return button
    end

    --- "Page 2 of 5" between two arrows. onTurn(page) is called with the page to show. pager.Set(page, pages)
    --- updates it; pager.Turn(step) acts like an arrow and stops at the first and last page.
    function widgets.CreatePager(parent, width, onTurn)
        local pager, current, last = CreateFrame("Frame", nil, parent), 1, 1
        pager:SetSize(width, 26)
        local label = widgets.CreateText(pager, "GameFontHighlightSmall", "CENTER", pager, "CENTER", 0, 0, width - 60)
        label:SetJustifyH("CENTER")
        function pager.Turn(step)
            local page = math.max(1, math.min(last, current + step))
            if page ~= current then onTurn(page) end
        end
        local function CreateArrow(side, name, step)
            local arrow = CreateFrame("Button", nil, pager)
            local art = "Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "Page-"
            arrow:SetSize(26, 26)
            arrow:SetPoint(side, pager, side, 0, 0)
            arrow:SetNormalTexture(art .. "Up")
            arrow:SetPushedTexture(art .. "Down")
            arrow:SetDisabledTexture(art .. "Disabled")
            arrow:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
            arrow:SetScript("OnClick", function() pager.Turn(step) end)
            return arrow
        end
        pager.previous, pager.next = CreateArrow("LEFT", "Prev", -1), CreateArrow("RIGHT", "Next", 1)
        function pager.Set(page, pages)
            current, last = page, pages
            label:SetText(L("|cffc4b28ePage|r %d |cffc4b28eof|r %d", page, pages))
            pager.previous:SetEnabled(page > 1)
            pager.next:SetEnabled(page < pages)
        end
        return pager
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
        placeholder:SetText(L("Search name or note..."))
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

    ns.InstallDropdown(widgets)
    return widgets
end
