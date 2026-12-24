-- GrudgeHyper UI/Tabs/VengeanceShared.lua
-- Artwork, wording and tooltips shared by the Vengeance Hall sections.
local _, ns = ...

local Theme, Rules = ns.Theme, ns.VengeanceRules
local S = Rules.SCORING

local Shared = {}
ns.VengeanceUI = Shared

-- Artwork --------------------------------------------------------------------------------------------

local PANEL_TILE = 256 -- pixels of VH_PANEL, repeated without scaling

--- Background art filling a frame inside its border. Returns nil, leaving the plain look, while the file does
--- not exist. crop: optional { left, right, top, bottom } part of the image. isSolid: it ignores the window's opacity.
function Shared.AddArt(frame, path, crop, isSolid)
    local art = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    if art:SetTexture(path) == false then
        art:Hide()
        return nil
    end
    art:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
    art:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    if crop then art:SetTexCoord(unpack(crop)) end
    if not isSolid then ns.Fading.Add(art) end
    return art
end

--- Covers a panel of the given size with the shared, repeating panel art.
function Shared.AddPanelArt(frame, width, height)
    local art = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    if art:SetTexture(ns.Assets.VH_PANEL, "REPEAT", "REPEAT") == false then
        art:Hide()
        return
    end
    art:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
    art:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    art:SetTexCoord(0, (width - 6) / PANEL_TILE, 0, (height - 6) / PANEL_TILE)
    ns.Fading.Add(art)
end

function Shared.CreatePanel(widgets, parent, x, y, width, height)
    local panel = widgets.CreateInset(parent, x, y, width, height)
    Shared.AddPanelArt(panel, width, height)
    return panel
end

--- widgets.CreateList on the shared panel art.
function Shared.CreateList(widgets, parent, name, x, y, width, height, ...)
    local list = widgets.CreateList(parent, name, x, y, width, height, ...)
    Shared.AddPanelArt(list.inset, width, height)
    return list
end

--- Class icon in front of a dossier's name line, which was placed at x, y of parent.
function Shared.CreateClassIcon(parent, x, y)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y + 4)
    icon:Hide()
    return { texture = icon, parent = parent, x = x, y = y }
end

--- Shows the class beside the name, or only the name when the class is unknown.
function Shared.ShowClassIcon(icon, nameText, class)
    local isShown = ns.Icons.ApplyClass(icon.texture, class)
    nameText:ClearAllPoints()
    nameText:SetPoint("TOPLEFT", icon.parent, "TOPLEFT", isShown and icon.x + 30 or icon.x, icon.y)
end

--- Section title with an ornamental line below it; content starts 32 below y. Returns the title's text.
function Shared.CreateHeading(widgets, parent, x, y, width, title)
    local text = widgets.CreateText(parent, "GameFontNormal", "TOPLEFT", parent, "TOPLEFT", x + 2, y, width - 4)
    text:SetText("|cfff0d394" .. title .. "|r")
    local line = parent:CreateTexture(nil, "ARTWORK")
    if line:SetTexture(ns.Assets.VH_DIVIDER) == false then
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 20)
        line:SetSize(width, 1)
        line:SetColorTexture(0.76, 0.58, 0.24, 0.55)
    else
        -- Only the line is stretched; the skull at its left end keeps its shape.
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 14)
        line:SetSize(16, 16)
        line:SetTexCoord(16 / 512, 48 / 512, 0, 1)
        local rest = parent:CreateTexture(nil, "ARTWORK")
        rest:SetTexture(ns.Assets.VH_DIVIDER)
        rest:SetTexCoord(48 / 512, 1, 0, 1)
        rest:SetPoint("TOPLEFT", line, "TOPRIGHT", 0, 0)
        rest:SetSize(width - 16, 16)
    end
    return text
end

--- The thin line between two rows of a list.
function Shared.AddRowLine(row)
    local line = row:CreateTexture(nil, "BORDER")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, -1)
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, -1)
    line:SetColorTexture(0.62, 0.45, 0.18, 0.35)
end

