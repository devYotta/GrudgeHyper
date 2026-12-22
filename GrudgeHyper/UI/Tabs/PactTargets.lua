-- GrudgeHyper UI/Tabs/PactTargets.lua
-- The "Targets" page of a pact, built like The Hunt: everybody's targets and the enemies on cooldown on the left, the
-- user's five slots on the right. Also the questions that belong to naming a target, for this page and the Grudge List.
local _, ns = ...

local Theme, AssistText, Shared, PactBoard = ns.Theme, ns.AssistText, ns.VengeanceUI, ns.PactBoard
local SLOT_HEIGHT, SLOT_STEP = 70, 76

--- deps: dialogs, pactTargets, wanted, units, view, log
function ns.CreatePactNaming(deps)
    local dialogs, targets, wanted, units, view = deps.dialogs, deps.pactTargets, deps.wanted, deps.units, deps.view
    local naming = {}

    --- Asks for a reason and names the enemy { name, class, level }. index: the slot to use, or nil for a free one.
    function naming.Ask(enemy, index)
        index = index or view.pactSlot
        if not enemy then return end
        local isAllowed, why = targets.CanName(enemy, index)
        if not isAllowed then
            deps.log.Print(why)
            return
        end
        dialogs.Reason({
            title = "New Pact Target", player = enemy.name, value = "", confirmLabel = "Name Target",
            onConfirm = function(reason)
                view.pactSlot = nil
                if targets.Name(enemy, reason, index) then
                    view.bloodboundPage, view.pactPage = "pact", "targets"
                    view.ShowTab("bloodbound")
                end
            end,
        })
    end

    function naming.AskTarget() naming.Ask(wanted.TargetEnemy()) end

    --- For an empty slot: the targeted enemy, or else the user picks one from the Grudge List.
    function naming.Fill(index)
        view.pactSlot = index
        if units.IsOpposingPlayer("target") then
            naming.Ask(wanted.TargetEnemy(), index)
        else
            deps.log.Print("Pick a player from your Grudge List and click \"Name in Pact\", or target an enemy player first.")
            view.ShowTab("grudge")
        end
    end

    --- For a filled slot: another reason or another enemy.
    function naming.Change(slot)
        local target, choices = slot.target, { { value = "reason", label = "The reason" } }
        local enemy = units.IsOpposingPlayer("target") and units.FullName("target")
        if enemy and enemy ~= target.enemy then choices[2] = { value = "target", label = "The enemy: take " .. enemy } end
        choices[#choices + 1] = { value = "list", label = "The enemy: pick one from your Grudge List" }
        dialogs.Choose({
            title = "Change This Target", confirmLabel = "Continue",
            message = string.format("%s stays your target until you picked somebody else.", target.enemy),
            groups = { { title = "What do you want to change?", choices = choices, value = "reason" } },
            onConfirm = function(values)
                if values[1] == "reason" then
                    dialogs.Reason({
                        title = "Change the Reason", player = target.enemy, value = target.reason, confirmLabel = "Save",
                        onConfirm = function(reason) targets.SetReason(slot.index, reason) end,
                    })
                elseif values[1] == "target" then
                    naming.Ask(wanted.TargetEnemy(), slot.index)
                else
                    view.pactSlot = slot.index
                    view.ShowTab("grudge")
                end
            end,
        })
    end

    --- The X of a filled slot.
    function naming.Remove(slot)
        dialogs.Confirm({
            title = "Remove This Target?", confirmLabel = "Remove",
            message = string.format("%s is taken off the target list of your whole pact, and the slot is free again.", slot.target.enemy),
            onConfirm = function() targets.Remove(slot.index) end,
        })
    end

    return naming
end

--- deps: widgets, dialogs, pact, pactTargets, pactNaming, calendar, settings, view
function ns.CreatePactTargets(deps)
    local widgets, targets, naming = deps.widgets, deps.pactTargets, deps.pactNaming
    local pact, calendar, settings = deps.pact, deps.calendar, deps.settings
    local section = {}
    local page, count, list, empty, cooldowns, noCooldowns, soundBox
    local slots = {}

    local function LevelAndClass(entry)
        return Theme.LevelAndClass((entry.level or 0) > 0 and entry.level or nil, entry.class ~= "UNKNOWN" and entry.class or nil)
    end

    local function Names(members)
        local names = {}
        for i, member in ipairs(members) do
            local seen = pact.LastSeen(member.key)
            local when = pact.IsOnline(member.key) and "" or seen and " (seen " .. Theme.Ago(calendar.Now() - seen) .. ")" or " (not seen yet)"
            names[i] = member.name .. when
        end
        return table.concat(names, ", ")
    end

    local function SlotTooltip(slot, tooltip)
        local entry = slot.entry
        if not entry or not entry.target then
            tooltip:SetText("Empty Slot", 1.00, 0.78, 0.39)
            tooltip:AddLine("Click to name an enemy your whole pact hunts: your target, or somebody from your Grudge List.", 0.9, 0.9, 0.9, true)
            return
        end
        tooltip:SetText(entry.target.enemy, 1.00, 0.78, 0.39)
        tooltip:AddLine(LevelAndClass(entry.target), 0.9, 0.9, 0.9)
        if entry.target.reason ~= "" then tooltip:AddLine("Reason: " .. entry.target.reason, 1, 0.85, 0.35, true) end
        if #entry.has > 0 then tooltip:AddLine("Received by: " .. Names(entry.has), 0.64, 0.90, 0.21, true) end
        if #entry.misses > 0 then tooltip:AddLine("Not yet: " .. Names(entry.misses), 0.8, 0.8, 0.8, true) end
        if #entry.misses > 0 then tooltip:AddLine("They receive it when you are both online.", 0.6, 0.6, 0.6, true) end
        tooltip:AddLine("Click to change this target. The X removes it.", 0.55, 0.85, 1.0, true)
    end

    local function OnSlotClick(slot)
        if slot.entry and slot.entry.target then naming.Change(slot.entry) else naming.Fill(slot.index) end
    end

    local function TargetTooltip(row, tooltip)
        local target = row.item
        tooltip:SetText(target.enemy, 1.00, 0.78, 0.39)
        tooltip:AddLine(LevelAndClass(target), 0.9, 0.9, 0.9)
        tooltip:AddLine("Nominated by " .. target.by .. " on " .. Theme.Clock(target.since), 0.9, 0.9, 0.9)
        if target.reason ~= "" then tooltip:AddLine("Reason: " .. target.reason, 1, 0.85, 0.35, true) end
        if target.seen then
            tooltip:AddLine(string.format("Seen by %s in %s, %s", target.seen.by, Theme.ZoneName(target.seen.zone),
                Theme.Ago(calendar.Now() - target.seen.at)), 0.64, 0.90, 0.21, true)
        end
        tooltip:AddLine("Whoever kills them frees the slot. They can be named again a day later.", 0.6, 0.6, 0.6, true)
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, 0, 500, "PACT TARGETS")
        count = widgets.CreateText(page, "GameFontDisableSmall", "TOPRIGHT", page, "TOPLEFT", 496, -1, 160)
        count:SetJustifyH("RIGHT")
        list = Shared.CreateList(widgets, page, "PactTargetScroll", 0, -32, 500, 206, 40, nil, TargetTooltip)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 450)
        empty:SetText("Nobody yet. Click an empty slot to name an enemy, and your whole pact looks out for them.")
        widgets.CreateWrappedText(page, "GameFontDisableSmall", 2, -250, 496)
            :SetText("Sightings are marked on your world map for 5 minutes. Right-click a marker to remove it.")
        Shared.CreateHeading(widgets, page, 0, -282, 500, "ON COOLDOWN")
        cooldowns = Shared.CreateList(widgets, page, "PactCooldownScroll", 0, -314, 500, 62, 22)
        noCooldowns = widgets.CreateWrappedText(cooldowns.inset, "GameFontDisableSmall", 14, -12, 460)
        noCooldowns:SetText("Enemies your pact killed can be named again after 24 hours, or as soon as they kill one of you.")
        soundBox = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        soundBox:SetPoint("TOPLEFT", page, "TOPLEFT", -4, -382)
        soundBox:SetSize(24, 24)
        if soundBox.Text then soundBox.Text:SetText("") end
        soundBox:SetScript("OnClick", function(self) settings.Set("pactSound", self:GetChecked() == true) end)
        widgets.CreateText(page, "GameFontHighlightSmall", "LEFT", soundBox, "RIGHT", 4, 0, 360)
            :SetText("Play a sound for sightings and invitations")

        Shared.CreateHeading(widgets, page, 516, 0, 312, "YOUR TARGETS")
        for i = 1, PactBoard.SLOTS do
            slots[i] = Shared.CreateSlot(widgets, page, 516, -32 - (i - 1) * SLOT_STEP, 312, SLOT_HEIGHT, OnSlotClick, SlotTooltip)
            slots[i].index = i
            Shared.AddSlotRemove(widgets, slots[i], "Remove This Target", function(slot) naming.Remove(slot.entry) end)
        end
        return page
    end

    local function ShowSlot(slot, entry)
        local target = entry.target
        slot.entry, slot.canRemove = entry, target ~= nil
        slot.UpdateRemove()
        Shared.StyleSlot(widgets, slot, target ~= nil, true)
        ns.Icons.Apply(slot.icon, ns.Icons.TargetEmblem("PACT"))
        if not target then
            slot.name:SetText("|cfff0d394Empty Slot|r")
            slot.detail:SetText("Click to name your target, or")
            slot.status:SetText("a player from your Grudge List")
            return
        end
        slot.name:SetText(Theme.ClassColor(target.class) .. target.enemy .. "|r")
        slot.detail:SetText("|cffc4b28e" .. LevelAndClass(target) .. "|r")
        slot.status:SetText(string.format("%sReceived by %d of %d|r", entry.received == entry.others and "|cffa3e635" or "|cff9c907a",
            entry.received, entry.others))
    end

    local function FillTarget(now)
        return function(row, target)
            if not row.detail then
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
                row.text:SetWidth(330)
                row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -23, 450)
                row.seen = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -6, 120)
                row.seen:SetJustifyH("RIGHT")
            end
            row:SetSelected(targets.IsOwn(target))
            row.text:SetText(string.format("%s%s|r |cff9c907a%s|r", Theme.ClassColor(target.class), target.enemy, target.level > 0 and target.level or ""))
            row.detail:SetText(string.format("Nominated by %s%s", targets.IsOwn(target) and "you" or target.by,
                target.reason ~= "" and ": " .. target.reason or ""))
            row.seen:SetText(target.seen and "|cffa3e635Seen " .. Theme.Ago(now - target.seen.at) .. "|r" or "")
        end
    end

    local function FillCooldown(row, entry)
        if not row.left then
            row.left = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 150)
            row.left:SetJustifyH("RIGHT")
            row.text:SetWidth(300)
        end
        row.text:SetText(string.format("%s |cff9c907aby %s|r", entry.enemy, entry.by))
        row.left:SetText((Theme.Ago(entry.left):gsub(" ago$", "")) .. " left")
    end

    function section.Refresh()
        local now, all, killed = calendar.Now(), targets.List(), targets.Cooldowns()
        for i, entry in ipairs(targets.Slots()) do ShowSlot(slots[i], entry) end
        list.Set(all, FillTarget(now))
        count:SetText(ns.Util.CountOf(#all, "target"))
        empty:SetShown(#all == 0)
        cooldowns.Set(killed, FillCooldown)
        noCooldowns:SetShown(#killed == 0)
        soundBox:SetChecked(settings.Get("pactSound") == true)
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
