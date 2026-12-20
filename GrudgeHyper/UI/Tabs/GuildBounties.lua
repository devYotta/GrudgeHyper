-- GrudgeHyper UI/Tabs/GuildBounties.lua
-- "The Hunt" page of the Guild Vendetta tab: the players the guild hunts, and the user's three nominations of the week as slots.
-- Also the nomination itself, asked first because it is final, from the Grudge List, this page or a command.
local _, ns = ...

local Theme, GuildBoard, Icons, Shared = ns.Theme, ns.GuildBoard, ns.Icons, ns.VengeanceUI
local SLOT_HEIGHT, SLOT_STEP = 108, 116
local GOLD, GRAY = { 0.78, 0.58, 0.22, 0.95 }, { 0.40, 0.34, 0.26, 0.80 }

--- deps: dialogs, wanted, view
function ns.CreateNominations(deps)
    local dialogs, wanted, view = deps.dialogs, deps.wanted, deps.view
    local nominations = {}

    --- Asks before nominating; afterwards shows The Hunt. enemy: { name, class, level }
    function nominations.Ask(enemy)
        if not enemy or not wanted.CanNominate(enemy) then return end
        local left = wanted.NominationsLeft() - 1
        dialogs.Confirm({
            title = "Nominate " .. enemy.name .. "?",
            message = string.format("%s goes on your guild's Hunt until somebody kills them or the week ends.\n\n"
                .. "A nomination is final: you can't take it back or change it. You'll have %s left this week, "
                .. "and the next one only once this one is killed.",
                enemy.name, ns.Util.CountOf(left, "nomination")),
            confirmLabel = "Nominate",
            onConfirm = function()
                if wanted.Nominate(enemy) then
                    view.guildPage = "board"
                    view.ShowTab("guild")
                end
            end,
        })
    end

    --- The same for the targeted enemy player.
    function nominations.AskTarget() nominations.Ask(wanted.TargetEnemy()) end

    return nominations
end

