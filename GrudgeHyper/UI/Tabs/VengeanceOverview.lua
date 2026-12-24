-- GrudgeHyper UI/Tabs/VengeanceOverview.lua
-- Vengeance Hall landing page: banner with rank and progress, number cards, debts, challenges, latest events.
-- The page is taller than the window and scrolls.
local _, ns = ...

local L = ns.L
local Theme, Rules, Shared = ns.Theme, ns.VengeanceRules, ns.VengeanceUI
local Icons, Assets = ns.Icons, ns.Assets
local ACCENTS = {
    gold = { 1.0, 0.76, 0.30 }, green = { 0.48, 0.88, 0.52 }, red = { 1.0, 0.34, 0.25 }, blue = { 0.58, 0.72, 1.0 },
}
local CHALLENGE_LINES = 8 -- two headings and six objectives
local DEBT_ROWS = 5       -- with more debts, the last row leads to the full list

-- Layout: two columns on an 800 wide page.
local WIDTH, GAP = 800, 16
local COLUMN = (WIDTH - GAP) / 2
local RIGHT = COLUMN + GAP
local HERO_HEIGHT = 190
local CARD_WIDTH, CARD_HEIGHT = (WIDTH - 3 * GAP) / 4, 108
local CARDS_Y = -(HERO_HEIGHT + GAP)
local LISTS_Y = CARDS_Y - CARD_HEIGHT - 24
local LIST_HEIGHT = 204
local LATEST_Y = LISTS_Y - 32 - LIST_HEIGHT - 24
local LATEST_HEIGHT = 96
local PAGE_HEIGHT = -LATEST_Y + 32 + LATEST_HEIGHT + 8

