-- GrudgeHyper Platform/AddonMessages.lua
-- The only file that talks to other copies of the addon. Sending is slow on purpose and stops wherever the game
-- limits addons. Everything received is text from a stranger: it is checked and cleaned before anyone sees it.
local _, ns = ...

local L = ns.L
local PREFIX = "GrudgeHyper"
local BURST, PER_SECOND = 5, 1       -- well below the game's own limit of 10 at once, then 1 per second
local MAX_WAITING, KEPT_FREE = 40, 10 -- the last 10 places are only for urgent messages
local MAX_ATTEMPTS, RETRY_SECONDS = 3, 2
local MAX_PER_SENDER = 90            -- accepted from one player per minute
local MAX_FROM_STRANGERS = 60        -- accepted per minute from everybody the user has nothing to do with, together

local function Set(...)
    local set = {}
    for _, name in ipairs({ ... }) do set[name] = true end
    return set
end
-- What somebody waits for: rallies, warnings, sightings and kills. These go first.
local URGENT = Set("CALL", "HELP", "LEAVE", "FULL", "SEEN", "DONE", "WARN", "KINSAW", "EV", "OK", "NOTMINE",
    "PACTCALL", "PACTHELP", "PACTLEAVE", "PACTFULL", "PACTSEEN", "PACTDONE", "PACTSAW", "PACTKILL", "PACTDIED", "PACTINV", "PACTYES")
-- Only their numbers go into the log: they tell whether two players have the same data. Other messages may hold a place.
local NUMBERS_LOGGED = Set("HI", "PACTHI", "PACTVER", "PACTACK", "KIN")
-- A new one makes the waiting one to the same receiver useless.
local REPLACED = Set("HI", "PACTHI")

-- Results of SendAddonMessage (Enum.SendAddonMessageResult).
local RESULTS = {
    [0] = "sent", [1] = "invalid prefix", [2] = "invalid message", [3] = "throttled", [4] = "invalid channel type",
    [5] = "not in a group", [6] = "no target", [7] = "invalid channel", [8] = "throttled", [9] = "error",
    [10] = "not in a guild", [11] = "blocked by the game", [12] = "offline",
}