--- deps: widgets, wanted, view, nominations
function ns.CreateGuildBounties(deps)
    local widgets, wanted, view = deps.widgets, deps.wanted, deps.view
    local section = {}
    local page, list, empty
    local slots = {}

    local function LevelAndClass(entry)
        return Theme.LevelAndClass(entry.level > 0 and entry.level or nil, entry.class ~= "UNKNOWN" and entry.class or nil)
    end

    local function TimeLeft(entry, now)
        return (Theme.Ago(entry.endsAt - now):gsub(" ago$", "")) .. " left"
    end

    local function WantedTooltip(row, tooltip)
        local entry = row.item
        tooltip:SetText(entry.enemy, 1.00, 0.78, 0.39)
        tooltip:AddLine(LevelAndClass(entry), 0.9, 0.9, 0.9)
        tooltip:AddLine("Nominated by " .. entry.by .. " on " .. Theme.Clock(entry.at), 0.9, 0.9, 0.9)
        tooltip:AddLine(string.format("The kill is worth %d guild points, and %d for group members.", GuildBoard.POINTS.KILL,
            GuildBoard.POINTS.JOINED), 0.64, 0.90, 0.21, true)
        tooltip:AddLine("Half if they are more than 5 levels below you, nothing beyond 10 levels. Nobody earns points for an enemy they nominated.", 0.7, 0.7, 0.7, true)
    end

    -- slot.state: "empty", "locked" (another nomination is active), or the state of slot.entry
    local function SlotTooltip(slot, tooltip)
        if slot.state == "empty" then
            tooltip:SetText("Empty Slot", 1.00, 0.78, 0.39)
            tooltip:AddLine("Click to open your Grudge List. Pick a player there, then click \"Nominate in Guild\".", 0.9, 0.9, 0.9, true)
        elseif slot.state == "locked" then
            tooltip:SetText("Locked", 0.7, 0.7, 0.7)
            tooltip:AddLine("You can have one nomination at a time. This slot opens when yours is killed.", 0.9, 0.9, 0.9, true)
        else
            WantedTooltip({ item = slot.entry }, tooltip)
        end
    end

    local function BuildSlot(index)
        local slot = CreateFrame("Button", nil, page, "BackdropTemplate")
        slot:SetSize(312, SLOT_HEIGHT)
        slot:SetPoint("TOPLEFT", page, "TOPLEFT", 516, -32 - (index - 1) * SLOT_STEP)
        widgets.ApplyBackdrop(slot, { edge = 12, inset = 3, bg = { 0.05, 0.04, 0.03, 0.92 }, border = GOLD })
        slot.art = Shared.AddArt(slot, ns.Assets.VH_CARD, { 16 / 256, 240 / 256, 0, 1 })
        local hover = slot:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(0.90, 0.70, 0.30, 0.08)
        slot.icon = slot:CreateTexture(nil, "ARTWORK")
        slot.icon:SetSize(60, 60)
        slot.icon:SetPoint("LEFT", slot, "LEFT", 14, 0)
        slot.name = widgets.CreateText(slot, "GameFontNormal", "TOPLEFT", slot, "TOPLEFT", 88, -30, 184)
        slot.detail = widgets.CreateText(slot, "GameFontHighlightSmall", "TOPLEFT", slot, "TOPLEFT", 88, -50, 210)
        slot.status = widgets.CreateText(slot, "GameFontHighlightSmall", "TOPLEFT", slot, "TOPLEFT", 88, -68, 210)
        slot:SetScript("OnClick", function()
            if slot.state == "empty" then view.ShowTab("grudge") end
        end)
        widgets.AddTooltip(slot, "ANCHOR_LEFT", SlotTooltip)
        return slot
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, 0, 500, "THE HUNT")
        list = Shared.CreateList(widgets, page, "GuildWantedScroll", 0, -32, 500, 340, 40, nil, WantedTooltip)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 450)
        empty:SetText("Nobody is hunted right now. Click an empty slot to nominate somebody from your Grudge List, or target an enemy player and nominate them.")
        page.nominate = widgets.CreateButton(page, 180, "Nominate Your Target", deps.nominations.AskTarget)
        page.nominate:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -382)
        Shared.CreateHeading(widgets, page, 516, 0, 312, "YOUR NOMINATIONS THIS WEEK")
        for i = 1, GuildBoard.NOMINATIONS_PER_WEEK do slots[i] = BuildSlot(i) end
        widgets.CreateText(page, "GameFontDisableSmall", "TOPLEFT", page, "TOPLEFT", 520, -388, 300)
            :SetText("One at a time, and final. New slots at the weekly reset.")
        return page
    end

    local function FillWanted(summary)
        return function(row, entry)
            if not row.detail then
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
                row.text:SetWidth(330)
                row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -23, 350)
                row.ends = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 90)
                row.ends:SetJustifyH("RIGHT")
            end
            local isOwn = entry.byKey == summary.ownKey
            row:SetSelected(isOwn)
            row.text:SetText(string.format("%s%s|r  |cffc4b28e%s|r", Theme.ClassColor(entry.class), entry.enemy, LevelAndClass(entry)))
            row.detail:SetText(string.format("Nominated by %s, %s", isOwn and "you" or entry.by, Theme.Ago(summary.now - entry.at)))
            row.ends:SetText(TimeLeft(entry, summary.now))
        end
    end

    local function ShowSlot(slot, nomination, hasActive, now)
        local entry = nomination and nomination.entry
        slot.entry, slot.state = entry, nomination and nomination.state or hasActive and "locked" or "empty"
        local isActive, isEmpty = slot.state == "active", slot.state == "empty"
        Icons.Apply(slot.icon, slot.state == "locked" and Icons.MEDAL.locked or Icons.TargetEmblem("GUILD"))
        slot.icon:SetAlpha(isActive and 1 or 0.3)
        widgets.SetBorderColor(slot, (isActive or isEmpty) and GOLD or GRAY)
        if slot.art then slot.art:SetAlpha((isActive or isEmpty) and 1 or 0.45) end
        if entry then
            slot.name:SetText((isActive and Theme.ClassColor(entry.class) or "|cff8a8172") .. entry.enemy .. "|r")
            slot.detail:SetText((isActive and "|cffc4b28e" or "|cff8a8172") .. LevelAndClass(entry) .. "|r")
            slot.status:SetText(isActive and "|cffa3e635Hunted|r, " .. TimeLeft(entry, now)
                or slot.state == "killed" and "|cff8a8172Killed by " .. entry.killedBy .. "|r" or "|cff8a8172Withdrawn|r")
        else
            slot.name:SetText(isEmpty and "|cfff0d394Empty Slot|r" or "|cff8a8172Locked|r")
            slot.detail:SetText(isEmpty and "Click to pick a player" or "|cff8a8172One nomination at a time|r")
            slot.status:SetText(isEmpty and "from your Grudge List" or "")
        end
    end

    function section.Refresh()
        local summary = wanted.Summary()
        if not summary then return end
        list.Set(summary.list, FillWanted(summary))
        empty:SetShown(#summary.list == 0)
        for i, slot in ipairs(slots) do ShowSlot(slot, summary.nominations[i], summary.own ~= nil, summary.now) end
        page.nominate:SetEnabled(wanted.CanNominate(nil, true))
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
