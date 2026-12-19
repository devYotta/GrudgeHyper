-- GrudgeHyper Platform/DeathRecap.lua
-- Gateway to C_DeathRecap. Converts raw recap events into plain tables.
local _, ns = ...

--- deps: safeApi, identity
function ns.CreateDeathRecap(deps)
    local api, identity = deps.safeApi, deps.identity
    local recap = {}

    -- The documented API takes an OPTIONAL recap ID; the client's default is the latest recap.
    -- GetRecapIDs is undocumented here and only used when a client happens to provide it.
    local function LatestId()
        if not api.Has(C_DeathRecap, "GetRecapIDs") then
            return nil
        end
        local ok, ids = api.Call(C_DeathRecap.GetRecapIDs)
        if ok and api.IsReadable(ids) and type(ids) == "table" and #ids > 0 then
            return api.ToNumber(ids[#ids])
        end
        return nil
    end

    local function RawEvents(recapId)
        if not api.Has(C_DeathRecap, "GetRecapEvents") then
            return nil
        end
        local ok, events = api.Call(C_DeathRecap.GetRecapEvents, recapId)
        if ok and api.IsReadable(events) and type(events) == "table" then
            return events
        end
        return nil
    end

    --- True when the recap has data, or when there is no recap API to wait for.
    function recap.IsReady()
        if type(C_DeathRecap) ~= "table" then
            return true
        end
        local recapId = LatestId()
        local has = api.QueryBool(C_DeathRecap.HasRecapEvents, recapId)
        if has ~= nil then
            return has
        end
        local events = RawEvents(recapId)
        return events ~= nil and #events > 0
    end

    --- Returns the named events in order as { rawSource, sourceName, spellName, amount, event }, plus a
    --- summary for diagnostics. Each field is read on its own, so one secret field (an amount, for
    --- example) never loses the rest of the event.
    function recap.Read()
        local recapId = LatestId()
        local raw = RawEvents(recapId)
        local events = {}
        for _, ev in ipairs(raw or {}) do
            if api.IsReadable(ev) and type(ev) == "table" then
                local source = identity.Clean(api.FirstReadable(ev.sourceName, ev.casterName, ev.source))
                if source ~= "" then
                    local spell = identity.Clean(ev.spellName)
                    events[#events + 1] = {
                        rawSource = source,
                        sourceName = (identity.Split(source)),
                        spellName = spell ~= "" and spell or "Attack",
                        amount = api.ToNumber(api.FirstReadable(ev.amount, ev.damage)),
                        event = api.ToString(ev.event) or "DAMAGE",
                    }
                end
            end
        end
        return events, {
            recapId = recapId, tableReturned = raw ~= nil,
            rawEvents = raw and #raw or 0, namedEvents = #events,
        }
    end

    return recap
end
