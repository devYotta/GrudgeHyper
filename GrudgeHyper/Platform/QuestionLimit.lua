-- GrudgeHyper Platform/QuestionLimit.lua
-- Most players nearby don't have the addon and never answer. Whoever stays silent is asked again after 10 minutes, then
-- after an hour, and then not any more until the next login. Any message from a player starts it over.
local _, ns = ...

local ROUND_SECONDS = 600           -- questions within this time count as one attempt
local PAUSES = { 600, 3600 }        -- after the first and the second attempt
local MAX_REMEMBERED = 1000

--- deps: identity, clock
function ns.CreateQuestionLimit(deps)
    local identity, clock = deps.identity, deps.clock
    local silent, count = {}, 0 -- canonical name -> { attempts, at }
    local questions = {}

    --- Whether a player may be asked something now.
    function questions.MayAsk(name)
        local entry = silent[identity.Canonical(name)]
        if not entry then return true end
        local age = clock.Now() - entry.at
        return age < ROUND_SECONDS or PAUSES[entry.attempts] ~= nil and age >= PAUSES[entry.attempts]
    end

    --- A question was sent.
    function questions.Asked(name)
        local key, now = identity.Canonical(name), clock.Now()
        local entry = silent[key]
        if not entry then
            if count >= MAX_REMEMBERED then silent, count = {}, 0 end
            count = count + 1
            silent[key] = { attempts = 1, at = now }
        elseif now - entry.at >= ROUND_SECONDS then
            entry.attempts, entry.at = entry.attempts + 1, now
        end
    end

    --- The player sent something, so they have the addon.
    function questions.Heard(name)
        local key = identity.Canonical(name)
        if silent[key] then silent[key], count = nil, count - 1 end
    end

    return questions
end
