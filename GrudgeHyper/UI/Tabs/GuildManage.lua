-- GrudgeHyper UI/Tabs/GuildManage.lua
-- Two pages of the Guild Vendetta tab, reached from the leaderboard. Reports, for officers and the guild master: pick a
-- player and see every report about them, their kills, and what can be done. Settings, for the guild master: next
-- month's rewards, the results waiting for approval, and recruiting.
local _, ns = ...

local L = ns.L
local Theme, GuildBoard, Shared = ns.Theme, ns.GuildBoard, ns.VengeanceUI
local TOP = -48 -- below the leaderboard's own buttons
local LEFT_WIDTH, RIGHT_X = 280, 296
local HALF_WIDTH, SECOND_X = 258, 570
-- What can be unusual about a kill, see ModerationService.Review
local DEMO_RANKS = { L("Officer"), L("Veteran"), L("Member") }
local REASONS = { nobody = L("Nobody saw it"), pair = L("%d times the same two"), late = L("Came in later") }

--- deps: widgets, dialogs, moderation, rewards, summaries, guildRepo, guildRoster, calendar, view. nav: { ShowPage(pageId) }
function ns.CreateGuildManage(deps, nav)
    local widgets, dialogs, moderation, rewards = deps.widgets, deps.dialogs, deps.moderation, deps.rewards
    local repo, roster, calendar, view = deps.guildRepo, deps.guildRoster, deps.calendar, deps.view
    local manage, reportsPage, settingsPage = {}, {}, {}
    local players, card, reportList, killList, plan, approval, recruiting, officers
    local review = {} -- kill ID -> entry of moderation.Review
    local month, shownPlan -- month being reviewed; amounts in the boxes

    -- Draws again whichever of the two pages is open.
    local function Refresh()
        for _, shown in ipairs({ reportsPage, settingsPage }) do
            if shown.frame and shown.frame:IsShown() then shown.Refresh() end
        end
    end
    local selected, kill = nil, nil

    local function Colored(text) return "|cffff9955" .. text .. "|r" end

    -- Reports page -----------------------------------------------------------------------------------

    local function ConfirmBan()
        local score, banMonth = selected, month
        local list = moderation.Reports(month)[score.key] or {}
        -- The reason most reports gave is chosen already; it can still be changed.
        local counts, likely = {}, nil
        for _, report in ipairs(list) do
            counts[report.reason] = (counts[report.reason] or 0) + 1
            if not likely or counts[report.reason] > counts[likely] then likely = report.reason end
        end
        local reasons = {}
        for i, text in ipairs(GuildBoard.REASONS) do reasons[i] = { value = i, label = text } end
        dialogs.Choose({
            title = L("Ban %s?", score.name),
            message = L("They won't be ranked or win rewards. Their points are hidden, not deleted, and they're told why."),
            groups = {
                { title = L("How long"), value = "month", choices = {
                    { value = "month", label = L("Only %s", Theme.MonthName(banMonth)) },
                    { value = "open", label = L("Until you lift the ban") },
                } },
                { title = L("Why"), value = likely, choices = reasons },
            },
            confirmLabel = L("Ban Player"),
            summary = function(values)
                return L("%s will be banned %s for: %s.", score.name,
                    values[1] == "open" and L("until you lift the ban") or L("for %s", Theme.MonthName(banMonth)), GuildBoard.REASONS[values[2]])
            end,
            onConfirm = function(values)
                moderation.Ban(score, banMonth, values[1] == "open", values[2])
                Refresh()
            end,
        })
    end

    local function ConfirmCancel()
        local chosen = kill
        dialogs.Confirm({
            title = L("Cancel This Kill?"),
            message = L("%s killed %s. Everybody loses the points for this kill, and the player is back on The Hunt. This can't be undone.",
                chosen.by, chosen.entry.enemy),
            confirmLabel = L("Cancel Kill"),
            onConfirm = function()
                moderation.CancelKill(chosen)
                kill = nil
                Refresh()
            end,
        })
    end

    local function BuildPlayers(frame)
        Shared.CreateHeading(widgets, frame, 0, TOP, LEFT_WIDTH, L("PLAYERS"))
        players = {}
        players.month = widgets.CreateDropdown(frame, {
            width = LEFT_WIDTH, caption = L("Month:"),
            options = function()
                local current = calendar.Month(calendar.Now())
                local previous = calendar.MonthBefore(current)
                return { { value = current, label = Theme.MonthName(current) }, { value = previous, label = Theme.MonthName(previous) } }
            end,
            current = function() return month end,
            onSelect = function(value)
                month, kill = value, nil
                Refresh()
            end,
        })
        players.month:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, TOP - 32)
        players.list = Shared.CreateList(widgets, frame, "GuildPlayerScroll", 0, TOP - 62, LEFT_WIDTH, 300, 26, function(row)
            view.guildPlayer, kill = row.item.key, nil
            Refresh()
        end)
        players.empty = widgets.CreateWrappedText(players.list.inset, "GameFontDisable", 16, -16, LEFT_WIDTH - 40)
        players.empty:SetText(L("Nobody scored this month."))

        card = Shared.CreatePanel(widgets, frame, RIGHT_X, TOP, 532, 80)
        card.name = widgets.CreateText(card, "GameFontNormalLarge", "TOPLEFT", card, "TOPLEFT", 16, -12, 360)
        card.stats = widgets.CreateText(card, "GameFontHighlightSmall", "TOPLEFT", card, "TOPLEFT", 16, -36, 500)
        card.status = widgets.CreateText(card, "GameFontHighlightSmall", "TOPLEFT", card, "TOPLEFT", 16, -55, 500)
        card.ban = widgets.CreateButton(card, 130, L("Ban Player"), ConfirmBan)
        card.ban:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -12)
        card.lift = widgets.CreateButton(card, 130, L("Lift Ban"), function()
            moderation.LiftBan(selected)
            Refresh()
        end)
        card.lift:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -12)

        Shared.CreateHeading(widgets, frame, RIGHT_X, TOP - 92, HALF_WIDTH, L("REPORTS"))
        reportList = Shared.CreateList(widgets, frame, "GuildReportScroll", RIGHT_X, TOP - 124, HALF_WIDTH, 196, 38)
        reportList.empty = widgets.CreateWrappedText(reportList.inset, "GameFontDisable", 16, -16, HALF_WIDTH - 40)
        reportList.dismiss = widgets.CreateButton(frame, HALF_WIDTH, L("Dismiss Reports"), function()
            moderation.CloseReports(selected.key, month)
            Refresh()
        end)
        reportList.dismiss:SetPoint("TOPLEFT", frame, "TOPLEFT", RIGHT_X, TOP - 328)
        widgets.AddTooltip(reportList.dismiss, "ANCHOR_TOP", function(_, tooltip)
            tooltip:SetText(L("Dismiss Reports"), 1.00, 0.78, 0.39)
            tooltip:AddLine(L("Hides these reports for you and for the officers who are online. Nothing changes for the player."), 0.9, 0.9, 0.9, true)
        end)

        Shared.CreateHeading(widgets, frame, SECOND_X, TOP - 92, HALF_WIDTH, L("KILLS"))
        killList = Shared.CreateList(widgets, frame, "GuildKillScroll", SECOND_X, TOP - 124, HALF_WIDTH, 196, 65, function(row)
            kill = not row.item.isVoid and row.item or nil
            Refresh()
        end)
        killList.empty = widgets.CreateWrappedText(killList.inset, "GameFontDisable", 16, -16, HALF_WIDTH - 40)
        killList.cancel = widgets.CreateButton(frame, HALF_WIDTH, L("Cancel Kill"), ConfirmCancel)
        killList.cancel:SetPoint("TOPLEFT", frame, "TOPLEFT", SECOND_X, TOP - 328)
        widgets.AddTooltip(killList.cancel, "ANCHOR_TOP", function(_, tooltip)
            tooltip:SetText(L("Cancel Kill"), 1.00, 0.78, 0.39)
            tooltip:AddLine(L("A kill nobody saw can still be real, so ask first. Two friends who often avenge each other, or a kill that came in later, are worth a look too."), 0.9, 0.9, 0.9, true)
            tooltip:AddLine(L("Pick a kill first. Its points are taken back from everybody, while the month is still open."), 0.9, 0.9, 0.9, true)
        end)
    end

    -- Settings page ----------------------------------------------------------------------------------

    -- Digits only; anything else counts as 0.
    local function Gold(box)
        return math.min(GuildBoard.MAX_GOLD, tonumber((box:GetText() or ""):match("^%s*(%d+)%s*$")) or 0)
    end

    local function ReviewText(pending)
        return L("%s of the winners should be looked at first.", ns.Util.CountOf(#pending.review, "kill"))
    end

    local function ApproveText(pending)
        local lines = {}
        for place, winner in ipairs(pending.winners) do
            lines[place] = L("%s  %s, %s: %dg", Theme.Ordinal(place), winner.name, ns.Util.CountOf(winner.points, "point"), pending.plan[place])
        end
        if #lines == 0 then lines[1] = L("Nobody reached %d points, so nobody wins a reward.", rewards.MIN_POINTS) end
        if #pending.review > 0 then lines[#lines + 1] = "\n|cffff9955" .. ReviewText(pending) .. "|r" end
        return L("%s\n\nThis can't be changed afterwards. You pay the rewards yourself.", table.concat(lines, "\n"))
    end

    local function BuildPlan(frame)
        Shared.CreateHeading(widgets, frame, 0, TOP, 400, L("NEXT MONTH'S REWARDS"))
        plan = Shared.CreatePanel(widgets, frame, 0, TOP - 32, 400, 180)
        plan.month = widgets.CreateText(plan, "GameFontNormal", "TOPLEFT", plan, "TOPLEFT", 16, -14, 368)
        plan.boxes = {}
        for place = 1, 3 do
            local y = -44 - (place - 1) * 30
            widgets.CreateText(plan, "GameFontHighlight", "TOPLEFT", plan, "TOPLEFT", 16, y - 4, 90):SetText(L("%s place", Theme.Ordinal(place)))
            local box = CreateFrame("EditBox", ns.FRAME_PREFIX .. "RewardBox" .. place, plan, "InputBoxTemplate")
            box:SetSize(70, 22)
            box:SetPoint("TOPLEFT", plan, "TOPLEFT", 112, y)
            box:SetAutoFocus(false)
            box:SetMaxLetters(5)
            box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
            box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            widgets.CreateText(plan, "GameFontNormalSmall", "LEFT", box, "RIGHT", 8, 0, 40):SetText(L("gold"))
            plan.boxes[place] = box
        end
        plan.save = widgets.CreateButton(plan, 130, L("Save Rewards"), function()
            rewards.SetPlan(Gold(plan.boxes[1]), Gold(plan.boxes[2]), Gold(plan.boxes[3]))
            Refresh()
        end)
        plan.save:SetPoint("TOPRIGHT", plan, "TOPRIGHT", -16, -72)
        plan.hint = widgets.CreateWrappedText(plan, "GameFontDisableSmall", 16, -136, 368, 34)

        Shared.CreateHeading(widgets, frame, 0, TOP - 224, 400, L("RECRUITING"))
        recruiting = Shared.CreatePanel(widgets, frame, 0, TOP - 256, 400, 88)
        recruiting.check = CreateFrame("CheckButton", nil, recruiting, "UICheckButtonTemplate")
        recruiting.check:SetPoint("TOPLEFT", recruiting, "TOPLEFT", 12, -10)
        recruiting.check:SetSize(26, 26)
        if recruiting.check.Text then recruiting.check.Text:SetText("") end
        recruiting.check:SetScript("OnClick", function(self)
            deps.summaries.SetRecruiting(self:GetChecked() == true)
            Refresh()
        end)
        widgets.CreateText(recruiting, "GameFontHighlight", "LEFT", recruiting.check, "RIGHT", 6, 0, 300):SetText(L("Show your guild as recruiting"))
        widgets.CreateWrappedText(recruiting, "GameFontDisableSmall", 16, -44, 368)
            :SetText(L("Players of other guilds, or without one, then see it and can whisper the guild member they met with one click."))
    end

    local function BuildApproval(frame)
        Shared.CreateHeading(widgets, frame, 416, TOP, 412, L("RESULTS TO APPROVE"))
        approval = Shared.CreatePanel(widgets, frame, 416, TOP - 32, 412, 230)
        approval.title = widgets.CreateText(approval, "GameFontNormal", "TOPLEFT", approval, "TOPLEFT", 16, -14, 380)
        approval.places = {}
        for place = 1, 3 do
            local y = -46 - (place - 1) * 28
            local line = {}
            line.medal = approval:CreateTexture(nil, "ARTWORK")
            line.medal:SetSize(22, 22)
            line.medal:SetPoint("TOPLEFT", approval, "TOPLEFT", 14, y + 3)
            local hasMedal = line.medal:SetTexture(ns.Assets["GV_PLACE_" .. place]) ~= false
            line.place = widgets.CreateText(approval, "GameFontNormalSmall", "CENTER", line.medal, "CENTER", 0, hasMedal and -2 or 0, 30)
            line.place:SetJustifyH("CENTER")
            line.place:SetText(hasMedal and tostring(place) or Theme.Ordinal(place))
            line.name = widgets.CreateText(approval, "GameFontHighlight", "TOPLEFT", approval, "TOPLEFT", 44, y, 260)
            line.gold = widgets.CreateText(approval, "GameFontNormal", "TOPRIGHT", approval, "TOPRIGHT", -16, y, 80)
            line.gold:SetJustifyH("RIGHT")
            approval.places[place] = line
        end
        approval.text = widgets.CreateWrappedText(approval, "GameFontDisableSmall", 16, -130, 380, 56)
        approval.review = widgets.CreateButton(approval, 140, L("Look at Kills"), function()
            local pending = rewards.ToApprove()
            if not pending then return end
            month, kill = pending.month, nil
            view.guildPlayer = pending.review[1] and pending.review[1].kill.byKey or nil
            nav.ShowPage("reports")
        end)
        approval.review:SetPoint("BOTTOMRIGHT", approval, "BOTTOMRIGHT", -16, 16)
        approval.approve = widgets.CreateButton(approval, 220, L("Approve Results"), function()
            local pending = rewards.ToApprove()
            if not pending then return end
            dialogs.Confirm({
                title = L("Approve %s?", Theme.MonthName(pending.month)), message = ApproveText(pending), confirmLabel = L("Approve"),
                onConfirm = function()
                    rewards.Approve(pending)
                    Refresh()
                end,
            })
        end)
        approval.approve:SetPoint("BOTTOMLEFT", approval, "BOTTOMLEFT", 16, 16)

        Shared.CreateHeading(widgets, frame, 416, TOP - 270, 412, L("OFFICERS"))
        officers = Shared.CreatePanel(widgets, frame, 416, TOP - 302, 412, 44)
        officers.rank = widgets.CreateDropdown(officers, {
            width = 380, caption = L("Lowest officer rank:"),
            options = function()
                local options = {}
                for rank = 1, GuildBoard.MAX_OFFICER_RANK do
                    local name = repo.IsDemo() and DEMO_RANKS[rank] or not repo.IsDemo() and roster.RankName(rank)
                    if name then options[#options + 1] = { value = rank, label = name } end
                end
                return options
            end,
            current = function() return (moderation.OfficerRank()) end,
            onSelect = function(rank)
                moderation.SetOfficerRank(rank)
                Refresh()
            end,
        })
        officers.rank:SetPoint("LEFT", officers, "LEFT", 16, 0)
        widgets.AddTooltip(officers.rank, "ANCHOR_TOP", function(_, tooltip)
            tooltip:SetText(L("Lowest Officer Rank"), 1.00, 0.78, 0.39)
            tooltip:AddLine(L("Members with this rank or a higher one see reports, cancel kills and ban players from the leaderboard."), 0.9, 0.9, 0.9, true)
        end)
    end

    local function NewPage(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetAllPoints()
        return frame
    end

    function reportsPage.Build(parent)
        reportsPage.frame = NewPage(parent)
        BuildPlayers(reportsPage.frame)
        return reportsPage.frame
    end

    function settingsPage.Build(parent)
        settingsPage.frame = NewPage(parent)
        BuildPlan(settingsPage.frame)
        BuildApproval(settingsPage.frame)
        return settingsPage.frame
    end

    -- Refresh: reports -------------------------------------------------------------------------------

    local function FillPlayer(reports, board, toCheck)
        return function(row, score, place)
            if not row.points then
                row.points = widgets.CreateText(row, "GameFontNormalSmall", "RIGHT", row, "RIGHT", -8, 0, 36)
                row.points:SetJustifyH("RIGHT")
                row.state = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -48, 0, 70)
                row.state:SetJustifyH("RIGHT")
                row.text:SetWidth(140)
            end
            row:SetSelected(selected ~= nil and score.key == selected.key)
            row.text:SetText(string.format("|cffc4b28e%s|r  %s", score.isExtra and "-" or place .. ".", score.name))
            row.points:SetText(tostring(math.max(0, score.points)))
            local count = #(reports[score.key] or {})
            row.state:SetText(board.BanOf(score.key, month) and L("|cffff6655Banned|r")
                or count > 0 and Colored(ns.Util.CountOf(count, "report"))
                or toCheck[score.key] and L("|cffff9955%d to check|r", toCheck[score.key]) or "")
        end
    end

    local function FillReport(row, report)
        if not row.detail then
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -5)
            row.text:SetWidth(210)
            row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -21, 210)
        end
        row:SetSelected(false)
        row.text:SetText("|cffff9955" .. (GuildBoard.REASONS[report.reason] or GuildBoard.REASONS[#GuildBoard.REASONS]) .. "|r")
        row.detail:SetText(L("By %s, %s", report.by, Theme.ClockShort(report.at)))
    end

    -- Who can confirm a kill, or what an officer should look at.
    local function ProofText(item)
        local entry = not item.isVoid and review[item.id]
        if entry then
            local parts = {}
            for i, reason in ipairs(entry.reasons) do parts[i] = L.Format(REASONS[reason], entry.count) end
            return "|cffff9955" .. table.concat(parts, ", ") .. "|r"
        end
        local names = {}
        for _, name in pairs(item.witnesses) do names[#names + 1] = name end
        table.sort(names)
        return #names > 0 and L("|cffa3e635Seen by %s|r", table.concat(names, ", ")) or ""
    end

    local function FillKill(row, item)
        if not row.how then
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -5)
            row.text:SetWidth(150)
            row.points = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -8, -5, 64)
            row.points:SetJustifyH("RIGHT")
            row.how = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 12, -20, 210)
            row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -34, 210)
            row.proof = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 12, -48, 226)
        end
        row:SetSelected(kill == item)
        row.text:SetText(string.format("%s |cffc4b28e%s|r", item.entry.enemy, item.level > 0 and item.level or "?"))
        row.points:SetText(item.isVoid and L("|cffff6655Canceled|r") or ns.Util.CountOf(item.points, "point"))
        row.how:SetText(item.caller and L("Rally of %s", item.caller) or L("The Hunt, nominated by %s", item.entry.by))
        row.detail:SetText(string.format("%s, %s", Theme.ZoneName(item.zone), Theme.ClockShort(item.time)))
        row.proof:SetText(ProofText(item))
    end

    -- Everybody on the leaderboard of the month, then players banned without points that month, so their ban can
    -- still be lifted.
    local function PlayersOf(board)
        local list, listed = {}, {}
        for _, score in ipairs(board.Ranking(month, true)) do
            list[#list + 1], listed[score.key] = score, true
        end
        for _, banned in ipairs(board.Banned(month)) do
            if not listed[banned.key] and banned.name then
                list[#list + 1] = { key = banned.key, name = banned.name, points = 0, kills = 0, assists = 0, isExtra = true }
            end
        end
        return list
    end

    local function StatusText(ban, list)
        if ban then
            return L("|cffff6655Banned %s:|r %s", ban.isOpen and L("until you lift the ban") or L("for %s", Theme.MonthName(month)),
                GuildBoard.REASONS[ban.reason] or "")
        end
        if #list > 0 then return L("%s. Read them below.", Colored(ns.Util.CountOf(#list, "open report"))) end
        return L("|cffa3e635No open reports.|r")
    end

    local function ShowPlayers(board)
        local reports = moderation.Reports(month)
        local list, toCheck = PlayersOf(board), {}
        review = {}
        for _, entry in ipairs(moderation.Review(month)) do
            review[entry.kill.id] = entry
            toCheck[entry.kill.byKey] = (toCheck[entry.kill.byKey] or 0) + 1
        end
        selected = nil
        for _, score in ipairs(list) do
            if score.key == view.guildPlayer then selected = score end
        end
        -- Nobody picked yet: the first one with reports, so they are seen at once.
        if not selected then
            for _, score in ipairs(list) do
                if not selected and reports[score.key] then selected = score end
            end
            for _, score in ipairs(list) do
                if not selected and toCheck[score.key] then selected = score end
            end
        end
        if kill and (board.Kill(kill.id) ~= kill or kill.isVoid) then kill = nil end
        players.month.SetLabel(Theme.MonthName(month))
        players.list.Set(list, FillPlayer(reports, board, toCheck))
        players.empty:SetShown(#list == 0)

        local ban = selected and board.BanOf(selected.key, month)
        local open = selected and reports[selected.key] or {}
        local kills = selected and board.KillsOf(selected.key, month) or {}
        card.name:SetText(selected and "|cffffd98a" .. selected.name .. "|r" or L("Pick a player"))
        card.stats:SetText(selected and L("%s, %s, %s in %s", ns.Util.CountOf(math.max(0, selected.points), "point"),
            ns.Util.CountOf(selected.kills, "kill"), ns.Util.CountOf(selected.assists, "assist"), Theme.MonthName(month))
            or L("Their reports and kills show up here."))
        card.status:SetText(selected and StatusText(ban, open) or "")
        local mayBan = selected ~= nil and moderation.MayBan(selected.key)
        card.ban:SetShown(mayBan and not ban)
        card.lift:SetShown(mayBan and ban ~= nil)

        reportList.Set(open, FillReport)
        reportList.empty:SetShown(#open == 0)
        reportList.empty:SetText(selected and L("Nobody reported this player.") or L("Reports show up here."))
        reportList.dismiss:SetEnabled(#open > 0)

        killList.Set(kills, FillKill)
        killList.empty:SetShown(#kills == 0)
        killList.empty:SetText(selected and L("No kills of their own. They helped others.") or L("Kills show up here."))
        killList.cancel:SetEnabled(kill ~= nil and board.Result(month) == nil)
    end

    -- Refresh: settings ------------------------------------------------------------------------

    local function ShowPlan(board)
        local nextMonth = calendar.MonthAfter(calendar.Month(calendar.Now()))
        local amounts = board.Plan(nextMonth) or rewards.Plan(calendar.Month(calendar.Now())) or { 0, 0, 0 }
        -- The boxes only change with the saved amounts, so a refresh does not undo what is being typed.
        local key = nextMonth .. table.concat(amounts, "/") .. tostring(repo.IsDemo())
        if key ~= shownPlan then
            shownPlan = key
            for place, box in ipairs(plan.boxes) do box:SetText(tostring(amounts[place])) end
        end
        local active, saved = rewards.ActiveMembers(), rewards.Plan(nextMonth)
        plan.month:SetText(L("Rewards for %s", Theme.MonthName(nextMonth)))
        plan.save:SetEnabled(active >= rewards.ACTIVE_MEMBERS)
        if active < rewards.ACTIVE_MEMBERS then
            plan.hint:SetText(L("Rewards need %d active members with GrudgeHyper. You have %d so far.", rewards.ACTIVE_MEMBERS, active))
        else
            plan.hint:SetText(L("%s You can change it until the month begins. You pay the rewards yourself.", saved and L("Saved: %s.", rewards.PlanText(saved)) or L("Not set yet.")))
        end
        recruiting.check:SetChecked(board.IsRecruiting())
        local rank, name = moderation.OfficerRank()
        officers.rank.SetLabel(repo.IsDemo() and DEMO_RANKS[rank] or name or L("Rank %s", rank + 1))
    end

    local function ShowApproval()
        local pending = rewards.ToApprove()
        approval.title:SetText(pending and Theme.MonthName(pending.month) or L("Nothing to approve"))
        for place, line in ipairs(approval.places) do
            local winner = pending and pending.winners[place]
            line.medal:SetShown(winner ~= nil)
            line.place:SetShown(winner ~= nil)
            line.name:SetText(winner and string.format("%s |cff9c907a%s|r", winner.name, ns.Util.CountOf(winner.points, "point")) or "")
            line.gold:SetText(winner and "|cffffc864" .. pending.plan[place] .. "g|r" or "")
        end
        if pending and #pending.winners == 0 then
            approval.places[1].name:SetText(L("|cff9c907aNobody reached %d points.|r", rewards.MIN_POINTS))
        end
        approval.review:SetShown(pending ~= nil and #pending.review > 0)
        approval.text:SetText(pending and L("%sApproving tells the whole guild who won. It can't be changed afterwards. Winners are then asked whether you paid them.", #pending.review > 0 and "|cffff9955" .. ReviewText(pending) .. "|r " or "")
            or L("When a month with rewards ends, its winners show up here for you to approve."))
        approval.approve:SetShown(pending ~= nil)
        approval.approve:SetText(pending and L("Approve %s", Theme.MonthName(pending.month)) or "")
    end

    function reportsPage.Refresh()
        local board = repo.Board()
        if not board then return end
        local current = calendar.Month(calendar.Now())
        -- Last month first while it waits for approval.
        if not month or (month ~= current and month ~= calendar.MonthBefore(current)) then
            local pending = rewards.ToApprove()
            month = pending and pending.month or current
        end
        ShowPlayers(board)
    end

    function settingsPage.Refresh()
        local board = repo.Board()
        if not board then return end
        ShowPlan(board)
        ShowApproval()
    end

    function reportsPage.SetShown(isShown) reportsPage.frame:SetShown(isShown) end
    function settingsPage.SetShown(isShown) settingsPage.frame:SetShown(isShown) end

    --- Another guild, or the demo: start again.
    function manage.Reset()
        month, selected, kill, shownPlan, view.guildPlayer = nil, nil, nil, nil, nil
    end

    manage.reports, manage.settings = reportsPage, settingsPage
    return manage
end
