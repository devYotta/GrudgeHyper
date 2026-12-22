-- GrudgeHyper UI/PactWindow.lua
-- Asks the user what another player wants from them: to found or join a pact, to return to one, or to disband theirs.
local _, ns = ...

local AssistText = ns.AssistText
local WIDTH, HEIGHT, MARGIN = 420, 178, 16
local SHARED = "Members see your name, class, when you're online, your targets, rallies and sightings. You can leave at any time."
local QUESTIONS = {
    C = { title = "Found a Pact?", text = "|cffffc864%s|r asks you to be a co-founder of a new pact. It takes three players.", note = SHARED },
    M = { title = "Join a Pact?", text = "|cffffc864%s|r invites you to their pact of %d players.", note = SHARED },
    R = { title = "Return to Your Pact?", text = "|cffffc864%s|r says that you belong to their pact, but your saved data doesn't know it.",
        note = "Decline if you don't know them. They are then told that you left." },
    D = { title = "Disband the Pact?", text = "|cffffc864%s|r wants to disband your pact. It ends for everybody if you agree.",
        note = "All targets of the pact are deleted." },
}

--- deps: widgets, pact, bus
function ns.CreatePactWindow(deps)
    local widgets, pact = deps.widgets, deps.pact
    local frame, title, timer, text, note, accept
    local hidden -- the question the user closed without answering: player and kind
    local window = {}

    local function Key(question) return question.kind .. question.from end

    local function Build()
        frame = CreateFrame("Frame", ns.FRAME_PREFIX .. "PactFrame", UIParent, "BackdropTemplate")
        frame:SetSize(WIDTH, HEIGHT)
        frame:SetPoint("TOP", UIParent, "TOP", 0, -480)
        frame:SetFrameStrata("HIGH")
        frame:SetClampedToScreen(true)
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4, bg = { 0.09, 0.065, 0.045, 0.96 }, border = { 0.60, 0.42, 0.86, 0.95 } })
        widgets.MakeDraggable(frame)
        title = widgets.CreateText(frame, "GameFontNormalLarge", "TOPLEFT", frame, "TOPLEFT", MARGIN, -15, WIDTH - 110)
        timer = widgets.CreateText(frame, "GameFontHighlightSmall", "TOPRIGHT", frame, "TOPRIGHT", -36, -18, 50)
        timer:SetJustifyH("RIGHT")
        text = widgets.CreateWrappedText(frame, "GameFontHighlight", MARGIN, -44, WIDTH - 2 * MARGIN)
        note = widgets.CreateWrappedText(frame, "GameFontDisableSmall", MARGIN, -88, WIDTH - 2 * MARGIN)
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
        close:SetScript("OnClick", function()
            local question = pact.Question()
            hidden = question and Key(question)
            window.Refresh()
        end)
        accept = widgets.CreateButton(frame, 130, "", function() pact.Answer(true) end)
        accept:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", MARGIN, 14)
        widgets.CreateButton(frame, 110, "Decline", function() pact.Answer(false) end):SetPoint("LEFT", accept, "RIGHT", 10, 0)
        local elapsed = 0
        frame:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= 1 then
                elapsed = 0
                window.Refresh()
            end
        end)
    end

    function window.Refresh()
        local question = pact.Question()
        if not question then hidden = nil end
        if not question or hidden == Key(question) then
            if frame then frame:Hide() end
            return
        end
        if not frame then Build() end
        local wording = QUESTIONS[question.kind]
        title:SetText("|cffcfa6ff" .. wording.title .. "|r")
        timer:SetText(AssistText.Timer(question.left))
        text:SetText(string.format(wording.text, question.from, question.count or 0))
        note:SetText(wording.note)
        accept:SetText(question.kind == "D" and "Disband" or "Accept")
        frame:Show()
    end

    deps.bus.Subscribe(ns.Events.PACT_CHANGED, window.Refresh)

    return window
end
