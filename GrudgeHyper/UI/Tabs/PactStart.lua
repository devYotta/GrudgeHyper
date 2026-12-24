-- GrudgeHyper UI/Tabs/PactStart.lua
-- What the Pact page shows without a pact: what a pact is, and the two places for co-founders.
local _, ns = ...

local L = ns.L
local AssistText, Theme, Shared = ns.AssistText, ns.Theme, ns.VengeanceUI

local ABOUT = L("A sworn group of 3 to 15 players of your faction. Guilds don't matter.\n\n"
    .. "|cffffc864Shared targets|r   Every member names up to 5 enemies the whole pact hunts.\n\n"
    .. "|cffffc864Sightings|r   When a member sees a target, the others learn where.\n\n"
    .. "|cffffc864Rally|r   Call the pact when an enemy player killed you.\n\n"
    .. "|cff9c907aYour Grudge List, your notes and your kill history stay private. A pact with fewer than 3 players disbands.|r")
local HINT = L("Choose a name for your pact and invite two players of your faction who have GrudgeHyper. Both must accept within 10 minutes. "
    .. "Only members ever learn the name.")

--- deps: widgets, pact, pactInvite
function ns.CreatePactStart(deps)
    local widgets, pact = deps.widgets, deps.pact
    local section = {}
    local page, hint, invite, cancel
    local places = {}

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, 0, 440, L("WHAT A PACT IS"))
        local about = Shared.CreatePanel(widgets, page, 0, -32, 440, 300)
        widgets.CreateWrappedText(about, "GameFontHighlight", 20, -20, 400):SetText(ABOUT)
        Shared.CreateHeading(widgets, page, 456, 0, 372, L("FOUND YOUR PACT"))
        local pane = Shared.CreatePanel(widgets, page, 456, -32, 372, 300)
        for i = 1, ns.PactBoard.CO_FOUNDERS do
            local place = CreateFrame("Frame", nil, pane, "BackdropTemplate")
            place:SetSize(340, 62)
            place:SetPoint("TOPLEFT", pane, "TOPLEFT", 16, -16 - (i - 1) * 72)
            widgets.ApplyBackdrop(place, { edge = 12, inset = 3, bg = { 0.05, 0.04, 0.03, 0.92 }, border = { 0.78, 0.58, 0.22, 0.95 } })
            place.class = Shared.CreateClassIcon(place, 14, -18)
            place.name = widgets.CreateText(place, "GameFontNormal", "TOPLEFT", place, "TOPLEFT", 14, -18, 200)
            place.state = widgets.CreateText(place, "GameFontHighlightSmall", "RIGHT", place, "RIGHT", -14, 0, 100)
            place.state:SetJustifyH("RIGHT")
            places[i] = place
        end
        hint = widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 16, -170, 340)
        invite = widgets.CreateButton(pane, 180, L("Invite Player to Pact"), function() deps.pactInvite.Open() end)
        invite:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 16, 16)
        cancel = widgets.CreateButton(pane, 110, L("Cancel"), function() pact.CancelFounding() end)
        cancel:SetPoint("LEFT", invite, "RIGHT", 10, 0)
        widgets.CreateButton(page, 150, L("Show an Example"), pact.ToggleDemo):SetPoint("TOPLEFT", page, "TOPLEFT", 0, -342)
        widgets.CreateButton(page, 170, L("Try Founding a Pact"), pact.RunDemoFounding):SetPoint("TOPLEFT", page, "TOPLEFT", 160, -342)
        return page
    end

    function section.Refresh()
        local founding, waitingFor = pact.Founding(), pact.WaitingFor()
        for i, place in ipairs(places) do
            local entry = founding and founding.invited[i]
            Shared.ShowClassIcon(place.class, place.name, entry and entry.class)
            place.name:SetText(entry and Theme.ClassColor(entry.class or "UNKNOWN") .. entry.name .. "|r" or L("|cfff0d394Co-founder %s|r", i))
            place.state:SetText(not entry and L("|cff8a8172Nobody yet|r") or entry.answer == "yes" and L("|cffa3e635Accepted|r") or L("Asked..."))
        end
        hint:SetText(waitingFor and L("You agreed to join %s. The pact begins once everybody accepted.", waitingFor)
            or founding and L("|cffcfa6ff%s|r\n\nTime left: %s", founding.name, AssistText.Timer(founding.left)) or HINT)
        local isAllowed = pact.CanInvite()
        invite:SetEnabled(isAllowed)
        cancel:SetShown(founding ~= nil)
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
