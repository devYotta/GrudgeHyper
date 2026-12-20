-- GrudgeHyper Platform/GuildCalendar.lua
-- Weeks and months of the guild features. They follow server time, so every member changes over together.
local _, ns = ...

local WEEK = 604800
local FALLBACK_RESET = 486000 -- Tuesday 15:00 UTC, as seconds after the start of a week counted from 1970

--- deps: safeApi, clock
function ns.CreateGuildCalendar(deps)
    local api, clock = deps.safeApi, deps.clock
    local offset
    local calendar = {}

    -- Seconds between the start of a counted week and the game's weekly reset.
    local function ResetOffset()
        if not offset then
            local ok, start = false, nil
            if api.Has(C_DateAndTime, "GetWeeklyResetStartTime") then
                ok, start = api.Call(C_DateAndTime.GetWeeklyResetStartTime)
            end
            start = ok and api.ToNumber(start) or 0
            if start <= 0 then return FALLBACK_RESET end -- asked again next time
            offset = start % WEEK
        end
        return offset
    end

    function calendar.Now()
        return math.floor(clock.ServerTime())
    end

    function calendar.Week(time)
        return math.floor((time - ResetOffset()) / WEEK)
    end

    function calendar.WeekEnd(time)
        return (calendar.Week(time) + 1) * WEEK + ResetOffset()
    end

    --- "2026-12"
    function calendar.Month(time)
        return clock.Date("!%Y-%m", time)
    end

    --- First second of the month.
    function calendar.MonthStart(time)
        return time - time % 86400 - (tonumber(clock.Date("!%d", time)) - 1) * 86400
    end

    --- "2026-01" -> "2025-12"
    function calendar.MonthBefore(month)
        local year, number = month:match("^(%d+)%-(%d+)$")
        year, number = tonumber(year), tonumber(number) - 1
        if number == 0 then year, number = year - 1, 12 end
        return string.format("%04d-%02d", year, number)
    end

    --- "2025-12" -> "2026-01"
    function calendar.MonthAfter(month)
        local year, number = month:match("^(%d+)%-(%d+)$")
        year, number = tonumber(year), tonumber(number) + 1
        if number == 13 then year, number = year + 1, 1 end
        return string.format("%04d-%02d", year, number)
    end

    local function MonthNumber(time)
        return tonumber(clock.Date("!%Y", time)) * 12 + tonumber(clock.Date("!%m", time))
    end

    --- Whether a time is in the current month or at most `months` before it.
    function calendar.IsKept(time, months)
        local age = MonthNumber(calendar.Now()) - MonthNumber(time)
        return age >= 0 and age <= months
    end

    return calendar
end
