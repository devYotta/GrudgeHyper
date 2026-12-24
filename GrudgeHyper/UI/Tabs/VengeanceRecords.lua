-- GrudgeHyper UI/Tabs/VengeanceRecords.lua
-- Vengeance Hall sections that are plain lists: Achievements and the Chronicle.
local _, ns = ...

local L = ns.L
local Shared, Icons = ns.VengeanceUI, ns.Icons
local ClockOrNever = Shared.ClockOrNever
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
        tooltip:AddLine(L("Progress: %d / %d", item.current, item.definition.target), 0.9, 0.9, 0.9)
        if item.hint then tooltip:AddLine(item.hint, 0.55, 0.85, 1.0, true) end
        tooltip:AddLine(L("Epithet: %s", tostring(item.definition.epithet)), 0.92, 0.76, 0.36, true)
        if item.unlocked then
            tooltip:AddLine(L("Unlocked %s", ClockOrNever(item.unlockedAt)), 0.64, 0.89, 0.21)
        end
    end

    function section.Build(parent)
        Shared.CreateHeading(widgets, parent, 0, 0, 828, L("Achievements"))
        list = widgets.CreateList(parent, "AchievementScroll", 0, -32, 828, 378, 60, nil, FillTooltip)
        Shared.AddPanelArt(list.inset, 828, 378)
    end

    -- Medal on the left, title and description in the middle, progress on the right.
    local function MakeCard(row)
        row.medal = row:CreateTexture(nil, "ARTWORK")
        row.medal:SetSize(44, 44)
        row.medal:SetPoint("LEFT", row, "LEFT", 16, 0)
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 76, -12)
        row.text:SetWidth(440)
        row.text:SetFontObject("GameFontNormalLarge")
        row.desc = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 76, -35, 450)
        row.status = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -18, -16, 230)
        row.status:SetJustifyH("RIGHT")
        row.bar = Shared.CreateBar(row, 230, 8)
        row.bar:SetPoint("TOPRIGHT", row, "TOPRIGHT", -18, -36)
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
            if not row.medal then MakeCard(row) end
            local definition = item.definition
            row.activeBar:SetShown(item.unlocked)
            Icons.Apply(row.medal, item.unlocked and Icons.MEDAL.unlocked or Icons.MEDAL.locked)
            row.text:SetText((item.unlocked and "|cffffc864" or "|cffb9a58c") .. definition.title .. "|r")
            row.desc:SetText(definition.desc)
            row.status:SetText(item.unlocked and (L("|cffa3e635Unlocked|r  %s", ClockOrNever(item.unlockedAt)))
                or string.format("|cffc4b28e%d / %d|r", item.current, definition.target))
            row.bar:SetValue(item.unlocked and 1 or item.current / definition.target)
            if item.unlocked then
                row.bar:SetStatusBarColor(0.95, 0.70, 0.22, 1)
            else
                row.bar:SetStatusBarColor(0.66, 0.20, 0.14, 1)
            end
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
            title = L("Clear the Chronicle?"),
            message = L("This erases every entry on this ruleset. Your points, rank, achievements and Blood Debts stay."),
            confirmLabel = L("Erase It"),
            onConfirm = vengeance.ClearChronicle,
        })
    end

    function section.Build(parent)
        Shared.CreateHeading(widgets, parent, 0, 0, 680, L("The Chronicle"))
        widgets.CreateButton(parent, 136, L("Clear Chronicle"), ConfirmClear)
            :SetPoint("TOPRIGHT", parent, "TOPLEFT", 828, 0)
        list = widgets.CreateList(parent, "ChronicleScroll", 0, -32, 828, 378, 44, nil, FillTooltip)
        Shared.AddPanelArt(list.inset, 828, 378)
        emptyText = widgets.CreateWrappedText(list.inset, "GameFontDisableSmall", 14, -14, 740, 60)
        emptyText:SetText(L("The pages are still blank.\n\nYour kills, deaths, pardons, new ranks and achievements are written down here as they happen."))
    end

    -- Chronicle sentences can be long: two wrapped lines per row instead of a clipped one.
    local function MakeTwoLine(row)
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 14, -9)
        row.text:SetSize(766, 28)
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
