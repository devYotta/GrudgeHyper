-- GrudgeHyper Platform/Clock.lua
-- Time and timers behind one injectable object.
local _, ns = ...

function ns.CreateClock()
    local clock = {}
    local onError

    -- An error in a timer is reported like every other one.
    local function Run(fn)
        local ok, err = ns.Try(fn)
        if not ok then
            if not onError then error(err, 0) end
            onError(err)
        end
    end

    --- fn(err) gets the errors of all timers.
    function clock.OnError(fn) onError = fn end

    function clock.Now()
        return time()
    end

    --- The server's time as a timestamp, the same for every player.
    function clock.ServerTime()
        return type(GetServerTime) == "function" and GetServerTime() or time()
    end

    function clock.Date(format, timestamp)
        return date(format, timestamp)
    end

    function clock.TimeOf(parts)
        return time(parts)
    end

    function clock.DayKey(timestamp)
        return date("%Y-%m-%d", timestamp or time())
    end

    function clock.HasTimers()
        return type(C_Timer) == "table" and type(C_Timer.After) == "function"
    end

    --- One-shot timer. Returns a handle with Cancel(), or nil when the client has no timers.
    --- C_Timer.After itself returns nothing, so its result must never be kept as a "handle".
    function clock.After(delay, fn)
        if not clock.HasTimers() then
            return nil
        end
        local cancelled = false
        C_Timer.After(delay, function()
            if not cancelled then
                Run(fn)
            end
        end)
        return { Cancel = function() cancelled = true end }
    end

    function clock.Every(seconds, fn)
        if type(C_Timer) ~= "table" or type(C_Timer.NewTicker) ~= "function" then
            return nil
        end
        return C_Timer.NewTicker(seconds, function() Run(fn) end)
    end

    return clock
end
