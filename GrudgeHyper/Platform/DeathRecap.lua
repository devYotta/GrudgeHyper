-- GrudgeHyper Platform/DeathRecap.lua
-- Gateway to C_DeathRecap. Converts raw recap events into plain tables.
local _, ns = ...

local MAX_OLDER_IDS = 60 -- how many recaps back a death is searched
local PLAYER_FLAG = 0x400 -- "controlled as a player character" in combat log unit flags

--- deps: safeApi, identity, units
function ns.CreateDeathRecap(deps)
    local api, identity, units = deps.safeApi, deps.identity, deps.units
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

    -- { class, faction } when the event itself shows that its source is a player, else nil. Neither field is
    -- documented, so both are optional.
    local function PlayerInfo(ev)
        if units.IsPlayerGUID(ev.sourceGUID) then
            local class, faction = units.MetadataFromGUID(ev.sourceGUID)
            return { class = class, faction = faction }
        end
        local flags = api.ToNumber(ev.sourceFlags)
        if flags and math.floor(flags / PLAYER_FLAG) % 2 == 1 then
            return {}
        end
        return nil
    end

    --- Returns the named events, newest first, as { sourceName, spellName, amount, event, killingBlow,
    --- overkill, secondsBefore }, plus a
    --- summary for diagnostics and the sources that are players (name -> { class, faction }). Each field is read on its own, so one secret field (an amount, for
    --- example) never loses the rest of the event.
    local function ReadRecap(recapId)
        local raw = RawEvents(recapId)
        local events, sources, identified, diedAt = {}, {}, 0, nil
        for index, ev in ipairs(raw or {}) do
            if api.IsReadable(ev) and type(ev) == "table" then
                local timestamp = api.ToNumber(ev.timestamp)
                if index == 1 then diedAt = timestamp end -- the client lists the killing blow first
                local overkill = api.ToNumber(ev.overkill)
                local source = identity.Clean(api.FirstReadable(ev.sourceName, ev.casterName, ev.source))
                if source ~= "" then
                    if not sources[source] then
                        sources[source] = PlayerInfo(ev)
                        if sources[source] then identified = identified + 1 end
                    end
                    local spell = identity.Clean(ev.spellName)
                    events[#events + 1] = {
                        sourceName = source,
                        spellName = spell ~= "" and spell or "Attack",
                        amount = api.ToNumber(api.FirstReadable(ev.amount, ev.damage)),
                        event = api.ToString(ev.event) or "DAMAGE",
                        killingBlow = index == 1 or nil,
                        overkill = overkill and overkill > 0 and overkill or nil,
                        secondsBefore = diedAt and timestamp
                            and math.max(0, ns.Util.Round((diedAt - timestamp) * 10) / 10) or nil,
                    }
                end
            end
        end
        return events, {
            recapId = recapId, tableReturned = raw ~= nil,
            rawEvents = raw and #raw or 0, namedEvents = #events,
            identified = identified,
        }, sources
    end

    function recap.Read()
        return ReadRecap(LatestId())
    end

    -- IDs start over with each game session, so an ID alone proves nothing: the hits have to be the same.
    local function Matches(recapId, stored)
        if api.QueryBool(C_DeathRecap.HasRecapEvents, recapId) == false then
            return false
        end
        local events = ReadRecap(recapId)
        if #events == 0 or #events ~= #stored then
            return false
        end
        for i, event in ipairs(events) do
            local other = stored[i]
            if type(other) ~= "table" or event.sourceName ~= other.sourceName or event.spellName ~= other.spellName
                or event.amount ~= other.amount then
                return false
            end
        end
        return true
    end

    -- The number in the chat link of the latest recap.
    local function LinkedId()
        if not api.Has(C_DeathRecap, "GetRecapLink") then
            return nil
        end
        local ok, link = api.Call(C_DeathRecap.GetRecapLink)
        return tonumber((ok and api.ToString(link) or ""):match("death:(%d+)"))
    end

    --- Whether the client still has the recap of a stored death, and its ID (nil: the latest one).
    function recap.Find(death)
        local stored = type(death) == "table" and type(death.recapEvents) == "table" and death.recapEvents or {}
        if #stored == 0 or not api.Has(C_DeathRecap, "GetRecapEvents") then
            return false
        end
        if death.recapId and Matches(death.recapId, stored) then
            return true, death.recapId
        end
        local newest = LatestId() or LinkedId()
        for id = newest or MAX_OLDER_IDS, math.max(1, (newest or 0) - MAX_OLDER_IDS), -1 do
            if Matches(id, stored) then return true, id end
        end
        return Matches(nil, stored), nil
    end

    --- Opens the client's recap window for a stored death. False when it has no recap of it (any more).
    function recap.Open(death)
        local found, id = recap.Find(death)
        return found and type(OpenDeathRecapUI) == "function" and (pcall(OpenDeathRecapUI, id))
    end

    return recap
end
