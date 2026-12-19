-- GrudgeHyper UI/Tabs/VengeanceShared.lua
-- Wording, icons and tooltips shared by the Vengeance Hall sections.
local _, ns = ...

local Theme, Rules = ns.Theme, ns.VengeanceRules
local S, SCORE = Rules.SCORING, Rules.NEMESIS.SCORE

local Shared = {
    ICONS = {
        coin = "Interface\\Icons\\INV_Misc_Coin_01",
        victory = "Interface\\Icons\\Ability_Warrior_Revenge",
        debt = "Interface\\Icons\\INV_Misc_Note_01",
        nemesis = "Interface\\Icons\\INV_Sword_27",
        skull = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    },
}
ns.VengeanceUI = Shared

--- Optional artwork in Assets\Vengeance, used only when VengeanceRules.CUSTOM_ART is on.
function Shared.Art(name, builtIn)
    if Rules.CUSTOM_ART then
        return ns.MEDIA_PATH .. "Assets\\Vengeance\\" .. name
    end
    return builtIn
end

function Shared.ClockOrNever(timestamp)
    return type(timestamp) == "number" and timestamp > 0 and Theme.Clock(timestamp) or "never"
end

function Shared.ZoneOrUnknown(zone)
    return type(zone) == "string" and zone ~= "" and zone or "unknown zone"
end

function Shared.FillHelpTooltip(tooltip)
    tooltip:SetText("|cfff0d394Vengeance Points & Blood Debts|r")
    tooltip:AddLine("VP is a local, non-tradable addon score - not honor, gold, reputation or a Blizzard achievement.", 0.9, 0.85, 0.75, true)
    tooltip:AddLine(string.format("+%d VP per confirmed honorable kill; +%d (instead) when it settles a Blood Debt, plus +%d per debt settled (max %d per kill).",
        S.KILL, S.REVENGE_KILL, S.SETTLE_BONUS, S.MAX_SETTLE_BONUS_DEBTS), 0.8, 0.95, 0.6, true)
    tooltip:AddLine(string.format("+%d one-time bonus for your first victory over each rival.", S.FIRST_VICTORY_BONUS), 0.8, 0.95, 0.6, true)
    tooltip:AddLine(string.format("-%d VP when a recap-confirmed player is the clear primary source of your death (capped: %d per rival / %d per day). VP never drops below 0.",
        S.DEATH_PENALTY, S.PENALTY_RIVAL_CAP, S.PENALTY_DAILY_CAP), 1, 0.6, 0.5, true)
    tooltip:AddLine("Repeat kills of the same player within an hour pay 100% / 50% / 25% / 0%.", 0.9, 0.9, 0.9, true)
    tooltip:AddLine("A Blood Debt is created only from recap-confirmed evidence. [Possible] candidates never create debts or penalties. Settle it with a later honorable kill on the same player (same realm).", 0.9, 0.9, 0.9, true)
end

function Shared.CreateRivalTooltip(identity)
    return function(row, tooltip)
        local item = row.item
        tooltip:SetText(identity.Display(item.displayKey, item.name, item.realm))
        tooltip:AddLine(string.format("Status: %s  |  Title: %s", item.status ~= "" and item.status or "none", item.titleLabel), 1, 1, 1)
        tooltip:AddLine(string.format("Confirmed deaths to them: %d  |  Your kills: %d  |  Revenge kills: %d", item.deaths, item.kills, item.revengeKills), 0.92, 0.76, 0.36)
        tooltip:AddLine(string.format("Outstanding Blood Debt: %d VP (%d active)", item.activeValue, item.activeCount), 1, 0.5, 0.4)
        tooltip:AddLine(string.format("Nemesis Score: %d (deaths x%d + revenge x%d + active debts x%d)",
            item.score, SCORE.DEATH, SCORE.REVENGE, SCORE.ACTIVE_DEBT), 0.8, 0.8, 0.8)
        tooltip:AddLine("Last: " .. Shared.ClockOrNever(item.lastAt) .. " (" .. Shared.ZoneOrUnknown(item.zone) .. ")", 0.7, 0.7, 0.7)
        tooltip:AddLine("Local record only - never shared with other players.", 0.55, 0.55, 0.55)
    end
end
