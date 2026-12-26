-- GrudgeHyper Platform/SafeApi.lua
-- The secret-value gate. On the 12.x engine a value returned by the client can be "secret": testing
-- it for truth, comparing it, measuring it or using it as a table key raises an error. Every value
-- that comes from the client goes through IsReadable (or a helper built on it) BEFORE any such use.
local _, ns = ...

-- The client's xpcall passes values on, plain Lua's does not.
local canPassValues = select(2, xpcall(function(value) return value end, function() end, true)) == true
local errorPlace

local function RememberPlace(err)
    errorPlace = type(debugstack) == "function" and debugstack(2, 4, 0) or nil
    return err
end

--- Like pcall. Use it where an error is reported afterwards: the log then also tells which functions led to it.
function ns.Try(fn, ...)
    if not canPassValues then return pcall(fn, ...) end
    return xpcall(fn, RememberPlace, ...)
end

--- The functions that led to the last error of ns.Try, once.
function ns.TakeErrorPlace()
    local place = errorPlace
    errorPlace = nil
    return place
end

function ns.CreateSafeApi()
    local api = {}

    --- False for nil, secret and inaccessible values. The secrecy check comes first because even
    --- `value == nil` is a comparison. If the client's own check fails, the value is not trusted.
    function api.IsReadable(value)
        if type(issecretvalue) == "function" then
            local ok, secret = pcall(issecretvalue, value)
            if not ok or secret then
                return false
            end
        end
        if value == nil then
            return false
        end
        if type(canaccessvalue) == "function" then
            local ok, readable = pcall(canaccessvalue, value)
            if not ok or not readable then
                return false
            end
        end
        if type(value) == "table" and type(canaccesstable) == "function" then
            local ok, readable = pcall(canaccesstable, value)
            if not ok or not readable then
                return false
            end
        end
        return true
    end

    --- True for a value that exists but may not be read. Unlike `not IsReadable`, false for nil.
    function api.IsSecret(value)
        if api.IsReadable(value) then
            return false
        end
        return api.Describe(value) == "<secret>"
    end

    --- Readable string (numbers are converted), or nil.
    function api.ToString(value)
        if not api.IsReadable(value) then
            return nil
        end
        if type(value) ~= "string" and type(value) ~= "number" then
            return nil
        end
        return tostring(value)
    end

    function api.ToNumber(value)
        if not api.IsReadable(value) then
            return nil
        end
        return tonumber(value)
    end

    --- pcall wrapper that tolerates functions this client does not provide.
    function api.Call(fn, ...)
        if type(fn) ~= "function" then
            return false
        end
        return pcall(fn, ...)
    end

    --- true / false, or nil when the query is unavailable, fails or returns something unreadable.
    function api.QueryBool(fn, ...)
        local ok, value = api.Call(fn, ...)
        if ok and api.IsReadable(value) and type(value) == "boolean" then
            return value
        end
        return nil
    end

    --- First readable argument. Use this instead of `a or b`: `or` tests `a` for truth, which is
    --- itself an error when `a` is secret.
    function api.FirstReadable(...)
        for i = 1, select("#", ...) do
            local value = (select(i, ...))
            if api.IsReadable(value) then
                return value
            end
        end
        return nil
    end

    --- Text for diagnostics. Never formats a secret value.
    function api.Describe(value)
        if api.IsReadable(value) then
            return tostring(value)
        end
        if type(issecretvalue) == "function" then
            local ok, secret = pcall(issecretvalue, value)
            if not ok or secret then return "<secret>" end
        end
        return value == nil and "nil" or "<secret>"
    end

    --- Feature detection: does this API namespace provide the function?
    function api.Has(namespace, name)
        return type(namespace) == "table" and type(namespace[name]) == "function"
    end

    return api
end
