-- GrudgeHyper Services/LogSnapshot.lua
-- The user's situation as lines for a recorded log: versions, settings that differ from the defaults, whether messages
-- can be sent, guild, pact and Kindred, and which signals the game has given so far. Numbers and states, no names.
local _, ns = ...

local EVENTS = { "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "PARTY_KILL", "CHAT_MSG_COMBAT_HONOR_GAIN",
    "CHAT_MSG_COMBAT_HOSTILE_DEATH", "PLAYER_PVP_KILLS_CHANGED", "PLAYER_DEAD", "PLAYER_REGEN_DISABLED", "CHAT_MSG_ADDON" }
-- Parts of the game the addon needs, which can be missing in a version.
local FUNCTIONS = { { "C_DeathRecap", "GetRecapEvents" }, { "C_DamageMeter", "GetAvailableCombatSessions" }, { "C_NamePlate", "GetNamePlateForUnit" },
    { "C_Map", "GetPlayerMapPosition" }, { "C_PartyInfo", "InviteUnit" }, { "C_Secrets", "ShouldUnitIdentityBeSecret" },
    { "C_RestrictedActions", "GetAddOnRestrictionState" }, { "C_Timer", "After" } }
-- Addons that work with the same things.
local OTHERS = { "CamelGrudge", "Grudgekeeper", "Bloodmark", "Plater", "ElvUI", "TidyPlates_ThreatPlates", "Kui_Nameplates", "NeatPlates", "TipTac",
    "BugSack", "Questie" }
local NOT_SETTINGS = { profileNoticeShown = true, kindredNoticeShown = true, trialNoticeShown = true }

--- deps: safeApi, settings, servers, rulesets, players, journal, units, layers, environment, messages, gameEvents, guildRepo, guildSync, pactRepo,
---       pactSync, kindred, log
function ns.CreateLogSnapshot(deps)
    local api, log, units = deps.safeApi, deps.log, deps.units
    local snapshot = {}

    local function Reason(text) return text and log.Text(text) or "no" end

    --- For the top of every log.
    function snapshot.Header()
        local ok, version, build, _, interface = api.Call(GetBuildInfo)
        return {
            string.format("GrudgeHyper %s | WoW %s, build %s, interface %s", ns.VERSION, ok and api.Describe(version) or "?",
                ok and api.Describe(build) or "?", ok and api.Describe(interface) or "?"),
            string.format("Language: %s, the game is in %s", ns.language, type(GetLocale) == "function" and api.Describe(GetLocale()) or "?"),
        }
    end

    local function Changed()
        local list = {}
        for key, default in pairs(ns.DEFAULTS) do
            local value = deps.settings.Get(key)
            if value ~= default and not NOT_SETTINGS[key] and type(value) ~= "table" then list[#list + 1] = key .. "=" .. tostring(value) end
        end
        table.sort(list)
        return #list > 0 and table.concat(list, ", ") or "none"
    end

    local function Missing()
        local list = {}
        for _, entry in ipairs(FUNCTIONS) do
            if not api.Has(_G[entry[1]], entry[2]) then list[#list + 1] = entry[1] .. "." .. entry[2] end
        end
        return #list > 0 and table.concat(list, ", ") or "none"
    end

    local function Others()
        local list = {}
        for _, name in ipairs(OTHERS) do
            if api.Has(C_AddOns, "IsAddOnLoaded") and api.QueryBool(C_AddOns.IsAddOnLoaded, name) then list[#list + 1] = name end
        end
        return #list > 0 and table.concat(list, ", ") or "none"
    end

    local function Signals()
        local list = {}
        for i, event in ipairs(EVENTS) do
            local isRegistered, count = deps.gameEvents.Status(event)
            list[i] = event .. "=" .. (isRegistered and count or "unavailable")
        end
        return table.concat(list, ", ")
    end

    local function Guild()
        if not deps.guildRepo.GuildName() then return "not in a guild" end
        local isOpen, count, reason = deps.guildSync.Status()
        return string.format("sharing=%s, kills and nominations can be stored=%s, other members available=%d, paused=%s, own messages come back=%s, newer rules seen=%s",
            tostring(deps.guildSync.IsSharing()), tostring(isOpen), count, Reason(reason), tostring(not deps.guildSync.IsUnheard()),
            tostring(deps.guildSync.IsOutdated()))
    end

    local function Pact()
        local pact = deps.pactRepo.Pact()
        if not pact then return "none" end
        local own = deps.pactSync.Own()
        return string.format("%d members, others online=%d, own role=%s, kills kept=%d", #deps.pactSync.Members(), deps.pactSync.OnlineCount(),
            own and own.role or "?", ns.Util.Count(pact.kills))
    end

    --- The situation now. The same at the start and at the end of a recording shows what changed meanwhile.
    function snapshot.State()
        local class = units.Metadata("player")
        local kindredStatus, why = deps.kindred.Status()
        local stats = deps.messages.Stats()
        local screen = string.format("%dx%d", ns.Util.Round(UIParent:GetWidth() or 0), ns.Util.Round(UIParent:GetHeight() or 0))
        return {
            string.format("character: level %s %s, %s", tostring(units.OwnLevel()), tostring(class), tostring(units.PlayerFaction())),
            string.format("place: %s, layer=%s, resting=%s, combat=%s, dead=%s", deps.environment.Zone(), tostring(deps.layers.Current()),
                tostring(deps.environment.IsResting()), tostring(units.InCombat()), tostring(units.IsSelfDead())),
            string.format("ruleset: %s (%s), recording kills and deaths: %s", deps.servers.ActiveKey(), deps.rulesets.IsManual() and "chosen" or "detected",
                deps.environment.IsPaused() and "paused, " .. log.Text(deps.environment.PauseReason()) or "yes"),
            string.format("messages: blocked=%s, sent=%d, received=%d, not accepted=%d, refused while busy=%d, unreadable=%d, waiting=%d, last result=%s",
                Reason(deps.messages.BlockReason()), stats.sent, stats.received, stats.rejected, stats.refused, stats.unreadable, deps.messages.Waiting(),
                stats.lastResult),
            "guild: " .. Guild(),
            "pact: " .. Pact(),
            string.format("kindred: %s%s, players on the list=%d", kindredStatus, why and " (" .. log.Text(why) .. ")" or "", #deps.kindred.List()),
            string.format("saved: grudges=%d, encounters=%d, deaths=%d, kills=%d", ns.Util.Count(deps.players.Grudges()),
                ns.Util.Count(deps.players.Encounters()), #deps.journal.Deaths(), #deps.journal.Kills()),
            "changed settings: " .. Changed(),
            "game signals this session: " .. Signals(),
            "missing game functions: " .. Missing(),
            "other addons with similar features: " .. Others(),
            "screen: " .. screen,
            "last error: " .. (log.LastError() or "none"),
        }
    end

    return snapshot
end
