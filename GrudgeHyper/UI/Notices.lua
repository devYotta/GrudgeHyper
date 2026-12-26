-- GrudgeHyper UI/Notices.lua
-- The one look of every alert and notification outside the main window: a small flat card with an emblem, up to three
-- short lines and a thin bar for the time left. A card that needs an answer has a row of buttons below, and those the
-- user should press glow. Hovering a card shows the details. Where the cards stand is decided by UI/NoticeGroups.lua,
-- what they say by their own files.
local _, ns = ...

local L = ns.L
local Icons = ns.Icons
local PADDING = 10
local ICON, TEXT_X = 34, 54
local BUTTON_HEIGHT, BUTTON_GAP, BUTTON_ROW = 26, 6, 34
local LIST_TOP, LIST_ROW, LIST_ICON, MAX_ROWS = 26, 34, 26, 3
local MAX_BUTTONS = 3
local FADE_SECONDS, CONFIRM_SECONDS, COMBAT_CHECK_SECONDS = 0.4, 4, 1
local WHITE = "Interface\\Buttons\\WHITE8X8"
local GLOW_RGB = { 1.00, 0.80, 0.34 }
local GLOW_RINGS = { 0.95, 0.45, 0.18 } -- strength of the rings around a glowing button, from the inside out

--- deps: widgets, noticeGroups, settings, units, sounds, clock, log
function ns.CreateNotices(deps)
    local widgets, groups, settings, clock = deps.widgets, deps.noticeGroups, deps.settings, deps.clock
    local WIDTH, HEIGHT = groups.WIDTH, groups.HEIGHT
    local log = deps.log
    local notices = {}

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

    -- A soft golden frame around a button that breathes, so the user sees where an answer is needed.
    local function CreateGlow(button)
        local glow = CreateFrame("Frame", nil, button)
        glow:SetAllPoints()
        local r, g, b = GLOW_RGB[1], GLOW_RGB[2], GLOW_RGB[3]
        Fill(glow, "ARTWORK", 0, r, g, b, 0.20):SetAllPoints()
        for ring, strength in ipairs(GLOW_RINGS) do
            local out = (ring - 1) * 2
            for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
                local line, isFlat = Fill(glow, "OVERLAY", 0, r, g, b, strength), side == "TOP" or side == "BOTTOM"
                local first, last = isFlat and side .. "LEFT" or "TOP" .. side, isFlat and side .. "RIGHT" or "BOTTOM" .. side
                local x, y = side == "LEFT" and -out or side == "RIGHT" and out or 0, side == "TOP" and out or side == "BOTTOM" and -out or 0
                if isFlat then line:SetHeight(2) else line:SetWidth(2) end
                line:SetPoint(first, glow, first, x, y)
                line:SetPoint(last, glow, last, x, y)
            end
        end
        glow.pulse = glow:CreateAnimationGroup()
        glow.pulse:SetLooping("BOUNCE")
        local fade = glow.pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.15)
        fade:SetDuration(0.7)
        fade:SetSmoothing("IN_OUT")
        glow:Hide()
        return glow
    end

    local function CreateActionButton(parent, onClick)
        local button = CreateFrame("Button", nil, parent)
        button:SetHeight(BUTTON_HEIGHT)
        Fill(button, "BACKGROUND", 0, 1, 1, 1, 0.09):SetAllPoints()
        button.hover = Fill(button, "BACKGROUND", 1, 1, 0.82, 0.42, 0.28)
        button.hover:SetAllPoints()
        button.hover:Hide()
        button.text = widgets.CreateText(button, "GameFontHighlightSmall", "CENTER", button, "CENTER", 0, 0)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(BUTTON_HEIGHT - 8, BUTTON_HEIGHT - 8)
        button.icon:SetPoint("RIGHT", button.text, "LEFT", -4, 0)
        button.glow = CreateGlow(button)
        widgets.OnClick(button, function() onClick(button.action) end)
        widgets.AddTooltip(button, "ANCHOR_BOTTOM", function(_, tooltip)
            if not button.action or not button.action.tip then return end
            tooltip:SetText(button.action.label, 1.00, 0.78, 0.39)
            tooltip:AddLine(button.action.tip, 0.9, 0.9, 0.9, true)
        end)
        button:HookScript("OnEnter", function() button.hover:Show() end)
        button:HookScript("OnLeave", function() button.hover:Hide() end)
        return button
    end

    local function CreateClose(parent, onClick)
        local close = CreateFrame("Button", nil, parent)
        close:SetSize(24, 24)
        close:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -1)
        close:SetAlpha(0.6)
        local cross = widgets.CreateText(close, "GameFontHighlight", "CENTER", close, "CENTER", 0, 1, 16)
        cross:SetJustifyH("CENTER")
        cross:SetText("x")
        widgets.OnClick(close, onClick)
        widgets.AddTooltip(close, "ANCHOR_BOTTOM", function(_, tooltip) tooltip:SetText(close.label, 1.00, 0.78, 0.39) end)
        close:HookScript("OnEnter", function() close:SetAlpha(1) end)
        close:HookScript("OnLeave", function() close:SetAlpha(0.6) end)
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

    local function CreateCard(spec, frameName, onAction, onClose)
        local card = CreateFrame("Frame", ns.FRAME_PREFIX .. frameName, UIParent)
        card:SetSize(WIDTH, HEIGHT)
        card:SetFrameStrata("HIGH")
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
        card.icon:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -(HEIGHT - ICON) / 2)
        card.glow:SetPoint("CENTER", card.icon, "CENTER", 0, 0)
        card.title = widgets.CreateText(card, "GameFontNormal", "TOPLEFT", card, "TOPLEFT", TEXT_X, -8, 100)
        card.time = widgets.CreateText(card, "GameFontHighlightSmall", "TOPRIGHT", card, "TOPRIGHT", -28, -8, 44)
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
        for i = 1, MAX_BUTTONS do card.buttons[i] = CreateActionButton(card, onAction) end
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
        local hasButtons = content.actions ~= nil and #content.actions > 0
        card:SetSize(WIDTH, (rows and LIST_TOP + math.min(#rows, MAX_ROWS) * LIST_ROW + 6 or HEIGHT) + (hasButtons and BUTTON_ROW or 0))
        card.icon:SetShown(rows == nil)
        card.glow:SetShown(rows == nil)
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", card, "TOPLEFT", rows and 12 or TEXT_X, -8)
    end

    -- The buttons share the width of the card, longer labels get more of it.
    local function DrawButtons(card, content)
        local count, letters = math.min(content.actions and #content.actions or 0, MAX_BUTTONS), 0
        for i = 1, count do letters = letters + ns.Util.Letters(content.actions[i].label) + 5 end
        local free, x = WIDTH - 2 * PADDING - (count - 1) * BUTTON_GAP, PADDING
        for i, button in ipairs(card.buttons) do
            local action = i <= count and content.actions[i] or nil
            button.action, button.label = action, action and action.label or nil
            button:SetShown(action ~= nil)
            if action then
                local width = free * (ns.Util.Letters(action.label) + 5) / letters
                button:SetWidth(width)
                button:ClearAllPoints()
                button:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", x, 8)
                x = x + width + BUTTON_GAP
                button.text:SetText(action.label)
                button.text:ClearAllPoints()
                button.text:SetPoint("CENTER", button, "CENTER", action.icon and 11 or 0, 0)
                button.icon:SetShown(action.icon ~= nil)
                if action.icon then Icons.Apply(button.icon, action.icon) end
            end
            local isGlowing = action ~= nil and action.isWanted == true
            if isGlowing ~= button.glow:IsShown() then
                button.glow:SetShown(isGlowing)
                if isGlowing then button.glow.pulse:Play() else button.glow.pulse:Stop() end
            end
        end
        card.line:SetWidth(WIDTH - TEXT_X - PADDING)
        card.detail:SetWidth(WIDTH - TEXT_X - PADDING)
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
        card.title:SetWidth(WIDTH - TEXT_X - (content.left and 78 or 30))
        card.time:SetText(content.left and ns.AssistText.Timer(content.left) or "")
        card.line:SetText(content.line or "")
        card.detail:SetText(armed and "|cffff6655" .. armed .. "|r" or content.detail or "")
        card.tip = content.tip
        if card.close then card.close.label = content.closeLabel or L("Close") end
    end

    -- Cards ----------------------------------------------------------------------------------------

    --- Adds a kind of alert, which can have several cards at the same time.
    --- spec: { group, label, frameName, sound, soundSetting, isCalm, isPassive, onTick(), Sample() }
    --- group: an ID from UI/NoticeGroups.lua. sound: a key of ns.ALERT_SOUNDS. With
    --- soundSetting each new content plays it, otherwise its service does. isCalm: waits until the fight is over.
    --- isPassive: ignores the mouse. onTick: called every second while any card is shown. Sample(): the example of the edit mode.
    function notices.Create(spec)
        local notice, views = {}, {}
        local isEditing, elapsed = false, 0

        -- One card on screen keeps the time for all of them.
        local function TimeKeeper()
            for _, view in ipairs(views) do
                if view.IsShown() then return view end
            end
        end

        local function CreateView()
            local view = { item = { group = spec.group } }
            local item = view.item
            local card, content, shownKey -- shownKey: of the content on screen
            local remaining, longest = 0, 0
            local armed -- { label, at } of a button that wants a second click
            local isPausing = false
            local frameName = spec.frameName .. (#views > 0 and #views + 1 or "")

            function view.IsShown() return shownKey ~= nil end
            function view.Id() return content and (content.id or "only") end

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

            local function End(callback)
                view.Hide()
                if callback then callback() end
            end

            local function OnUpdate(_, delta)
                if isEditing or not content then return end
                if content.seconds then
                    -- The user can keep it open by holding the mouse over it.
                    if spec.isPassive or not card:IsMouseOver() then remaining = remaining - delta end
                    if remaining <= 0 then
                        if not spec.isPassive then log.Trace("alert %s: closed by itself, not answered", spec.frameName) end
                        return End(content.onExpire)
                    end
                    card:SetAlpha(math.min(1, remaining / FADE_SECONDS))
                    DrawTime(card, remaining, content.seconds)
                end
                if spec.onTick and view == TimeKeeper() then
                    elapsed = elapsed + delta
                    if elapsed >= 1 then
                        elapsed = 0
                        spec.onTick()
                    end
                end
            end

            local function Build()
                card = CreateCard(spec, frameName, OnAction, function()
                    if not isEditing and content then End(content.onClose) end
                end)
                card:SetScript("OnUpdate", OnUpdate)
                if not spec.isPassive then groups.MakeMovable(card, spec.group) end
            end

            function item.Height() return card:GetHeight() * groups.Scale() end
            function item.Move(offset)
                local scale = groups.Scale()
                card:SetScale(scale)
                card:ClearAllPoints()
                card:SetPoint("TOP", groups.Anchor(spec.group), "TOP", 0, offset / scale)
            end

            local function MustWait()
                return spec.isCalm and settings.Get("quietCombat") == true and deps.units.InCombat()
            end

            local function PutAway()
                shownKey = nil
                if card then card:Hide() end
            end

            local function Draw()
                if isEditing then return end
                if not content then
                    PutAway()
                    return groups.Leave(item)
                end
                local isNew = content.key ~= shownKey
                if isNew and MustWait() then
                    log.State("alert " .. frameName, "alert %s: waits for the end of the fight (%s)", spec.frameName, content.logTitle)
                    PutAway()
                    groups.Leave(item)
                    if isPausing then return end
                    isPausing = clock.After(COMBAT_CHECK_SECONDS, function()
                        isPausing = false
                        Draw()
                    end) ~= nil
                    return
                end
                if not card then Build() end
                if isNew then
                    remaining, longest, armed = content.seconds or 0, 0, nil
                    card:SetAlpha(1)
                end
                if armed and clock.Now() - armed.at > CONFIRM_SECONDS then armed = nil end
                DrawCard(card, content, armed and armed.text)
                longest = math.max(longest, content.total or content.left or 0)
                DrawTime(card, content.left or content.seconds and remaining, content.seconds or longest)
                item.isForced = content.isFirst == true
                if not groups.Enter(item) then -- the group is full
                    log.State("alert " .. frameName, "alert %s: waits for a free place (%s)", spec.frameName, content.logTitle)
                    return PutAway()
                end
                shownKey = content.key
                card:Show()
                if not isNew then return end
                log.State("alert " .. frameName, nil)
                log.Trace("alert %s: shown, %s, sound=%s", spec.frameName, content.logTitle, content.isSilent and "none" or spec.soundSetting and settings.Get(spec.soundSetting))
                card.appear:Stop()
                card.appear:Play()
                card.breathe:Stop()
                if content.isUrgent then card.breathe:Play() end
                if spec.soundSetting and settings.Get(spec.soundSetting) == true and not content.isSilent then deps.sounds.Alert(spec.sound, spec.isCalm) end
            end
            item.Admit = Draw

            function view.Show(newContent)
                -- For the log, while it is still known where the text came from.
                local isSame = content ~= nil and content.key == newContent.key
                newContent.logTitle = isSame and content.logTitle or log.Text(newContent.title)
                content = newContent
                Draw()
            end

            function view.Hide()
                content, armed = nil, nil
                Draw()
            end

            function view.Pause() if card then card:Hide() end end

            function view.Resume()
                shownKey = nil
                if content then content.isSilent = true end
                Draw()
            end

            function view.ShowSample(sample)
                if not card then Build() end
                card:SetAlpha(1)
                card.breathe:Stop()
                DrawCard(card, sample)
                card.tip = nil
                DrawTime(card, 0.6, 1)
                card:Show()
                return item
            end

            views[#views + 1] = view
            return view
        end

        -- The card with this content, or a free one when isNew.
        local function ViewFor(id, isNew)
            local free
            for _, view in ipairs(views) do
                if view.Id() == id then return view end
                if not view.Id() then free = free or view end
            end
            return isNew and (free or CreateView()) or nil
        end

        --- content: { id, key, rgb, title, icon, line, detail, rows, actions, left, total, seconds, isUrgent, isFirst, isSilent, tip,
        --- closeLabel, onClose(), onExpire() }. id: each one has its own card; without it there is only one. key: the same
        --- key updates the card, another one makes it appear anew. rows: a list of { icon, text, detail } instead of icon and
        --- lines. actions: up to three { label, icon, run(), tip, confirm, isWanted }; confirm: text that asks for a second
        --- click, isWanted: the button glows. left, total: seconds of a countdown the caller keeps. seconds: the card closes
        --- by itself. isFirst: never waits for a free place. tip: a title and lines for the tooltip.
        function notice.Show(content)
            ViewFor(content.id or "only", true).Show(content)
        end

        --- id: one card, or nil for all of them.
        function notice.Hide(id)
            for _, view in ipairs(views) do
                if view.Id() and (id == nil or view.Id() == id) then view.Hide() end
            end
        end

        --- Shows exactly these contents.
        function notice.Sync(contents)
            local isWanted = {}
            for _, content in ipairs(contents) do isWanted[content.id or "only"] = true end
            for _, view in ipairs(views) do
                if view.Id() and not isWanted[view.Id()] then view.Hide() end
            end
            for _, content in ipairs(contents) do notice.Show(content) end
        end

        function notice.Count()
            local count = 0
            for _, view in ipairs(views) do
                if view.Id() then count = count + 1 end
            end
            return count
        end

        groups.AddExample(spec.group, {
            label = spec.label, sound = spec.sound,
            SetEditing = function(value)
                isEditing = value
                for _, view in ipairs(views) do
                    if value then view.Pause() else view.Resume() end
                end
                return value and (views[1] or CreateView()).ShowSample(spec.Sample()) or nil
            end,
        })
        return notice
    end

    return notices
end
