-- GrudgeHyper Platform/Logger.lua
-- Local chat output, the in-memory event log behind "/ghyper log", and error collection.
-- Nothing here is ever sent to another player.
local _, ns = ...

local MAX_LOG_LINES = 60

--- deps: safeApi, clock
function ns.CreateLogger(deps)
    local api, clock = deps.safeApi, deps.clock
    local lines, live, lastError = {}, false, nil
    local logger = {}

    function logger.Print(message)
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cffe8c574[" .. ns.DISPLAY_NAME .. "]|r " .. tostring(message))
        end
    end

    function logger.Printf(fmt, ...)
        logger.Print(string.format(fmt, ...))
    end

    --- Always recorded (last 60 lines, session only); printed as well while live trace is on.
    function logger.Trace(fmt, ...)
        local count = select("#", ...)
        local args = { ... }
        for i = 1, count do
            args[i] = api.Describe(args[i])
        end
        local ok, message = pcall(string.format, fmt, unpack(args, 1, count))
        if not ok then
            message = tostring(fmt)
        end
        lines[#lines + 1] = clock.Date("%H:%M:%S") .. " " .. message
        while #lines > MAX_LOG_LINES do
            table.remove(lines, 1)
        end
        if live then
            logger.Print("|cff88ccff[trace]|r " .. message)
        end
    end

    function logger.IsLive() return live end
    function logger.SetLive(enabled) live = enabled and true or false end
    function logger.Lines() return lines end

    --- Records a contained failure and hands it to the client's error handler, so error-catching
    --- addons see it while the rest of the pipeline keeps running.
    function logger.ReportError(source, err)
        lastError = tostring(source) .. ": " .. api.Describe(err)
        logger.Trace("ERROR %s", lastError)
        if type(geterrorhandler) == "function" then
            local ok, handler = pcall(geterrorhandler)
            if ok and type(handler) == "function" then
                pcall(handler, ns.DISPLAY_NAME .. " " .. lastError)
            end
        end
    end

    function logger.LastError() return lastError end

    return logger
end
