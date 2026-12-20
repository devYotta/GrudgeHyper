-- GrudgeHyper Platform/AddonMessages.lua
-- The only file that talks to other copies of the addon. Sending is slow on purpose and stops wherever the game
-- limits addons. Everything received is text from a stranger: it is checked and cleaned before anyone sees it.
local _, ns = ...

local PREFIX = "GrudgeHyper"
local BURST, PER_SECOND = 5, 1       -- well below the game's own limit of 10 at once, then 1 per second
local MAX_WAITING = 40
local MAX_ATTEMPTS, RETRY_SECONDS = 3, 2
local MAX_PER_SENDER = 90            -- accepted from one player per minute

-- Results of SendAddonMessage (Enum.SendAddonMessageResult).
local RESULTS = {
    [0] = "sent", [1] = "invalid prefix", [2] = "invalid message", [3] = "throttled", [4] = "invalid channel type",
    [5] = "not in a group", [6] = "no target", [7] = "invalid channel", [8] = "throttled", [9] = "error",
    [10] = "not in a guild", [11] = "blocked by the game", [12] = "offline",
}

--- deps: safeApi, identity, environment, clock, log
function ns.CreateAddonMessages(deps)
    local api, identity, environment = deps.safeApi, deps.identity, deps.environment
    local clock, log = deps.clock, deps.log
    local queue, handlers = {}, {}
    local tokens, refilledAt, timer = BURST, nil, nil
    local received, receivedSince = {}, 0
    local stats = { sent = 0, received = 0, unreadable = 0, rejected = 0, lastResult = "nothing sent yet" }
    local messages = {}

    --- Must run before anything can be received.
    function messages.Start()
        if api.Has(C_ChatInfo, "RegisterAddonMessagePrefix") then
            api.Call(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
        end
    end

    --- Why nothing can be sent right now, or nil.
    function messages.BlockReason()
        if not api.Has(C_ChatInfo, "SendAddonMessage") or not clock.HasTimers() then
            return "this game version does not support it"
        end
        if api.QueryBool(IsInInstance) then
            return "you are in an instance"
        end
        if api.QueryBool(C_ChatInfo.InChatMessagingLockdown) then
            return "the game limits addon messages right now"
        end
        return environment.PauseReason()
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
        if #queue > 0 and messages.BlockReason() then
            local dropped = queue
            queue = {}
            for _, item in ipairs(dropped) do Finish(item, "paused") end
        end
        while #queue > 0 and tokens >= 1 do
            local item = table.remove(queue, 1)
            tokens = tokens - 1
            local status = Send(item)
            item.attempts = (item.attempts or 0) + 1
            if status == "throttled" and item.attempts < MAX_ATTEMPTS then
                table.insert(queue, 1, item)
                tokens, wait = 0, RETRY_SECONDS
            else
                if status ~= "sent" then log.Trace("addon message not sent: %s", status) end
                Finish(item, status)
            end
        end
        if #queue > 0 then
            timer = clock.After(wait, Pump)
        end
    end

    local function Enqueue(item)
        if not item.text or #queue >= MAX_WAITING or messages.BlockReason() then
            return false
        end
        queue[#queue + 1] = item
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

    function messages.Waiting() return #queue end
    function messages.Stats() return stats end

    --- fn(fields, sender, channel) for one kind of message. sender is the name the game attached.
    function messages.Handle(kind, fn)
        handlers[kind] = fn
    end

    local function WithinLimit(sender)
        local now = clock.Now()
        if now - receivedSince >= 60 then
            received, receivedSince = {}, now
        end
        received[sender] = (received[sender] or 0) + 1
        return received[sender] <= MAX_PER_SENDER
    end

    --- CHAT_MSG_ADDON
    function messages.OnMessage(rawPrefix, rawText, rawChannel, rawSender)
        if api.ToString(rawPrefix) ~= PREFIX then
            return
        end
        local text, sender = api.ToString(rawText), identity.Clean(rawSender)
        if not text or sender == "" then
            stats.unreadable = stats.unreadable + 1
            return
        end
        stats.received = stats.received + 1
        local kind, fields = ns.WireFormat.Decode(text)
        if not kind or not handlers[kind] or not WithinLimit(sender) then
            stats.rejected = stats.rejected + 1
            return
        end
        local ok, err = pcall(handlers[kind], fields, sender, api.ToString(rawChannel))
        if not ok then log.ReportError("Message " .. kind, err) end
    end

    return messages
end
