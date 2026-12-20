-- GrudgeHyper UI/Tabs/GuildOverview.lua
-- The "Overview" page of the Guild Vendetta tab: hunting status, own place, the members with the most Vengeance Points,
-- statistics of calls for help, and this month at a glance.
local _, ns = ...

local Theme, GuildBoard, Icons = ns.Theme, ns.GuildBoard, ns.Icons
local COPIES = GuildBoard.REQUIRED_COPIES
local TOP = 5
local GUILD_FACTS = { "Kills", "Most Wanted", "Busiest zone", "Members", "Rewards" }
local OWN_FACTS = { "Kills", "Next place", "Nominations", "Call for help", "Missed calls" }
local CALL_ROWS = { { "count", "Calls" }, { "accepted", "Accepted" }, { "avenged", "Avenged" } }

--- deps: widgets, overview, moderation, guildSync, rewards
function ns.CreateGuildOverview(deps)
    local widgets, overview, moderation, sync = deps.widgets, deps.overview, deps.moderation, deps.guildSync
    local section = {}
    local page, light, status, place, topHint
    local topRows, callCells, guildFacts, ownFacts = {}, {}, {}, {}

    local function StatusTooltip(_, tooltip)
        local isOpen, count, blocked = sync.Status()
        tooltip:SetText(isOpen and "Hunt Open" or "Hunt Closed", isOpen and 0.64 or 1, isOpen and 0.90 or 0.40, isOpen and 0.21 or 0.33)
        if blocked then
            tooltip:AddLine("Paused: " .. blocked .. ".", 0.9, 0.9, 0.9, true)
        elseif isOpen then
            tooltip:AddLine(ns.Util.CountOf(count, "guildmate") .. " can record your kills.", 0.9, 0.9, 0.9, true)
        else
            tooltip:AddLine(string.format("%d of %d guildmates with GrudgeHyper online. At least %d must record a kill, so kills and nominations don't count now.",
                count, COPIES, COPIES), 0.9, 0.9, 0.9, true)
        end
    end

    local function BuildStatus()
        local pane = widgets.CreateInset(page, 0, -40, 828, 44)
        local area = CreateFrame("Frame", nil, pane)
        area:SetSize(140, 30)
        area:SetPoint("LEFT", pane, "LEFT", 10, 0)
        area:EnableMouse(true)
        widgets.AddTooltip(area, "ANCHOR_RIGHT", StatusTooltip)
        light = area:CreateTexture(nil, "ARTWORK")
        light:SetSize(18, 18)
        light:SetPoint("LEFT", area, "LEFT", 2, 0)
        status = widgets.CreateText(area, "GameFontNormal", "LEFT", area, "LEFT", 24, 0, 110)
        place = widgets.CreateText(pane, "GameFontNormal", "RIGHT", pane, "RIGHT", -14, 0, 400)
        place:SetJustifyH("RIGHT")
    end

    local function Cell(pane, font, x, y, width, text)
        local cell = widgets.CreateText(pane, font, "TOPLEFT", pane, "TOPLEFT", x, y, width)
        cell:SetJustifyH("CENTER")
        if text then cell:SetText(text) end
        return cell
    end

    local function BuildTop()
        widgets.CreateSectionHeader(page, 0, -96, 400, "Most Vengeance Points")
        local pane = widgets.CreateInset(page, 0, -124, 400, 168)
        widgets.CreateText(pane, "GameFontNormalSmall", "TOPLEFT", pane, "TOPLEFT", 16, -12, 180):SetText("Player")
        Cell(pane, "GameFontNormalSmall", 206, -12, 80, "Points")
        Cell(pane, "GameFontNormalSmall", 294, -12, 92, "Achievements")
        for i = 1, TOP do
            local y = -12 - i * 22
            topRows[i] = {
                name = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 16, y, 190),
                points = Cell(pane, "GameFontNormalSmall", 206, y, 80), unlocked = Cell(pane, "GameFontHighlightSmall", 294, y, 92),
            }
        end
        topHint = widgets.CreateText(pane, "GameFontDisableSmall", "BOTTOMLEFT", pane, "BOTTOMLEFT", 16, 10, 370)
    end

    local function BuildCalls()
        widgets.CreateSectionHeader(page, 416, -96, 412, "Calls for Help")
        local pane = widgets.CreateInset(page, 416, -124, 412, 168)
        for column = 1, 4 do
            callCells[column] = { label = Cell(pane, "GameFontNormalSmall", 92 + (column - 1) * 78, -12, 76) }
            for i, row in ipairs(CALL_ROWS) do
                callCells[column][row[1]] = Cell(pane, "GameFontHighlightSmall", 92 + (column - 1) * 78, -12 - i * 28, 76)
            end
        end
        for i, row in ipairs(CALL_ROWS) do
            widgets.CreateText(pane, "GameFontNormalSmall", "TOPLEFT", pane, "TOPLEFT", 16, -12 - i * 28, 76):SetText(row[2])
        end
        widgets.CreateWrappedText(pane, "GameFontDisableSmall", 16, -130, 380)
            :SetText("Calls you were online for, without canceled ones.")
    end

    local function BuildFacts(x, width, title, labels, facts)
        widgets.CreateSectionHeader(page, x, -304, width, title)
        local pane = widgets.CreateInset(page, x, -332, width, 126)
        for i, label in ipairs(labels) do
            local y = -13 - (i - 1) * 21
            widgets.CreateText(pane, "GameFontNormalSmall", "TOPLEFT", pane, "TOPLEFT", 16, y, 100):SetText(label)
            facts[i] = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 120, y, width - 132)
        end
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        BuildStatus()
        BuildTop()
        BuildCalls()
        BuildFacts(0, 400, "Your Guild This Month", GUILD_FACTS, guildFacts)
        BuildFacts(416, 412, "You This Month", OWN_FACTS, ownFacts)
        return page
    end

    local function ShowStatus(summary)
        local isOpen = sync.Status()
        Icons.Apply(light, isOpen and Icons.STATUS.open or Icons.STATUS.closed)
        status:SetText(isOpen and "|cffa3e635Hunt Open|r" or "|cffff6655Hunt Closed|r")
        place:SetText(moderation.OwnBan(summary.month) and "|cffff6655Not ranked this month|r"
            or summary.place and string.format("|cffffc864%s place|r on the leaderboard, %s", Theme.Ordinal(summary.place),
            ns.Util.CountOf(math.max(0, summary.points), "guild point")) or "|cff9c907aNo guild points this month yet|r")
    end

    local function ShowTop()
        local list, known = overview.Top(TOP)
        for i, row in ipairs(topRows) do
            local entry = list[i]
            row.name:SetText(entry and string.format("|cffc4b28e%d.|r  %s%s", i, entry.isOwn and "|cffffc864" or "|cffffffff", entry.name .. "|r") or "")
            row.points:SetText(entry and Theme.Number(entry.points) or "")
            row.unlocked:SetText(entry and string.format("%d of %d", entry.unlocked, #ns.VengeanceRules.ACHIEVEMENTS) or "")
        end
        topHint:SetText(known > 1 and string.format("From %s who share their profile.", ns.Util.CountOf(known, "member"))
            or "Guildmates appear once they were online with you.")
    end

    local function ShowCalls()
        for column, entry in ipairs(overview.Calls()) do
            local cells = callCells[column]
            cells.label:SetText(entry.label)
            cells.count:SetText(tostring(entry.count))
            for _, field in ipairs({ "accepted", "avenged" }) do
                cells[field]:SetText(entry.count > 0 and string.format("%d (%d%%)", entry[field], ns.Util.Round(entry[field] / entry.count * 100)) or "-")
            end
        end
    end

    local function ShowFacts(summary)
        local guild, own = overview.Guild(summary), overview.Own(summary)
        guildFacts[1]:SetText(guild.kills > 0 and string.format("%d by %s", guild.kills, ns.Util.CountOf(guild.hunters, "member")) or "None yet")
        guildFacts[2]:SetText(string.format("%d killed, %d still wanted", guild.bounties, guild.open))
        guildFacts[3]:SetText(guild.zone and string.format("%s, %s", guild.zone, ns.Util.CountOf(guild.zoneKills, "kill")) or "None yet")
        guildFacts[4]:SetText(string.format("%d active in 30 days, %s online now", guild.active, ns.Util.CountOf(guild.online, "guildmate")))
        guildFacts[5]:SetText(guild.plan and deps.rewards.PlanText(guild.plan) or "None this month")

        ownFacts[1]:SetText(string.format("%d, with %d Most Wanted and %s avenged", own.kills, own.bounties, ns.Util.CountOf(own.answered, "call")))
        ownFacts[2]:SetText(moderation.OwnBan(summary.month) and "Not ranked this month"
            or own.isFirst and "You're in the lead" or own.ahead and own.ahead.points > 0
            and string.format("%s behind %s", ns.Util.CountOf(own.ahead.points, "point"), own.ahead.name)
            or own.ahead and "Same points as " .. own.ahead.name or "Earn guild points to get ranked")
        ownFacts[3]:SetText(string.format("%d of %d left this week", own.left, GuildBoard.NOMINATIONS_PER_WEEK))
        ownFacts[4]:SetText(own.wait > 0 and "Again in " .. ns.AssistText.Duration(own.wait) or "Ready when an enemy kills you")
        ownFacts[5]:SetText(string.format("%s%d|r in 24 hours, %d cost you points", own.missed >= GuildBoard.MISSED_CALLS - 1 and "|cffff6655" or "|cffffffff",
            own.missed, GuildBoard.MISSED_CALLS))
    end

    function section.Refresh()
        local summary = overview.Summary()
        if not summary then return end
        ShowStatus(summary)
        ShowTop()
        ShowCalls()
        ShowFacts(summary)
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
