-- GrudgeHyper UI/Tabs/BloodboundOverview.lua
-- The "Overview" page of the Bloodbound tab: Kindred and the pact at a glance, built like the other overviews.
local _, ns = ...

local L = ns.L
local Theme, Shared, Icons, Parts, AssistText = ns.Theme, ns.VengeanceUI, ns.Icons, ns.OverviewParts, ns.AssistText
local ACCENTS = Parts.ACCENTS
local VIOLET = { 0.72, 0.50, 1.00 }
local ROWS, ROW_HEIGHT, ROW_STEP = 5, 36, 38
local ROLES = { F = L("Founder"), C = L("Co-founder"), M = L("Member") }
local KINDRED = { -- word, light, explanation
    ready = { L("|cffa3e635Kindred On|r"), "open", L("You and players near you warn each other about killers.") },
    demo = { L("|cffa3e635Kindred On|r"), "open", L("This is an example.") },
    resting = { L("|cffffc864Resting|r"), "closed", L("Nobody is added while you are in a city or an inn.") },
    paused = { L("|cffff6655Paused|r"), "closed", L("Paused: %s.") },
    off = { L("|cffff6655Kindred Off|r"), "closed", L("Nobody warns you, and you warn nobody. Turn it on on the Kindred page.") },
}
local OWN_FACTS = { L("Target slots"), L("Received"), L("Targets slain"), L("Rallies"), L("Next rally"), L("Warnings") }
local NO_PACT = L("|cff8a8172No pact yet|r")

