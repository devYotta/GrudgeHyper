-- GrudgeHyper Platform/SoundPlayer.lua
-- Plays one short preset at a time. Built-in WoW sounds are stopped after a fixed maximum duration; the
-- addon's own files are short enough to play to their end. A voice line plays on top of a preset.
local _, ns = ...

-- asset: name of the path in UI/Assets.lua. kitKey, fallbackId: built-in WoW sound.
ns.SOUND_PRESETS = {
    { id = "marked",      label = "Marked",               asset = "SOUND_MARKED" },
    { id = "debt_paid",   label = "Debt Paid",            asset = "SOUND_DEBT_PAID" },
    { id = "blood_debt",  label = "Blood Debt",           asset = "SOUND_BLOOD_DEBT" },
    { id = "horn_queue",  label = "War Horn",             kitKey = "PVP_ENTERQUEUE",                   fallbackId = 8458 },
    { id = "battle_drum", label = "Battle Countdown",     kitKey = "UI_BATTLEGROUND_COUNTDOWN_TIMER", fallbackId = 8995 },
    { id = "raid_alert",  label = "Ready Check",          kitKey = "READY_CHECK",                      fallbackId = 8960 },
    { id = "duel_gong",   label = "Arena Bell",           kitKey = "PVP_THROUGHPUT_INDICATOR",         fallbackId = 10788 },
}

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
}
local QUIET_SECONDS = 2.5 -- a polite sound stays silent this long after another one

--- deps: safeApi, clock, settings
function ns.CreateSoundPlayer(deps)
    local api, clock, settings = deps.safeApi, deps.clock, deps.settings
    local activeHandle, stopTimer, voiceHandle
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

    --- Speaks one of the VOICE_ lines in UI/Assets.lua without stopping the current sound. Silent while the line
    --- has no file.
    function sounds.Speak(asset)
        if voiceHandle ~= nil then
            api.Call(StopSound, voiceHandle)
            voiceHandle = nil
        end
        if asset and type(PlaySoundFile) == "function" then
            local ok, willPlay, handle = api.Call(PlaySoundFile, asset, "SFX")
            voiceHandle = ok and willPlay and handle or nil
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
            if activeHandle ~= nil then return end
        end
        if preset.fallbackId then PlayKit(preset) end
    end

    --- Plays the given preset, or the user's configured one.
    function sounds.Play(presetId) PlayAny(sounds.Preset(presetId)) end

    --- Plays the sound of an alert, a key of ns.ALERT_SOUNDS. isPolite: not while another sound may still be heard.
    function sounds.Alert(id, isPolite)
        if isPolite and lastAt and clock.Now() - lastAt < QUIET_SECONDS then return end
        PlayAny(ns.ALERT_SOUNDS[id])
    end

    return sounds
end
