-- GrudgeHyper Services/ProfileService.lua
-- Exchanges profiles with players the user hovers or targets. A question carries the user's own summary, so one
-- exchange informs both sides. With sharing turned off nothing is sent, and nothing is asked.
local _, ns = ...

local L = ns.L
local WireFormat, Profile = ns.WireFormat, ns.Profile
local ASK_AGAIN_SECONDS = 600
local ANSWER_AGAIN_SECONDS = 30
local KEEP_SECONDS = 1800
local MAX_KNOWN = 200
local MAX_STRANGERS = 10 -- answers per minute to players the user doesn't see and has nothing to do with
local MAX_WAITING = 5 -- while this many messages wait, hovering more players asks nothing

--- deps: messages, questions, vengeanceRepo, progress, identity, units, settings, clock, bus, log
function ns.CreateProfileService(deps)
    local messages, repo, progress = deps.messages, deps.vengeanceRepo, deps.progress
    local identity, units, settings = deps.identity, deps.units, deps.settings
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local known, order = {}, {} -- session only: canonical name -> profile, oldest first
    local asked, answered = {}, {}
    local strangers, strangersSince = 0, 0
    local questions = deps.questions
    local profiles = {}

    local function IsSharing()
        return settings.Get("shareProfile") == true
    end

    --- The user's own profile, or nil while the saved data is not open.
    function profiles.Own()
        local state = repo.State()
        if not state then
            return nil
        end
        local profile = Profile.FromState(state, progress.Achievement)
        profile.displayName, profile.isOwn = units.OwnFullName(), true
        return profile
    end

    local function Store(sender, summary)
        local key, name, realm = identity.Split(sender)
        local canonical = string.lower(key)
        local entry = known[canonical]
        local isNew = entry == nil
        if isNew then
            entry = { key = canonical, name = name, realm = realm }
            known[canonical] = entry
            order[#order + 1] = canonical
            if #order > MAX_KNOWN then known[table.remove(order, 1)] = nil end
        end
        entry.displayName = realm ~= "" and name .. " " .. realm or name
        entry.points, entry.unlocked, entry.version = summary.points, summary.unlocked, summary.version
        entry.receivedAt = clock.Now()
        bus.Publish(ns.Events.VERSION_HEARD, sender, summary.version)
        return entry, isNew
    end

    -- Removes old times, so the tables stay small during a long session.
    local function IsDue(times, key, seconds)
        local now = clock.Now()
        if times[key] and now - times[key] < seconds then
            return false
        end
        for other, at in pairs(times) do
            if now - at >= seconds then times[other] = nil end
        end
        times[key] = now
        return true
    end

    -- Profile of a unit, or nil when the player never answered or the answer is old.
    function profiles.For(unit)
        if not units.IsPlayer(unit) then
            return nil
        end
        local key, name, realm = units.PlayerKey(unit)
        local entry = key and identity.FindEntry(known, identity.Canonical(key, name, realm)) or nil
        return entry and clock.Now() - entry.receivedAt <= KEEP_SECONDS and entry or nil
    end

    local function CanAsk(unit)
        return IsSharing() and units.IsPlayer(unit) and units.IsOwnFaction(unit) and not units.IsSelf(unit)
            and not units.InCombat()
    end

    --- Asks a hovered or targeted player. withAchievements: also their achievement list, for the profile window.
    function profiles.Ask(unit, withAchievements)
        if not CanAsk(unit) then
            return false
        end
        local fullName, own = units.FullName(unit), profiles.Own()
        if not fullName or not own or messages.BlockReason() or messages.Waiting() >= MAX_WAITING then
            return false
        end
        if not withAchievements and not questions.MayAsk(fullName) then return false end
        local seconds = withAchievements and ANSWER_AGAIN_SECONDS or ASK_AGAIN_SECONDS
        if not IsDue(asked, fullName:lower() .. (withAchievements and "+" or ""), seconds) then
            return false
        end
        local isSent = messages.Whisper(fullName, WireFormat.Encode("ASK", withAchievements and 1 or 0, Profile.SummaryFields(own)))
        if isSent then questions.Asked(fullName) end
        return isSent
    end

    --- Asks a player by name, also for their achievements.
    function profiles.AskPlayer(fullName)
        local own = profiles.Own()
        if not IsSharing() or units.InCombat() or not own or messages.BlockReason() or messages.Waiting() >= MAX_WAITING
            or not IsDue(asked, fullName:lower() .. "+", ANSWER_AGAIN_SECONDS) then
            return false
        end
        return messages.Whisper(fullName, WireFormat.Encode("ASK", 1, Profile.SummaryFields(own)))
    end

    -- Players the user sees, and those of the guild, pact, group or Kindred, always get an answer. Others may hover over the
    -- user without being seen, so a few of them get one too.
    local function MayAnswer(sender)
        if messages.IsAcquainted(sender) then return true end
        for _, unit in ipairs(units.VisibleFriends()) do
            if units.FullName(unit) == sender then return true end
        end
        local now = clock.Now()
        if now - strangersSince >= 60 then strangers, strangersSince = 0, now end
        strangers = strangers + 1
        return strangers <= MAX_STRANGERS
    end

    messages.Handle("ASK", function(fields, sender, channel)
        local summary = Profile.ReadSummary(fields[2], fields[3], fields[4])
        local own = profiles.Own()
        if channel ~= "WHISPER" or not IsSharing() or not summary or not own or not MayAnswer(sender) then
            return
        end
        local entry, isNew = Store(sender, summary)
        bus.Publish(ns.Events.PROFILE_RECEIVED, entry, isNew)
        local withAchievements = fields[1] == "1"
        if IsDue(answered, sender:lower() .. (withAchievements and "+" or ""), ANSWER_AGAIN_SECONDS) then
            messages.Whisper(sender, WireFormat.Encode("PROFILE", Profile.SummaryFields(own)))
            if withAchievements then
                messages.Whisper(sender, WireFormat.Encode("FEATS", Profile.WriteAchievements(own)))
            end
        end
    end)

    messages.Handle("PROFILE", function(fields, sender, channel)
        local summary = Profile.ReadSummary(fields[1], fields[2], fields[3])
        if channel == "WHISPER" and IsSharing() and summary then
            local entry, isNew = Store(sender, summary)
            bus.Publish(ns.Events.PROFILE_RECEIVED, entry, isNew)
        end
    end)

    messages.Handle("FEATS", function(fields, sender, channel)
        local entry = identity.FindEntry(known, identity.Canonical(sender))
        if channel == "WHISPER" and IsSharing() and entry then
            entry.achievements = Profile.ReadAchievements(fields[1])
            bus.Publish(ns.Events.PROFILE_RECEIVED, entry, false)
        end
    end)

    bus.Subscribe(ns.Events.MOUSEOVER_SETTLED, function()
        if not profiles.For("mouseover") then profiles.Ask("mouseover") end
    end)
    bus.Subscribe(ns.Events.TARGET_CHANGED, function()
        if not profiles.For("target") then profiles.Ask("target") end
    end)

    local function Forget()
        known, order, asked, answered = {}, {}, {}, {}
    end
    bus.Subscribe(ns.Events.DATA_RESET, Forget)
    bus.Subscribe(ns.Events.SETTING_CHANGED, function(setting)
        if setting == "shareProfile" then Forget() end
    end)

    --- Tells the user once what others can see.
    function profiles.ShowNotice()
        if IsSharing() and not settings.Get("profileNoticeShown") and not messages.BlockReason() then
            settings.Set("profileNoticeShown", true)
            log.Print(L("Players with GrudgeHyper can see your rank, Vengeance Points and achievements when they hover over you or inspect you. You can turn this off in Settings."))
        end
    end

    return profiles
end
