-- GrudgeHyper UI/TargetBadges.lua
-- Two display-only badges beside the target frame: GRUDGE, and the Vengeance status stacked under it.
-- They only ever describe the player the user selected, from local records.
local _, ns = ...

local Theme = ns.Theme

--- deps: widgets, players, queries, rivals, identity, units, settings, database, bus
function ns.CreateTargetBadges(deps)
    local widgets, players, queries, rivals = deps.widgets, deps.players, deps.queries, deps.rivals
    local identity, units, settings = deps.identity, deps.units, deps.settings
    local database, bus = deps.database, deps.bus
    local grudgeBadge, statusBadge
    local badges = {}

    local function AnchorToTarget(badge)
        badge:ClearAllPoints()
        if TargetFrame then
            badge:SetPoint("LEFT", TargetFrame, "RIGHT", 4, 14)
        else
            badge:SetPoint("CENTER", UIParent, "CENTER", 140, 120)
        end
    end

    local function CreateBadge(name, height, style)
        local badge = CreateFrame("Frame", ns.FRAME_PREFIX .. name, UIParent, "BackdropTemplate")
        badge:SetSize(108, height)
        badge:SetFrameStrata("HIGH")
        badge:EnableMouse(true)
        badge:Hide()
        widgets.ApplyBackdrop(badge, style)
        AnchorToTarget(badge)
        return badge
    end

    local function CreateGrudgeBadge()
        local badge = CreateBadge("TargetBadge", 28,
            { bg = { 0.20, 0.05, 0.05, 0.92 }, border = { 0.85, 0.45, 0.18, 0.95 } })
        local icon = badge:CreateTexture(nil, "ARTWORK")
        icon:SetSize(20, 20)
        icon:SetPoint("LEFT", badge, "LEFT", 5, 0)
        ns.Icons.Apply(icon, ns.Icons.TARGET_BADGE)
        widgets.RoundIcon(badge, icon, 20)
        widgets.CreateText(badge, "GameFontNormalSmall", "LEFT", icon, "RIGHT", 5, 0, 74):SetText("|cffff6655GRUDGE|r")
        widgets.AddTooltip(badge, "ANCHOR_RIGHT", function(self, tooltip)
            local entry = self.entry
            local tier, count = queries.Title(entry.key)
            local tally = players.Tally(entry.key)
            tooltip:SetText("|cffff6655On Grudge List|r")
            tooltip:AddLine(identity.Display(identity.DisplayKey(entry), entry.name, entry.realm), 1, 1, 1)
            tooltip:AddLine(string.format("Title: %s%s|r (%d death recap(s))", tier.color, tier.label, count), 0.9, 0.9, 0.9)
            tooltip:AddLine(string.format("Record: %d kill(s) / %d death(s)", tally.kills, tally.deaths), 0.9, 0.78, 0.45)
            if entry.note and entry.note ~= "" then
                tooltip:AddLine("Reason: " .. entry.note, 1, 0.85, 0.35, true)
            end
        end)
        return badge
    end

    local function CreateStatusBadge()
        local badge = CreateBadge("VengeanceBadge", 22,
            { edge = 10, bg = { 0.16, 0.04, 0.04, 0.92 }, border = { 0.70, 0.22, 0.18, 0.95 } })
        badge.label = widgets.CreateText(badge, "GameFontNormalSmall", "CENTER", badge, "CENTER", 0, 0, 100)
        badge.label:SetJustifyH("CENTER")
        widgets.AddTooltip(badge, "ANCHOR_RIGHT", function(self, tooltip)
            local item = self.item
            tooltip:SetText("|cffff6655Vengeance Hall|r")
            tooltip:AddLine(identity.Display(item.displayKey, item.name, item.realm), 1, 1, 1)
            tooltip:AddLine(string.format("Status: %s  |  Title: %s", item.status, item.titleLabel), 0.9, 0.9, 0.9)
            tooltip:AddLine(string.format("Confirmed deaths to them: %d  |  Your kills: %d", item.deaths, item.kills), 0.9, 0.78, 0.45)
            if item.activeCount > 0 then
                tooltip:AddLine(string.format("Outstanding Blood Debt: %d VP (%d record(s))", item.activeValue, item.activeCount), 1, 0.45, 0.35)
            end
            if item.lastAt > 0 then
                tooltip:AddLine("Last encounter: " .. Theme.Clock(item.lastAt), 0.7, 0.7, 0.7)
            end
            tooltip:AddLine("Local record only - visible to you alone.", 0.55, 0.55, 0.55)
        end)
        return badge
    end

    --- Re-evaluates both badges for the current target.
    function badges.Refresh()
        if not database.IsOpen() then
            return
        end
        grudgeBadge = grudgeBadge or CreateGrudgeBadge()
        statusBadge = statusBadge or CreateStatusBadge()
        local key, name, realm
        if units.IsPlayer("target") then
            key, name, realm = units.PlayerKey("target")
        end

        local entry = key and players.FindGrudge(key, name, realm) or nil
        local showGrudge = entry ~= nil and settings.Get("showTargetBadge") == true
        if showGrudge then grudgeBadge.entry = entry end
        grudgeBadge:SetShown(showGrudge)

        local item = key and settings.Get("vhTargetStatus") and rivals.Find(key, name, realm)
        if not item or item.status == "" then
            statusBadge:Hide()
            return
        end
        statusBadge.item = item
        statusBadge.label:SetText((Theme.STATUS_COLORS[item.status] or "|cffffffff") .. item.status .. "|r")
        if showGrudge then
            statusBadge:ClearAllPoints()
            statusBadge:SetPoint("TOPLEFT", grudgeBadge, "BOTTOMLEFT", 0, -2)
        else
            AnchorToTarget(statusBadge)
        end
        statusBadge:Show()
    end

    local E = ns.Events
    bus.SubscribeMany({
        E.TARGET_CHANGED, E.TARGET_STALE, E.GRUDGE_CHANGED, E.VENGEANCE_CHANGED,
        E.RULESET_CHANGED, E.DATA_RESET, E.WORLD_ENTERED,
    }, badges.Refresh, 10)
    bus.Subscribe(E.SETTING_CHANGED, function(setting)
        if setting == "showTargetBadge" or setting == "vhTargetStatus" then badges.Refresh() end
    end)

    return badges
end
