-- GrudgeHyper UI/Tabs/PactTargets.lua
-- The "Targets" page of a pact, built like The Hunt: everybody's targets and the enemies on cooldown on the left, the
-- user's five slots on the right. Also the questions that belong to naming a target, for this page and the Grudge List.
local _, ns = ...

local L = ns.L
local Theme, AssistText, Shared, PactBoard = ns.Theme, ns.AssistText, ns.VengeanceUI, ns.PactBoard
local SLOT_HEIGHT, SLOT_STEP = 70, 76

--- deps: dialogs, pactTargets, wanted, view, log
function ns.CreatePactNaming(deps)
    local dialogs, targets, wanted, view = deps.dialogs, deps.pactTargets, deps.wanted, deps.view
    local naming = {}

    local function Reasons()
        local choices = {}
        for i, reason in ipairs(PactBoard.REASONS) do choices[i] = { value = reason, label = L(reason) } end
        choices[#choices + 1] = { value = "", label = L("No reason") }
        return choices
    end

    --- Asks for a reason and names the enemy { name, class, level }. index: the slot to use, or nil for a free one.
    function naming.Ask(enemy, index)
        index = index or view.pactSlot
        if not enemy then return end
        local isAllowed, why = targets.CanName(enemy, index)
        if not isAllowed then
            deps.log.Print(why)
            return
        end
        dialogs.Choose({
            title = L("New Pact Target"), confirmLabel = L("Name Target"),
            message = L("Your whole pact looks out for %s and sees the reason.", enemy.name),
            groups = { { title = L("Why?"), choices = Reasons(), value = "" } },
            onConfirm = function(values)
                view.pactSlot = nil
                if targets.Name(enemy, values[1], index) then
                    view.bloodboundPage, view.pactPage = "pact", "targets"
                    view.ShowTab("bloodbound")
                end
            end,
        })
    end

    function naming.AskTarget() naming.Ask(wanted.TargetEnemy()) end

    --- The user picks the enemy for a slot from the Grudge List.
    function naming.Fill(index)
        view.pactSlot = index
        deps.log.Print(L("Pick a player from your Grudge List and click \"Pact Target\"."))
        view.ShowTab("grudge")
    end

    --- For a filled slot: another reason or another enemy.
    function naming.Change(slot)
        local target = slot.target
        local choices = { { value = "reason", label = L("The reason") }, { value = "list", label = L("The enemy: pick one from your Grudge List") } }
        dialogs.Choose({
            title = L("Change This Target"), confirmLabel = L("Continue"),
            message = L("%s stays your target until you picked somebody else.", target.enemy),
            groups = { { title = L("What do you want to change?"), choices = choices, value = "reason" } },
            onConfirm = function(values)
                if values[1] == "reason" then
                    dialogs.Choose({
                        title = L("Change the Reason"), confirmLabel = L("Save"), message = L("Your whole pact sees why you named %s.", target.enemy),
                        groups = { { title = L("Why?"), choices = Reasons(), value = target.reason } },
                        onConfirm = function(chosen) targets.SetReason(slot.index, chosen[1]) end,
                    })
                else
                    naming.Fill(slot.index)
                end
            end,
        })
    end

    --- The X of a filled slot.
    function naming.Remove(slot)
        dialogs.Confirm({
            title = L("Remove This Target?"), confirmLabel = L("Remove"),
            message = L("%s is taken off the target list of your whole pact, and the slot is free again.", slot.target.enemy),
            onConfirm = function() targets.Remove(slot.index) end,
        })
    end

    --- A click on an enemy who was killed: the user may say that it never happened.
    function naming.TakeBack(kill)
        if not targets.MayTakeBack(kill) then return end
        dialogs.Confirm({
            title = L("Take Back This Kill?"), confirmLabel = L("Take Back"),
            message = L("%s says they killed %s, whom you named. If that didn't happen, take it back: the kill doesn't count, and %s is your target again.",
                kill.by, kill.enemy, kill.enemy),
            onConfirm = function() targets.TakeBack(kill) end,
        })
    end

    return naming
end

--- deps: widgets, dialogs, pact, pactTargets, pactNaming, calendar, view
function ns.CreatePactTargets(deps)
    local widgets, targets, naming = deps.widgets, deps.pactTargets, deps.pactNaming
    local pact, calendar = deps.pact, deps.calendar
    local section = {}
    local page, count, list, empty, cooldowns, noCooldowns
    local slots = {}

    local function LevelAndClass(entry)
        return Theme.LevelAndClass((entry.level or 0) > 0 and entry.level or nil, entry.class ~= "UNKNOWN" and entry.class or nil)
    end

    local function Names(members)
        local names = {}
        for i, member in ipairs(members) do
            local seen = pact.LastSeen(member.key)
            local when = pact.IsOnline(member.key) and "" or seen and L(" (seen %s)", Theme.Ago(calendar.Now() - seen)) or L(" (not seen yet)")
            names[i] = member.name .. when
        end
        return table.concat(names, ", ")
    end

    local function SlotTooltip(slot, tooltip)
        local entry = slot.entry
        if not entry or not entry.target then
            tooltip:SetText(L("Empty Slot"), 1.00, 0.78, 0.39)
            tooltip:AddLine(L("Click to open your Grudge List and pick an enemy your whole pact hunts."), 0.9, 0.9, 0.9, true)
            return
        end
        tooltip:SetText(entry.target.enemy, 1.00, 0.78, 0.39)
        tooltip:AddLine(LevelAndClass(entry.target), 0.9, 0.9, 0.9)
        if entry.target.reason ~= "" then tooltip:AddLine(L("Reason: %s", L(entry.target.reason)), 1, 0.85, 0.35, true) end
        if #entry.has > 0 then tooltip:AddLine(L("Received by: %s", Names(entry.has)), 0.64, 0.90, 0.21, true) end
        if #entry.misses > 0 then tooltip:AddLine(L("Not yet: %s", Names(entry.misses)), 0.8, 0.8, 0.8, true) end
        if #entry.misses > 0 then tooltip:AddLine(L("They receive it when you are both online."), 0.6, 0.6, 0.6, true) end
        tooltip:AddLine(L("Click to change this target. The X removes it."), 0.55, 0.85, 1.0, true)
    end

    local function OnSlotClick(slot)
        if slot.entry and slot.entry.target then naming.Change(slot.entry) else naming.Fill(slot.index) end
    end

    local function TargetTooltip(row, tooltip)
        local target = row.item
        tooltip:SetText(target.enemy, 1.00, 0.78, 0.39)
        tooltip:AddLine(LevelAndClass(target), 0.9, 0.9, 0.9)
        tooltip:AddLine(L("Nominated by %s on %s", target.by, Theme.Clock(target.since)), 0.9, 0.9, 0.9)
        if target.reason ~= "" then tooltip:AddLine(L("Reason: %s", L(target.reason)), 1, 0.85, 0.35, true) end
        if target.seen then
            tooltip:AddLine(L("Seen by %s in %s, %s", target.seen.by, Theme.ZoneName(target.seen.zone, target.seen.position),
                Theme.Ago(calendar.Now() - target.seen.at)), 0.64, 0.90, 0.21, true)
        end
        tooltip:AddLine(L("Whoever kills them frees the slot. They can be named again a day later."), 0.6, 0.6, 0.6, true)
    end

    local function CooldownTooltip(row, tooltip)
        local entry = row.item
        tooltip:SetText(entry.enemy, 1.00, 0.78, 0.39)
        tooltip:AddLine(L("Killed by %s on %s.", entry.by, Theme.Clock(entry.kill.at)), 0.9, 0.9, 0.9, true)
        if targets.MayTakeBack(entry.kill) then
            tooltip:AddLine(L("You named this enemy. Click if the kill never happened."), 0.55, 0.85, 1.0, true)
        end
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, 0, 500, L("PACT TARGETS"))
        count = widgets.CreateText(page, "GameFontDisableSmall", "TOPRIGHT", page, "TOPLEFT", 496, -1, 160)
        count:SetJustifyH("RIGHT")
        list = Shared.CreateList(widgets, page, "PactTargetScroll", 0, -32, 500, 206, 40, nil, TargetTooltip)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 450)
        empty:SetText(L("Nobody yet. Click an empty slot to pick an enemy from your Grudge List, and your whole pact looks out for them."))
        widgets.CreateWrappedText(page, "GameFontDisableSmall", 2, -250, 496)
            :SetText(L("Sightings are marked on your world map for 5 minutes. Right-click a marker to remove it."))
        Shared.CreateHeading(widgets, page, 0, -282, 500, L("ON COOLDOWN"))
        cooldowns = Shared.CreateList(widgets, page, "PactCooldownScroll", 0, -314, 500, 84, 22,
            function(row) naming.TakeBack(row.item.kill) end, CooldownTooltip)
        noCooldowns = widgets.CreateWrappedText(cooldowns.inset, "GameFontDisableSmall", 14, -12, 460)
        noCooldowns:SetText(L("Enemies your pact killed can be named again after 24 hours, or as soon as they kill one of you."))

        Shared.CreateHeading(widgets, page, 516, 0, 312, L("YOUR TARGETS"))
        for i = 1, PactBoard.SLOTS do
            slots[i] = Shared.CreateSlot(widgets, page, 516, -32 - (i - 1) * SLOT_STEP, 312, SLOT_HEIGHT, OnSlotClick, SlotTooltip)
            slots[i].index = i
            Shared.AddSlotRemove(widgets, slots[i], L("Remove This Target"), function(slot) naming.Remove(slot.entry) end)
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
            slot.name:SetText(L("|cfff0d394Empty Slot|r"))
            slot.detail:SetText(L("Click to pick an enemy"))
            slot.status:SetText(L("from your Grudge List"))
            return
        end
        slot.name:SetText(Theme.ClassColor(target.class) .. target.enemy .. "|r")
        slot.detail:SetText("|cffc4b28e" .. LevelAndClass(target) .. "|r")
        slot.status:SetText(L("%sReceived by %d of %d|r", entry.received == entry.others and "|cffa3e635" or "|cff9c907a",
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
            row.detail:SetText(L("Nominated by %s%s", targets.IsOwn(target) and L("you") or target.by,
                target.reason ~= "" and ": " .. L(target.reason) or ""))
            row.seen:SetText(target.seen and L("|cffa3e635Seen %s|r", Theme.Ago(now - target.seen.at)) or "")
        end
    end

    local function FillCooldown(row, entry)
        if not row.left then
            row.left = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 150)
            row.left:SetJustifyH("RIGHT")
            row.text:SetWidth(300)
        end
        row.text:SetText(L("%s |cff9c907aby %s|r", entry.enemy, entry.by))
        row.left:SetText(L("%s left", Theme.Age(entry.left)))
    end

    function section.Refresh()
        local now, all, killed = calendar.Now(), targets.List(), targets.Cooldowns()
        for i, entry in ipairs(targets.Slots()) do ShowSlot(slots[i], entry) end
        list.Set(all, FillTarget(now))
        count:SetText(ns.Util.CountOf(#all, "target"))
        empty:SetShown(#all == 0)
        cooldowns.Set(killed, FillCooldown)
        noCooldowns:SetShown(#killed == 0)
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
