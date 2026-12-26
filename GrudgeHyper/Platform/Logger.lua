-- GrudgeHyper Platform/Logger.lua
-- Local chat output, the event log behind "/ghyper log" and the Log Recorder, and error collection.
-- Nothing here is ever sent to another player.
-- Log lines are English in every language. Names of players in them are marked, so a copied log can hide them
-- (Domain/NameMask.lua).
local _, ns = ...

local L = ns.L
local MAX_LINES = 300
local MAX_NAMES = 500
local UNKNOWN_TEXT = "<text>"

--- deps: safeApi, clock, identity
function ns.CreateLogger(deps)
    local api, clock, identity = deps.safeApi, deps.clock, deps.identity
    local lines, live, lastError = {}, false, nil -- lines: { at, text, count }
    local names, nameCount = {}, 0                -- canonical names that were in the log
    local plain = {}                              -- words of the game that tell nothing about a player
    local states = {}
    local listener
    local logger = {}

    local function Write(message)
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cffe8c574[" .. ns.DISPLAY_NAME .. "]|r " .. tostring(message))
        end
    end

    -- isShown: the user already sees it in the chat.
    local function Add(text, isShown)
        local last = lines[#lines]
        if last and last.text == text then
            last.at, last.count = clock.ServerTime(), last.count + 1
        else
            lines[#lines + 1] = { at = clock.ServerTime(), text = text, count = 1 }
            if #lines > MAX_LINES then table.remove(lines, 1) end
        end
        if listener then listener(text) end
        if live and not isShown then Write("|cff88ccff[trace]|r " .. ns.NameMask.Unmark(text)) end
    end

    local function Fill(fmt, ...)
        local count = select("#", ...)
        local args = { ... }
        for i = 1, count do
            args[i] = api.Describe(args[i])
        end
        local ok, message = pcall(string.format, fmt, unpack(args, 1, count))
        return ok and message or tostring(fmt)
    end

    -- Marking ----------------------------------------------------------------------------------------

    --- Marks a player's name for a log line. Anything unreadable stays readable as "<secret>" or "nil".
    function logger.Name(name)
        local text = api.ToString(name)
        if not text then return api.Describe(name) end
        local key = identity.Canonical(text)
        if key == "" then return "none" end
        if not names[key] then
            if nameCount >= MAX_NAMES then names, nameCount = {}, 0 end
            names[key], nameCount = true, nameCount + 1
        end
        return ns.NameMask.Mark(text)
    end

    --- Allows a word of the game in shown texts, like the name of a zone.
    function logger.Allow(word) plain[word] = true end

    -- A part of a shown text that is not one of the addon's own: a player's name, or something the user should not
    -- have to share, like a note.
    local function DescribePart(part)
        if plain[part] or part:find("^ghyper") then return part end -- a command of the addon
        return names[identity.Canonical(part)] and ns.NameMask.Mark(part) or UNKNOWN_TEXT
    end

    --- What a text on the screen says in English, without names and notes. nil stays "nil".
    function logger.Text(shown)
        local text = api.ToString(shown)
        return text and L.InEnglish(text, DescribePart) or api.Describe(shown)
    end

    -- Writing ----------------------------------------------------------------------------------------

    --- To the user's own chat frame, without a line in the log.
    logger.Show = Write

    --- To the user's own chat frame.
    function logger.Print(message)
        Write(message)
        local text = logger.Text(message)
        if text ~= UNKNOWN_TEXT then Add("chat: " .. text, true) end
    end

    function logger.Printf(fmt, ...)
        logger.Print(string.format(fmt, ...))
    end

    --- Always recorded, for this session only; printed as well while live trace is on. Say why something did not happen.
    function logger.Trace(fmt, ...)
        Add(Fill(fmt, ...))
    end

    --- For what happens often. Only recorded while somebody listens.
    function logger.Detail(fmt, ...)
        if listener or live then Add(Fill(fmt, ...)) end
    end

    --- For what is checked again and again: only recorded when it differs from the last time. key: what it is about.
    --- Without fmt, the next line about it is recorded in any case.
    function logger.State(key, fmt, ...)
        if not fmt then
            states[key] = nil
            return
        end
        local text = Fill(fmt, ...)
        if states[key] == text then return end
        states[key] = text
        Add(text)
    end

    --- fn(text) gets every new line, also the details. nil ends it.
    function logger.Listen(fn) listener = fn end

    -- Reading ----------------------------------------------------------------------------------------

    --- A line with its time. isShared: the time of the server's clock, which is the same for every player.
    function logger.Stamp(at, text, count, isShared)
        return clock.Date(isShared and "!%H:%M:%S" or "%H:%M:%S", at) .. "  " .. text .. (count > 1 and " (x" .. count .. ")" or "")
    end

    --- For the user's own chat.
    function logger.Lines()
        local list = {}
        for i, line in ipairs(lines) do list[i] = logger.Stamp(line.at, ns.NameMask.Unmark(line.text), line.count) end
        return list
    end

    --- For copying. Names are still marked.
    function logger.Recent()
        local list = {}
        for i, line in ipairs(lines) do list[i] = logger.Stamp(line.at, line.text, line.count, true) end
        return list
    end

    function logger.IsLive() return live end
    function logger.SetLive(enabled) live = enabled and true or false end

    -- Errors -----------------------------------------------------------------------------------------

    --- Records a contained failure and hands it to the client's error handler, so error-catching
    --- addons see it while the rest of the pipeline keeps running.
    function logger.ReportError(source, err)
        lastError = tostring(source) .. ": " .. api.Describe(err)
        logger.Trace("ERROR %s", lastError)
        local place = ns.TakeErrorPlace()
        if place then Add("  at " .. place:gsub("%s*\n%s*", " < ")) end
        if type(geterrorhandler) == "function" then
            local ok, handler = pcall(geterrorhandler)
            if ok and type(handler) == "function" then
                pcall(handler, ns.DISPLAY_NAME .. " " .. lastError)
            end
        end
    end

    function logger.LastError() return lastError end

    clock.OnError(function(err) logger.ReportError("Timer", err) end)

    return logger
end
