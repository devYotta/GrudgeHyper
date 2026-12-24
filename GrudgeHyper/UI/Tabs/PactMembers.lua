-- GrudgeHyper UI/Tabs/PactMembers.lua
-- The "Members" page of a pact: everybody with their role on the left, the selected one and all actions on the right.
local _, ns = ...

local L = ns.L
local Theme, PactBoard, Shared = ns.Theme, ns.PactBoard, ns.VengeanceUI
local ROLES = { F = L("Founder"), C = L("Co-founder"), M = L("Member") }
local LAST = L("\n\nYour pact has 3 players. It disbands at once.")

--- deps: widgets, dialogs, pact, pactRecord, pactInvite, calendar
function ns.CreatePactMembers(deps)
    local widgets, dialogs, pact, calendar = deps.widgets, deps.dialogs, deps.pact, deps.calendar
    local section = {}
    local page, list, count, name, classIcon, lines, promote, remove, invite, rename, leave, disband, vacancy, pactName
    local selected

    local function Chosen() return selected and pact.Member(selected) or pact.Own() end

    local function AskRemove()
        local member = Chosen()
        dialogs.Confirm({
            title = L("Remove %s?", member.name), confirmLabel = L("Remove"),
            message = L("%s leaves your pact, and their targets go with them.", member.name) .. (pact.IsLastThree() and LAST or ""),
            onConfirm = function() pact.Remove(member) end,
        })
    end

    local function AskPromote()
        local member, leaders = Chosen(), pact.CoFounders()
        if #leaders < PactBoard.CO_FOUNDERS then
            dialogs.Confirm({
                title = L("New Co-founder?"), confirmLabel = L("Promote"),
                message = L("%s can then invite and remove members, and must agree if you want to disband the pact.", member.name),
                onConfirm = function() pact.Promote(member) end,
            })
            return
        end
        local choices = {}
        for i, leader in ipairs(leaders) do choices[i] = { value = leader.key, label = leader.name } end
        dialogs.Choose({
            title = L("New Co-founder?"), confirmLabel = L("Promote"),
            message = L("A pact has two co-founders. %s takes the place of one of them, who stays as a member.", member.name),
            groups = { { title = L("Who gives up their place?"), choices = choices } },
            onConfirm = function(values) pact.Promote(member, pact.Member(values[1])) end,
        })
    end

    local function AskLeave()
        local isLast = pact.IsLastThree()
        dialogs.Confirm({
            title = L("Leave the Pact?"), confirmLabel = L("Leave"),
            message = L("Your targets go with you. You need a new invitation to come back.%s", isLast and LAST or ""),
            onConfirm = pact.Leave,
        })
    end

    local function AskDisband()
        dialogs.Confirm({
            title = L("Disband the Pact?"), confirmLabel = L("Ask Them"),
            message = L("One of your co-founders must agree. The pact then ends for everybody, and all its targets are deleted."),
            onConfirm = pact.AskDisband,
        })
    end

    local function AskRename()
        dialogs.Reason({
            title = L("Name of the Pact"), value = pact.Name() or "", confirmLabel = L("Save"), maxLetters = PactBoard.MAX_NAME,
            prompt = L("%d to %d letters. Only members ever see it.", PactBoard.MIN_NAME, PactBoard.MAX_NAME),
            onConfirm = pact.Rename,
        })
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, 0, 500, L("MEMBERS"))
        count = widgets.CreateText(page, "GameFontDisableSmall", "TOPRIGHT", page, "TOPLEFT", 496, -1, 200)
        count:SetJustifyH("RIGHT")
        for _, column in ipairs({ { 40, L("PLAYER") }, { 206, L("VENGEANCE") }, { 322, L("SLAIN") }, { 376, L("RALLIES") } }) do
            widgets.CreateText(page, "GameFontDisableSmall", "TOPLEFT", page, "TOPLEFT", column[1] + 4, -34, 110):SetText(column[2])
        end
        list = Shared.CreateList(widgets, page, "PactMemberScroll", 0, -50, 500, 342, 40, function(row)
            selected = row.item.key
            section.Refresh()
        end)
        Shared.CreateHeading(widgets, page, 516, 0, 312, L("DETAILS"))
        local pane = Shared.CreatePanel(widgets, page, 516, -32, 312, 222)
        name = widgets.CreateText(pane, "GameFontNormalLarge", "TOPLEFT", pane, "TOPLEFT", 16, -18, 240)
        classIcon = Shared.CreateClassIcon(pane, 16, -18)
        lines = widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 16, -50, 280)
        promote = widgets.CreateButton(pane, 150, L("Make Co-founder"), AskPromote)
        promote:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 16, 16)
        remove = widgets.CreateButton(pane, 110, L("Remove"), AskRemove)
        remove:SetPoint("LEFT", promote, "RIGHT", 10, 0)
        Shared.CreateHeading(widgets, page, 516, -266, 312, L("YOUR PACT"))
        pactName = widgets.CreateText(page, "GameFontHighlight", "TOPLEFT", page, "TOPLEFT", 518, -298, 216)
        rename = widgets.CreateButton(page, 86, L("Rename"), AskRename, 20)
        rename:SetPoint("TOPRIGHT", page, "TOPLEFT", 828, -295)
        invite = widgets.CreateButton(page, 180, L("Invite Player to Pact"), function() deps.pactInvite.Open() end)
        invite:SetPoint("TOPLEFT", page, "TOPLEFT", 516, -320)
        leave = widgets.CreateButton(page, 120, L("Leave Pact"), AskLeave)
        leave:SetPoint("TOPLEFT", page, "TOPLEFT", 516, -348)
        disband = widgets.CreateButton(page, 130, L("Disband Pact"), AskDisband)
        disband:SetPoint("LEFT", leave, "RIGHT", 10, 0)
        vacancy = widgets.CreateWrappedText(page, "GameFontHighlightSmall", 518, -376, 306)
        return page
    end

    local function Presence(member, now)
        if member.key == pact.Own().key then return L("|cffa3e635You|r") end
        if pact.IsOnline(member.key) then return L("|cffa3e635Online|r") end
        local seen = pact.LastSeen(member.key)
        return seen and L("|cff9c907aSeen %s|r", Theme.Ago(now - seen)) or L("|cff9c907aNot seen yet|r")
    end

    -- "9 of 12 (75%)"
    local function Rallies(stats)
        return stats.percent and L("%d of %d (%d%%)", stats.helped, stats.told, stats.percent) or L("None yet")
    end

    local function FillMember(now)
        return function(row, member)
            if not row.class then
                row.class = Shared.CreateClassIcon(row, 10, -12)
                row.text:SetWidth(154)
                row.role = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 40, -22, 154)
                row.rank = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 202, -6, 112)
                row.points = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 202, -22, 112)
                row.kills = widgets.CreateText(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 318, 0, 48)
                row.rallies = widgets.CreateText(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 372, 0, 94)
            end
            local stats = deps.pactRecord.Of(member)
            Shared.ShowClassIcon(row.class, row.text, member.class)
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 40, -6)
            row:SetSelected(member.key == selected)
            row.text:SetText(member.name)
            row.role:SetText((member.role == "M" and "" or "|cffcfa6ff" .. ROLES[member.role] .. "|r, ") .. Presence(member, now))
            row.rank:SetText(stats and stats.rank and stats.rank.color .. stats.rank.label .. "|r" or "|cff8a8172" .. (stats and L("Not shown") or "-") .. "|r")
            row.points:SetText(stats and stats.points and L("%s VP", Theme.Number(stats.points)) or "")
            row.kills:SetText(stats and tostring(stats.kills) or "-")
            row.rallies:SetText(stats and Rallies(stats) or "-")
        end
    end

    function section.Refresh()
        local members, filledAt = pact.Members()
        local now, own, online = calendar.Now(), pact.Own(), 0
        if not own then return end
        local chosen = Chosen()
        selected = chosen.key
        for _, member in ipairs(members) do if pact.IsOnline(member.key) then online = online + 1 end end
        list.Set(members, FillMember(now))
        count:SetText(L("%d online, %d of %d places taken", online, #members, PactBoard.MAX))
        Shared.ShowClassIcon(classIcon, name, chosen.class)
        name:SetText("|cffffc864" .. chosen.name .. "|r")
        local stats = deps.pactRecord.Of(chosen)
        lines:SetText(table.concat({
            ROLES[chosen.role] .. ", " .. Presence(chosen, now), L("Joined %s", Theme.Clock(chosen.joinedAt)), "",
            stats and (stats.rank and L("%s%s|r, %s Vengeance Points", stats.rank.color, stats.rank.label, Theme.Number(stats.points))
                or L("They don't show their Vengeance Points.")) or L("They haven't told their numbers yet."),
            stats and L("\n|cff9c907aIn the last 30 days|r") or "",
            stats and L("%s slain", ns.Util.CountOf(stats.kills, "pact target")) or "",
            stats and L("Rallies answered: %s", Rallies(stats)) or "",
        }, "\n"))
        pactName:SetText(pact.Name() and string.format("|cffcfa6ff%s|r |cff8a8172#%s|r", pact.Name(), pact.Tag()) or L("|cff8a8172No name yet|r"))
        rename:SetShown(own.role == "F")
        rename:SetText(pact.Name() and L("Rename") or L("Name It"))
        promote:SetShown(own.role == "F")
        promote:SetEnabled(pact.CanPromote(chosen))
        remove:SetShown(own.role ~= "M")
        remove:SetEnabled(pact.CanRemove(chosen))
        remove:ClearAllPoints()
        if own.role == "F" then
            remove:SetPoint("LEFT", promote, "RIGHT", 10, 0)
        else
            remove:SetPoint("BOTTOMLEFT", promote, "BOTTOMLEFT", 0, 0)
        end
        invite:SetShown(own.role ~= "M")
        invite:SetEnabled((pact.CanInvite()))
        disband:SetShown(own.role == "F")
        vacancy:SetText(filledAt and L("A co-founder's place is empty. %s, otherwise the longest-standing member gets it on %s.",
            own.role == "F" and L("Promote a member") or L("The founder can promote a member"), Theme.Clock(filledAt)) or "")
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