--- deps: widgets, rivals, progress, settings, identity. nav: { ShowSection(id), SelectDebt(rivalKey) }
function ns.CreateVengeanceOverview(deps, nav)
    local widgets, rivals, progress = deps.widgets, deps.rivals, deps.progress
    local settings, identity = deps.settings, deps.identity
    local hero, rankBar, cards, debtRows, debtEmpty, challengeRows, achievement, chronicleText
    local latestChronicle
    local hugeFont = _G.GameFontNormalHuge and "GameFontNormalHuge" or "GameFontNormalLarge"
    local overview = {}

    -- Interactive panes --------------------------------------------------------------------------

    --- Tooltip plus optional click. lines is a table, or a function returning one.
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
            tooltip:SetText(title, 1, 0.82, 0.35)
            for _, line in ipairs(type(lines) == "function" and lines() or lines) do
                tooltip:AddLine(line, 0.88, 0.86, 0.80, true)
            end
            if clickHint then tooltip:AddLine(clickHint, 0.55, 0.85, 1.0, true) end
        end, highlight and function() highlight:Hide() end)
    end

    local function OpenSection(id)
        return function() nav.ShowSection(id) end
    end

    -- Building blocks ------------------------------------------------------------------------------

    -- The rank emblem with a slowly pulsing light in the rank's color.
    local function BuildEmblem(frame)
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
        local emblem = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        emblem:SetSize(128, 128)
        emblem:SetPoint("CENTER", frame, "TOPLEFT", 104, -74)
        return emblem, glow
    end

    local function BuildRankBar(frame)
        local area = CreateFrame("Frame", nil, frame)
        area:SetSize(592, 56)
        area:SetPoint("TOPLEFT", frame, "TOPLEFT", 192, -120)
        widgets.CreateText(area, "GameFontNormalSmall", "TOPLEFT", area, "TOPLEFT", 2, 0, 200):SetText(L("RANK PROGRESS"))
        local bar = Shared.CreateBar(area, 520, 18)
        bar:SetPoint("TOPLEFT", area, "TOPLEFT", 36, -25)
        -- The frame lies above the bar, and the text above the frame.
        local border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
        border:SetPoint("CENTER", bar, "CENTER", 0, 0)
        local art = border:CreateTexture(nil, "ARTWORK")
        if art:SetTexture(Assets.VH_BAR_FRAME) == false then
            art:Hide()
            border:SetSize(528, 26)
            widgets.ApplyBackdrop(border, { edge = 12, border = { 0.78, 0.58, 0.22, 0.95 } })
        else
            border:SetSize(609, 46) -- its opening is slightly smaller than the bar
            art:SetAllPoints()
        end
        rankBar = {
            bar = bar, tip = {},
            text = widgets.CreateText(border, "GameFontHighlightSmall", "CENTER", bar, "CENTER", 0, 0, 500),
            next = widgets.CreateText(area, "GameFontHighlightSmall", "TOPRIGHT", area, "TOPRIGHT", -2, 0, 240),
        }
        rankBar.text:SetJustifyH("CENTER")
        rankBar.next:SetJustifyH("RIGHT")
        MakeInteractive(area, L("Rank progress"), function() return rankBar.tip end)
    end

    local function BuildHero(parent)
        local frame = widgets.CreateInset(parent, 0, 0, WIDTH, HERO_HEIGHT)
        local hasArt = Shared.AddArt(frame, Assets.VH_BANNER, { 0, 1, 6 / 256, 250 / 256 }) ~= nil
        local shade = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
        shade:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
        shade:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
        shade:SetColorTexture(0.10, 0.035, 0.025, hasArt and 0.25 or 0.80)
        ns.Fading.Add(shade)
        if not hasArt then
            -- Ember glow along the bottom edge: three additive strips of { height, strength }.
            for _, strip in ipairs({ { 44, 0.08 }, { 26, 0.10 }, { 10, 0.12 } }) do
                local ember = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
                ember:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 3)
                ember:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
                ember:SetHeight(strip[1])
                ember:SetBlendMode("ADD")
                ember:SetColorTexture(0.85, 0.30, 0.08, strip[2])
            end
        end

        local emblem, glow = BuildEmblem(frame)
        hero = {
            emblem = emblem, glow = glow,
            rank = widgets.CreateText(frame, "GameFontNormalLarge", "TOP", frame, "TOPLEFT", 104, -143, 176),
            epithet = widgets.CreateText(frame, "GameFontHighlightSmall", "TOP", frame, "TOPLEFT", 104, -165, 176),
        }
        hero.rank:SetJustifyH("CENTER")
        hero.epithet:SetJustifyH("CENTER")
        widgets.CreateText(frame, hugeFont, "TOPLEFT", frame, "TOPLEFT", 193, -30, 480)
            :SetText(L("|cffffe2a0VENGEANCE HALL|r"))
        widgets.CreateText(frame, "GameFontHighlight", "TOPLEFT", frame, "TOPLEFT", 194, -66, 480)
            :SetText(L("They had their fun. Now it's your turn."))
        BuildRankBar(frame)
        local help = widgets.CreateButton(frame, 26, "?", nil, 24)
        help:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -14)
        widgets.AddTooltip(help, "ANCHOR_LEFT", function(_, tooltip) Shared.FillHelpTooltip(tooltip) end)
    end

    --- Icon and large number, caption below. Returns the number's text.
    local function BuildCard(parent, index, icon, accent, caption, title, lines, clickHint, onClick)
        local card = widgets.CreateInset(parent, (index - 1) * (CARD_WIDTH + GAP), CARDS_Y, CARD_WIDTH, CARD_HEIGHT)
        if not Shared.AddArt(card, Assets.VH_CARD, { 16 / 256, 240 / 256, 0, 1 }) then
            local tint = card:CreateTexture(nil, "BACKGROUND", nil, 1)
            tint:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -4)
            tint:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -4, 4)
            tint:SetColorTexture(accent[1], accent[2], accent[3], 0.08)
        end
        local image = card:CreateTexture(nil, "ARTWORK")
        image:SetSize(56, 56)
        image:SetPoint("TOPLEFT", card, "TOPLEFT", 18, -14)
        Icons.Apply(image, icon)
        local value = widgets.CreateText(card, hugeFont, "LEFT", image, "RIGHT", 16, 0, CARD_WIDTH - 102)
        value:SetTextColor(accent[1], accent[2], accent[3])
        local label = widgets.CreateText(card, "GameFontHighlightSmall", "BOTTOM", card, "BOTTOM", 0, 14, CARD_WIDTH - 16)
        label:SetJustifyH("CENTER")
        label:SetTextColor(0.77, 0.70, 0.56)
        label:SetText(caption)
        MakeInteractive(card, title, lines, clickHint, onClick)
        return value
    end

    local function BuildCards(parent)
        cards = {
            points = BuildCard(parent, 1, Icons.CARDS.points, ACCENTS.gold, L("VENGEANCE POINTS"), L("Vengeance Points (VP)"), {
                L("Your score. Kills raise it, deaths lower it, and it decides your rank."),
                L("Hover over the ? in the banner for the full rules."),
            }),
            kills = BuildCard(parent, 2, Icons.CARDS.kills, ACCENTS.green, L("HONORABLE KILLS"), L("Honorable kills"), {
                L("Your kills out in the open world."),
                L("Battlegrounds and arenas don't count."),
            }),
            debts = BuildCard(parent, 3, Icons.CARDS.debts, ACCENTS.red, L("OPEN BLOOD DEBTS"), L("Open Blood Debts"), {
                L("Deaths you haven't avenged yet."),
                L("Kill the player who did it to settle the debt."),
            }, L("Click to see who owes you."), OpenSection("debts")),
            nemeses = BuildCard(parent, 4, Icons.CARDS.nemeses, ACCENTS.blue, L("NEMESES"), L("Nemeses"), {
                L("Everyone you've killed, or who has killed you."),
                L("Just being nearby doesn't count."),
            }, L("Click to see them ranked."), OpenSection("nemeses")),
        }
    end

    local function BuildDebts(page)
        Shared.CreateHeading(widgets, page, 0, LISTS_Y, COLUMN, L("OPEN BLOOD DEBTS"))
        local panel = Shared.CreatePanel(widgets, page, 0, LISTS_Y - 32, COLUMN, LIST_HEIGHT)
        local fillTooltip = Shared.CreateRivalTooltip(identity)
        debtRows = {}
        for i = 1, DEBT_ROWS do
            debtRows[i] = widgets.CreateSelectButton(panel, COLUMN - 16, 34, function(row)
                if row.item then nav.SelectDebt(row.item.key) else nav.ShowSection("debts") end
            end, function(row, tooltip)
                if row.item then
                    fillTooltip(row, tooltip)
                else
                    tooltip:SetText(L("Blood Debts"))
                    tooltip:AddLine(L("Click to see them all."), 0.55, 0.85, 1.0, true)
                end
            end)
            debtRows[i]:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -10 - (i - 1) * 37)
        end
        debtEmpty = widgets.CreateWrappedText(panel, "GameFontDisableSmall", 20, -20, COLUMN - 40, 120)
        debtEmpty:SetText(L("Nobody owes you blood right now.\n\nWhen a player kills you, they end up here until you return the favor."))
    end

    local function BuildChallenges(page)
        Shared.CreateHeading(widgets, page, RIGHT, LISTS_Y, COLUMN, L("CHALLENGES"))
        local panel = Shared.CreatePanel(widgets, page, RIGHT, LISTS_Y - 32, COLUMN, LIST_HEIGHT)
        challengeRows = {}
        for i = 1, CHALLENGE_LINES do
            local y = -14 - (i - 1) * 23
            local row = {
                heading = widgets.CreateText(panel, "GameFontNormalSmall", "TOPLEFT", panel, "TOPLEFT", 18, y, COLUMN - 36),
                title = widgets.CreateText(panel, "GameFontHighlightSmall", "TOPLEFT", panel, "TOPLEFT", 44, y, 218),
                reward = widgets.CreateText(panel, "GameFontHighlightSmall", "TOPRIGHT", panel, "TOPRIGHT", -18, y, 110),
                icon = panel:CreateTexture(nil, "ARTWORK"),
            }
            row.reward:SetJustifyH("RIGHT")
            row.icon:SetSize(18, 18)
            row.icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y + 3)
            challengeRows[i] = row
        end
        MakeInteractive(panel, L("Challenges"), {
            L("Small goals for a few extra Vengeance Points. Daily ones reset at midnight, weekly ones on Monday."),
            L("You can hide them in Settings."),
        })
    end

    --- Panel with a large icon and text beside it. Returns panel, text, icon.
    local function BuildLatest(page, x, title)
        Shared.CreateHeading(widgets, page, x, LATEST_Y, COLUMN, title)
        local panel = Shared.CreatePanel(widgets, page, x, LATEST_Y - 32, COLUMN, LATEST_HEIGHT)
        local icon = panel:CreateTexture(nil, "ARTWORK")
        icon:SetSize(64, 64)
        icon:SetPoint("LEFT", panel, "LEFT", 16, 0)
        return panel, widgets.CreateWrappedText(panel, "GameFontHighlightSmall", 96, -18, COLUMN - 114, 64), icon
    end

    function overview.Build(parent)
        local scroll = CreateFrame("ScrollFrame", ns.FRAME_PREFIX .. "OverviewScroll", parent, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -26, 0)
        local page = CreateFrame("Frame", nil, scroll)
        page:SetSize(WIDTH, PAGE_HEIGHT)
        scroll:SetScrollChild(page)

        BuildHero(page)
        BuildCards(page)
        BuildDebts(page)
        BuildChallenges(page)

        local panel, text, icon = BuildLatest(page, 0, L("LATEST ACHIEVEMENT"))
        achievement = { text = text, icon = icon }
        MakeInteractive(panel, "Achievements", { L("The latest one gives you the epithet under your rank.") },
            L("Click to see them all."), OpenSection("achievements"))

        panel, chronicleText, icon = BuildLatest(page, RIGHT, L("FROM THE CHRONICLE"))
        Icons.Apply(icon, Icons.CHRONICLE)
        MakeInteractive(panel, L("The Chronicle"), function()
            return { latestChronicle or L("Your kills and deaths will be written down here.") }
        end, L("Click to read the whole story."), OpenSection("chronicle"), "ANCHOR_LEFT")
    end

    -- Refresh --------------------------------------------------------------------------------------

    local function RefreshRank(points)
        local rank, _, nextRank = Rules.RankFor(points)
        hero.rank:SetText(rank.color .. rank.label .. "|r")
        Icons.Apply(hero.emblem, Icons.Rank(rank.id))
        hero.glow:SetVertexColor(rank.rgb[1], rank.rgb[2], rank.rgb[3])
        rankBar.bar:SetStatusBarColor(rank.rgb[1], rank.rgb[2], rank.rgb[3], 1)
        if not nextRank then
            rankBar.bar:SetValue(1)
            rankBar.text:SetText(L("HIGHEST RANK REACHED"))
            rankBar.next:SetText(L("Nothing left to prove"))
            rankBar.tip = { L("No rank stands above yours."), L("You carry the %s.", rank.seal) }
            return
        end
        local fraction = ns.Util.Clamp((points - rank.min) / math.max(1, nextRank.min - rank.min), 0, 1)
        rankBar.bar:SetValue(fraction)
        rankBar.text:SetText(string.format("%d / %d VP  (%d%%)", points, nextRank.min, math.floor(fraction * 100)))
        rankBar.next:SetText(L("Next rank: %s", nextRank.label))
        rankBar.tip = {
            L("%d VP to go until you're ranked %s (%d VP).", math.max(0, nextRank.min - points), nextRank.label, nextRank.min),
            L("You carry the %s.", rank.seal),
        }
    end

    -- List of { heading } and { title, reward, done }.
    local function ChallengeItems(challenges)
        if not settings.Get("vhShowChallenges") then
            return { { heading = L("|cff9ca3afChallenges are hidden. You can bring them back in Settings.|r") } }
        end
        local items = {}
        for _, group in ipairs({ { L("DAILY"), challenges.daily }, { L("WEEKLY"), challenges.weekly } }) do
            local period = group[2]
            items[#items + 1] = { heading = "|cffffc45e" .. group[1] .. "|r" }
            for _, item in ipairs(period.items) do
                local definition = progress.Definition(item.id)
                if definition then
                    items[#items + 1] = {
                        title = item.done and ("|cff8fe08f" .. definition.title .. "|r") or definition.title, done = item.done,
                        reward = L("%d/%d  |cffc4b28e+%d VP|r",
                            math.min(definition.target, progress.ChallengeValue(period, definition.metric)),
                            definition.target, definition.reward),
                    }
                end
            end
        end
        return items
    end

    local function RefreshChallenges(challenges)
        local items = ChallengeItems(challenges)
        for i, row in ipairs(challengeRows) do
            local item = items[i] or {}
            row.heading:SetText(item.heading or "")
            row.title:SetText(item.title or "")
            row.reward:SetText(item.reward or "")
            row.icon:SetShown(item.title ~= nil)
            if item.title then Icons.Apply(row.icon, item.done and Icons.CHALLENGE.done or Icons.CHALLENGE.open) end
        end
    end

    local function RefreshDebts()
        local debts = rivals.Debts("ACTIVE", "")
        local shown = #debts > DEBT_ROWS and DEBT_ROWS - 1 or #debts
        for i, row in ipairs(debtRows) do
            local item = i <= shown and debts[i] or nil
            row.item = item
            if item then
                row.text:SetText(L("%s%s  |cffff765c%d VP|r  |cffc4b28e%dK / %dD|r",
                    identity.Display(item.displayKey, item.name, item.realm), Theme.StatusTag(item.status),
                    item.activeValue, item.kills, item.deaths))
            elseif #debts > shown then
                row.text:SetText(L("|cffffc45eView all %d Blood Debts|r", #debts))
            end
            row:SetShown(item ~= nil or (i == DEBT_ROWS and #debts > shown))
        end
        debtEmpty:SetShown(#debts == 0)
    end

    local function LatestAchievement(state)
        local latest, latestAt
        for _, definition in ipairs(Rules.ACHIEVEMENTS) do
            local record = state.achievements[definition.id]
            if record and record.unlocked and (not latest or (record.unlockedAt or 0) >= latestAt) then
                latest, latestAt = definition, record.unlockedAt or 0
            end
        end
        return latest, latestAt
    end

    function overview.Refresh(state)
        local profile = state.profile
        RefreshRank(profile.points)
        cards.points:SetText(tostring(profile.points))
        cards.kills:SetText(tostring(profile.stats.kills))
        cards.debts:SetText(tostring(rivals.CountActiveDebts()))
        cards.nemeses:SetText(tostring(#rivals.Nemeses("SCORE", "")))

        RefreshDebts()
        RefreshChallenges(state.challenges)

        local latest, unlockedAt = LatestAchievement(state)
        hero.epithet:SetText(latest and ("|cffffd98a" .. latest.epithet .. "|r") or L("|cffb9a58cNo epithet yet|r"))
        Icons.Apply(achievement.icon, latest and Icons.MEDAL.unlocked or Icons.MEDAL.locked)
        achievement.text:SetText(latest and string.format("|cffffd16b%s|r\n|cffc4b28e%s|r\n|cff9c907a%s|r",
                latest.title, latest.desc, Shared.ClockOrNever(unlockedAt))
            or L("|cff9ca3afNone yet. Your first honorable kill will change that.|r"))

        local entry = rivals.Chronicle(1)[1]
        latestChronicle = entry and entry.text
        chronicleText:SetText(entry
            and ("|cffffd16b" .. Shared.ClockOrNever(entry.t) .. "|r\n" .. ns.Util.Shorten(entry.text, 150))
            or L("|cff9ca3afNothing written yet. Go make some history.|r"))
    end

    return overview
end