--- deps: questions, safeApi, identity, environment, clock, log
function ns.CreateAddonMessages(deps)
    local api, identity, environment = deps.safeApi, deps.identity, deps.environment
    local clock, log = deps.clock, deps.log
    local urgent, queue, handlers = {}, {}, {}
    local acquaintances = {}         -- functions that tell whether the user has something to do with a player
    local fromStrangers = 0
    local tokens, refilledAt, timer = BURST, nil, nil
    local received, receivedSince = {}, 0
    local stats = { sent = 0, received = 0, unreadable = 0, rejected = 0, refused = 0, lastResult = "nothing sent yet" }
    local messages = {}

    --- Must run before anything can be received.
    function messages.Start()
        if api.Has(C_ChatInfo, "RegisterAddonMessagePrefix") then
            api.Call(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
        end
    end

    --- Trial accounts can't send messages to other addons. The game may also call an expired account a trial.
    function messages.IsTrial()
        return api.QueryBool(IsTrialAccount) == true or api.QueryBool(IsVeteranTrialAccount) == true
    end

    --- Why nothing can be sent right now, or nil.
    function messages.BlockReason()
        if not api.Has(C_ChatInfo, "SendAddonMessage") or not clock.HasTimers() then
            return L("this game version does not support it")
        end
        if api.QueryBool(IsInInstance) then
            return L("you are in an instance")
        end
        if api.QueryBool(C_ChatInfo.InChatMessagingLockdown) then
            return L("the game limits addon messages right now")
        end
        if messages.IsTrial() then
            return L("trial accounts can't send messages to other addons")
        end
        return environment.PauseReason()
    end

    local function Receiver(item) return item.target and log.Name(item.target) or "the guild" end

    local function Numbers(kind, fields)
        if not NUMBERS_LOGGED[kind] then return "" end
        local list = {}
        for i, field in ipairs(fields) do list[i] = (field == "=" or field:find("^[%d:%-]*$") or ns.Version.Read(field)) and field or "<text>" end
        return " [" .. table.concat(list, " ") .. "]"
    end

    -- Hands one message to the game. Returns a text from RESULTS.
    local function Send(item)
        local ok, result = api.Call(C_ChatInfo.SendAddonMessage, PREFIX, item.text, item.channel, item.target)
        local status = "error"
        if ok and api.IsReadable(result) then
            status = result == true and "sent" or RESULTS[result] or status
        end
        stats.lastResult = status
        if status == "sent" then stats.sent = stats.sent + 1 end
        return status
    end

    local function Finish(item, status)
        if item.onResult then item.onResult(status) end
    end

    local function Pump()
        timer = nil
        local now = clock.Now()
        tokens = math.min(BURST, tokens + math.max(0, now - (refilledAt or now)) * PER_SECOND)
        refilledAt = now
        local wait = 1
        if messages.Waiting() > 0 and messages.BlockReason() then
            local dropped = { urgent, queue }
            log.Trace("%d waiting messages dropped: %s", #urgent + #queue, log.Text(messages.BlockReason()))
            urgent, queue = {}, {}
            for _, list in ipairs(dropped) do
                for _, item in ipairs(list) do Finish(item, "paused") end
            end
        end
        while messages.Waiting() > 0 and tokens >= 1 do
            local list = #urgent > 0 and urgent or queue
            local item = table.remove(list, 1)
            tokens = tokens - 1
            local status = Send(item)
            item.attempts = (item.attempts or 0) + 1
            if status == "throttled" and item.attempts < MAX_ATTEMPTS then
                table.insert(list, 1, item)
                tokens, wait = 0, RETRY_SECONDS
            else
                if status == "sent" then
                    log.Detail("sent %s to %s", item.kind, Receiver(item))
                else
                    log.Trace("message %s to %s not sent: %s (attempt %d)", item.kind, Receiver(item), status, item.attempts)
                end
                Finish(item, status)
            end
        end
        if messages.Waiting() > 0 then
            timer = clock.After(wait, Pump)
        end
    end

    -- Puts a new message in the place of the waiting one it replaces.
    local function Replace(item)
        for i, waiting in ipairs(queue) do
            if waiting.kind == item.kind and waiting.channel == item.channel and waiting.target == item.target then
                queue[i] = item
                return true
            end
        end
        return false
    end

    local function Enqueue(item)
        local reason = messages.BlockReason()
        log.State("messages", "messages to other players: %s", reason and "blocked, " .. log.Text(reason) or "possible")
        if not item.text or reason then
            if not item.text then log.Trace("message to %s is too long or has unusable fields: not sent", Receiver(item)) end
            return false
        end
        item.kind = item.text:match("^%d+\t(%u+)")
        local isUrgent = URGENT[item.kind] == true
        if REPLACED[item.kind] and Replace(item) then return true end
        if messages.Waiting() >= MAX_WAITING - (isUrgent and 0 or KEPT_FREE) then
            stats.refused = stats.refused + 1
            log.Trace("message %s to %s refused: %d messages are waiting", item.kind, Receiver(item), messages.Waiting())
            return false
        end
        table.insert(isUrgent and urgent or queue, item)
        if not timer then Pump() end
        return true
    end

    --- target: "First Surname". onResult(status) is optional. Returns false when the message was not accepted.
    function messages.Whisper(target, text, onResult)
        return target ~= nil and target ~= "" and Enqueue({ channel = "WHISPER", target = target, text = text, onResult = onResult })
    end

    function messages.Guild(text, onResult)
        return Enqueue({ channel = "GUILD", text = text, onResult = onResult })
    end

    --- Skips the queue. Only for measuring how much the game accepts (/ghyper net burst).
    function messages.WhisperNow(target, text)
        return messages.BlockReason() or Send({ channel = "WHISPER", target = target, text = text })
    end

    function messages.Waiting() return #urgent + #queue end
    function messages.Stats() return stats end

    --- fn(fields, sender, channel) for one kind of message. sender is the name the game attached.
    function messages.Handle(kind, fn)
        handlers[kind] = fn
    end

    --- fn(name) tells whether the user has something to do with a player: same guild, same pact, or met nearby.
    function messages.AddAcquaintance(fn) acquaintances[#acquaintances + 1] = fn end

    --- Whether one of these functions knows the player.
    function messages.IsAcquainted(name)
        for _, fn in ipairs(acquaintances) do
            if fn(name) then return true end
        end
        return false
    end

    local function WithinLimit(sender, channel)
        local now = clock.Now()
        if now - receivedSince >= 60 then
            received, receivedSince, fromStrangers = {}, now, 0
        end
        received[sender] = (received[sender] or 0) + 1
        if received[sender] > MAX_PER_SENDER then return false end
        if channel == "GUILD" or messages.IsAcquainted(sender) then return true end
        fromStrangers = fromStrangers + 1
        return fromStrangers <= MAX_FROM_STRANGERS
    end

    --- CHAT_MSG_ADDON
    function messages.OnMessage(rawPrefix, rawText, rawChannel, rawSender)
        if api.ToString(rawPrefix) ~= PREFIX then
            return
        end
        local text, sender = api.ToString(rawText), identity.Clean(rawSender)
        if not text or sender == "" then
            stats.unreadable = stats.unreadable + 1
            log.State("unreadable", "received a message, but the game hides its %s", text and "sender" or "text")
            return
        end
        stats.received = stats.received + 1
        local kind, fields = ns.WireFormat.Decode(text)
        local channel = api.ToString(rawChannel)
        local reason = not kind and "not understood, maybe another version" or not handlers[kind] and "unknown kind, maybe a newer version"
            or not WithinLimit(sender, channel) and "too many messages" or nil
        if reason then
            stats.rejected = stats.rejected + 1
            log.Trace("received %s from %s: ignored, %s", kind and kind:sub(1, 12) or "?", log.Name(sender), reason)
            return
        end
        log.Detail("received %s from %s by %s%s", kind, log.Name(sender), channel, Numbers(kind, fields))
        deps.questions.Heard(sender)
        local ok, err = ns.Try(handlers[kind], fields, sender, channel)
        if not ok then log.ReportError("Message " .. kind, err) end
    end

    return messages
end
