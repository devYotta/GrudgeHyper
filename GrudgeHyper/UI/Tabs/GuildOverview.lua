-- GrudgeHyper UI/Tabs/GuildOverview.lua
-- The "Overview" page of the Guild Vendetta tab, built like the Vengeance Hall's: a banner with the guild crest, the
-- hunting status, the own place and the guildmates with the addon, number cards, the members with the most Vengeance Points, rallies, and this month at a glance. The page is taller than the tab and scrolls.
local _, ns = ...

local Theme, GuildBoard, Rules = ns.Theme, ns.GuildBoard, ns.VengeanceRules
local Shared, Icons, Assets = ns.VengeanceUI, ns.Icons, ns.Assets
local COPIES, POINTS = GuildBoard.REQUIRED_COPIES, GuildBoard.POINTS
local ACCENTS = {
    gold = { 1.0, 0.76, 0.30 }, green = { 0.48, 0.88, 0.52 }, red = { 1.0, 0.34, 0.25 }, blue = { 0.58, 0.72, 1.0 },
}
local HUNT_COLORS = { open = { 0.35, 0.95, 0.40 }, closed = { 1.0, 0.30, 0.22 } }
local TOP = 5
local TABARD_SIZE = 112
local GUILD_FACTS = { "Kills", "The Hunt", "Busiest zone", "Members", "Rewards" }
local OWN_FACTS = { "Kills", "Next place", "Nominations", "Rally", "Missed rallies" }

-- Layout: two columns on an 800 wide page, as in the Vengeance Hall.
local WIDTH, GAP = 800, 16
local COLUMN = (WIDTH - GAP) / 2
local RIGHT = COLUMN + GAP
local HERO_HEIGHT = 190
local CARD_WIDTH, CARD_HEIGHT = (WIDTH - 3 * GAP) / 4, 100
local CARDS_Y = -(HERO_HEIGHT + GAP)
local LISTS_Y = CARDS_Y - CARD_HEIGHT - 24
local LIST_HEIGHT = 218
local ROW_HEIGHT, ROW_STEP = 36, 38
local FACTS_Y = LISTS_Y - 32 - LIST_HEIGHT - 24
local FACTS_HEIGHT = 132
local PAGE_HEIGHT = -FACTS_Y + 32 + FACTS_HEIGHT + 8
local BAR_COLUMNS = { { "accepted", "ACCEPTED", 150, ACCENTS.gold }, { "avenged", "AVENGED", 268, ACCENTS.green } }

