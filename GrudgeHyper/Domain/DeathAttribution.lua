-- GrudgeHyper Domain/DeathAttribution.lua
-- Deterministic policy for "who killed me":
--  1. Only recap-confirmed players are considered; "possible" candidates are context only.
--  2. One confirmed player is the primary source.
--  3. With several, the top one must out-damage the runner-up AND deal >= DOMINANT_SHARE of all
--     confirmed-player damage.
--  4. A primary source below MIN_PLAYER_DAMAGE_SHARE of all named recap damage is contextual only
--     (an NPC did the real work).
-- Anything else stays unresolved: no debt, no penalty, no guessing.
local _, ns = ...

local DeathAttribution = { DOMINANT_SHARE = 0.5, MIN_PLAYER_DAMAGE_SHARE = 0.25 }
ns.DeathAttribution = DeathAttribution

--- Returns the primary candidate, or nil and a reason: "none" | "ambiguous" | "minor".
function DeathAttribution.Resolve(death, identity)
    local summary = ns.RecapSummary.Build(death, identity)
    local confirmed, seen, confirmedTotal = {}, {}, 0
    for _, player in ipairs(death.players or {}) do
        if type(player) == "table" and player.recapConfirmed == true then
            local canonical = identity.Canonical(player.displayKey or player.key, player.name, player.realm)
            local stats = summary.players[canonical]
            if stats and not seen[canonical] then
                seen[canonical] = true
                confirmed[#confirmed + 1] = { player = player, damage = stats.damage }
                confirmedTotal = confirmedTotal + stats.damage
            end
        end
    end
    if #confirmed == 0 then
        return nil, "none"
    end

    table.sort(confirmed, function(a, b) return a.damage > b.damage end)
    local primary, second = confirmed[1], confirmed[2]
    if second and not (primary.damage > second.damage
        and primary.damage / confirmedTotal >= DeathAttribution.DOMINANT_SHARE) then
        return nil, "ambiguous"
    end
    if primary.damage > 0 and primary.damage / summary.total < DeathAttribution.MIN_PLAYER_DAMAGE_SHARE then
        return nil, "minor"
    end
    return primary.player
end
