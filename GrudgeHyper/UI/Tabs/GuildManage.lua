-- GrudgeHyper UI/Tabs/GuildManage.lua
-- The "Manage" page of the Guild Vendetta tab. Officers review players and cancel kills. The guild master also bans, sets the
-- rewards and approves the results.
local _, ns = ...

local Theme, GuildBoard, Shared = ns.Theme, ns.GuildBoard, ns.VengeanceUI
local TOP = -48 -- below the leaderboard's own buttons

--- deps: widgets, dialogs, moderation, rewards, summaries, guildRepo, calendar, view
function ns.CreateGuildManage(deps)
    local widgets, dialogs, moderation, rewards = deps.widgets, deps.dialogs, deps.moderation, deps.rewards
    local repo, calendar, view = deps.guildRepo, deps.calendar, deps.view
    local section = {}
    local page, players, monthField, noPlayers, detail, plan
    local month, shownPlan -- month being reviewed; the amounts in the boxes
    local selected, kill, reason = nil, nil, 1

    local function Build_Players()
        Shared.CreateHeading(widgets, page, 0, TOP, 400, "PLAYERS")
        monthField = widgets.CreateDropdown(page, {
            width = 400, caption = "Month:",
            options = function()
                local current = calendar.Month(calendar.Now())
                local previous = calendar.MonthBefore(current)
                return { { value = current, label = Theme.MonthName(current) }, { value = previous, label = Theme.MonthName(previous) } }
            end,
            current = function() return month end,
            onSelect = function(value)
                month, kill = value, nil
                section.Refresh()
            end,
        })
        monthField:SetPoint("TOPLEFT", page, "TOPLEFT", 0, TOP - 32)
        players = Shared.CreateList(widgets, page, "GuildPlayerScroll", 0, TOP - 62, 400, 180, 24, function(row)
            view.guildPlayer, kill = row.item.key, nil
            section.Refresh()
        end)
        noPlayers = widgets.CreateWrappedText(players.inset, "GameFontDisable", 20, -20, 350)
        noPlayers:SetText("Nobody has scored in this month.")
    end

    -- Digits only; anything else counts as 0.
    local function Gold(box)
        return math.min(GuildBoard.MAX_GOLD, tonumber((box:GetText() or ""):match("^%s*(%d+)%s*$")) or 0)
    end

    local function ApproveText(pending)
        local lines = {}
        for place, winner in ipairs(pending.winners) do
            lines[place] = string.format("%s  %s, %s: %dg", Theme.Ordinal(place), winner.name, ns.Util.CountOf(winner.points, "point"), pending.plan[place])
        end
        if #lines == 0 then lines[1] = string.format("Nobody reached %d points, so nobody wins a reward.", rewards.MIN_POINTS) end
        return table.concat(lines, "\n") .. "\n\nThis can't be changed afterwards. You pay the rewards yourself."
    end

    local function BuildPlan()
        plan = CreateFrame("Frame", nil, page)
        plan:SetAllPoints()
        Shared.CreateHeading(widgets, plan, 0, -302, 400, "NEXT MONTH'S REWARDS")
        plan.boxes = {}
        for place = 1, 3 do
            local x = (place - 1) * 88
            widgets.CreateText(plan, "GameFontNormalSmall", "TOPLEFT", plan, "TOPLEFT", x, -340, 24):SetText(Theme.Ordinal(place))
            local box = CreateFrame("EditBox", ns.FRAME_PREFIX .. "RewardBox" .. place, plan, "InputBoxTemplate")
            box:SetSize(48, 22)
            box:SetPoint("TOPLEFT", plan, "TOPLEFT", x + 30, -335)
            box:SetAutoFocus(false)
            box:SetMaxLetters(5)
            box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
            box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            plan.boxes[place] = box
        end
        plan.save = widgets.CreateButton(plan, 130, "Set Rewards", function()
            rewards.SetPlan(Gold(plan.boxes[1]), Gold(plan.boxes[2]), Gold(plan.boxes[3]))
            section.Refresh()
        end)
        plan.save:SetPoint("TOPLEFT", page, "TOPLEFT", 270, -334)
        plan.hint = widgets.CreateText(plan, "GameFontDisableSmall", "TOPLEFT", plan, "TOPLEFT", 0, -364, 400)
        plan.approve = widgets.CreateButton(plan, 220, "Approve Results", function()
            local pending = rewards.ToApprove()
            if not pending then return end
            dialogs.Confirm({
                title = "Approve " .. Theme.MonthName(pending.month) .. "?", message = ApproveText(pending), confirmLabel = "Approve",
                onConfirm = function()
                    rewards.Approve(pending)
                    section.Refresh()
                end,
            })
        end)
        plan.approve:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -384)
        plan.recruiting = CreateFrame("CheckButton", nil, plan, "UICheckButtonTemplate")
        plan.recruiting:SetPoint("TOPLEFT", page, "TOPLEFT", 232, -384)
        plan.recruiting:SetSize(24, 24)
        if plan.recruiting.Text then plan.recruiting.Text:SetText("") end
        plan.recruiting:SetScript("OnClick", function(self)
            deps.summaries.SetRecruiting(self:GetChecked() == true)
            section.Refresh()
        end)
        widgets.AddTooltip(plan.recruiting, "ANCHOR_RIGHT", function(_, tooltip)
            tooltip:SetText("Recruiting", 1.00, 0.78, 0.39)
            tooltip:AddLine("Players of other guilds, or without one, can whisper the guild member they met.", 0.9, 0.9, 0.9, true)
        end)
        widgets.CreateText(plan, "GameFontHighlightSmall", "LEFT", plan.recruiting, "RIGHT", 4, 0, 130):SetText("Recruiting")
    end

    local function ConfirmBan(isOpen)
        local score, banMonth, banReason = selected, month, reason
        dialogs.Confirm({
            title = string.format("Ban %s?", score.name),
            message = string.format("%s won't be ranked or win rewards %s. Their points are hidden, not deleted, and they're told the reason: %s.",
                score.name, isOpen and "until you lift the ban" or "for " .. Theme.MonthName(month), GuildBoard.REASONS[reason]),
            confirmLabel = "Ban",
            onConfirm = function()
                moderation.Ban(score, banMonth, isOpen, banReason)
                section.Refresh()
            end,
        })
    end

    local function BuildDetail()
        Shared.CreateHeading(widgets, page, 416, TOP, 412, "REVIEW")
        detail = { pane = Shared.CreatePanel(widgets, page, 416, TOP - 32, 412, 88) }
        detail.name = widgets.CreateText(detail.pane, "GameFontNormal", "TOPLEFT", detail.pane, "TOPLEFT", 14, -12, 380)
        detail.info = widgets.CreateWrappedText(detail.pane, "GameFontHighlightSmall", 14, -32, 384, 48)
        detail.kills = Shared.CreateList(widgets, page, "GuildKillScroll", 416, TOP - 128, 412, 148, 40, function(row)
            kill = not row.item.isVoid and row.item or nil
            section.Refresh()
        end)
        detail.noKills = widgets.CreateWrappedText(detail.kills.inset, "GameFontDisable", 20, -20, 360)

        detail.cancel = widgets.CreateButton(page, 130, "Cancel Kill", function()
            local chosen = kill
            dialogs.Confirm({
                title = "Cancel This Kill?",
                message = string.format("%s killed %s. Everybody loses the points for this kill, and the player is back on The Hunt. This can't be undone.",
                    chosen.by, chosen.entry.enemy),
                confirmLabel = "Cancel Kill",
                onConfirm = function()
                    moderation.CancelKill(chosen)
                    kill = nil
                    section.Refresh()
                end,
            })
        end)
        detail.cancel:SetPoint("TOPLEFT", page, "TOPLEFT", 416, -330)
        detail.close = widgets.CreateButton(page, 130, "Close Reports", function()
            moderation.CloseReports(selected.key, month)
            section.Refresh()
        end)
        detail.close:SetPoint("LEFT", detail.cancel, "RIGHT", 10, 0)

        detail.reason = widgets.CreateDropdown(page, {
            width = 412, caption = "Reason:", label = GuildBoard.REASONS[1],
            options = function()
                local options = {}
                for i, text in ipairs(GuildBoard.REASONS) do options[i] = { value = i, label = text } end
                return options
            end,
            current = function() return reason end,
            onSelect = function(value) reason = value end,
        })
        detail.reason:SetPoint("TOPLEFT", page, "TOPLEFT", 416, -357)
        detail.banMonth = widgets.CreateButton(page, 180, "Ban for This Month", function() ConfirmBan(false) end)
        detail.banMonth:SetPoint("TOPLEFT", page, "TOPLEFT", 416, -384)
        detail.banOpen = widgets.CreateButton(page, 130, "Ban Until Lifted", function() ConfirmBan(true) end)
        detail.banOpen:SetPoint("LEFT", detail.banMonth, "RIGHT", 10, 0)
        detail.lift = widgets.CreateButton(page, 180, "Lift Ban", function()
            moderation.LiftBan(selected)
            section.Refresh()
        end)
        detail.lift:SetPoint("TOPLEFT", page, "TOPLEFT", 416, -384)
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Build_Players()
        BuildPlan()
        BuildDetail()
        return page
    end

    -- Refresh ----------------------------------------------------------------------------------------

    local function FillPlayer(reports, board)
        return function(row, score, place)
            if not row.points then
                row.points = widgets.CreateText(row, "GameFontNormalSmall", "RIGHT", row, "RIGHT", -10, 0, 50)
                row.points:SetJustifyH("RIGHT")
                row.state = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -66, 0, 90)
                row.state:SetJustifyH("RIGHT")
                row.text:SetWidth(200)
            end
            row:SetSelected(selected ~= nil and score.key == selected.key)
            row.text:SetText(string.format("|cffc4b28e%d.|r  %s", place, score.name))
            row.points:SetText(tostring(math.max(0, score.points)))
            local count = #(reports[score.key] or {})
            row.state:SetText(board.BanOf(score.key, month) and "|cffff6655Banned|r"
                or count > 0 and "|cffff9955" .. ns.Util.CountOf(count, "report") .. "|r" or "")
        end
    end

    local function FillKill(row, item)
        if not row.detail then
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
            row.text:SetWidth(270)
            row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -23, 350)
            row.points = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -6, 80)
            row.points:SetJustifyH("RIGHT")
        end
        row:SetSelected(kill == item)
        row.text:SetText(string.format("%s |cffc4b28e%s|r", item.entry.enemy, "Level " .. (item.level > 0 and item.level or "?")))
        row.detail:SetText(string.format("%s, %s, %s", Theme.ZoneName(item.zone), Theme.Clock(item.time),
            item.caller and "avenged " .. item.caller or "nominated by " .. item.entry.by))
        row.points:SetText(item.isVoid and "|cffff6655Canceled|r" or ns.Util.CountOf(item.points, "point"))
    end

    local function ReportText(list)
        local counts, names, parts = {}, {}, {}
        for _, report in ipairs(list) do
            counts[report.reason] = (counts[report.reason] or 0) + 1
            names[#names + 1] = report.by
        end
        for i, text in ipairs(GuildBoard.REASONS) do
            if counts[i] then parts[#parts + 1] = text .. (counts[i] > 1 and " x" .. counts[i] or "") end
        end
        return string.format("Reported: %s. By %s.", table.concat(parts, ", "), table.concat(names, ", "))
    end

    local function ShowDetail(board, reports, isMaster)
        local ban = selected and board.BanOf(selected.key, month)
        local list = selected and reports[selected.key] or {}
        local kills = selected and board.KillsOf(selected.key, month) or {}
        detail.name:SetText(selected and selected.name or "Pick a player")
        local lines = {}
        if selected then
            lines[1] = string.format("%s, %s, %s", ns.Util.CountOf(math.max(0, selected.points), "point"), ns.Util.CountOf(selected.kills, "kill"),
                ns.Util.CountOf(selected.assists, "assist"))
            if ban then
                lines[#lines + 1] = string.format("|cffff6655Banned %s.|r %s.", ban.isOpen and "until lifted" or "for this month", GuildBoard.REASONS[ban.reason])
            end
            lines[#lines + 1] = #list > 0 and ReportText(list) or not ban and "No open reports." or nil
        end
        detail.info:SetText(table.concat(lines, "\n"))
        detail.kills.Set(kills, FillKill)
        detail.noKills:SetShown(#kills == 0)
        detail.noKills:SetText(selected and "No kills of their own. They helped others." or "Their kills will show up here.")
        detail.cancel:SetEnabled(kill ~= nil and board.Result(month) == nil)
        detail.close:SetEnabled(#list > 0)
        local mayBan = isMaster and selected ~= nil
        detail.reason:SetShown(mayBan and not ban)
        detail.banMonth:SetShown(mayBan and not ban)
        detail.banOpen:SetShown(mayBan and not ban)
        detail.lift:SetShown(mayBan and ban ~= nil)
    end

    local function ShowPlan(isMaster)
        plan:SetShown(isMaster)
        if not isMaster then return end
        local nextMonth = calendar.MonthAfter(calendar.Month(calendar.Now()))
        local amounts = repo.Board().Plan(nextMonth) or rewards.Plan(calendar.Month(calendar.Now())) or { 0, 0, 0 }
        -- The boxes only change with the saved amounts, so a refresh does not undo what is being typed.
        local key = nextMonth .. table.concat(amounts, "/") .. tostring(repo.IsDemo())
        if key ~= shownPlan then
            shownPlan = key
            for place, box in ipairs(plan.boxes) do box:SetText(tostring(amounts[place])) end
        end
        local active, saved = rewards.ActiveMembers(), rewards.Plan(nextMonth)
        plan.save:SetEnabled(active >= rewards.ACTIVE_MEMBERS)
        if active < rewards.ACTIVE_MEMBERS then
            plan.hint:SetText(string.format("Needs %d active members with GrudgeHyper. You have %d so far.", rewards.ACTIVE_MEMBERS, active))
        else
            plan.hint:SetText(string.format("Gold for %s. %s", Theme.MonthName(nextMonth), saved and "Set: " .. rewards.PlanText(saved) .. "." or "Not set yet."))
        end
        plan.recruiting:SetChecked(repo.Board().IsRecruiting())
        local pending = rewards.ToApprove()
        plan.approve:SetEnabled(pending ~= nil)
        plan.approve:SetText(pending and "Approve " .. Theme.MonthName(pending.month) or "Nothing to Approve")
    end

    function section.Refresh()
        local board, isMaster = repo.Board(), moderation.IsMaster()
        if not board then return end
        local current = calendar.Month(calendar.Now())
        -- Last month first while it waits for approval.
        if not month or (month ~= current and month ~= calendar.MonthBefore(current)) then
            local pending = rewards.ToApprove()
            month = pending and pending.month or current
        end
        local ranking, reports = board.Ranking(month, true), moderation.Reports(month)
        selected = nil
        for _, score in ipairs(ranking) do
            if score.key == view.guildPlayer then selected = score end
        end
        if kill and (board.Kill(kill.id) ~= kill or kill.isVoid) then kill = nil end
        monthField.SetLabel(Theme.MonthName(month))
        players.Set(ranking, FillPlayer(reports, board))
        noPlayers:SetShown(#ranking == 0)
        detail.banMonth:SetText("Ban for " .. Theme.MonthName(month))
        ShowDetail(board, reports, isMaster)
        ShowPlan(isMaster)
    end

    --- Another guild, or the demo: start again.
    function section.Reset()
        month, selected, kill, shownPlan, view.guildPlayer = nil, nil, nil, nil, nil
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
