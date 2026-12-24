-- GrudgeHyper UI/PactWindow.lua
-- Asks the user what another player wants from them: to found or join a pact, to return to one, or to disband theirs.
local _, ns = ...

local Icons = ns.Icons
local PURPLE = { 0.70, 0.48, 1.00 }
local SHARED = "Members see your name, class, when you're online, your targets, rallies and sightings. You can leave at any time."
local QUESTIONS = {
    C = { title = "Found a Pact?", detail = "asks you to be a co-founder", note = "It takes three players. " .. SHARED },
    M = { title = "Join a Pact?", detail = "invites you to a pact of %s players", note = SHARED },
    R = { title = "Return to Your Pact?", detail = "says you belong to their pact",
        note = "Your saved data doesn't know this pact. Decline if you don't know them. They are then told that you left." },
    K = { title = "Remove a Member?", detail = "wants to remove %s", confirm = "Click again to remove them", label = "Remove",
        note = "The founder already removed several players within an hour, so a co-founder must agree to more." },
    D = { title = "Disband the Pact?", label = "Disband", detail = "wants to end your pact", confirm = "Click again to end it for everybody",
        note = "It ends for everybody if you agree, and all targets of the pact are deleted." },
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
            line = "|cffffc864" .. question.from .. "|r", detail = string.format(wording.detail, question.count or 0),
            tip = { wording.title, wording.note },
            actions = {
                { label = wording.label or "Accept", icon = Icons.ACTIONS.accept, tip = wording.note, confirm = wording.confirm,
                    run = function() pact.Answer(true) end },
                { label = "Decline", icon = Icons.ACTIONS.decline, run = function() pact.Answer(false) end },
            },
            closeLabel = "Answer Later", onClose = function()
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
        id = "pact", label = "Pact Invitation", frameName = "PactFrame", sound = "invitation", soundSetting = "pactSound", isCalm = true,
        onTick = window.Refresh, Sample = function() return Content({ kind = "M", from = "Mira Dawnfield", count = 5, left = 95 }) end,
    })

    deps.bus.Subscribe(ns.Events.PACT_CHANGED, window.Refresh)

    return window
end
