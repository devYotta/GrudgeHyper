-- GrudgeHyper UI/PactWindow.lua
-- Asks the user what another player wants from them: to found or join a pact, to return to one, or to disband theirs.
local _, ns = ...

local L = ns.L
local Icons = ns.Icons
local PURPLE = { 0.70, 0.48, 1.00 }
local SHARED = L("Members see your name, class, when you're online, your targets, rallies and sightings. You can leave at any time.")
local QUESTIONS = {
    C = { title = L("Found a Pact?"), detail = L("asks you to be a co-founder"), note = L("It takes three players. %s", SHARED) },
    M = { title = L("Join a Pact?"), detail = L("invites you to a pact of %s players"), note = SHARED },
    R = { title = L("Return to Your Pact?"), detail = L("says you belong to their pact"),
        note = L("Your saved data doesn't know this pact. Decline if you don't know them. They are then told that you left.") },
    K = { title = L("Remove a Member?"), detail = L("wants to remove %s"), confirm = L("Click again to remove them"), label = L("Remove"),
        note = L("The founder already removed several players within an hour, so a co-founder must agree to more.") },
    D = { title = L("Disband the Pact?"), label = L("Disband"), detail = L("wants to end your pact"), confirm = L("Click again to end it for everybody"),
        note = L("It ends for everybody if you agree, and all targets of the pact are deleted.") },
}

--- deps: notices, pact, bus
function ns.CreatePactWindow(deps)
    local pact = deps.pact
    local hidden -- the question the user closed without answering: player and kind
    local window, notice = {}, nil

    local function Content(question)
        local wording = QUESTIONS[question.kind]
        return {
            key = question.kind .. question.from, rgb = PURPLE, icon = Icons.BLOODBOUND_PAGES.pact, title = wording.title, left = question.left,
            line = "|cffffc864" .. question.from .. "|r", detail = L.Format(wording.detail, question.count or 0),
            tip = { wording.title, wording.note },
            actions = {
                { label = wording.label or L("Accept"), icon = Icons.ACTIONS.accept, tip = wording.note, confirm = wording.confirm, isWanted = true,
                    run = function() pact.Answer(true) end },
                { label = L("Decline"), icon = Icons.ACTIONS.decline, isWanted = wording.confirm ~= nil, run = function() pact.Answer(false) end },
            },
            closeLabel = L("Answer Later"), onClose = function()
                hidden = question.kind .. question.from
                window.Refresh()
            end,
        }
    end

    function window.Refresh()
        local question = pact.Question()
        if not question then hidden = nil end
        if not question or hidden == question.kind .. question.from then notice.Hide() else notice.Show(Content(question)) end
    end

    notice = deps.notices.Create({
        group = "action", label = L("Pact Invitation"), frameName = "PactFrame", sound = "invitation", soundSetting = "pactSound", isCalm = true,
        onTick = window.Refresh, Sample = function() return Content({ kind = "M", from = "Mira Dawnfield", count = 5, left = 95 }) end,
    })

    deps.bus.Subscribe(ns.Events.PACT_CHANGED, window.Refresh)

    return window
end
