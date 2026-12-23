-- GrudgeHyper UI/KillBanner.lua
-- Decides when the kill banner is shown and what it says. It reacts to KILL_RECORDED, after the kill is stored
-- and scored, and a failure here can never affect tracking. Kinds and texts: Domain/KillMoments.lua. Look and
-- motion: UI/KillBannerView.lua.
local _, ns = ...

local MAX_PENDING = 2
local MAX_AGE_SECONDS = 10 -- older notices are worthless
local SAFETY_SECONDS = 1.5
local VOICE_DELAY = 0.5     -- the hit of the sound fades first, otherwise it covers the word
local SCREENSHOT_DELAY = 1.2 -- the banner is open and the points are counted

--- deps: widgets, notices, players, rivals, wanted, pactTargets, identity, environment, settings, sounds, safeApi, clock, bus, log
function ns.CreateKillBanner(deps)
    local players, rivals, wanted, identity = deps.players, deps.rivals, deps.wanted, deps.identity
    local environment, settings, sounds = deps.environment, deps.settings, deps.sounds
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local view = ns.CreateKillBannerView({ widgets = deps.widgets, notices = deps.notices })
    local killBanner = {}
    local queue, isBusy, isBroken, isEditing = {}, false, false, false
    local token, previewIndex = 0, 0

    -- Playback ---------------------------------------------------------------------------------------

    local PlayNext

    local function Finish()
        isBusy = false
        view.Stop()
        PlayNext()
    end

    -- A picture of a kill from The Hunt or of a pact target. The chat line comes later, so it is not in the picture.
    local function TakeScreenshot()
        clock.After(SCREENSHOT_DELAY, function()
            if not deps.safeApi.Call(Screenshot) then return end
            clock.After(1, function() log.Print("Trophy screenshot saved in the Screenshots folder of your game.") end)
        end)
    end

    -- The text pop-up still acknowledges the kill when the banner cannot be shown.
    local function ShowAsText(moment)
        bus.Publish(ns.Events.TOAST, moment.heading, moment.victim, moment.rgb)
    end

    local function Start(moment)
        if moment.hasScreenshot then TakeScreenshot() end
        if isBroken then
            ShowAsText(moment)
            return
        end
        local ok, duration = pcall(view.Play, moment, Finish)
        if not ok then
            isBroken = true
            log.ReportError("Kill banner", duration)
            pcall(view.Stop)
            ShowAsText(moment)
            return
        end
        isBusy = true
        token = token + 1
        local current = token
        if settings.Get("killBannerSound") then
            sounds.Play("debt_paid")
            if settings.Get("killBannerVoice") then
                clock.After(VOICE_DELAY, function()
                    if token == current then sounds.Speak(ns.Assets["VOICE_" .. moment.id]) end
                end)
            end
        end
        -- The motion stands still while the whole interface is hidden, so the end is also timed.
        clock.After(duration + SAFETY_SECONDS, function()
            if isBusy and token == current then Finish() end
        end)
    end

    PlayNext = function()
        if isEditing then return end
        while #queue > 0 and not isBusy do
            local moment = table.remove(queue, 1)
            if clock.Now() - moment.t <= MAX_AGE_SECONDS then Start(moment) end
        end
        if #queue > 0 then view.Hurry() end
    end

    local function Enqueue(moment)
        queue[#queue + 1] = moment
        while #queue > MAX_PENDING do
            table.remove(queue, 1)
        end
        PlayNext()
    end

    -- Content ----------------------------------------------------------------------------------------

    local function EscapePipes(text)
        return (tostring(text):gsub("|", "||"))
    end

    -- Rank progress from 0 to 1 before and after earning `earned` points.
    local function RankProgress(points, earned)
        local function Progress(value)
            local rank, index, nextRank = ns.VengeanceRules.RankFor(value)
            return nextRank and (value - rank.min) / (nextRank.min - rank.min) or 1, index
        end
        local before, oldIndex = Progress(math.max(0, points - earned))
        local after, index = Progress(points)
        return before, index > oldIndex and 1 or after -- a new rank fills the old bar to its end
    end

    -- count: kills of this player by any of the user's characters. points: Vengeance Points after the kill.
    local function Compose(facts, victim, class, count, points)
        local moment = ns.KillMoments.Describe(facts)
        moment.t = clock.Now()
        moment.victim = (ns.Theme.ClassName(class) and ns.Theme.ClassColor(class) or "|cffff5544") .. EscapePipes(victim) .. "|r"
        if count >= 1 then
            moment.victim = moment.victim .. "  |cffe2ccaa(" .. ns.Util.CountOf(count, "kill") .. ")|r"
        end
        if points and (facts.vp or 0) > 0 then
            moment.points = facts.vp
            moment.from, moment.to = RankProgress(points, facts.vp)
        end
        return moment
    end

    -- nil for an ordinary kill: no grudge, no revenge, no comeback, not on The Hunt and no target of the pact.
    local function FromKill(kill)
        local grudge = players.FindGrudge(identity.Split(kill.victim))
        local event = rivals.KillEvent(kill) or {}
        local hunted, pactTarget = wanted.FindOpen(kill.victim), deps.pactTargets.FindOpen(kill.victim)
        if not (grudge or event.revenge or event.comeback or hunted or pactTarget) then
            return nil
        end
        local victim = grudge and identity.Display(identity.DisplayKey(grudge), grudge.name, grudge.realm) or kill.victim
        local count = players.Tally(victim).kills
        local note = grudge and grudge.note or ""
        local moment = Compose({
            revenge = event.revenge, settled = event.settled, streak = event.streak, comeback = event.comeback,
            kills = math.max(count, event.kills or 0), deaths = event.deaths, levelGap = kill.levelGap, vp = event.vp,
            note = EscapePipes((note:gsub("[%c]", " "))),
            huntedBy = hunted and EscapePipes(hunted.by), isOwnHunt = hunted and wanted.IsOwn(hunted),
            pactBy = pactTarget and EscapePipes(pactTarget.by), isOwnPact = pactTarget and deps.pactTargets.IsOwn(pactTarget),
        }, victim, kill.class, count, rivals.Points())
        moment.hasScreenshot = (hunted or pactTarget) and settings.Get("killScreenshot")
        return moment
    end

    function killBanner.OnKill(kill)
        if environment.IsPaused() then return end
        local moment = FromKill(kill)
        if not moment then return end
        if settings.Get("killBannerEnabled") then
            Enqueue(moment)
        elseif moment.hasScreenshot then
            TakeScreenshot()
        end
    end

    --- Config button or /ghyper banner: shows another kind each time, at once. Ignores the enable setting.
    function killBanner.Preview(number)
        local kinds = ns.KillMoments.KINDS
        previewIndex = type(number) == "number" and kinds[number] and number or previewIndex % #kinds + 1
        local sample = kinds[#kinds + 1 - previewIndex].sample -- the most common kind first
        queue, isBusy = {}, false
        Enqueue(Compose(sample, "Some Ganker", "ROGUE", sample.kills, 120))
    end

    --- /ghyper screenshot: the banner of a kill from The Hunt, with the picture. Ignores the settings.
    function killBanner.TestScreenshot()
        for _, kind in ipairs(ns.KillMoments.KINDS) do
            if kind.id == "HUNT" then
                local moment = Compose(kind.sample, "Some Ganker", "ROGUE", kind.sample.kills, 120)
                moment.hasScreenshot = true
                queue, isBusy = {}, false
                Enqueue(moment)
            end
        end
    end

    deps.notices.AddSpot({
        id = "banner", label = "Kill Banner", sound = "banner", Frame = view.Frame, Arrange = view.Arrange,
        SetEditing = function(value)
            isEditing, isBusy = value, false
            if value then
                local sample = ns.KillMoments.KINDS[#ns.KillMoments.KINDS].sample
                view.ShowStill(Compose(sample, "Some Ganker", "ROGUE", sample.kills, 120))
            else
                Finish()
            end
        end,
    })

    -- Below VengeanceService (100), which decides whether this kill settled a Blood Debt, and above WantedService and
    -- PactTargetService (0), which take the player off their lists.
    bus.Subscribe(ns.Events.KILL_RECORDED, killBanner.OnKill, 50)

    return killBanner
end
