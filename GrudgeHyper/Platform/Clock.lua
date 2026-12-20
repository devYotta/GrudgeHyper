-- GrudgeHyper Platform/Clock.lua
-- Time and timers behind one injectable object.
local _, ns = ...

function ns.CreateClock()
    local clock = {}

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
                fn()
            end
        end)
        return { Cancel = function() cancelled = true end }
    end

    function clock.Every(seconds, fn)
        if type(C_Timer) ~= "table" or type(C_Timer.NewTicker) ~= "function" then
            return nil
        end
        return C_Timer.NewTicker(seconds, fn)
    end

    return clock
end
