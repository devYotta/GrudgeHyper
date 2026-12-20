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
--- not exist. crop: optional { left, right, top, bottom } part of the image.
function Shared.AddArt(frame, path, crop)
    local art = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    if art:SetTexture(path) == false then
        art:Hide()
        return nil
    end
    art:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
    art:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    if crop then art:SetTexCoord(unpack(crop)) end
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

--- Section title with an ornamental line below it; content starts 32 below y.
function Shared.CreateHeading(widgets, parent, x, y, width, title)
    widgets.CreateText(parent, "GameFontNormal", "TOPLEFT", parent, "TOPLEFT", x + 2, y, width - 4)
        :SetText("|cfff0d394" .. title .. "|r")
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

--- Button of a navigation bar. item: { label, icon, tip }; isActive(): whether its page is open. height: optional,
--- for a smaller bar.
function Shared.CreateNavButton(widgets, bar, width, item, onClick, isActive, height)
    local button = CreateFrame("Button", nil, bar, "BackdropTemplate")
    button:SetSize(width, height or Shared.NAV_BUTTON_HEIGHT)
    button.idleArt = Shared.AddArt(button, ns.Assets.VH_NAV_IDLE)
    button.activeArt = Shared.AddArt(button, ns.Assets.VH_NAV_ACTIVE)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    local iconSize = math.min(24, (height or Shared.NAV_BUTTON_HEIGHT) - 10)
    button.icon:SetSize(iconSize, iconSize)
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
