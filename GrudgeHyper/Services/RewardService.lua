-- GrudgeHyper Services/RewardService.lua
-- Gold rewards for the first three places of a month. The guild master sets the amounts before the month begins and
-- approves the result after it ends; each winner then says whether they were paid. The addon only shows this.
-- It never handles gold, trades or mail.
local _, ns = ...

local GuildBoard = ns.GuildBoard
local ACTIVE_MEMBERS, ACTIVE_SECONDS = 10, 30 * 86400
local MIN_POINTS = 30
local ASK_AGAIN_SECONDS = 3 * 86400
local REMIND_SECONDS = 7 * 86400 -- before a month ends

--- deps: guildSync, guildHistory, guildRepo, guildRoster, moderation, calendar, identity, units, bus, log
function ns.CreateRewardService(deps)
    local sync, repo, roster, moderation = deps.guildSync, deps.guildRepo, deps.guildRoster, deps.moderation
    local calendar, identity, units, bus, log = deps.calendar, deps.identity, deps.units, deps.bus, deps.log
    local reminded = {}
    local rewards = { ACTIVE_MEMBERS = ACTIVE_MEMBERS, MIN_POINTS = MIN_POINTS }

    local REFUSED = {
        rank = "Only the guild master can do that.",
        approved = "The results of that month are already approved.",
        month = "That month can't be changed any more.",
        noplan = "There were no rewards that month.",
        unlisted = "That has already been answered.",
    }

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end
    local function ThisMonth() return calendar.Month(calendar.Now()) end

    local function Say(text)
        log.Print((repo.IsDemo() and "|cff9c907a(Demo)|r " or "") .. text)
    end

    sync.SetLiveCheck("PLAN", function(event) return not moderation.IsMaster(event.authorKey) and "rank" or nil end)
    -- The guild master approves the result, so they cannot be one of the winners.
    sync.SetLiveCheck("RESULT", function(event)
        if not moderation.IsMaster(event.authorKey) then return "rank" end
        for place = 1, 3 do
            if event["name" .. place]:lower() == event.author:lower() then return "rank" end
        end
        return nil
    end)
    for _, kind in ipairs({ "PLAN", "RESULT" }) do
        deps.guildHistory.SetAuthority(kind, function(key) return moderation.IsMaster(key) end)
    end

    -- Questions ------------------------------------------------------------------------------------

    --- Guild members whose addon was ever heard and who are still in the guild, the user included.
    function rewards.AddonMembers()
        if repo.IsDemo() then return 18 end
        local store, ownKey, count = repo.Store(), OwnKey(), 1
        for key in pairs(store and store.seen or {}) do
            if key ~= ownKey and roster.IsMember(key) ~= false then count = count + 1 end
        end
        return count
    end

    --- Guild members whose addon was heard in the last 30 days, the user included.
    function rewards.ActiveMembers()
        if repo.IsDemo() then return 12 end
        local store, now, ownKey, count = repo.Store(), calendar.Now(), OwnKey(), 1
        for key, heardAt in pairs(store and store.seen or {}) do
            if key ~= ownKey and now - heardAt <= ACTIVE_SECONDS and roster.IsMember(key) ~= false then count = count + 1 end
        end
        return count
    end

    --- Amounts of a month { first, second, third }, or nil when it has no rewards.
    function rewards.Plan(month)
        local board = repo.Board()
        local plan = board and board.Plan(month)
        return plan and plan[1] + plan[2] + plan[3] > 0 and plan or nil
    end

    --- "1st 50g, 2nd 30g, 3rd 10g"
    function rewards.PlanText(plan)
        local parts = {}
        for place = 1, 3 do
            if plan[place] > 0 then parts[#parts + 1] = string.format("%s %dg", ns.Theme.Ordinal(place), plan[place]) end
        end
        return table.concat(parts, ", ")
    end

    -- The first three who can win: enough points, not banned, still in the guild and not the guild master.
    local function Winners(month)
        local winners, ownKey = {}, OwnKey()
        for _, score in ipairs(repo.Board().Ranking(month)) do
            if #winners < 3 and score.key ~= ownKey and score.points >= MIN_POINTS
                and (repo.IsDemo() or roster.IsMember(score.key) ~= false) then
                winners[#winners + 1] = score
            end
        end
        return winners
    end

    --- For the guild master: last month's result while it waits for approval, or nil. { month, plan, winners, review }
    --- review: kills of the winners that somebody should look at, see moderation.Review.
    function rewards.ToApprove()
        local month = calendar.MonthBefore(ThisMonth())
        local plan = moderation.IsMaster() and rewards.Plan(month)
        if not plan or repo.Board().Result(month) then return nil end
        local winners, isWinner, review = Winners(month), {}, {}
        for _, score in ipairs(winners) do isWinner[score.key] = true end
        for _, entry in ipairs(moderation.Review(month)) do
            local isTheirs = isWinner[entry.kill.byKey]
            for key in pairs(entry.kill.joined) do isTheirs = isTheirs or isWinner[key] end
            if isTheirs then review[#review + 1] = entry end
        end
        return { month = month, plan = plan, winners = winners, review = review }
    end

    --- Rewards of all approved months, newest first: { month, place, name, gold, isOwn, answer = nil, "paid" or "unpaid" }
    function rewards.History()
        local list, board, ownName = {}, repo.Board(), units.OwnFullName():lower()
        for _, result in ipairs(board and board.Results() or {}) do
            for place = 1, 3 do
                local winner = result.places[place]
                if winner and winner.gold > 0 then
                    list[#list + 1] = {
                        month = result.month, place = place, name = winner.name, gold = winner.gold, answer = winner.answer,
                        isOwn = winner.name:lower() == ownName,
                    }
                end
            end
        end
        return list
    end

    --- The user's oldest reward that was not paid yet, or nil.
    function rewards.Question()
        local found
        for _, entry in ipairs(rewards.History()) do
            if entry.isOwn and entry.answer ~= "paid" then found = entry end
        end
        return found
    end

    --- The same, but only when it is time to ask (again).
    function rewards.QuestionDue()
        local question, store = rewards.Question(), repo.Store()
        if not question or not (repo.IsDemo() or sync.IsSharing()) then return nil end
        return calendar.Now() - (store.asked[question.month] or 0) >= ASK_AGAIN_SECONDS and question or nil
    end

    --- The user closed the question. It comes back after 3 days.
    function rewards.Postpone(question)
        repo.Store().asked[question.month] = calendar.Now()
    end

    -- Actions --------------------------------------------------------------------------------------

    --- Sets the amounts for next month. Returns whether they were sent.
    function rewards.SetPlan(first, second, third)
        local active = rewards.ActiveMembers()
        if active < ACTIVE_MEMBERS and first + second + third > 0 then
            Say(string.format("Rewards need %d guild members active with GrudgeHyper in the last 30 days. You have %d so far.",
                ACTIVE_MEMBERS, active))
            return false
        end
        return sync.Try("PLAN", { calendar.MonthAfter(ThisMonth()), first, second, third }, Say, REFUSED)
    end

    function rewards.Approve(pending)
        local fields = { pending.month }
        for place = 1, 3 do
            local winner = pending.winners[place]
            fields[place * 2] = winner and winner.name or ""
            fields[place * 2 + 1] = winner and pending.plan[place] or 0
        end
        return sync.Try("RESULT", fields, Say, REFUSED)
    end

    --- The user's answer. "Yes" is final; "not yet" is asked again.
    function rewards.Answer(question, isPaid)
        rewards.Postpone(question)
        if isPaid or question.answer ~= "unpaid" then
            sync.Try("PAID", { question.month, question.place, isPaid and 1 or 0 }, Say, REFUSED)
        end
    end

    bus.Subscribe(ns.Events.GUILD_EVENT_STORED, function(event, isOwn)
        if repo.Board().ignored[event.id] then return end
        if event.kind == "PLAN" then
            local plan = rewards.Plan(event.month)
            Say(plan and string.format("Guild rewards for %s: %s.", ns.Theme.MonthName(event.month), rewards.PlanText(plan))
                or string.format("There will be no guild rewards in %s.", ns.Theme.MonthName(event.month)))
        elseif event.kind == "RESULT" then
            local parts = {}
            for place = 1, 3 do
                if event["name" .. place] ~= "" then parts[#parts + 1] = ns.Theme.Ordinal(place) .. " " .. event["name" .. place] end
            end
            Say(#parts > 0 and string.format("Guild results for %s: %s.", ns.Theme.MonthName(event.month), table.concat(parts, ", "))
                or string.format("Nobody won a guild reward in %s.", ns.Theme.MonthName(event.month)))
        elseif event.kind == "PAID" and isOwn then
            Say(event.isPaid == 1 and "Your answer is saved. Enjoy your reward!"
                or "Your answer is saved. You'll be asked again in a few days.")
        elseif event.kind == "PAID" and moderation.IsMaster() then
            Say(string.format(event.isPaid == 1 and "%s says their reward for %s was paid." or "%s says their reward for %s hasn't been paid yet.",
                event.author, ns.Theme.MonthName(event.month)))
        end
    end)

    -- Tells the guild master what is waiting, once per session.
    local function Remind(id, text)
        if not reminded[id] then
            reminded[id] = true
            Say(text)
        end
    end

    --- Every minute.
    function rewards.Tick()
        if repo.IsDemo() or not sync.IsSharing() or not repo.Store() or not moderation.IsMaster() then return end
        local pending, now = rewards.ToApprove(), calendar.Now()
        if pending then
            Remind(pending.month, string.format("The guild results for %s are waiting for your approval. You find them in the Guild Vendetta tab under Manage.",
                ns.Theme.MonthName(pending.month)))
        end
        local month = ThisMonth()
        local nextMonth = calendar.MonthAfter(month)
        if calendar.Month(now + REMIND_SECONDS) == nextMonth and rewards.Plan(month) and not repo.Board().Plan(nextMonth) then
            Remind(nextMonth, string.format("There are no guild rewards for %s yet. You can set them in the Guild Vendetta tab under Manage.",
                ns.Theme.MonthName(nextMonth)))
        end
    end

    return rewards
end
