-- GrudgeHyper UI/Notices.lua
-- The one look of every alert and notification outside the main window: a small flat card with an emblem, up to three
-- short lines, icon buttons and a thin bar for the time left. Hovering it shows the details. The user can move every
-- card (UI/NoticeEditor.lua); what a card says is decided by its own file.
local _, ns = ...

local Icons = ns.Icons
local WIDTH, HEIGHT, PADDING = 330, 58, 10
local ICON, TEXT_X = 34, 54
local BUTTON, BUTTON_GAP = 28, 4
local LIST_TOP, LIST_ROW, LIST_ICON, MAX_ROWS = 26, 34, 26, 3
local MAX_BUTTONS = 3
local FADE_SECONDS, CONFIRM_SECONDS, COMBAT_CHECK_SECONDS = 0.4, 4, 1
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- Default places: middle of the upper edge, measured from the middle of the screen's upper edge.
local PLACES = {
    banner = { 0, -46 }, popup = { 0, -232 }, rally = { 0, -308 },
    kindred = { -440, -150 }, pact = { -440, -226 }, reward = { -440, -302 }, killer = { -440, -378 },
    nearby = { 440, -150 }, corpse = { 440, -302 },
}

--- deps: widgets, settings, units, sounds, clock, bus
function ns.CreateNotices(deps)
    local widgets, settings, clock = deps.widgets, deps.settings, deps.clock
    local spots, byId = {}, {}
    local notices = {}

    -- Places ---------------------------------------------------------------------------------------

    local function Scale()
        return ns.Util.Clamp(settings.Number("noticeSize"), settings.Number("minNoticeSize"), settings.Number("maxNoticeSize")) / 100
    end

    --- Where the middle of an element's upper edge belongs, from the middle of the screen's upper edge.
    function notices.Place(id)
        local x, y = settings.NoticePlace(id)
        if x then return x, y end
        return PLACES[id][1], PLACES[id][2]
    end

    --- Adds something the user can move. spot: { id, label, sound, Frame(), Arrange(), SetEditing(isEditing) }
    function notices.AddSpot(spot)
        spots[#spots + 1], byId[spot.id] = spot, spot
    end

    function notices.Spots() return spots end

    --- Saves where the user dropped the element. Near the middle of the screen it snaps to it.
    function notices.SavePlace(id)
        local frame = byId[id].Frame()
        local scale, x, top = frame:GetScale(), frame:GetCenter(), frame:GetTop()
        if x and top then
            x, top = x * scale - UIParent:GetWidth() / 2, top * scale - UIParent:GetHeight()
            settings.SetNoticePlace(id, math.abs(x) < 12 and 0 or ns.Util.Round(x), math.min(0, ns.Util.Round(top)))
        end
        byId[id].Arrange()
    end

    --- id: one element, or nil for all of them.
    function notices.ResetPlace(id)
        for _, spot in ipairs(spots) do
            if not id or spot.id == id then
                settings.SetNoticePlace(spot.id, nil)
                spot.Arrange()
            end
        end
    end

    --- Lets a frame be moved; it is saved when it is dropped.
    function notices.MakeMovable(frame, handle, id)
        frame:SetMovable(true)
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", function() frame:StartMoving() end)
        handle:SetScript("OnDragStop", function()
            frame:StopMovingOrSizing()
            if type(frame.SetUserPlaced) == "function" then frame:SetUserPlaced(false) end -- the addon saves the place itself
            notices.SavePlace(id)
        end)
    end

    -- Parts ----------------------------------------------------------------------------------------

    local function Fill(parent, layer, sublevel, r, g, b, a)
        local texture = parent:CreateTexture(nil, layer, nil, sublevel)
        texture:SetColorTexture(r, g, b, a)
        return texture
    end

    -- Accent color that runs out to the right. Without gradients the card stays plain.
    local function ApplyWash(texture, r, g, b)
        local ok = type(texture.SetGradient) == "function" and type(CreateColor) == "function"
            and pcall(texture.SetGradient, texture, "HORIZONTAL", CreateColor(r, g, b, 0.26), CreateColor(r, g, b, 0))
        texture:SetShown(ok == true)
    end

    local function CreateIconButton(parent, onClick)
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(BUTTON, BUTTON)
        Fill(button, "BACKGROUND", 0, 1, 1, 1, 0.07):SetAllPoints()
        button.hover = Fill(button, "BACKGROUND", 1, 1, 0.82, 0.42, 0.28)
        button.hover:SetAllPoints()
        button.hover:Hide()
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(BUTTON - 6, BUTTON - 6)
        button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
        button:SetScript("OnClick", function() onClick(button.action) end)
        widgets.AddTooltip(button, "ANCHOR_BOTTOM", function(_, tooltip)
            tooltip:SetText(button.label, 1.00, 0.78, 0.39)
            if button.action and button.action.tip then tooltip:AddLine(button.action.tip, 0.9, 0.9, 0.9, true) end
        end)
        button:HookScript("OnEnter", function() button.hover:Show() end)
        button:HookScript("OnLeave", function() button.hover:Hide() end)
        return button
    end

    local function CreateClose(parent, onClick)
        local close = CreateFrame("Button", nil, parent)
        close:SetSize(20, 20)
        close:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -3, -2)
        close:SetAlpha(0.5)
        local cross = widgets.CreateText(close, "GameFontHighlight", "CENTER", close, "CENTER", 0, 1, 16)
        cross:SetJustifyH("CENTER")
        cross:SetText("x")
        close:SetScript("OnClick", onClick)
        widgets.AddTooltip(close, "ANCHOR_BOTTOM", function(_, tooltip) tooltip:SetText(close.label, 1.00, 0.78, 0.39) end)
        close:HookScript("OnEnter", function() close:SetAlpha(1) end)
        close:HookScript("OnLeave", function() close:SetAlpha(0.5) end)
        return close
    end

    local function CreateMotion(card)
        card.appear = card:CreateAnimationGroup()
        local fade = card.appear:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        fade:SetDuration(0.22)
        -- Up at once, then down into place.
        for order, step in ipairs({ { 10, 0 }, { -10, 0.22 } }) do
            local move = card.appear:CreateAnimation("Translation")
            move:SetOffset(0, step[1])
            move:SetDuration(step[2])
            move:SetOrder(order)
        end
        fade:SetOrder(2)
        card.breathe = card.glow:CreateAnimationGroup()
        card.breathe:SetLooping("BOUNCE")
        local pulse = card.breathe:CreateAnimation("Alpha")
        pulse:SetFromAlpha(1)
        pulse:SetToAlpha(0.3)
        pulse:SetDuration(0.9)
        pulse:SetSmoothing("IN_OUT")
    end

    local function CreateCard(spec, onAction, onClose)
        local card = CreateFrame("Frame", ns.FRAME_PREFIX .. spec.frameName, UIParent)
        card:SetSize(WIDTH, HEIGHT)
        card:SetFrameStrata("HIGH")
        card:SetClampedToScreen(true)
        card:Hide()
        Fill(card, "BACKGROUND", 0, 0.045, 0.038, 0.034, 0.90):SetAllPoints()
        card.wash = card:CreateTexture(nil, "BACKGROUND", nil, 1)
        card.wash:SetTexture(WHITE)
        card.wash:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
        card.wash:SetPoint("BOTTOMRIGHT", card, "BOTTOM", 30, 0)
        for _, side in ipairs({ "TOP", "BOTTOM" }) do
            local line = Fill(card, "BORDER", 0, 1, 0.9, 0.7, 0.12)
            line:SetHeight(1)
            line:SetPoint(side .. "LEFT", card, side .. "LEFT", 0, 0)
            line:SetPoint(side .. "RIGHT", card, side .. "RIGHT", 0, 0)
        end
        card.edge = Fill(card, "ARTWORK", 0, 1, 1, 1, 1)
        card.edge:SetWidth(3)
        card.edge:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
        card.edge:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
        card.bar = Fill(card, "ARTWORK", 1, 1, 1, 1, 1)
        card.bar:SetHeight(2)
        card.bar:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)

        card.glow = card:CreateTexture(nil, "BORDER", nil, 1)
        card.glow:SetTexture(ns.Assets.VH_RANK_GLOW)
        card.glow:SetBlendMode("ADD")
        card.glow:SetSize(ICON * 1.7, ICON * 1.7)
        card.icon = card:CreateTexture(nil, "ARTWORK", nil, 1)
        card.icon:SetSize(ICON, ICON)
        card.icon:SetPoint("LEFT", card, "LEFT", 12, 0)
        card.glow:SetPoint("CENTER", card.icon, "CENTER", 0, 0)
        card.title = widgets.CreateText(card, "GameFontNormal", "TOPLEFT", card, "TOPLEFT", TEXT_X, -8, 100)
        card.time = widgets.CreateText(card, "GameFontHighlightSmall", "TOPRIGHT", card, "TOPRIGHT", -26, -8, 44)
        card.time:SetJustifyH("RIGHT")
        card.line = widgets.CreateText(card, "GameFontHighlightSmall", "TOPLEFT", card, "TOPLEFT", TEXT_X, -25, 100)
        card.detail = widgets.CreateText(card, "GameFontDisableSmall", "TOPLEFT", card, "TOPLEFT", TEXT_X, -39, 100)
        card.rows, card.buttons = {}, {}
        for i = 1, MAX_ROWS do
            local row, y = {}, -LIST_TOP - (i - 1) * LIST_ROW
            row.icon = card:CreateTexture(nil, "ARTWORK", nil, 1)
            row.icon:SetSize(LIST_ICON, LIST_ICON)
            row.icon:SetPoint("TOPLEFT", card, "TOPLEFT", 12, y - 2)
            row.text = widgets.CreateText(card, "GameFontHighlightSmall", "TOPLEFT", card, "TOPLEFT", 46, y - 3, WIDTH - 56)
            row.detail = widgets.CreateText(card, "GameFontDisableSmall", "TOPLEFT", card, "TOPLEFT", 46, y - 16, WIDTH - 56)
            card.rows[i] = row
        end
        CreateMotion(card)
        if spec.isPassive then
            card:EnableMouse(false)
            return card
        end
        for i = 1, MAX_BUTTONS do card.buttons[i] = CreateIconButton(card, onAction) end
        card.close = CreateClose(card, onClose)
        card:EnableMouse(true)
        widgets.AddTooltip(card, "ANCHOR_BOTTOM", function(self, tooltip)
            if not self.tip then return end
            tooltip:SetText(self.tip[1], 1.00, 0.78, 0.39)
            for i = 2, #self.tip do tooltip:AddLine(self.tip[i], 0.9, 0.9, 0.9, true) end
        end)
        return card
    end

    -- Drawing --------------------------------------------------------------------------------------

    local function DrawRows(card, content)
        local rows = content.rows
        for i, row in ipairs(card.rows) do
            local item = rows and rows[i]
            row.icon:SetShown(item ~= nil)
            if item then Icons.Apply(row.icon, item.icon) end
            row.text:SetText(item and item.text or "")
            row.detail:SetText(item and item.detail or "")
        end
        card:SetSize(WIDTH, rows and LIST_TOP + math.min(#rows, MAX_ROWS) * LIST_ROW + 6 or HEIGHT)
        card.icon:SetShown(rows == nil)
        card.glow:SetShown(rows == nil)
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", card, "TOPLEFT", rows and 12 or TEXT_X, -8)
    end

    local function DrawButtons(card, content)
        local count = math.min(content.actions and #content.actions or 0, MAX_BUTTONS)
        for i, button in ipairs(card.buttons) do
            local action = i <= count and content.actions[i] or nil
            button.action, button.label = action, action and action.label or nil
            button:SetShown(action ~= nil)
            if action then
                button:ClearAllPoints()
                button:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -PADDING - (count - i) * (BUTTON + BUTTON_GAP), 8)
                Icons.Apply(button.icon, action.icon)
            end
        end
        local width = WIDTH - TEXT_X - PADDING - count * (BUTTON + BUTTON_GAP)
        card.line:SetWidth(width)
        card.detail:SetWidth(width)
    end

    local function DrawTime(card, left, total)
        local share = left and total and total > 0 and ns.Util.Clamp(left / total, 0, 1) or 0
        card.bar:SetShown(share > 0)
        if share > 0 then card.bar:SetWidth(WIDTH * share) end
    end

    local function DrawCard(card, content, armed)
        local r, g, b = content.rgb[1], content.rgb[2], content.rgb[3]
        ApplyWash(card.wash, r, g, b)
        card.edge:SetColorTexture(r, g, b, 1)
        card.bar:SetColorTexture(r, g, b, 0.85)
        card.glow:SetVertexColor(r, g, b, 0.55)
        DrawRows(card, content)
        DrawButtons(card, content)
        if content.icon then Icons.Apply(card.icon, content.icon) end
        card.title:SetText(content.title)
        card.title:SetTextColor(r + (1 - r) * 0.35, g + (1 - g) * 0.35, b + (1 - b) * 0.35)
        card.title:SetWidth(WIDTH - TEXT_X - (content.left and 74 or 28))
        card.time:SetText(content.left and ns.AssistText.Timer(content.left) or "")
        card.line:SetText(content.line or "")
        card.detail:SetText(armed and "|cffff6655" .. armed .. "|r" or content.detail or "")
        card.tip = content.tip
        if card.close then card.close.label = content.closeLabel or "Close" end
    end

    -- Cards ----------------------------------------------------------------------------------------

    --- spec: { id, label, frameName, sound, soundSetting, isCalm, isPassive, onTick(), Sample() }
    --- sound: a key of ns.ALERT_SOUNDS. A card with soundSetting plays it for each new content, otherwise its service does.
    --- isCalm: waits until the fight is over. isPassive: ignores the mouse. onTick: called every second while it is shown.
    --- Sample(): the content shown while the user moves the cards.
    function notices.Create(spec)
        local notice = {}
        local card, content, shownKey -- shownKey: of the content on screen
        local remaining, longest = 0, 0
        local armed -- { label, at } of a button that wants a second click
        local isEditing, isWaiting, elapsed = false, false, 0

        local function Arrange()
            if not card then return end
            local scale, x, y = Scale(), notices.Place(spec.id)
            card:SetScale(scale)
            card:ClearAllPoints()
            card:SetPoint("TOP", UIParent, "TOP", x / scale, y / scale)
        end

        local function OnAction(action)
            if isEditing or not action then return end
            if action.confirm and not (armed and armed.label == action.label and clock.Now() - armed.at <= CONFIRM_SECONDS) then
                armed = { label = action.label, at = clock.Now(), text = action.confirm }
                DrawCard(card, content, armed.text)
                return
            end
            armed = nil
            action.run()
        end

        local function Leave(callback)
            notice.Hide()
            if callback then callback() end
        end

        local function OnUpdate(_, delta)
            if isEditing or not content then return end
            if content.seconds then
                -- The user can keep it open by holding the mouse over it.
                if spec.isPassive or not card:IsMouseOver() then remaining = remaining - delta end
                if remaining <= 0 then return Leave(content.onExpire) end
                card:SetAlpha(math.min(1, remaining / FADE_SECONDS))
                DrawTime(card, remaining, content.seconds)
            end
            elapsed = elapsed + delta
            if elapsed >= 1 then
                elapsed = 0
                if spec.onTick then spec.onTick() end
            end
        end

        local function Build()
            card = CreateCard(spec, OnAction, function()
                if not isEditing and content then Leave(content.onClose) end
            end)
            card:SetScript("OnUpdate", OnUpdate)
            if not spec.isPassive then notices.MakeMovable(card, card, spec.id) end
            Arrange()
        end

        local function MustWait()
            return spec.isCalm and settings.Get("quietCombat") == true and deps.units.InCombat()
        end

        local function Draw()
            if isEditing then return end
            if not content then
                shownKey = nil
                if card then card:Hide() end
                return
            end
            local isNew = content.key ~= shownKey
            if isNew and MustWait() then
                if card then card:Hide() end
                shownKey = nil
                if isWaiting then return end
                isWaiting = clock.After(COMBAT_CHECK_SECONDS, function()
                    isWaiting = false
                    Draw()
                end) ~= nil
                return
            end
            if not card then Build() end
            if isNew then
                shownKey, remaining, longest, armed, elapsed = content.key, content.seconds or 0, 0, nil, 0
                card:SetAlpha(1)
            end
            if armed and clock.Now() - armed.at > CONFIRM_SECONDS then armed = nil end
            DrawCard(card, content, armed and armed.text)
            longest = math.max(longest, content.total or content.left or 0)
            DrawTime(card, content.left or content.seconds and remaining, content.seconds or longest)
            card:Show()
            if not isNew then return end
            card.appear:Stop()
            card.appear:Play()
            card.breathe:Stop()
            if content.isUrgent then card.breathe:Play() end
            if spec.soundSetting and settings.Get(spec.soundSetting) == true and not content.isSilent then deps.sounds.Alert(spec.sound, spec.isCalm) end
        end

        --- content: { key, rgb, title, icon, line, detail, rows, actions, left, total, seconds, isUrgent, isSilent, tip,
        --- closeLabel, onClose(), onExpire() }. key: the same key updates the card, another one makes it appear anew.
        --- rows: a list of { icon, text, detail } instead of icon and lines. actions: { label, icon, run(), tip, confirm };
        --- confirm: text that asks for a second click. left, total: seconds of a countdown the caller keeps. seconds: the
        --- card closes by itself. tip: a title and lines for the tooltip.
        function notice.Show(newContent)
            content = newContent
            Draw()
        end

        function notice.Hide()
            content, armed = nil, nil
            Draw()
        end

        notices.AddSpot({
            id = spec.id, label = spec.label, sound = spec.sound, Arrange = Arrange,
            Frame = function() return card end,
            SetEditing = function(value)
                if value and not card then Build() end
                isEditing = value
                if value then
                    local sample = spec.Sample()
                    card:SetAlpha(1)
                    card.breathe:Stop()
                    DrawCard(card, sample)
                    card.tip = nil
                    DrawTime(card, 0.6, 1)
                    card:Show()
                elseif card then
                    shownKey = nil
                    if content then content.isSilent = true end
                    Draw()
                end
            end,
        })
        return notice
    end

    deps.bus.Subscribe(ns.Events.SETTING_CHANGED, function(key)
        if key ~= "noticeSize" then return end
        for _, spot in ipairs(spots) do spot.Arrange() end
    end)
    deps.bus.Subscribe(ns.Events.DATA_RESET, function()
        for _, spot in ipairs(spots) do spot.Arrange() end
    end)

    return notices
end
