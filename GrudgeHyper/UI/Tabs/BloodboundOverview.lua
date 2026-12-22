-- GrudgeHyper UI/Tabs/BloodboundOverview.lua
-- The "Overview" page of the Bloodbound tab: Kindred and the pact at a glance, built like the other overviews.
local _, ns = ...

local Theme, Shared, Icons, Parts, AssistText = ns.Theme, ns.VengeanceUI, ns.Icons, ns.OverviewParts, ns.AssistText
local ACCENTS = Parts.ACCENTS
local VIOLET = { 0.72, 0.50, 1.00 }
local ROWS, ROW_HEIGHT, ROW_STEP = 5, 36, 38
local ROLES = { F = "Founder", C = "Co-founder", M = "Member" }
local KINDRED = { -- word, light, explanation
    ready = { "|cffa3e635Kindred On|r", "open", "You and players near you warn each other about killers." },
    demo = { "|cffa3e635Kindred On|r", "open", "This is an example." },
    resting = { "|cffffc864Resting|r", "closed", "Nobody is added while you are in a city or an inn." },
    paused = { "|cffff6655Paused|r", "closed", "Paused: %s." },
    off = { "|cffff6655Kindred Off|r", "closed", "Nobody warns you, and you warn nobody. Turn it on on the Kindred page." },
}
local OWN_FACTS = { "Target slots", "Received", "Targets slain", "Rallies", "Next rally", "Warnings" }
local NO_PACT = "|cff8a8172No pact yet|r"

