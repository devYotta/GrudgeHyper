-- GrudgeHyper UI/Tabs/VengeanceRecords.lua
-- Vengeance Hall sections that are plain lists: Achievements and the Chronicle.
local _, ns = ...

local ClockOrNever = ns.VengeanceUI.ClockOrNever
local CHRONICLE_ROWS = 200

--- deps: widgets, progress
function ns.CreateVengeanceAchievements(deps)
    local widgets, progress = deps.widgets, deps.progress
    local list
    local section = {}

    local function FillTooltip(row, tooltip)
        local item = row.item
        tooltip:SetText(item.definition.title)
        tooltip:AddLine(item.definition.desc, 1, 1, 1, true)
        tooltip:AddLine(string.format("Progress: %d / %d", item.current, item.definition.target), 0.9, 0.9, 0.9)
        if item.hint then tooltip:AddLine(item.hint, 0.55, 0.85, 1.0, true) end
        tooltip:AddLine("Cosmetic reward: epithet \"" .. tostring(item.definition.epithet) .. "\" (shown on the Overview).", 0.92, 0.76, 0.36, true)
        if item.unlocked then
            tooltip:AddLine("Unlocked " .. ClockOrNever(item.unlockedAt), 0.64, 0.89, 0.21)
        end
    end

    function section.Build(parent)
        widgets.CreateSectionHeader(parent, 0, 0, 828, "Vengeance Achievements (local & cosmetic - not Blizzard achievements)")
        list = widgets.CreateList(parent, "AchievementScroll", 0, -28, 828, 396, 24, nil, FillTooltip)
    end

    function section.Refresh(state)
        local items = {}
        for i, definition in ipairs(ns.VengeanceRules.ACHIEVEMENTS) do
            local record = state.achievements[definition.id]
            items[i] = {
                definition = definition, hint = progress.AchievementHint(state, definition), current = (progress.Achievement(state, definition)),
                unlocked = record ~= nil and record.unlocked == true, unlockedAt = record and record.unlockedAt,
            }
        end
        list.Set(items, function(row, item)
            row.activeBar:SetShown(item.unlocked)
            row.text:SetText(string.format("%s |cffffc864%s|r - %s  |cffc4b28e(%d/%d)%s|r",
                item.unlocked and "|cffa3e635[Unlocked]|r" or "|cff8899aa[Locked]|r",
                item.definition.title, item.definition.desc, item.current, item.definition.target,
                item.unlocked and ("  " .. ClockOrNever(item.unlockedAt)) or ""))
        end)
    end

    return section
end

--- deps: widgets, dialogs, rivals, vengeance
function ns.CreateVengeanceChronicle(deps)
    local widgets, dialogs, rivals, vengeance = deps.widgets, deps.dialogs, deps.rivals, deps.vengeance
    local list, emptyText
    local section = {}

    local function FillTooltip(row, tooltip)
        tooltip:SetText(ClockOrNever(row.item.t))
        tooltip:AddLine(row.item.text, 1, 1, 1, true)
    end

    local function ConfirmClear()
        dialogs.Confirm({
            title = "Clear Chronicle",
            message = "Remove all Chronicle entries on this ruleset? Your Vengeance Points, ranks, achievements, Blood Debts and statistics are NOT affected.",
            confirmLabel = "Clear Chronicle",
            onConfirm = vengeance.ClearChronicle,
        })
    end

    function section.Build(parent)
        widgets.CreateSectionHeader(parent, 0, 0, 680, "Chronicle of Revenge (generated only from recorded, confirmed events)")
        widgets.CreateButton(parent, 136, "Clear Chronicle", ConfirmClear)
            :SetPoint("TOPRIGHT", parent, "TOPLEFT", 828, 0)
        list = widgets.CreateList(parent, "ChronicleScroll", 0, -32, 828, 392, 34, nil, FillTooltip)
        emptyText = widgets.CreateWrappedText(list.inset, "GameFontDisableSmall", 14, -14, 740, 60)
        emptyText:SetText("Your chronicle is empty.\n\nEntries are written from confirmed honorable kills, recap-confirmed deaths, pardons, rank-ups and achievements. Nothing is invented.")
    end

    -- Chronicle sentences can be long: two wrapped lines per row instead of a clipped one.
    local function MakeTwoLine(row)
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -5)
        row.text:SetSize(774, 26)
        row.text:SetWordWrap(true)
        row.text:SetJustifyV("TOP")
        row.isTwoLine = true
    end

    function section.Refresh()
        local entries = rivals.Chronicle(CHRONICLE_ROWS)
        list.Set(entries, function(row, entry)
            if not row.isTwoLine then MakeTwoLine(row) end
            row.text:SetText(string.format("|cffc4b28e%s|r  %s", date("%m-%d %H:%M", entry.t), entry.text))
        end)
        emptyText:SetShown(#entries == 0)
    end

    return section
end