--- Dark progress bar with the shared filling; values from 0 to 1.
function Shared.CreateBar(parent, width, height)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width, height)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    local hasArt = background:SetTexture(ns.Assets.VH_BAR_FILL) ~= false -- only to see whether the file exists
    background:SetColorTexture(0.025, 0.018, 0.015, 0.95)
    bar:SetStatusBarTexture(hasArt and ns.Assets.VH_BAR_FILL or "Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    return bar
end

-- Slots ---------------------------------------------------------------------------------------------

local SLOT_BRIGHT, SLOT_DARK = { 0.78, 0.58, 0.22, 0.95 }, { 0.40, 0.34, 0.26, 0.80 }

--- A clickable place for one player: icon, name, detail and status. fillTooltip(slot, tooltip)
function Shared.CreateSlot(widgets, parent, x, y, width, height, onClick, fillTooltip)
    local slot = CreateFrame("Button", nil, parent, "BackdropTemplate")
    local iconSize, top = math.min(60, height - 24), height / 2 - 24
    slot:SetSize(width, height)
    slot:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local bg = { 0.05, 0.04, 0.03, 0.92 }
    widgets.ApplyBackdrop(slot, { edge = 12, inset = 3, bg = bg, border = SLOT_BRIGHT })
    ns.Fading.AddBackdrop(slot, bg)
    slot.art = Shared.AddArt(slot, ns.Assets.VH_CARD, { 16 / 256, 240 / 256, 0, 1 })
    local hover = slot:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(0.90, 0.70, 0.30, 0.08)
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetSize(iconSize, iconSize)
    slot.icon:SetPoint("LEFT", slot, "LEFT", 14, 0)
    slot.name = widgets.CreateText(slot, "GameFontNormal", "TOPLEFT", slot, "TOPLEFT", iconSize + 28, -top, width - iconSize - 68)
    slot.detail = widgets.CreateText(slot, "GameFontHighlightSmall", "TOPLEFT", slot, "TOPLEFT", iconSize + 28, -top - 20, width - iconSize - 42)
    slot.status = widgets.CreateText(slot, "GameFontHighlightSmall", "TOPLEFT", slot, "TOPLEFT", iconSize + 28, -top - 38, width - iconSize - 42)
    slot:SetScript("OnClick", function() onClick(slot) end)
    widgets.AddTooltip(slot, "ANCHOR_LEFT", fillTooltip)
    return slot
end

--- A small X in the slot's corner that only shows while the mouse is over the slot. slot.canRemove turns it on.
function Shared.AddSlotRemove(widgets, slot, title, onRemove)
    local button = CreateFrame("Button", nil, slot, "UIPanelCloseButton")
    button:SetSize(24, 24)
    button:SetPoint("TOPRIGHT", slot, "TOPRIGHT", -4, -4)
    button:SetScript("OnClick", function() onRemove(slot) end)
    button:Hide()
    local function Update() button:SetShown(slot.canRemove == true and (slot:IsMouseOver() or button:IsMouseOver())) end
    widgets.AddTooltip(button, "ANCHOR_RIGHT", function(_, tooltip) tooltip:SetText(title, 1, 0.82, 0.35) end, Update)
    slot:HookScript("OnEnter", Update)
    slot:HookScript("OnLeave", Update)
    slot.remove, slot.UpdateRemove = button, Update
end

--- isFilled: a player is in it. isUsable: it is not locked or over.
function Shared.StyleSlot(widgets, slot, isFilled, isUsable)
    slot.icon:SetAlpha(isFilled and 1 or 0.3)
    widgets.SetBorderColor(slot, isUsable and SLOT_BRIGHT or SLOT_DARK)
    if slot.art then ns.Fading.Add(slot.art, isUsable and 1 or 0.45) end
end

-- Navigation bar -------------------------------------------------------------------------------------

local NAV_STYLES = {
    active = {
        bg = { 0.30, 0.16, 0.045, 1 }, border = { 1.0, 0.72, 0.25, 1 },
        text = { 1.0, 0.86, 0.55 }, icon = { 1, 1, 1, 1 },
    },
    idle = {
        bg = { 0.08, 0.045, 0.025, 0.96 }, border = { 0.48, 0.32, 0.14, 0.9 },
        text = { 0.78, 0.72, 0.62 }, icon = { 0.72, 0.66, 0.56, 0.9 },
    },
}
local NAV_HOVER_BORDER = { 0.95, 0.70, 0.28, 1 }
Shared.NAV_HEIGHT, Shared.NAV_BUTTON_HEIGHT, Shared.NAV_GAP = 48, 38, 8

function Shared.StyleNavButton(widgets, button, isActive)
    local style = isActive and NAV_STYLES.active or NAV_STYLES.idle
    widgets.ApplyBackdrop(button, { edge = 10, bg = style.bg, border = style.border })
    button.label:SetTextColor(unpack(style.text))
    button.icon:SetVertexColor(unpack(style.icon))
    if button.activeArt then button.activeArt:SetShown(isActive) end
    if button.idleArt then button.idleArt:SetShown(not isActive) end
end

--- Button of a navigation bar. item: { label, icon, tip }; isActive(): whether its page is open.
function Shared.CreateNavButton(widgets, bar, width, item, onClick, isActive)
    local button = CreateFrame("Button", nil, bar, "BackdropTemplate")
    button:SetSize(width, Shared.NAV_BUTTON_HEIGHT)
    button.idleArt = Shared.AddArt(button, ns.Assets.VH_NAV_IDLE, nil, true)
    button.activeArt = Shared.AddArt(button, ns.Assets.VH_NAV_ACTIVE, nil, true)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(24, 24)
    button.icon:SetPoint("LEFT", button, "LEFT", 9, 0)
    ns.Icons.Apply(button.icon, item.icon)
    button.label = widgets.CreateText(button, "GameFontNormal", "LEFT", button.icon, "RIGHT", 7, 0, width - 46)
    button.label:SetText(item.label)
    button:SetScript("OnClick", onClick)
    widgets.AddTooltip(button, "ANCHOR_TOP", function(self, tooltip)
        widgets.SetBorderColor(self, NAV_HOVER_BORDER)
        tooltip:SetText(item.label, 1, 0.82, 0.38)
        tooltip:AddLine(item.tip, 0.85, 0.82, 0.75, true)
    end, function(self)
        widgets.SetBorderColor(self, (isActive() and NAV_STYLES.active or NAV_STYLES.idle).border)
    end)
    return button
end

-- Pages inside of a page: smaller straps of leather with pointed ends instead of framed iron plates.
Shared.SUB_BUTTON_HEIGHT, Shared.SUB_GAP = 28, 4
local SUB_CUT = { 0.025, 0.975, 0.152, 0.848 } -- the strap in both images, without the empty space around it
local SUB_STYLES = {
    active = { text = { 1.0, 0.90, 0.62 }, icon = { 1, 1, 1, 1 }, fill = { 0.36, 0.20, 0.08, 0.9 } },
    idle = { text = { 0.70, 0.62, 0.50 }, icon = { 0.62, 0.57, 0.50, 0.85 }, fill = { 0.16, 0.10, 0.06, 0.7 } },
}

function Shared.StyleSubButton(button, isActive)
    local style = isActive and SUB_STYLES.active or SUB_STYLES.idle
    button.label:SetTextColor(unpack(style.text))
    button.icon:SetVertexColor(unpack(style.icon))
    if button.hasArt then
        button.back:SetTexture(isActive and ns.Assets.NAV_SUB_ACTIVE or ns.Assets.NAV_SUB_IDLE)
        button.back:SetTexCoord(unpack(SUB_CUT))
    else
        button.back:SetColorTexture(unpack(style.fill))
        button.line:SetShown(isActive)
    end
end

--- Button for a page inside of a page. item: { label, icon, tip }. Without the images it is a plain strip with a gold
--- line below the open page.
function Shared.CreateSubButton(widgets, bar, width, item, onClick)
    local button = CreateFrame("Button", nil, bar)
    button:SetSize(width, Shared.SUB_BUTTON_HEIGHT)
    button.back = button:CreateTexture(nil, "BACKGROUND", nil, 1)
    button.back:SetAllPoints()
    button.hasArt = button.back:SetTexture(ns.Assets.NAV_SUB_ACTIVE) ~= false and button.back:SetTexture(ns.Assets.NAV_SUB_IDLE) ~= false
    button.line = button:CreateTexture(nil, "BORDER")
    button.line:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    button.line:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    button.line:SetHeight(2)
    button.line:SetColorTexture(1.0, 0.72, 0.25, 1)
    button.line:Hide()
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    if button.hasArt then
        hover:SetTexture(ns.Assets.NAV_SUB_ACTIVE)
        hover:SetTexCoord(unpack(SUB_CUT))
        hover:SetBlendMode("ADD")
        hover:SetAlpha(0.35)
    else
        hover:SetColorTexture(0.90, 0.70, 0.30, 0.14)
    end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(16, 16)
    button.icon:SetPoint("LEFT", button, "LEFT", 16, 0)
    ns.Icons.Apply(button.icon, item.icon)
    button.label = widgets.CreateText(button, "GameFontNormalSmall", "LEFT", button.icon, "RIGHT", 6, 0, width - 50)
    button.label:SetText(item.label)
    button:SetScript("OnClick", onClick)
    widgets.AddTooltip(button, "ANCHOR_TOP", function(_, tooltip)
        tooltip:SetText(item.label, 1, 0.82, 0.38)
        tooltip:AddLine(item.tip, 0.85, 0.82, 0.75, true)
    end)
    return button
end

local ACTION_HEIGHT, ACTION_GAP = 54, 8
local ACTION_ICON, ACTION_ICON_GAP = 30, 6
local ACTION_FILL, ACTION_EDGE = { 0.24, 0.06, 0.04, 0.95 }, { 0.80, 0.58, 0.24, 1 }

-- An image whose ends keep their shape while its middle is stretched. Returns the three textures, or nil without the file.
local function CreateStretchedArt(button, path, sublevel, height)
    local parts, cap = {}, height / 2 -- each end is a quarter of the 2:1 image
    for i, cut in ipairs({ { 0, 0.25 }, { 0.25, 0.75 }, { 0.75, 1 } }) do
        local part = button:CreateTexture(nil, "BACKGROUND", nil, sublevel)
        if part:SetTexture(path) == false then
            part:Hide()
            return nil
        end
        part:SetTexCoord(cut[1], cut[2], 0, 1)
        part:SetPoint("TOPLEFT", button, i == 3 and "TOPRIGHT" or "TOPLEFT", i == 1 and 0 or i == 2 and cap or -cap, 0)
        part:SetPoint("BOTTOMRIGHT", button, i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", i == 1 and cap or i == 2 and -cap or 0, 0)
        parts[i] = part
    end
    return parts
end

--- Large buttons with icons, side by side. items: { label, icon, onClick, tip() }; without tip there is no tooltip. why(): why none of them can be used
--- right now, or nil. size: { height, icon } of a smaller group. Returns a frame without a look of its own; its buttons are
--- in frame.buttons, button:SetUsable(isUsable) turns one on or off and button:SetAction(label, icon) changes what it says.
--- The tooltip of a button that is off still tells why.
function Shared.CreateButtonGroup(widgets, parent, width, items, why, size)
    local height, iconSize = size and size.height or ACTION_HEIGHT, size and size.icon or ACTION_ICON
    local labelX = (iconSize + ACTION_ICON_GAP) / 2 -- centers the icon and the label together
    local group = CreateFrame("Frame", nil, parent)
    group:SetSize(width, height)
    group.buttons = {}
    local buttonWidth = (width - (#items - 1) * ACTION_GAP) / #items
    for i, item in ipairs(items) do
        local button = CreateFrame("Button", nil, group, "BackdropTemplate")
        button:SetSize(buttonWidth, height)
        button:SetPoint("LEFT", group, "LEFT", (i - 1) * (buttonWidth + ACTION_GAP), 0)
        if type(button.SetMotionScriptsWhileDisabled) == "function" then button:SetMotionScriptsWhileDisabled(true) end
        local back = CreateStretchedArt(button, ns.Assets.BT_ACTION, 0, height)
        -- Not on the HIGHLIGHT layer: that one is drawn above the label and the icon.
        local hover = back and CreateStretchedArt(button, ns.Assets.BT_ACTION_HOVER, 1, height)
        if not back then widgets.ApplyBackdrop(button, { edge = 14, bg = ACTION_FILL, border = ACTION_EDGE }) end
        if not hover then
            local light = button:CreateTexture(nil, "BACKGROUND", nil, 1)
            light:SetPoint("TOPLEFT", button, "TOPLEFT", 4, -4)
            light:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -4, 4)
            light:SetColorTexture(1.0, 0.55, 0.20, 0.16)
            hover = { light }
        end
        button.label = widgets.CreateText(button, "GameFontNormal", "CENTER", button, "CENTER", labelX, 0)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(iconSize, iconSize)
        button.icon:SetPoint("RIGHT", button.label, "LEFT", -ACTION_ICON_GAP, 0)
        function button:SetAction(label, icon)
            item.label = label
            self.label:SetText(label)
            ns.Icons.Apply(self.icon, icon)
        end
        button:SetAction(item.label, item.icon)
        local isUsable, isOver = true, false
        local function Press(offset) button.label:SetPoint("CENTER", button, "CENTER", labelX + offset, -offset) end
        local function ShowHover(value)
            isOver = value
            for _, part in ipairs(hover) do part:SetShown(isOver and isUsable) end
        end
        ShowHover(false)
        button:SetScript("OnMouseDown", function() if isUsable then Press(1) end end)
        button:SetScript("OnMouseUp", function() Press(0) end)
        button:SetScript("OnHide", function()
            Press(0)
            ShowHover(false)
        end)
        button:SetScript("OnClick", item.onClick)
        if item.tip then
            widgets.AddTooltip(button, "ANCHOR_TOP", function(_, tooltip)
                tooltip:SetText(item.label, 1.00, 0.78, 0.39)
                tooltip:AddLine(why and why() or item.tip(), 0.9, 0.9, 0.9, true)
            end)
        end
        button:HookScript("OnEnter", function() ShowHover(true) end)
        button:HookScript("OnLeave", function() ShowHover(false) end)
        function button:SetUsable(value)
            isUsable = value
            self:SetEnabled(value)
            self.icon:SetDesaturated(not value)
            self.icon:SetAlpha(value and 1 or 0.4)
            ShowHover(isOver)
            for _, part in ipairs(back or {}) do
                part:SetDesaturated(not value)
                part:SetAlpha(value and 1 or 0.6)
            end
            if not back then
                self:SetBackdropColor(unpack(value and ACTION_FILL or { 0.10, 0.08, 0.07, 0.85 }))
                self:SetBackdropBorderColor(unpack(value and ACTION_EDGE or { 0.40, 0.34, 0.26, 0.9 }))
            end
            if value then self.label:SetTextColor(1.0, 0.86, 0.45) else self.label:SetTextColor(0.55, 0.50, 0.44) end
        end
        group.buttons[i] = button
    end
    return group
end

--- The buttons below every dossier: Pardon, Pact Target, Guild Hunt. deps: grudges, wanted, nominations, pactTargets,
--- pactNaming, view. selected(): the record of the player shown, or nil. pardon: { onClick, tip() }.
--- frame.Update(canPardon) turns the buttons on or off.
function Shared.CreateDossierActions(widgets, parent, width, deps, selected, pardon)
    -- the enemy, or nil and the reason
    local function Enemy()
        local record = selected()
        if not record then return nil, "Pick a player first." end
        local isEnemy, why = deps.grudges.CanAdd(record)
        if not isEnemy then return nil, why end
        return deps.wanted.GrudgeEnemy(record)
    end
    local function CanName()
        local enemy, why = Enemy()
        if not enemy then return false, why end
        return deps.pactTargets.CanName(enemy, deps.view.pactSlot)
    end
    local function CanHunt()
        local enemy, why = Enemy()
        if not enemy then return false, why end
        return deps.wanted.CanNominate(enemy, true)
    end
    local function Tip(check, text)
        return function()
            local isOpen, why = check()
            return isOpen and text or why
        end
    end
    local icons = ns.Icons.DOSSIER
    local group = Shared.CreateButtonGroup(widgets, parent, width, {
        { label = "Pardon", icon = icons.pardon, onClick = pardon.onClick, tip = pardon.tip },
        { label = "Pact Target", icon = icons.pact, onClick = function()
            local enemy = Enemy()
            if enemy then deps.pactNaming.Ask(enemy) end
        end, tip = Tip(CanName, "Makes this player a target of your pact. You can change it at any time.") },
        { label = "Guild Hunt", icon = icons.hunt, onClick = function()
            local enemy = Enemy()
            if enemy then deps.nominations.Ask(enemy) end
        end, tip = Tip(CanHunt, "Puts this player on your guild's Hunt. You'll be asked first, because a nomination is final.") },
    }, function() if not selected() then return "Pick a player first." end end)
    function group.Update(canPardon)
        group.buttons[1]:SetUsable(canPardon)
        group.buttons[2]:SetUsable((CanName()))
        group.buttons[3]:SetUsable((CanHunt()))
    end
    return group
end

--- A small wax seal with a number in a button's corner; nothing for 0. Without the image the number goes into the
--- label instead.
function Shared.SetNavCount(widgets, button, label, count)
    if not button.count then
        local seal = button:CreateTexture(nil, "ARTWORK", nil, 7)
        seal:SetSize(22, 22)
        seal:SetPoint("CENTER", button, "TOPRIGHT", -6, -4)
        button.count = { seal = seal, hasArt = seal:SetTexture(ns.Assets.GV_COUNT) ~= false }
        button.count.text = widgets.CreateText(button, "GameFontHighlightSmall", "CENTER", seal, "CENTER", 0, 0, 22)
        button.count.text:SetJustifyH("CENTER")
    end
    local isShown = count > 0 and button.count.hasArt
    button.count.seal:SetShown(isShown)
    button.count.text:SetText(isShown and tostring(count) or "")
    button.label:SetText(count > 0 and not button.count.hasArt and string.format("%s (%d)", label, count) or label)
end

-- Wording and tooltips -------------------------------------------------------------------------------

function Shared.ClockOrNever(timestamp)
    return type(timestamp) == "number" and timestamp > 0 and Theme.Clock(timestamp) or "never"
end

function Shared.ZoneOrUnknown(zone)
    return type(zone) == "string" and zone ~= "" and zone or "unknown zone"
end

function Shared.FillHelpTooltip(tooltip)
    tooltip:SetText("|cfff0d394How Vengeance Points Work|r")
    tooltip:AddLine("Vengeance Points (VP) only exist in GrudgeHyper. They have nothing to do with honor or any other reward from Blizzard.", 0.9, 0.85, 0.75, true)
    tooltip:AddLine(string.format("+%d VP for an honorable kill. If it settles a Blood Debt you get +%d instead, and +%d for each debt settled (up to %d).",
        S.KILL, S.REVENGE_KILL, S.SETTLE_BONUS, S.MAX_SETTLE_BONUS_DEBTS), 0.8, 0.95, 0.6, true)
    tooltip:AddLine(string.format("+%d VP extra the first time you beat someone.", S.FIRST_VICTORY_BONUS), 0.8, 0.95, 0.6, true)
    tooltip:AddLine(string.format("-%d VP when another player kills you. You never lose more than %d to the same rival in 24 hours, or %d in a day, and you can't drop below 0.",
        S.DEATH_PENALTY, S.PENALTY_RIVAL_CAP, S.PENALTY_DAILY_CAP), 1, 0.6, 0.5, true)
    tooltip:AddLine("Farming doesn't pay. Kill the same player again within an hour and you get half, then a quarter, then nothing.", 0.9, 0.9, 0.9, true)
    tooltip:AddLine(string.format("After %d kills without revenge in a day, further ones pay half and no first-time extra. Revenge always pays in full.", S.FULL_KILLS_PER_DAY), 0.9, 0.9, 0.9, true)
    tooltip:AddLine("A player owes you a Blood Debt when the death recap makes it clear they killed you. Kill them later to settle it.", 0.9, 0.9, 0.9, true)
end

function Shared.CreateRivalTooltip(identity)
    return function(row, tooltip)
        local item = row.item
        tooltip:SetText(identity.Display(item.displayKey, item.name, item.realm))
        tooltip:AddLine(string.format("Status: %s  |  Title: %s", item.status ~= "" and item.status or "none", item.titleLabel), 1, 1, 1)
        tooltip:AddLine(string.format("Your record: %s  |  Revenge kills: %d", ns.Util.Record(item.kills, item.deaths), item.revengeKills), 0.92, 0.76, 0.36)
        tooltip:AddLine(string.format("Bounty: %d VP (%s)", item.activeValue, ns.Util.CountOf(item.activeCount, "open Blood Debt")), 1, 0.5, 0.4)
        tooltip:AddLine("Nemesis score: " .. item.score, 0.8, 0.8, 0.8)
        tooltip:AddLine("Last fight: " .. Shared.ClockOrNever(item.lastAt) .. " (" .. Shared.ZoneOrUnknown(item.zone) .. ")", 0.7, 0.7, 0.7)
        tooltip:AddLine("Only you can see this.", 0.55, 0.55, 0.55)
    end
end