--- deps: widgets, overview, moderation, guildSync, rewards, guildRepo. nav: { ShowPage(pageId) }
function ns.CreateGuildOverview(deps, nav)
    local widgets, overview, moderation, sync = deps.widgets, deps.overview, deps.moderation, deps.guildSync
    local hugeFont = _G.GameFontNormalHuge and "GameFontNormalHuge" or "GameFontNormalLarge"
    local section = {}
    local scroll, hero, cards, topHint
    local topRows, callRows, guildFacts, ownFacts = {}, {}, {}, {}
    local tips = {} -- tooltip lines that change with the numbers

    --- Tooltip plus optional click; lines is a table, or a function returning one.
    local function MakeInteractive(frame, title, lines, clickHint, onClick, anchor)
        frame:EnableMouse(true)
        local highlight
        if onClick then
            highlight = frame:CreateTexture(nil, "OVERLAY", nil, 6)
            highlight:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
            highlight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
            highlight:SetColorTexture(1, 0.85, 0.5, 0.07)
            highlight:Hide()
            frame:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" then onClick() end
            end)
        end
        widgets.AddTooltip(frame, anchor or "ANCHOR_RIGHT", function(_, tooltip)
            if highlight then highlight:Show() end
            tooltip:SetText(type(title) == "function" and title() or title, 1, 0.82, 0.35)
            for _, line in ipairs(type(lines) == "function" and lines() or lines) do
                tooltip:AddLine(line, 0.88, 0.86, 0.80, true)
            end
            if clickHint then tooltip:AddLine(clickHint, 0.55, 0.85, 1.0, true) end
        end, highlight and function() highlight:Hide() end)
    end

    local function OpenPage(pageId)
        return function() nav.ShowPage(pageId) end
    end

    -- Banner -----------------------------------------------------------------------------------------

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

    local function FillHelpTooltip(tooltip)
        tooltip:SetText("|cfff0d394How Guild Points Work|r")
        tooltip:AddLine("Guild points only exist in GrudgeHyper and start again on the 1st of each month. They are separate from your Vengeance Points.", 0.9, 0.85, 0.75, true)
        tooltip:AddLine(string.format("+%d for killing a player from The Hunt, +%d for helping.", POINTS.KILL, POINTS.JOINED), 0.8, 0.95, 0.6, true)
        tooltip:AddLine(string.format("+%d for avenging a guildmate's rally, +%d for helping.", POINTS.AID, POINTS.AID_JOINED), 0.8, 0.95, 0.6, true)
        tooltip:AddLine(string.format("-%d for missing %d rallies within 24 hours without helping once.", POINTS.MISSED, GuildBoard.MISSED_CALLS), 1, 0.6, 0.5, true)
        tooltip:AddLine(string.format("Kills only count while at least %d guildmates with GrudgeHyper are online to record them.", COPIES), 0.9, 0.9, 0.9, true)
    end

    -- The guild crest with a slowly pulsing light in the hunt's color.
    local function BuildCrest(frame)
        local glow = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        glow:SetSize(230, 230)
        glow:SetPoint("CENTER", frame, "TOPLEFT", 104, -74)
        if glow:SetTexture(Assets.VH_RANK_GLOW) == false then
            glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        end
        glow:SetBlendMode("ADD")
        glow:SetAlpha(0.35)
        local pulse = glow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.25)
        fade:SetToAlpha(0.55)
        fade:SetDuration(2.4)
        fade:SetSmoothing("IN_OUT")
        pulse:Play()
        local crest = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        crest:SetSize(124, 124)
        crest:SetPoint("CENTER", frame, "TOPLEFT", 104, -74)
        Icons.Apply(crest, Icons.GUILD_CREST)
        return glow, crest
    end

    -- The guild's own tabard, in place of the crest. Each of its six images holds one half of a layer, made to wrap
    -- around a character, so every one is shown twice: as it is on the right and mirrored on the left.
    local function BuildTabard(frame)
        local tabard = CreateFrame("Frame", nil, frame)
        tabard:SetSize(TABARD_SIZE, TABARD_SIZE)
        tabard:SetPoint("CENTER", frame, "TOPLEFT", 104, -74)
        tabard.pieces = {}
        for file = 1, 6 do
            for side = 0, 1 do -- 0: right, 1: left
                local piece = tabard:CreateTexture(nil, "ARTWORK", nil, 2 + math.ceil(file / 2))
                piece:SetSize(TABARD_SIZE / 2, TABARD_SIZE / 2)
                piece:SetPoint((file % 2 == 1 and "TOP" or "BOTTOM") .. (side == 1 and "LEFT" or "RIGHT"))
                piece:SetTexCoord(side == 1 and 0.5 or 1, side == 1 and 1 or 0.5, 0, 1)
                tabard.pieces[#tabard.pieces + 1] = { texture = piece, file = file }
            end
        end
        tabard:Hide()
        return tabard
    end

    local function BuildStatus(frame)
        local area = CreateFrame("Frame", nil, frame)
        area:SetSize(176, 20)
        area:SetPoint("TOP", frame, "TOPLEFT", 104, -162)
        area:EnableMouse(true)
        widgets.AddTooltip(area, "ANCHOR_RIGHT", StatusTooltip)
        hero.text = widgets.CreateText(area, "GameFontNormal", "CENTER", area, "CENTER", 10, 0, 150)
        hero.text:SetJustifyH("CENTER")
        hero.light = area:CreateTexture(nil, "ARTWORK")
        hero.light:SetSize(24, 24)
        hero.light:SetPoint("RIGHT", hero.text, "CENTER", -38, 0)
    end

    -- Own place, large, at the right end of the title.
    local function BuildPlace(frame)
        hero.place = widgets.CreateText(frame, hugeFont, "TOPRIGHT", frame, "TOPRIGHT", -52, -26, 180)
        hero.placeCaption = widgets.CreateText(frame, "GameFontNormalSmall", "TOPRIGHT", frame, "TOPRIGHT", -52, -54, 220)
        hero.points = widgets.CreateText(frame, "GameFontHighlightSmall", "TOPRIGHT", frame, "TOPRIGHT", -52, -70, 260)
        for _, text in ipairs({ hero.place, hero.placeCaption, hero.points }) do text:SetJustifyH("RIGHT") end
    end

    -- Guildmates with the addon, at the bottom left of the text column.
    local function BuildUsers(frame)
        local area = CreateFrame("Frame", nil, frame)
        area:SetSize(330, 24)
        area:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 190, 16)
        local icon = area:CreateTexture(nil, "ARTWORK")
        icon:SetSize(24, 24)
        icon:SetPoint("LEFT", area, "LEFT", 0, 0)
        Icons.Apply(icon, Icons.GUILD_MEMBERS)
        hero.users = widgets.CreateText(area, "GameFontHighlightSmall", "LEFT", icon, "RIGHT", 6, 0) -- as wide as its text
        local shade = area:CreateTexture(nil, "BACKGROUND")
        shade:SetPoint("TOPLEFT", area, "TOPLEFT", -6, 2)
        shade:SetPoint("BOTTOMRIGHT", hero.users, "BOTTOMRIGHT", 10, -8)
        shade:SetColorTexture(0.04, 0.03, 0.025, 0.72)
        MakeInteractive(area, "Guildmates with GrudgeHyper", function() return tips.users or {} end)
    end

    local function BuildHero(parent)
        local frame = widgets.CreateInset(parent, 0, 0, WIDTH, HERO_HEIGHT)
        local hasArt = Shared.AddArt(frame, Assets.GV_BANNER, { 0, 1, 6 / 256, 250 / 256 }) ~= nil
        local shade = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
        shade:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
        shade:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
        shade:SetColorTexture(0.05, 0.035, 0.03, hasArt and 0.25 or 0.80)
        if not hasArt then
            -- Crimson glow along the bottom edge: three additive strips of { height, strength }.
            for _, strip in ipairs({ { 44, 0.07 }, { 26, 0.09 }, { 10, 0.11 } }) do
                local ember = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
                ember:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 3)
                ember:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
                ember:SetHeight(strip[1])
                ember:SetBlendMode("ADD")
                ember:SetColorTexture(0.75, 0.12, 0.08, strip[2])
            end
        end
        hero = {}
        hero.glow, hero.crest = BuildCrest(frame)
        hero.tabard = BuildTabard(frame)
        hero.guild = widgets.CreateText(frame, "GameFontNormalLarge", "TOP", frame, "TOPLEFT", 104, -140, 176)
        hero.guild:SetJustifyH("CENTER")
        BuildStatus(frame)
        widgets.CreateText(frame, hugeFont, "TOPLEFT", frame, "TOPLEFT", 193, -30, 330)
            :SetText("|cffffe2a0GUILD VENDETTA|r")
        widgets.CreateText(frame, "GameFontHighlight", "TOPLEFT", frame, "TOPLEFT", 194, -66, 330)
            :SetText("Nobody kills one of us for free.")
        BuildPlace(frame)
        BuildUsers(frame)
        local help = widgets.CreateButton(frame, 26, "?", nil, 24)
        help:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -14)
        widgets.AddTooltip(help, "ANCHOR_LEFT", function(_, tooltip) FillHelpTooltip(tooltip) end)
    end

    -- Cards --------------------------------------------------------------------------------------------

    --- Icon and large number, caption below. Returns the number's text.
    local function BuildCard(parent, index, icon, accent, caption, title, tipKey, clickHint, onClick)
        local card = widgets.CreateInset(parent, (index - 1) * (CARD_WIDTH + GAP), CARDS_Y, CARD_WIDTH, CARD_HEIGHT)
        if not Shared.AddArt(card, Assets.VH_CARD, { 16 / 256, 240 / 256, 0, 1 }) then
            local tint = card:CreateTexture(nil, "BACKGROUND", nil, 1)
            tint:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -4)
            tint:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -4, 4)
            tint:SetColorTexture(accent[1], accent[2], accent[3], 0.08)
        end
        local image = card:CreateTexture(nil, "ARTWORK")
        image:SetSize(56, 56)
        image:SetPoint("TOPLEFT", card, "TOPLEFT", 18, -12)
        Icons.Apply(image, icon)
        local value = widgets.CreateText(card, hugeFont, "LEFT", image, "RIGHT", 16, 0, CARD_WIDTH - 102)
        value:SetTextColor(accent[1], accent[2], accent[3])
        local label = widgets.CreateText(card, "GameFontHighlightSmall", "BOTTOM", card, "BOTTOM", 0, 12, CARD_WIDTH - 16)
        label:SetJustifyH("CENTER")
        label:SetTextColor(0.77, 0.70, 0.56)
        label:SetText(caption)
        MakeInteractive(card, title, function() return tips[tipKey] or {} end, clickHint, onClick)
        return value
    end

    local function BuildCards(parent)
        local art = Icons.GUILD_CARDS
        cards = {
            kills = BuildCard(parent, 1, art.kills, ACCENTS.red, "GUILD KILLS", "Guild Kills This Month", "kills",
                "Click to see the leaderboard.", OpenPage("scores")),
            wanted = BuildCard(parent, 2, art.wanted, ACCENTS.gold, "HUNT KILLS", "The Hunt", "wanted",
                "Click to see who is still hunted.", OpenPage("board")),
            calls = BuildCard(parent, 3, art.calls, ACCENTS.green, "RALLIES AVENGED", "Rallies", "calls",
                "Click to see the open rallies.", OpenPage("assist")),
            targets = BuildCard(parent, 4, art.targets, ACCENTS.blue, "AVAILABLE TARGETS", "Available Targets", "targets",
                "Click to see The Hunt.", OpenPage("board")),
        }
    end

    -- Most Vengeance Points ----------------------------------------------------------------------------

    local function BuildTopRow(panel, i)
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(COLUMN - 16, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8 - (i - 1) * ROW_STEP)
        row.own = row:CreateTexture(nil, "BACKGROUND", nil, 2)
        row.own:SetAllPoints()
        row.own:SetColorTexture(0.76, 0.54, 0.18, 0.18)
        -- Gold, silver and bronze medals for the first three; a plain number without the image.
        row.medal = row:CreateTexture(nil, "ARTWORK")
        row.medal:SetSize(26, 26)
        row.medal:SetPoint("CENTER", row, "LEFT", 18, 0)
        local hasMedal = i <= 3 and row.medal:SetTexture(Assets["GV_PLACE_" .. i]) ~= false
        row.medal:SetShown(hasMedal)
        local number = widgets.CreateText(row, "GameFontNormal", "CENTER", row, "LEFT", 18, hasMedal and -2 or 0, 26) -- below the medal's loop
        number:SetJustifyH("CENTER")
        number:SetText((hasMedal and "|cff2a1a08" or "|cffc4b28e") .. i .. "|r")
        row.emblem = row:CreateTexture(nil, "ARTWORK")
        row.emblem:SetSize(32, 32)
        row.emblem:SetPoint("LEFT", row, "LEFT", 38, 0)
        row.name = widgets.CreateText(row, "GameFontHighlight", "TOPLEFT", row, "TOPLEFT", 76, -3, 170)
        row.rank = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 76, -20, 170)
        row.points = widgets.CreateText(row, "GameFontNormal", "RIGHT", row, "RIGHT", -82, 0, 90)
        row.points:SetJustifyH("RIGHT")
        local trophy = row:CreateTexture(nil, "ARTWORK")
        trophy:SetSize(18, 18)
        trophy:SetPoint("RIGHT", row, "RIGHT", -56, 0)
        Icons.Apply(trophy, Icons.MEDAL.unlocked)
        row.unlocked = widgets.CreateText(row, "GameFontHighlightSmall", "LEFT", trophy, "RIGHT", 4, 0, 50)
        MakeInteractive(row, function() return row.entry and row.entry.name or "" end, function() return row.tip or {} end)
        return row
    end

    local function BuildTop(page)
        Shared.CreateHeading(widgets, page, 0, LISTS_Y, COLUMN, "MOST VENGEANCE POINTS")
        local panel = Shared.CreatePanel(widgets, page, 0, LISTS_Y - 32, COLUMN, LIST_HEIGHT)
        for i = 1, TOP do topRows[i] = BuildTopRow(panel, i) end
        topHint = widgets.CreateText(panel, "GameFontDisableSmall", "BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 8, COLUMN - 32)
    end

    -- Calls for help ----------------------------------------------------------------------------------

    local function BuildCalls(page)
        Shared.CreateHeading(widgets, page, RIGHT, LISTS_Y, COLUMN, "RALLIES")
        local panel = Shared.CreatePanel(widgets, page, RIGHT, LISTS_Y - 32, COLUMN, LIST_HEIGHT)
        local function Caption(x, width, text)
            local caption = widgets.CreateText(panel, "GameFontNormalSmall", "TOPLEFT", panel, "TOPLEFT", x, -14, width)
            caption:SetJustifyH("CENTER")
            caption:SetText(text)
        end
        Caption(84, 56, "RALLIES")
        for _, column in ipairs(BAR_COLUMNS) do Caption(column[3], 108, column[2]) end
        for i = 1, 4 do
            local y = -38 - (i - 1) * 38
            local row = {
                label = widgets.CreateText(panel, "GameFontNormalSmall", "TOPLEFT", panel, "TOPLEFT", 16, y - 3, 70),
                count = widgets.CreateText(panel, "GameFontHighlight", "TOPLEFT", panel, "TOPLEFT", 84, y - 2, 56),
            }
            row.count:SetJustifyH("CENTER")
            for _, column in ipairs(BAR_COLUMNS) do
                local bar = Shared.CreateBar(panel, 108, 16)
                bar:SetPoint("TOPLEFT", panel, "TOPLEFT", column[3], y)
                bar:SetStatusBarColor(column[4][1], column[4][2], column[4][3], 0.85)
                local text = widgets.CreateText(bar, "GameFontHighlightSmall", "CENTER", bar, "CENTER", 0, 0, 104)
                text:SetJustifyH("CENTER")
                row[column[1]] = { bar = bar, text = text }
            end
            callRows[i] = row
        end
        widgets.CreateText(panel, "GameFontDisableSmall", "BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 8, COLUMN - 32)
            :SetText("Rallies you were online for, without canceled ones.")
    end

    -- This month ----------------------------------------------------------------------------------------

    local function BuildFacts(page, x, title, labels, icons, facts)
        Shared.CreateHeading(widgets, page, x, FACTS_Y, COLUMN, title)
        local panel = Shared.CreatePanel(widgets, page, x, FACTS_Y - 32, COLUMN, FACTS_HEIGHT)
        for i, label in ipairs(labels) do
            local y = -12 - (i - 1) * 23
            local icon = panel:CreateTexture(nil, "ARTWORK")
            icon:SetSize(18, 18)
            icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y + 3)
            Icons.Apply(icon, icons[i])
            widgets.CreateText(panel, "GameFontNormalSmall", "TOPLEFT", panel, "TOPLEFT", 40, y, 96):SetText(label)
            facts[i] = widgets.CreateText(panel, "GameFontHighlightSmall", "TOPLEFT", panel, "TOPLEFT", 138, y, COLUMN - 152)
        end
    end

    function section.Build(parent)
        scroll = CreateFrame("ScrollFrame", ns.FRAME_PREFIX .. "GuildOverviewScroll", parent, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -26, 0)
        local page = CreateFrame("Frame", nil, scroll)
        page:SetSize(WIDTH, PAGE_HEIGHT)
        scroll:SetScrollChild(page)
        BuildHero(page)
        BuildCards(page)
        BuildTop(page)
        BuildCalls(page)
        BuildFacts(page, 0, "YOUR GUILD THIS MONTH", GUILD_FACTS, Icons.GUILD_FACTS.guild, guildFacts)
        BuildFacts(page, RIGHT, "YOU THIS MONTH", OWN_FACTS, Icons.GUILD_FACTS.own, ownFacts)
        return scroll
    end

    -- Refresh ------------------------------------------------------------------------------------------

    local function ShowHunt()
        local isOpen = sync.Status()
        local color = isOpen and HUNT_COLORS.open or HUNT_COLORS.closed
        hero.glow:SetVertexColor(color[1], color[2], color[3])
        Icons.Apply(hero.light, isOpen and Icons.STATUS.open or Icons.STATUS.closed)
        hero.text:SetText(isOpen and "|cffa3e635Hunt Open|r" or "|cffff6655Hunt Closed|r")
        hero.guild:SetText("|cffffd98a" .. tostring(deps.guildRepo.GuildName()) .. "|r")
        local files = overview.Tabard()
        if files then
            for _, piece in ipairs(hero.tabard.pieces) do piece.texture:SetTexture(files[piece.file]) end
        end
        hero.tabard:SetShown(files ~= nil)
        hero.crest:SetShown(files == nil)
    end

    local function ShowPlace(summary)
        local isBanned, points = moderation.OwnBan(summary.month) ~= nil, math.max(0, summary.points or 0)
        local isRanked = not isBanned and summary.place ~= nil
        hero.place:SetText(isRanked and "|cffffc864" .. Theme.Ordinal(summary.place) .. "|r" or "")
        hero.placeCaption:SetText(isBanned and "|cffff6655NOT RANKED THIS MONTH|r" or isRanked and "PLACE THIS MONTH" or "NOT RANKED YET")
        hero.points:SetText(isBanned and "Your guild master took you off the leaderboard."
            or isRanked and ns.Util.CountOf(points, "guild point") or "No guild points this month yet")
    end

    local function Percent(part, whole) return whole > 0 and ns.Util.Round(part / whole * 100) or 0 end

    local function ShowCards(guild, calls)
        local month = calls[#calls]
        cards.kills:SetText(tostring(guild.kills))
        cards.wanted:SetText(tostring(guild.bounties))
        cards.calls:SetText(month.count > 0 and Percent(month.avenged, month.count) .. "%" or "-")
        cards.targets:SetText(tostring(guild.open))
        hero.users:SetText(string.format("|cff94b8ff%d|r online now, |cffffd98a%d|r with GrudgeHyper", guild.online, guild.users))
        tips.kills = { guild.kills > 0 and string.format("%d this month, by %s.", guild.kills, ns.Util.CountOf(guild.hunters, "member"))
            or "No kills recorded this month yet." }
        tips.wanted = { string.format("%d killed this month, %d still hunted.", guild.bounties, guild.open) }
        tips.calls = { month.count > 0 and string.format("%d of %s in the last 30 days were avenged.", month.avenged, ns.Util.CountOf(month.count, "rally", "rallies"))
            or "No rallies in the last 30 days." }
        tips.targets = { guild.open > 0 and string.format("%s on The Hunt list right now. Kill one for guild points.", ns.Util.CountOf(guild.open, "enemy", "enemies"))
            or "Nobody is on The Hunt list right now. Nominate an enemy who wronged you.", string.format("%d killed this month.", guild.bounties) }
        tips.users = { string.format("%s online now, not counting you. At least %d must be online for kills to count.", ns.Util.CountOf(guild.online, "guildmate"), COPIES),
            string.format("%s in the guild have used GrudgeHyper, you and those offline included.", ns.Util.CountOf(guild.users, "member")),
            ns.Util.CountOf(guild.active, "member") .. " active in the last 30 days." }
    end

    local function ShowTop()
        local list, known = overview.Top(TOP)
        for i, row in ipairs(topRows) do
            local entry = list[i]
            row.entry = entry
            row:SetShown(entry ~= nil)
            if entry then
                local rank = Rules.RankFor(entry.points)
                Icons.Apply(row.emblem, Icons.Rank(rank.id))
                row.own:SetShown(entry.isOwn == true)
                row.name:SetText((entry.isOwn and "|cffffc864" or "|cffffffff") .. entry.name .. "|r")
                row.rank:SetText(rank.color .. rank.label .. "|r")
                row.points:SetText(Theme.Number(entry.points) .. " |cffc4b28eVP|r")
                row.unlocked:SetText(string.format("%d/%d", entry.unlocked, #Rules.ACHIEVEMENTS))
                row.tip = {
                    string.format("%s, %s Vengeance Points.", rank.label, Theme.Number(entry.points)),
                    string.format("%d of %d achievements.", entry.unlocked, #Rules.ACHIEVEMENTS),
                }
            end
        end
        topHint:SetText(known > 1 and string.format("From %s who share their profile.", ns.Util.CountOf(known, "member"))
            or "Guildmates appear once they were online with you.")
    end

    local function ShowCalls(calls)
        for i, entry in ipairs(calls) do
            local row = callRows[i]
            row.label:SetText(entry.label)
            row.count:SetText(tostring(entry.count))
            for _, column in ipairs(BAR_COLUMNS) do
                local cell, value = row[column[1]], entry[column[1]]
                cell.bar:SetValue(entry.count > 0 and value / entry.count or 0)
                cell.text:SetText(entry.count > 0 and string.format("%d (%d%%)", value, Percent(value, entry.count)) or "-")
            end
        end
    end

    local function ShowFacts(summary, guild, own)
        guildFacts[1]:SetText(guild.kills > 0 and string.format("%d by %s", guild.kills, ns.Util.CountOf(guild.hunters, "member")) or "None yet")
        guildFacts[2]:SetText(string.format("%d killed, %d still hunted", guild.bounties, guild.open))
        guildFacts[3]:SetText(guild.zone and string.format("%s, %s", guild.zone, ns.Util.CountOf(guild.zoneKills, "kill")) or "None yet")
        guildFacts[4]:SetText(string.format("%d active in 30 days, %s online now", guild.active, ns.Util.CountOf(guild.online, "guildmate")))
        guildFacts[5]:SetText(guild.plan and deps.rewards.PlanText(guild.plan) or "None this month")

        ownFacts[1]:SetText(string.format("%d, with %d from The Hunt and %s avenged", own.kills, own.bounties, ns.Util.CountOf(own.answered, "rally", "rallies")))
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
        local guild, own, calls = overview.Guild(summary), overview.Own(summary), overview.Calls()
        ShowHunt()
        ShowPlace(summary)
        ShowCards(guild, calls)
        ShowTop()
        ShowCalls(calls)
        ShowFacts(summary, guild, own)
    end

    function section.SetShown(isShown) scroll:SetShown(isShown) end

    return section
end
