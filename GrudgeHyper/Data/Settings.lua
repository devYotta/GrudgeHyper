-- GrudgeHyper Data/Settings.lua
-- User settings with defaults. Publishes SETTING_CHANGED so nobody has to poll.
local _, ns = ...

--- deps: database, bus
function ns.CreateSettings(deps)
    local database, bus = deps.database, deps.bus
    local settings = {}

    function settings.Get(key)
        local db = database.Root()
        local value = db and db.config[key]
        if value == nil then
            return ns.DEFAULTS[key]
        end
        return value
    end

    --- Numeric setting; a malformed saved value falls back to the default.
    function settings.Number(key)
        return tonumber(settings.Get(key)) or ns.DEFAULTS[key]
    end

    function settings.Set(key, value)
        local db = database.Root()
        if not db or db.config[key] == value then
            return
        end
        db.config[key] = value
        bus.Publish(ns.Events.SETTING_CHANGED, key, value)
    end

    function settings.UiAlpha()
        local db = database.Root()
        return db and db.uiAlpha or ns.DEFAULTS.defaultUiAlpha
    end

    --- Returns the clamped value that was stored.
    function settings.SetUiAlpha(alpha)
        local value = ns.Util.Clamp(tonumber(alpha) or ns.DEFAULTS.defaultUiAlpha,
            ns.DEFAULTS.minUiAlpha, ns.DEFAULTS.maxUiAlpha)
        local db = database.Root()
        if db then db.uiAlpha = value end
        return value
    end

    --- Where the user moved an alert: x, y, or nil for its default place.
    function settings.NoticePlace(id)
        local db = database.Root()
        local place = db and type(db.noticePlaces) == "table" and db.noticePlaces[id]
        if type(place) ~= "table" then return nil end
        local x, y = tonumber(place.x), tonumber(place.y)
        if x and y then return x, y end
        return nil
    end

    --- Without x and y the alert goes back to its default place.
    function settings.SetNoticePlace(id, x, y)
        local db = database.Root()
        if not db then return end
        if type(db.noticePlaces) ~= "table" then db.noticePlaces = {} end
        db.noticePlaces[id] = x and { x = x, y = y } or nil
    end

    function settings.MinimapAngle()
        local db = database.Root()
        return db and tonumber(db.minimapAngle) or ns.DEFAULTS.minimapAngle
    end

    function settings.SetMinimapAngle(degrees)
        local db = database.Root()
        if db then db.minimapAngle = degrees end
    end

    return settings
end
