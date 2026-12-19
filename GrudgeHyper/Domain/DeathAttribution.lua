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
    local confirmed, seen = {}, {}
    for _, player in ipairs(death.players or {}) do
        if type(player) == "table" and player.recapConfirmed == true then
            local canonical = identity.Canonical(player.displayKey or player.key, player.name, player.realm)
            if identity.IsUsable(canonical) and not seen[canonical] then
                seen[canonical] = true
                confirmed[#confirmed + 1] = {
                    player = player, canonical = canonical, damage = 0, known = false,
                    short = string.lower(identity.Clean(player.name)),
                }
            end
        end
    end
    if #confirmed == 0 then
        return nil, "none"
    end

    local function FindSource(canonical)
        for _, c in ipairs(confirmed) do
            if c.canonical == canonical then return c end
        end
        for _, c in ipairs(confirmed) do
            if c.short ~= "" and c.short == canonical then return c end
        end
        return nil
    end

    local total, confirmedTotal = 0, 0
    for _, event in ipairs(death.recapEvents or {}) do
        local amount = type(event) == "table" and tonumber(event.amount) or nil
        if amount and amount > 0 then
            total = total + amount
            local source = FindSource(identity.Canonical(event.sourceName))
            if source then
                source.damage = source.damage + amount
                source.known = true
                confirmedTotal = confirmedTotal + amount
            end
        end
    end

    local primary = confirmed[1]
    if #confirmed > 1 then
        table.sort(confirmed, function(a, b) return a.damage > b.damage end)
        primary = confirmed[1]
        if not (primary.known and primary.damage > confirmed[2].damage
            and primary.damage / confirmedTotal >= DeathAttribution.DOMINANT_SHARE) then
            return nil, "ambiguous"
        end
    end
    if primary.known and primary.damage / total < DeathAttribution.MIN_PLAYER_DAMAGE_SHARE then
        return nil, "minor"
    end
    return primary.player
end