--- deps: widgets, bloodboundSummary, pact, pactTargets, calendar. nav: { ShowPage(pageId) }
function ns.CreateBloodboundOverview(deps, nav)
    local widgets, summary, calendar = deps.widgets, deps.bloodboundSummary, deps.calendar
    local section = {}
    local scroll, cards, example
    local hero, tips = {}, {}
    local targetRows, eventRows, ownFacts = {}, {}, nil
    local noTargets, noEvents

    local function FillHelp(tooltip)
        tooltip:SetText(L("|cfff0d394How Bloodbound Works|r"))
        tooltip:AddLine(L("Kindred are players near you who use GrudgeHyper too. They are found by themselves and warn each other about killers."), 0.9, 0.85, 0.75, true)
        tooltip:AddLine(L("A pact is a sworn group of 3 to 15 players, across guilds. You join by invitation only."), 0.9, 0.85, 0.75, true)
        tooltip:AddLine(L("Every member names up to %d targets. Whoever sees one tells the others, and whoever is killed can rally the pact.",
            summary.SLOTS), 0.8, 0.95, 0.6, true)
        tooltip:AddLine(L("Your Grudge List, your notes and your kill history stay private."), 0.9, 0.9, 0.9, true)
    end

    local function FillStatus(_, tooltip)
        local kindred = summary.Kindred()
        tooltip:SetText(L("Kindred"), 1.00, 0.78, 0.39)
        tooltip:AddLine(L.Format(KINDRED[kindred.status][3], tostring(kindred.reason)), 0.9, 0.9, 0.9, true)
    end

    local function Tip(key) return function() return tips[key] or {} end end
    local function Open(pageId) return function() nav.ShowPage(pageId) end end

    local function BuildHero(page)
        local frame = Parts.CreateBanner(widgets, page, ns.Assets.BB_BANNER, { 0.42, 0.16, 0.75 })
        hero.glow = Parts.CreateCrest(frame, Icons.KILL_EMBLEMS.PACT)
        hero.glow:SetVertexColor(VIOLET[1], VIOLET[2], VIOLET[3])
        hero.text, hero.light = Parts.CreateStatus(widgets, frame, FillStatus)
        Parts.CreateTitle(widgets, frame, L("BLOODBOUND"), L("Nobody bleeds alone."), FillHelp)
        hero.role, hero.caption, hero.detail = Parts.CreateStanding(widgets, frame)
        hero.friends = Parts.CreateFootnote(widgets, frame, Icons.BLOODBOUND_CARDS.members, L("Who Stands With You"), Tip("friends"))
        example = widgets.CreateButton(frame, 150, L("Show an Example"), summary.ToggleDemo)
        example:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    end

    local function BuildCards(page)
        local function Card(index, icon, accent, caption, title, key, hint, pageId)
            return Parts.CreateCard(widgets, page, index, icon, accent, caption, title, Tip(key), hint, Open(pageId))
        end
        cards = {
            kindred = Card(1, Icons.BLOODBOUND_CARDS.kindred, ACCENTS.green, L("KINDRED NEARBY"), L("Kindred"), "kindred", L("Click to see them."), "kindred"),
            members = Card(2, Icons.BLOODBOUND_CARDS.members, ACCENTS.blue, L("PACT ONLINE"), L("Your Pact"), "members", L("Click to see the members."), "members"),
            targets = Card(3, Icons.BLOODBOUND_CARDS.targets, ACCENTS.gold, L("PACT TARGETS"), L("Pact Targets"), "targets", L("Click to see the targets."), "targets"),
            kills = Card(4, Icons.BLOODBOUND_CARDS.kills, ACCENTS.red, L("TARGETS SLAIN"), L("Targets Slain"), "kills", L("Click to see the targets."), "targets"),
        }
    end

    --- Rows with an icon, two lines and a time at the right. Returns the note for an empty list.
    local function BuildList(page, x, title, rows, timeWidth, note, onClick)
        Shared.CreateHeading(widgets, page, x, Parts.LISTS_Y, Parts.COLUMN, title)
        local panel = Shared.CreatePanel(widgets, page, x, Parts.LISTS_Y - 32, Parts.COLUMN, Parts.LIST_HEIGHT)
        for i = 1, ROWS do
            local row = CreateFrame("Frame", nil, panel)
            row:SetSize(Parts.COLUMN - 16, ROW_HEIGHT)
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -10 - (i - 1) * (ROW_STEP + 2))
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(28, 28)
            row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
            row.name = widgets.CreateText(row, "GameFontHighlight", "TOPLEFT", row, "TOPLEFT", 46, -3, 318 - timeWidth)
            row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 46, -20, 318 - timeWidth)
            row.time = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -8, 0, timeWidth)
            row.time:SetJustifyH("RIGHT")
            Parts.MakeInteractive(widgets, row, function() return row.title or "" end, function() return row.tip or {} end, L("Click to open the page."),
                function() onClick(row) end)
            rows[i] = row
        end
        local text = widgets.CreateWrappedText(panel, "GameFontDisable", 20, -20, Parts.COLUMN - 40)
        text:SetText(note)
        return text
    end

    function section.Build(parent)
        local page
        scroll, page = Parts.CreatePage(parent, "BloodboundOverviewScroll")
        BuildHero(page)
        BuildCards(page)
        noTargets = BuildList(page, 0, L("NEWEST PACT TARGETS"), targetRows, 96, L("Nobody yet. Every member of a pact can name five enemies."), Open("targets"))
        noEvents = BuildList(page, Parts.RIGHT, L("LATEST EVENTS"), eventRows, 56,
            L("Quiet so far. Deaths of Kindred, rallies, sightings and slain targets appear here."), function(row) nav.ShowPage(row.page) end)
        ownFacts = Parts.CreateFacts(widgets, page, 0, L("YOU"), OWN_FACTS, Icons.BLOODBOUND_FACTS, true)
        page:SetHeight(Parts.PAGE_HEIGHT - 46) -- one box with three lines
        return scroll
    end

    local function ShowHero(kindred, pact)
        local state = KINDRED[kindred.status]
        hero.text:SetText(state[1])
        Icons.Apply(hero.light, Icons.STATUS[state[2]])
        hero.role:SetText(pact and "|cffcfa6ff" .. ROLES[pact.role] .. "|r" or "")
        hero.caption:SetText(pact and L("YOUR ROLE IN THE PACT") or L("NO PACT YET"))
        local name = pact and deps.pact.Name()
        hero.detail:SetText(pact and (name and "|cffcfa6ff" .. name .. "|r, " or "") .. ns.Util.CountOf(pact.members, "member")
            or L("Found one with two other players"))
        hero.friends:SetText(L("|cffa3e635%d|r Kindred nearby", kindred.count) .. ", "
            .. L.Count(pact and pact.online - 1 or 0, "|cffcfa6ff%d|r pact member online", "|cffcfa6ff%d|r pact members online"))
        tips.friends = { L("Players near you who warn you, and members of your pact who are online, not counting you.") }
        example:SetShown(not pact or summary.IsDemo())
        example:SetText(summary.IsDemo() and L("Close Example") or L("Show an Example"))
    end

    local function ShowCards(kindred, pact)
        cards.kindred:SetText(tostring(kindred.count))
        cards.members:SetText(pact and string.format("%d/%d", pact.online, pact.members) or "-")
        cards.targets:SetText(pact and tostring(pact.targets) or "-")
        cards.kills:SetText(pact and tostring(pact.kills) or "-")
        tips.kindred = { L("%d of %d places taken.", kindred.count, ns.Kindred.MAX),
            L("%s in the last 5 minutes.", ns.Util.CountOf(kindred.warnings, "death warning")) }
        local none = { L("You're not in a pact.") }
        tips.members = pact and { L("%d of %s online, you included.", pact.online, ns.Util.CountOf(pact.members, "member")) } or none
        tips.targets = pact and { L("%s to hunt right now.", ns.Util.CountOf(pact.targets, "enemy", "enemies")),
            L("%d seen in the last hour.", pact.seen) } or none
        tips.kills = pact and { L("%s slain in the last 30 days.", ns.Util.CountOf(pact.kills, "target")) } or none
    end

    local function ShowTargets(now)
        local list = deps.pactTargets.List()
        for i, row in ipairs(targetRows) do
            local target = list[i]
            row:SetShown(target ~= nil)
            if target then
                local by = L("Nominated by %s", deps.pactTargets.IsOwn(target) and L("you") or target.by)
                Icons.Apply(row.icon, Icons.TargetEmblem("PACT"))
                row.name:SetText(string.format("%s%s|r |cff9c907a%s|r", Theme.ClassColor(target.class), target.enemy, target.level > 0 and target.level or ""))
                row.detail:SetText(by)
                row.time:SetText(target.seen and L("|cffa3e635Seen %s|r", Theme.Ago(now - target.seen.at)) or L("|cff8a8172Not seen|r"))
                row.title, row.tip = target.enemy, { by .. ", " .. Theme.Ago(now - target.since) .. ".", target.reason ~= "" and L("Reason: %s", L(target.reason)) or nil }
            end
        end
        noTargets:SetShown(#list == 0)
    end

    local function ShowEvents(now)
        local list = summary.Events(ROWS)
        for i, row in ipairs(eventRows) do
            local event = list[i]
            row:SetShown(event ~= nil)
            if event then
                Icons.Apply(row.icon, Icons.EVENTS[event.kind])
                row.name:SetText(event.text)
                row.detail:SetText(event.detail)
                row.time:SetText(Theme.Ago(now - event.at))
                row.page, row.title, row.tip = event.page, event.text, { event.detail .. ", " .. Theme.Ago(now - event.at) .. "." }
            end
        end
        noEvents:SetShown(#list == 0)
    end

    local function ShowFacts(kindred, pact)
        local own = summary.Own()
        ownFacts[1]:SetText(pact and L("%d of %d used", own.used, summary.SLOTS) or NO_PACT)
        ownFacts[2]:SetText(own.received and (own.received == own.others and L("Everybody has your targets")
            or L("%d of %d members have all your targets", own.received, own.others)) or "-")
        ownFacts[3]:SetText(pact and L("%s in 30 days", own.stats.kills) or "-")
        local stats = own.stats
        ownFacts[4]:SetText(not pact and "-" or stats.percent and L("%d of %d answered (%d%%)", stats.helped, stats.told, stats.percent)
            or L("None to answer in 30 days"))
        ownFacts[5]:SetText(not pact and "-" or own.wait > 0 and L("Again in %s", AssistText.Duration(own.wait)) or L("Ready when an enemy kills you"))
        ownFacts[6]:SetText(kindred.status == "off" and L("Off") or L("%d from Kindred in the last 5 minutes", kindred.warnings))
    end

    function section.Refresh()
        local kindred, pact, now = summary.Kindred(), summary.Pact(), calendar.Now()
        ShowHero(kindred, pact)
        ShowCards(kindred, pact)
        ShowTargets(now)
        ShowEvents(now)
        ShowFacts(kindred, pact)
    end

    function section.StatusLine()
        return summary.IsDemo() and L("This is an example. Nothing here is saved or sent.") or L("Kindred are found nearby. A pact is chosen.")
    end

    function section.SetShown(isShown) scroll:SetShown(isShown) end

    return section
end