--- deps: widgets, bloodboundSummary, pact, pactTargets, calendar. nav: { ShowPage(pageId) }
function ns.CreateBloodboundOverview(deps, nav)
    local widgets, summary, calendar = deps.widgets, deps.bloodboundSummary, deps.calendar
    local section = {}
    local scroll, cards, example
    local hero, tips = {}, {}
    local targetRows, eventRows, ownFacts = {}, {}, nil
    local noTargets, noEvents

    local function FillHelp(tooltip)
        tooltip:SetText("|cfff0d394How Bloodbound Works|r")
        tooltip:AddLine("Kindred are players near you who use GrudgeHyper too. They are found by themselves and warn each other about killers.", 0.9, 0.85, 0.75, true)
        tooltip:AddLine("A pact is a sworn group of 3 to 15 players, across guilds. You join by invitation only.", 0.9, 0.85, 0.75, true)
        tooltip:AddLine(string.format("Every member names up to %d targets. Whoever sees one tells the others, and whoever is killed can rally the pact.",
            summary.SLOTS), 0.8, 0.95, 0.6, true)
        tooltip:AddLine("Your Grudge List, your notes and your kill history stay private.", 0.9, 0.9, 0.9, true)
    end

    local function FillStatus(_, tooltip)
        local kindred = summary.Kindred()
        tooltip:SetText("Kindred", 1.00, 0.78, 0.39)
        tooltip:AddLine(string.format(KINDRED[kindred.status][3], tostring(kindred.reason)), 0.9, 0.9, 0.9, true)
    end

    local function Tip(key) return function() return tips[key] or {} end end
    local function Open(pageId) return function() nav.ShowPage(pageId) end end

    local function BuildHero(page)
        local frame = Parts.CreateBanner(widgets, page, ns.Assets.BB_BANNER, { 0.42, 0.16, 0.75 })
        hero.glow = Parts.CreateCrest(frame, Icons.KILL_EMBLEMS.PACT)
        hero.glow:SetVertexColor(VIOLET[1], VIOLET[2], VIOLET[3])
        hero.text, hero.light = Parts.CreateStatus(widgets, frame, FillStatus)
        Parts.CreateTitle(widgets, frame, "BLOODBOUND", "Nobody bleeds alone.", FillHelp)
        hero.role, hero.caption, hero.detail = Parts.CreateStanding(widgets, frame)
        hero.friends = Parts.CreateFootnote(widgets, frame, Icons.BLOODBOUND_CARDS.members, "Who Stands With You", Tip("friends"))
        example = widgets.CreateButton(frame, 150, "Show an Example", summary.ToggleDemo)
        example:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    end

    local function BuildCards(page)
        local function Card(index, icon, accent, caption, title, key, hint, pageId)
            return Parts.CreateCard(widgets, page, index, icon, accent, caption, title, Tip(key), hint, Open(pageId))
        end
        cards = {
            kindred = Card(1, Icons.BLOODBOUND_CARDS.kindred, ACCENTS.green, "KINDRED NEARBY", "Kindred", "kindred", "Click to see them.", "kindred"),
            members = Card(2, Icons.BLOODBOUND_CARDS.members, ACCENTS.blue, "PACT ONLINE", "Your Pact", "members", "Click to see the members.", "members"),
            targets = Card(3, Icons.BLOODBOUND_CARDS.targets, ACCENTS.gold, "PACT TARGETS", "Pact Targets", "targets", "Click to see the targets.", "targets"),
            kills = Card(4, Icons.BLOODBOUND_CARDS.kills, ACCENTS.red, "TARGETS SLAIN", "Targets Slain", "kills", "Click to see the targets.", "targets"),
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
            Parts.MakeInteractive(widgets, row, function() return row.title or "" end, function() return row.tip or {} end, "Click to open the page.",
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
        noTargets = BuildList(page, 0, "NEWEST PACT TARGETS", targetRows, 96, "Nobody yet. Every member of a pact can name five enemies.", Open("targets"))
        noEvents = BuildList(page, Parts.RIGHT, "LATEST EVENTS", eventRows, 56,
            "Quiet so far. Deaths of Kindred, rallies, sightings and slain targets appear here.", function(row) nav.ShowPage(row.page) end)
        ownFacts = Parts.CreateFacts(widgets, page, 0, "YOU", OWN_FACTS, Icons.BLOODBOUND_FACTS, true)
        page:SetHeight(Parts.PAGE_HEIGHT - 46) -- one box with three lines
        return scroll
    end

    local function ShowHero(kindred, pact)
        local state = KINDRED[kindred.status]
        hero.text:SetText(state[1])
        Icons.Apply(hero.light, Icons.STATUS[state[2]])
        hero.role:SetText(pact and "|cffcfa6ff" .. ROLES[pact.role] .. "|r" or "")
        hero.caption:SetText(pact and "YOUR ROLE IN THE PACT" or "NO PACT YET")
        local name = pact and deps.pact.Name()
        hero.detail:SetText(pact and (name and "|cffcfa6ff" .. name .. "|r, " or "") .. ns.Util.CountOf(pact.members, "member")
            or "Found one with two other players")
        hero.friends:SetText(string.format("|cffa3e635%d|r Kindred nearby, |cffcfa6ff%d|r pact %s online", kindred.count,
            pact and pact.online - 1 or 0, pact and pact.online == 2 and "member" or "members"))
        tips.friends = { "Players near you who warn you, and members of your pact who are online, not counting you." }
        example:SetShown(not pact or summary.IsDemo())
        example:SetText(summary.IsDemo() and "Close Example" or "Show an Example")
    end

    local function ShowCards(kindred, pact)
        cards.kindred:SetText(tostring(kindred.count))
        cards.members:SetText(pact and string.format("%d/%d", pact.online, pact.members) or "-")
        cards.targets:SetText(pact and tostring(pact.targets) or "-")
        cards.kills:SetText(pact and tostring(pact.kills) or "-")
        tips.kindred = { string.format("%d of %d places taken.", kindred.count, ns.Kindred.MAX),
            ns.Util.CountOf(kindred.warnings, "death warning") .. " in the last 5 minutes." }
        local none = { "You're not in a pact." }
        tips.members = pact and { string.format("%d of %s online, you included.", pact.online, ns.Util.CountOf(pact.members, "member")) } or none
        tips.targets = pact and { ns.Util.CountOf(pact.targets, "enemy", "enemies") .. " to hunt right now.",
            string.format("%d seen in the last hour.", pact.seen) } or none
        tips.kills = pact and { string.format("%s slain in the last 30 days.", ns.Util.CountOf(pact.kills, "target")) } or none
    end

    local function ShowTargets(now)
        local list = deps.pactTargets.List()
        for i, row in ipairs(targetRows) do
            local target = list[i]
            row:SetShown(target ~= nil)
            if target then
                local by = "Nominated by " .. (deps.pactTargets.IsOwn(target) and "you" or target.by)
                Icons.Apply(row.icon, Icons.TargetEmblem("PACT"))
                row.name:SetText(string.format("%s%s|r |cff9c907a%s|r", Theme.ClassColor(target.class), target.enemy, target.level > 0 and target.level or ""))
                row.detail:SetText(by)
                row.time:SetText(target.seen and "|cffa3e635Seen " .. Theme.Ago(now - target.seen.at) .. "|r" or "|cff8a8172Not seen|r")
                row.title, row.tip = target.enemy, { by .. ", " .. Theme.Ago(now - target.since) .. ".", target.reason ~= "" and "Reason: " .. target.reason or nil }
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
        ownFacts[1]:SetText(pact and string.format("%d of %d used", own.used, summary.SLOTS) or NO_PACT)
        ownFacts[2]:SetText(own.received and (own.received == own.others and "Everybody has your targets"
            or string.format("%d of %d members have all your targets", own.received, own.others)) or "-")
        ownFacts[3]:SetText(pact and own.stats.kills .. " in 30 days" or "-")
        local stats = own.stats
        ownFacts[4]:SetText(not pact and "-" or stats.percent and string.format("%d of %d answered (%d%%)", stats.helped, stats.told, stats.percent)
            or "None to answer in 30 days")
        ownFacts[5]:SetText(not pact and "-" or own.wait > 0 and "Again in " .. AssistText.Duration(own.wait) or "Ready when an enemy kills you")
        ownFacts[6]:SetText(kindred.status == "off" and "Off" or string.format("%d from Kindred in the last 5 minutes", kindred.warnings))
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
        return summary.IsDemo() and "This is an example. Nothing here is saved or sent." or "Kindred are found nearby. A pact is chosen."
    end

    function section.SetShown(isShown) scroll:SetShown(isShown) end

    return section
end
