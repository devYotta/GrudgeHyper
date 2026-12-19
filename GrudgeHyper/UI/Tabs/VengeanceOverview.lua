-- GrudgeHyper UI/Tabs/VengeanceOverview.lua
-- Vengeance Hall landing page: hero, rank progress, metric cards, debts, challenges, latest events.
local _, ns = ...

local Theme, Rules, Shared = ns.Theme, ns.VengeanceRules, ns.VengeanceUI
local ICONS = Shared.ICONS
local ACCENTS = {
    gold = { 1.0, 0.76, 0.30 }, green = { 0.48, 0.88, 0.52 }, red = { 1.0, 0.34, 0.25 }, blue = { 0.58, 0.72, 1.0 },
}
local CHALLENGE_LINES = 8 -- two headings and six objectives

--- deps: widgets, rivals, progress, settings, identity. nav: { ShowSection(id), SelectDebt(rivalKey) }
function ns.CreateVengeanceOverview(deps, nav)
    local widgets, rivals, progress = deps.widgets, deps.rivals, deps.progress
    local settings, identity = deps.settings, deps.identity
    local hero, rankBar, cards, debtList, debtEmpty, challengeLines, achievementText, chronicleText
    local latestChronicle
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

    local function BuildCrest(parent)
        local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        frame:SetSize(70, 70)
        frame:SetPoint("LEFT", parent, "LEFT", 18, 0)
        local glow = parent:CreateTexture(nil, "ARTWORK", nil, 1)
        glow:SetSize(118, 118)
        glow:SetPoint("CENTER", frame, "CENTER", 0, 0)
        glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(1.0, 0.55, 0.18)
        glow:SetAlpha(0.35)
        widgets.ApplyBackdrop(frame, { edge = 14, border = { 0.96, 0.68, 0.22, 0.95 } })
        local crest = frame:CreateTexture(nil, "ARTWORK")
        crest:SetPoint("TOPLEFT", frame, "TOPLEFT", 7, -7)
        crest:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -7, 7)
        crest:SetTexture(Shared.Art("vh_neutral_crest", ICONS.skull))
        crest:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end

    local function BuildHero(parent)
        local frame = widgets.CreateInset(parent, 0, 0, 828, 88)
        if Rules.CUSTOM_ART then
            local art = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
            art:SetAllPoints(frame)
            art:SetTexture(Shared.Art("vh_hero_banner"))
            art:SetAlpha(0.72)
        end
        local base = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
        base:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
        base:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
        base:SetColorTexture(0.10, 0.035, 0.025, Rules.CUSTOM_ART and 0.48 or 0.80)
        -- Ember glow along the bottom edge: three additive strips of { height, strength }.
        for _, strip in ipairs({ { 26, 0.10 }, { 16, 0.12 }, { 7, 0.14 } }) do
            local ember = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
            ember:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 3)
            ember:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
            ember:SetHeight(strip[1])
            ember:SetBlendMode("ADD")
            ember:SetColorTexture(0.85, 0.30, 0.08, strip[2])
        end
        BuildCrest(frame)

        local titleFont = _G.GameFontNormalHuge and "GameFontNormalHuge" or "GameFontNormalLarge"
        widgets.CreateText(frame, "GameFontNormalSmall", "TOPLEFT", frame, "TOPLEFT", 104, -12, 520)
            :SetText("|cffffc45eTHE CHRONICLE OF CONFLICT|r")
        widgets.CreateText(frame, titleFont, "TOPLEFT", frame, "TOPLEFT", 102, -28, 520)
            :SetText("|cffffe2a0VENGEANCE HALL|r")
        widgets.CreateText(frame, "GameFontHighlightSmall", "TOPLEFT", frame, "TOPLEFT", 106, -64, 520)
            :SetText("Your victories. Your debts. Your legend.")
        hero = {
            rank = widgets.CreateText(frame, "GameFontNormalLarge", "TOPRIGHT", frame, "TOPRIGHT", -18, -16, 200),
            epithet = widgets.CreateText(frame, "GameFontDisableSmall", "TOPRIGHT", frame, "TOPRIGHT", -18, -38, 200),
        }
        hero.rank:SetJustifyH("RIGHT")
        hero.epithet:SetJustifyH("RIGHT")
        local help = widgets.CreateButton(frame, 24, "?", nil, 22)
        help:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 8)
        widgets.AddTooltip(help, "ANCHOR_LEFT", function(_, tooltip) Shared.FillHelpTooltip(tooltip) end)
    end

    local function BuildRankBar(parent)
        local frame = widgets.CreateInset(parent, 0, -96, 828, 38)
        widgets.CreateText(frame, "GameFontNormalSmall", "LEFT", frame, "LEFT", 12, 0, 100):SetText("RANK PROGRESS")
        local bar = CreateFrame("StatusBar", nil, frame)
        bar:SetSize(560, 14)
        bar:SetPoint("LEFT", frame, "LEFT", 118, 0)
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        local background = bar:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetColorTexture(0.025, 0.018, 0.015, 0.95)
        rankBar = {
            bar = bar, tip = {},
            text = widgets.CreateText(bar, "GameFontHighlightSmall", "CENTER", bar, "CENTER", 0, 0, 550),
            next = widgets.CreateText(frame, "GameFontDisableSmall", "RIGHT", frame, "RIGHT", -12, 0, 135),
        }
        rankBar.text:SetJustifyH("CENTER")
        rankBar.next:SetJustifyH("RIGHT")
        MakeInteractive(frame, "Rank progress", function() return rankBar.tip end)
    end

    --- Returns the card's value text.
    local function BuildCard(parent, index, icon, accent, caption, title, lines, clickHint, onClick)
        local width = 198
        local card = widgets.CreateInset(parent, (index - 1) * (width + 12), -142, width, 58)
        local glow = card:CreateTexture(nil, "BACKGROUND", nil, 1)
        glow:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -4)
        glow:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -4, 4)
        glow:SetColorTexture(accent[1], accent[2], accent[3], 0.10)
        local image = card:CreateTexture(nil, "ARTWORK")
        image:SetSize(32, 32)
        image:SetPoint("LEFT", card, "LEFT", 10, 0)
        image:SetTexture(icon)
        image:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local value = widgets.CreateText(card, "GameFontNormalLarge", "TOPLEFT", card, "TOPLEFT", 52, -10, width - 60)
        value:SetTextColor(accent[1], accent[2], accent[3])
        widgets.CreateText(card, "GameFontDisableSmall", "TOPLEFT", card, "TOPLEFT", 52, -34, width - 60):SetText(caption)
        MakeInteractive(card, title, lines, clickHint, onClick)
        return value
    end

    local function BuildCards(parent)
        cards = {
            points = BuildCard(parent, 1, ICONS.coin, ACCENTS.gold, "VENGEANCE POINTS", "Vengeance Points", {
                "Your local progression score. It is not Blizzard Honor, currency, reputation or an achievement.",
                "Hover the help button in the banner for the full scoring rules.",
            }),
            kills = BuildCard(parent, 2, ICONS.victory, ACCENTS.green, "CONFIRMED VICTORIES", "Confirmed victories", {
                "Open-world honorable kills recorded by " .. ns.DISPLAY_NAME .. ".",
                "Battleground and arena activity is excluded.",
            }),
            debts = BuildCard(parent, 3, Shared.Art("vh_blood_debt_icon", ICONS.debt), ACCENTS.red, "ACTIVE BLOOD DEBTS", "Active Blood Debts", {
                "A debt is created only when a death recap clearly attributes your death to an opposing player.",
                "Possible candidates never create debts or penalties.",
            }, "Click to open Blood Debts.", OpenSection("debts")),
            nemeses = BuildCard(parent, 4, Shared.Art("vh_nemesis_icon", ICONS.nemesis), ACCENTS.blue, "RECORDED NEMESES", "Recorded nemeses", {
                "Rivals with confirmed kills, recap-attributed deaths, or existing Grudge List tallies.",
                "Nearby enemies are never added automatically.",
            }, "Click to open the Hall of Nemeses.", OpenSection("nemeses")),
        }
    end

    function overview.Build(parent)
        BuildHero(parent)
        BuildRankBar(parent)
        BuildCards(parent)

        widgets.CreateSectionHeader(parent, 0, -210, 408, "ACTIVE BLOOD DEBTS")
        debtList = widgets.CreateList(parent, "OverviewDebtScroll", 0, -236, 408, 114, 24,
            function(row) nav.SelectDebt(row.item.key) end, Shared.CreateRivalTooltip(identity))
        debtEmpty = widgets.CreateWrappedText(debtList.inset, "GameFontDisableSmall", 14, -14, 370, 90)
        debtEmpty:SetText("No active Blood Debts.\n\nA confirmed attacker appears here when your death recap identifies them as the clear primary source.")

        widgets.CreateSectionHeader(parent, 420, -210, 408, "DAILY & WEEKLY CHALLENGES")
        local challenges = widgets.CreateInset(parent, 420, -236, 408, 114)
        challengeLines = {}
        for i = 1, CHALLENGE_LINES do
            challengeLines[i] = widgets.CreateText(challenges, "GameFontHighlightSmall", "TOPLEFT", challenges, "TOPLEFT", 12, -7 - (i - 1) * 13, 384)
        end
        MakeInteractive(challenges, "Challenges", {
            "Optional local objectives. Daily ones reset at local midnight, weekly ones on Monday.",
            "Completing one grants the Vengeance Points shown beside it.",
            "Visibility can be changed in Grimoire Config.",
        })

        widgets.CreateSectionHeader(parent, 0, -358, 408, "LATEST ACHIEVEMENT")
        local achievement = widgets.CreateInset(parent, 0, -384, 408, 40)
        achievementText = widgets.CreateWrappedText(achievement, "GameFontHighlightSmall", 12, -7, 384, 28)
        MakeInteractive(achievement, "Achievements", { "Local, cosmetic milestones. Each unlock grants an epithet." },
            "Click to open Achievements.", OpenSection("achievements"))

        widgets.CreateSectionHeader(parent, 420, -358, 408, "LATEST CHRONICLE ENTRY")
        local chronicle = widgets.CreateInset(parent, 420, -384, 408, 40)
        chronicleText = widgets.CreateWrappedText(chronicle, "GameFontHighlightSmall", 12, -7, 384, 28)
        MakeInteractive(chronicle, "Latest Chronicle entry", function()
            return { latestChronicle or "Confirmed events will be recorded here." }
        end, "Click to open the Chronicle.", OpenSection("chronicle"), "ANCHOR_LEFT")
    end

    -- Refresh --------------------------------------------------------------------------------------

    local function RefreshRank(points)
        local rank, _, nextRank = Rules.RankFor(points)
        hero.rank:SetText(rank.color .. rank.label .. "|r")
        rankBar.bar:SetStatusBarColor(rank.rgb[1], rank.rgb[2], rank.rgb[3], 1)
        if not nextRank then
            rankBar.bar:SetValue(1)
            rankBar.text:SetText("MAXIMUM RANK REACHED")
            rankBar.next:SetText("Highest rank")
            rankBar.tip = { "You have reached the highest Vengeance rank.", "Current seal: " .. rank.seal .. "." }
            return
        end
        local fraction = ns.Util.Clamp((points - rank.min) / math.max(1, nextRank.min - rank.min), 0, 1)
        rankBar.bar:SetValue(fraction)
        rankBar.text:SetText(string.format("%d / %d VP  -  %d%%", points, nextRank.min, math.floor(fraction * 100)))
        rankBar.next:SetText("Next seal: " .. nextRank.label)
        rankBar.tip = {
            string.format("%d VP to reach %s (%d VP).", math.max(0, nextRank.min - points), nextRank.label, nextRank.min),
            "Current seal: " .. rank.seal .. ".",
        }
    end

    local function ChallengeRows(challenges)
        if not settings.Get("vhShowChallenges") then
            return { "|cff9ca3afChallenges are hidden (Grimoire Config).|r" }
        end
        local rows = {}
        for _, group in ipairs({ { "DAILY", challenges.daily }, { "WEEKLY", challenges.weekly } }) do
            local period = group[2]
            rows[#rows + 1] = "|cffffc45e" .. group[1] .. "|r"
            for _, item in ipairs(period.items) do
                local definition = progress.Definition(item.id)
                if definition then
                    rows[#rows + 1] = string.format("%s %s  %d/%d  |cffc4b28e+%d VP|r",
                        item.done and "|cff8fe08f[Done]|r" or "|cff8c806e[    ]|r", definition.title,
                        math.min(definition.target, progress.ChallengeValue(period, definition.metric)),
                        definition.target, definition.reward)
                end
            end
        end
        return rows
    end

    local function LatestAchievement(state)
        local latest, latestAt
        for _, definition in ipairs(Rules.ACHIEVEMENTS) do
            local record = state.achievements[definition.id]
            if record and record.unlocked and (not latest or (record.unlockedAt or 0) > latestAt) then
                latest, latestAt = definition, record.unlockedAt or 0
            end
        end
        return latest, latestAt
    end

    function overview.Refresh(state)
        local profile = state.profile
        RefreshRank(profile.points)
        hero.epithet:SetText(state.lastEpithet and ("|cffffd98a" .. state.lastEpithet .. "|r") or "|cffb9a58cNo epithet earned yet|r")
        cards.points:SetText(tostring(profile.points))
        cards.kills:SetText(tostring(profile.stats.kills))
        cards.debts:SetText(tostring(rivals.CountActiveDebts()))
        cards.nemeses:SetText(tostring(#rivals.Nemeses("SCORE", "")))

        local debts = rivals.Debts("ACTIVE", "")
        debtList.Set(debts, function(row, item)
            row.text:SetText(string.format("%s%s  |cffff765c%d VP|r  |cffc4b28e%dD / %dR|r",
                identity.Display(item.displayKey, item.name, item.realm), Theme.StatusTag(item.status),
                item.activeValue, item.deaths, item.revengeKills))
        end)
        debtEmpty:SetShown(#debts == 0)

        local rows = ChallengeRows(state.challenges)
        for i, line in ipairs(challengeLines) do line:SetText(rows[i] or "") end

        local achievement, unlockedAt = LatestAchievement(state)
        achievementText:SetText(achievement and string.format("|cffffd16b%s|r\n|cffc4b28e%s  -  %s|r",
                achievement.title, achievement.epithet or "Achievement unlocked", Shared.ClockOrNever(unlockedAt))
            or "|cff9ca3afNo achievements unlocked yet. Your first milestone awaits.|r")

        local entry = rivals.Chronicle(1)[1]
        latestChronicle = entry and entry.text
        chronicleText:SetText(entry
            and ("|cffffd16b" .. Shared.ClockOrNever(entry.t) .. "|r\n" .. ns.Util.Truncate(entry.text, 62))
            or "|cff9ca3afNo entries yet. Confirmed events will be recorded here.|r")
    end

    return overview
end
