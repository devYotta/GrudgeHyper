-- GrudgeHyper Platform/SoundPlayer.lua
-- Plays one short preset at a time and stops it after a fixed maximum duration.
local _, ns = ...

ns.SOUND_PRESETS = {
    { id = "horn_queue",  label = "War Horn (PvP Queue)", kitKey = "PVP_ENTERQUEUE",                   fallbackId = 8458 },
    { id = "battle_drum", label = "Battleground Timer",   kitKey = "UI_BATTLEGROUND_COUNTDOWN_TIMER", fallbackId = 8995 },
    { id = "raid_alert",  label = "Ready / Rally Call",   kitKey = "READY_CHECK",                      fallbackId = 8960 },
    { id = "duel_gong",   label = "Arena / Duel Bell",    kitKey = "PVP_THROUGHPUT_INDICATOR",         fallbackId = 10788 },
}

--- deps: safeApi, clock, settings
function ns.CreateSoundPlayer(deps)
    local api, clock, settings = deps.safeApi, deps.clock, deps.settings
    local activeHandle, stopTimer
    local sounds = {}

    function sounds.Preset(presetId)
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

    --- Plays the given preset, or the user's configured one.
    function sounds.Play(presetId)
        if type(PlaySound) ~= "function" then
            return
        end
        sounds.Stop()
        local preset = sounds.Preset(presetId or settings.Get("soundPreset"))
        local soundId = (type(SOUNDKIT) == "table" and SOUNDKIT[preset.kitKey]) or preset.fallbackId
        local ok, willPlay, handle = api.Call(PlaySound, soundId, "SFX")
        if not ok or not willPlay then
            ok, willPlay, handle = api.Call(PlaySound, soundId)
        end
        if ok and willPlay and handle then
            activeHandle = handle
            stopTimer = clock.After(ns.DEFAULTS.maxAlertSoundSeconds, sounds.Stop)
        end
    end

    return sounds
end
