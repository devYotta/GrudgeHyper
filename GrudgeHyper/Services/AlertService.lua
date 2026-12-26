-- GrudgeHyper Services/AlertService.lua
-- Local alerts (own chat frame and a short sound) when the user selects, hovers or is killed by a grudged
-- player. Each selected or hovered player alerts at most once per cooldown. Nothing is sent to other players.
local _, ns = ...

local L = ns.L
local SOUND_SETTINGS = { playTargetSound = true, deathSound = true, killBannerSound = true }

--- deps: players, queries, identity, units, settings, sounds, clock, bus, log
function ns.CreateAlertService(deps)
    local players, queries, identity, units = deps.players, deps.queries, deps.identity, deps.units
    local settings, sounds, clock, bus, log = deps.settings, deps.sounds, deps.clock, deps.bus, deps.log
    local lastAlertAt = { target = {}, mouseover = {} }
    local alerts = {}

    -- Grudge entry and display key of the unit when an alert is due; starts its cooldown.
    local function ClaimAlert(unit)
        if not units.IsPlayer(unit) then
            return nil
        end
        local key, name, realm = units.PlayerKey(unit)
        local entry = key and players.FindGrudge(key, name, realm)
        if not entry then
            return nil
        end
        local canonical, now = identity.Canonical(key, name, realm), clock.Now()
        local last = lastAlertAt[unit][canonical]
        if last and now - last < settings.Number("alertCooldownSeconds") then
            log.Detail("no alert for %s: the last one was %d seconds ago", log.Name(canonical), now - last)
            return nil
        end
        lastAlertAt[unit][canonical] = now
        log.Trace("alert for %s (%s): sound=%s, chat=%s", log.Name(canonical), unit, settings.Get("playTargetSound"), settings.Get("announceTargetInChat"))
        return entry, canonical
    end

    local function Announce(entry, canonical, title)
        local tally = players.Tally(canonical)
        local note = (entry.note and entry.note ~= "") and (": \"" .. entry.note .. "\"") or ""
        log.Print(L("|cffff6655Grudge spotted:|r %s%s (%s)%s",
            identity.Display(identity.DisplayKey(entry), entry.name, entry.realm), title,
            ns.Util.Record(tally.kills, tally.deaths), note))
    end

    function alerts.OnTargetChanged()
        local entry, canonical = ClaimAlert("target")
        if not entry then
            return
        end
        if settings.Get("playTargetSound") then
            sounds.Play()
        end
        if settings.Get("announceTargetInChat") then
            local tier = queries.Title(canonical)
            Announce(entry, canonical, string.format(" %s[%s]|r", tier.color, tier.label))
        end
    end

    function alerts.OnMouseoverSettled()
        if not settings.Get("announceMouseoverInChat") then
            return
        end
        local entry, canonical = ClaimAlert("mouseover")
        if entry then
            Announce(entry, canonical, "")
        end
    end

    --- Plays the death sound when the recap names a grudged player among the attackers.
    function alerts.OnDeath(death)
        if not settings.Get("deathSound") then
            return
        end
        for _, player in ipairs(death.players) do
            if player.recapConfirmed and players.FindGrudge(player.displayKey, player.name, player.realm) then
                sounds.Alert("death")
                return
            end
        end
    end

    local function ResetCooldowns()
        lastAlertAt = { target = {}, mouseover = {} }
    end

    bus.Subscribe(ns.Events.TARGET_CHANGED, alerts.OnTargetChanged)
    -- The nearby alert has just told about this player, so targeting them right after it stays quiet.
    bus.Subscribe(ns.Events.ENEMY_NEARBY, function(enemy)
        lastAlertAt.target[enemy.canonical], lastAlertAt.mouseover[enemy.canonical] = clock.Now(), clock.Now()
    end)
    bus.Subscribe(ns.Events.MOUSEOVER_SETTLED, alerts.OnMouseoverSettled)
    bus.Subscribe(ns.Events.DEATH_RECORDED, alerts.OnDeath)
    bus.SubscribeMany({ ns.Events.RULESET_CHANGED, ns.Events.DATA_RESET }, ResetCooldowns)
    bus.Subscribe(ns.Events.SETTING_CHANGED, function(key, value)
        if SOUND_SETTINGS[key] and not value then sounds.Stop() end
    end)

    return alerts
end
