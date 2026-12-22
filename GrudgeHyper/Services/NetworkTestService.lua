-- GrudgeHyper Services/NetworkTestService.lua
-- /ghyper net: shows whether addon messages arrive, and how the game writes the names of the players involved.
local _, ns = ...

local WireFormat = ns.WireFormat
local BURST_SIZE = 20
local BURST_PAUSE_SECONDS = 60
local GUILD_ANSWER_DELAY = 3 -- members answer at a random moment, so a large guild does not answer all at once

--- deps: messages, units, identity, safeApi, settings, clock, log
function ns.CreateNetworkTestService(deps)
    local messages, units, identity, api = deps.messages, deps.units, deps.identity, deps.safeApi
    local settings, clock, log = deps.settings, deps.clock, deps.log
    local token, lastBurstAt, answeredAt = 0, nil, {}
    local burst = {} -- sender -> messages counted during a speed test
    local partners = {} -- players who answered this session
    local test = {}

    local function IsSharing()
        return settings.Get("shareProfile") == true
    end

    -- The name exactly as the guild list writes it, or nil.
    local function RosterName(canonical)
        local ok, count = api.Call(GetNumGuildMembers)
        for i = 1, ok and api.ToNumber(count) or 0 do
            local okInfo, rawName = api.Call(GetGuildRosterInfo, i)
            local name = okInfo and api.ToString(rawName) or nil
            if name and identity.Canonical(name) == canonical then
                return name
            end
        end
        return nil
    end

    local function Quote(text) return text and "\"" .. text .. "\"" or "not found" end

    local function PrintOwnName()
        local ok, name, surname = api.Call(UnitNameUnmodified or UnitName, "player")
        log.Printf("Your name: first %s, surname %s, guild list %s.", Quote(ok and api.ToString(name) or nil),
            Quote(ok and api.ToString(surname) or nil), Quote(RosterName(identity.Canonical(units.OwnFullName()))))
    end

    local function PrintGroup()
        for i = 1, 4 do
            local unit = "party" .. i
            if units.Exists(unit) then
                local name, isTogether = units.FullName(unit) or unit, units.IsInSameWorld(unit)
                log.Printf("%s: %s.", name, isTogether == nil and "the game does not say whether you share a world"
                    or isTogether and "in the same world as you" or "in another copy of the world")
            end
        end
    end

    local function FriendlyTarget()
        return units.IsPlayer("target") and units.IsOwnFaction("target") and not units.IsSelf("target")
            and units.FullName("target") or nil
    end

    local function ReportFailure(what)
        return function(status)
            if status ~= "sent" then log.Printf("%s: %s.", what, status) end
        end
    end

    --- /ghyper net
    function test.Run()
        PrintOwnName()
        PrintGroup()
        local stats = messages.Stats()
        log.Printf("Messages this session: %d sent, %d received, %d unreadable, %d ignored. Last result: %s.",
            stats.sent, stats.received, stats.unreadable, stats.rejected, stats.lastResult)
        local reason = messages.BlockReason()
        if reason or not IsSharing() then
            log.Printf("Nothing can be sent: %s.", reason or "sharing is turned off in Settings")
            return
        end
        token = token + 1
        local target, guild = FriendlyTarget(), units.Guild("player")
        if target then
            messages.Whisper(target, WireFormat.Encode("PING", token), ReportFailure("Whisper to " .. target))
        end
        if guild then
            messages.Guild(WireFormat.Encode("PING", token), ReportFailure("Message to your guild"))
        end
        if target or guild then
            log.Print("Asking " .. (target or "your guild") .. (target and guild and " and your guild" or "")
                .. ". Answers appear here within a few seconds.")
        else
            log.Print("Target a player of your faction who has GrudgeHyper, or join a guild, then try again.")
        end
    end

    messages.Handle("PING", function(fields, sender, channel)
        local number, now = WireFormat.ReadNumber(fields[1], 99999), clock.Now()
        local isOwn = identity.Canonical(sender) == identity.Canonical(units.OwnFullName())
        local isGuild = channel == "GUILD"
        local key = sender .. (isGuild and "+" or "") -- a whisper and a guild message are answered separately
        if not number or not IsSharing() or isOwn or now - (answeredAt[key] or 0) < 2 then
            return
        end
        answeredAt[key] = now
        local answer = WireFormat.Encode("PONG", number, isGuild and "guild" or "whisper", sender,
            isGuild and RosterName(identity.Canonical(sender)) or "", units.InCombat() and 1 or 0)
        clock.After(isGuild and math.random() * GUILD_ANSWER_DELAY or 0, function() messages.Whisper(sender, answer) end)
    end)

    messages.Handle("PONG", function(fields, sender, channel)
        if channel ~= "WHISPER" or WireFormat.ReadNumber(fields[1], 99999) ~= token or token == 0 then
            return
        end
        partners[identity.Canonical(sender)] = sender
        local byGuild = fields[2] == "guild"
        local text = string.format("\"%s\" got your %s and sees you as \"%s\".", sender,
            byGuild and "guild message" or "whisper", fields[3] or "?")
        if byGuild then
            text = text .. " In their guild list you are " .. Quote(fields[4] ~= "" and fields[4] or nil) .. "."
        end
        if fields[5] == "1" then text = text .. " They are in combat." end
        log.Print(text)
    end)

    --- /ghyper net burst
    function test.Burst()
        local target, now = FriendlyTarget(), clock.Now()
        local reason = messages.BlockReason()
        if reason then
            log.Printf("Nothing can be sent: %s.", reason)
        elseif not target or not partners[identity.Canonical(target)] then
            log.Print("Target a player who answered /ghyper net, then try again.")
        elseif lastBurstAt and now - lastBurstAt < BURST_PAUSE_SECONDS then
            log.Print("Please wait a minute between two speed tests.")
        else
            lastBurstAt = now
            local accepted, lastStatus = 0, "sent"
            for i = 1, BURST_SIZE do
                local status = messages.WhisperNow(target, WireFormat.Encode("BURST", i))
                if status == "sent" then accepted = accepted + 1 else lastStatus = status end
            end
            log.Printf("Speed test: the game accepted %d of %d messages at once%s.", accepted, BURST_SIZE,
                lastStatus ~= "sent" and " (then: " .. lastStatus .. ")" or "")
            clock.After(5, function() messages.Whisper(target, WireFormat.Encode("BURSTEND")) end)
        end
    end

    -- A guildmate who is not online, or else a name that nobody has.
    local function OfflineName()
        local ok, count = api.Call(GetNumGuildMembers)
        for i = 1, ok and api.ToNumber(count) or 0 do
            local okInfo, rawName, _, _, _, _, _, _, _, isOnline = api.Call(GetGuildRosterInfo, i)
            local name = okInfo and api.ToString(rawName) or nil
            if name and api.IsReadable(isOnline) and isOnline == false then return identity.Spaced(name) end
        end
        return "Nobody Nowhere"
    end

    --- /ghyper net offline: whether the game writes an error into the chat when the receiver is not online.
    function test.Offline()
        local reason = messages.BlockReason()
        if reason then
            log.Printf("Nothing can be sent: %s.", reason)
            return
        end
        local name = OfflineName()
        log.Printf("Sending a hidden message to %s, who isn't online. Watch whether the game writes a line of its own below.", name)
        messages.Whisper(name, WireFormat.Encode("PING", 0), function(status) log.Printf("The game answered: %s.", status) end)
    end

    messages.Handle("BURST", function(_, sender)
        burst[sender] = (burst[sender] or 0) + 1
    end)
    messages.Handle("BURSTEND", function(_, sender)
        if burst[sender] and IsSharing() then
            messages.Whisper(sender, WireFormat.Encode("BURSTCOUNT", burst[sender]))
        end
        burst[sender] = nil
    end)
    messages.Handle("BURSTCOUNT", function(fields, sender)
        local count = WireFormat.ReadNumber(fields[1], BURST_SIZE)
        if count and lastBurstAt and clock.Now() - lastBurstAt < BURST_PAUSE_SECONDS then
            log.Printf("Speed test: %s received %d messages.", sender, count)
        end
    end)

    return test
end
