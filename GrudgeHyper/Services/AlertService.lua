-- GrudgeHyper Services/AlertService.lua
-- Local alerts (own chat frame and a short sound) when the user selects or hovers a grudged player.
-- Each player alerts at most once per cooldown. Nothing is sent to other players.
local _, ns = ...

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
            return nil
        end
        lastAlertAt[unit][canonical] = now
        return entry, canonical
    end

    local function Announce(entry, canonical, title)
        local tally = players.Tally(canonical)
        local note = (entry.note and entry.note ~= "") and (" — \"" .. entry.note .. "\"") or ""
        log.Print(string.format("|cffff6655Warning: This player is on your Grudge List:|r %s%s (%dK / %dD)%s",
            identity.Display(identity.DisplayKey(entry), entry.name, entry.realm), title, tally.kills, tally.deaths, note))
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

    local function ResetCooldowns()
        lastAlertAt = { target = {}, mouseover = {} }
    end

    bus.Subscribe(ns.Events.TARGET_CHANGED, alerts.OnTargetChanged)
    bus.Subscribe(ns.Events.MOUSEOVER_SETTLED, alerts.OnMouseoverSettled)
    bus.SubscribeMany({ ns.Events.RULESET_CHANGED, ns.Events.DATA_RESET }, ResetCooldowns)
    bus.Subscribe(ns.Events.RANK_REACHED, function()
        if settings.Get("vhRankSound") then sounds.Play() end
    end)
    bus.Subscribe(ns.Events.SETTING_CHANGED, function(key, value)
        if key == "playTargetSound" and not value then sounds.Stop() end
    end)

    return alerts
end
