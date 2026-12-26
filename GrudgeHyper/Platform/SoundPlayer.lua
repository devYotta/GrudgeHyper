-- GrudgeHyper Platform/SoundPlayer.lua
-- Plays one short sound at a time. Built-in WoW sounds are stopped after a fixed maximum duration; the
-- addon's own files are short enough to play to their end. A kill theme plays on top of it.
local _, ns = ...

local L = ns.L

-- The choices for the alert sound. asset: name of the path in UI/Assets.lua.
ns.SOUND_PRESETS = {}
for i = 1, 7 do
    ns.SOUND_PRESETS[i] = { id = i == 1 and "marked" or "marked_" .. i, label = L("Mark %d", i), asset = "SOUND_MARKED_" .. i }
end

-- The sound of each alert. asset: as above. kitKey, fallbackId: a built-in WoW sound while the file does not exist.
ns.ALERT_SOUNDS = {
    nearby = { asset = "SOUND_NEARBY", kitKey = "RAID_WARNING", fallbackId = 8959 },
    corpse = { asset = "SOUND_CORPSE", kitKey = "RAID_WARNING", fallbackId = 8959 },
    kindred = { asset = "SOUND_KINDRED", kitKey = "RAID_WARNING", fallbackId = 8959 },
    rally = { asset = "SOUND_RALLY", kitKey = "PVP_ENTERQUEUE", fallbackId = 8458 },
    sighting = { asset = "SOUND_SIGHTING", kitKey = "RAID_WARNING", fallbackId = 8959 },
    invitation = { asset = "SOUND_INVITATION", kitKey = "READY_CHECK", fallbackId = 8960 },
    reward = { asset = "SOUND_REWARD", kitKey = "LOOT_WINDOW_COIN_SOUND", fallbackId = 120 },
    triumph = { asset = "SOUND_TRIUMPH", kitKey = "IG_QUEST_LIST_COMPLETE", fallbackId = 878 },
    banner = { asset = "SOUND_DEBT_PAID" },
    death = { asset = "SOUND_BLOOD_DEBT" },
}
local QUIET_SECONDS = 2.5 -- a polite sound stays silent this long after another one

--- deps: safeApi, clock, settings, log
function ns.CreateSoundPlayer(deps)
    local api, clock, settings, log = deps.safeApi, deps.clock, deps.settings, deps.log
    local activeHandle, stopTimer, themeHandle
    local lastAt -- time of the last sound
    local sounds = {}

    --- The given preset, or the user's configured one.
    function sounds.Preset(presetId)
        presetId = presetId or settings.Get("soundPreset")
        for _, preset in ipairs(ns.SOUND_PRESETS) do
            if preset.id == presetId then
                return preset
            end
        end
        return ns.SOUND_PRESETS[1]
    end

    function sounds.Stop()
        if stopTimer then
            stopTimer.Cancel()
            stopTimer = nil
        end
        if activeHandle ~= nil then
            api.Call(StopSound, activeHandle)
            activeHandle = nil
        end
    end

    --- Plays one of the THEME_ files in UI/Assets.lua without stopping the current sound. Silent while the file
    --- does not exist.
    function sounds.PlayTheme(asset)
        if themeHandle ~= nil then
            api.Call(StopSound, themeHandle)
            themeHandle = nil
        end
        if asset and type(PlaySoundFile) == "function" then
            local ok, willPlay, handle = api.Call(PlaySoundFile, asset, "SFX")
            themeHandle = ok and willPlay and handle or nil
            log.Detail("kill theme: %s", themeHandle and "playing" or "the game did not play it")
        end
    end

    local function PlayKit(preset)
        if type(PlaySound) ~= "function" then
            return
        end
        local soundId = (type(SOUNDKIT) == "table" and SOUNDKIT[preset.kitKey]) or preset.fallbackId
        local ok, willPlay, handle = api.Call(PlaySound, soundId, "SFX")
        if not ok or not willPlay then
            ok, willPlay, handle = api.Call(PlaySound, soundId)
        end
        log.Trace("sound of the game %d: %s", soundId, ok and willPlay and "playing" or "the game did not play it")
        if ok and willPlay and handle then
            activeHandle = handle
            stopTimer = clock.After(ns.DEFAULTS.maxAlertSoundSeconds, sounds.Stop)
        end
    end

    local function PlayAny(preset)
        sounds.Stop()
        lastAt = clock.Now()
        if preset.asset and type(PlaySoundFile) == "function" then
            local ok, willPlay, handle = api.Call(PlaySoundFile, ns.Assets[preset.asset], "SFX")
            activeHandle = ok and willPlay and handle or nil
            log.Trace("sound %s: %s", preset.asset, activeHandle ~= nil and "playing" or "the game did not play it, sound may be off or the file missing")
            if activeHandle ~= nil then return end
        end
        if preset.fallbackId then PlayKit(preset) end
    end

    --- Plays the given preset, or the user's configured one.
    function sounds.Play(presetId) PlayAny(sounds.Preset(presetId)) end

    --- Plays the sound of an alert, a key of ns.ALERT_SOUNDS. isPolite: not while another sound may still be heard.
    function sounds.Alert(id, isPolite)
        if isPolite and lastAt and clock.Now() - lastAt < QUIET_SECONDS then return log.Detail("sound %s: left out, another one just played", id) end
        PlayAny(ns.ALERT_SOUNDS[id])
    end

    return sounds
end
