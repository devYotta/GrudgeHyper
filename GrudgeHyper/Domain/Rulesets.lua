-- GrudgeHyper Domain/Rulesets.lua
-- The five rulesets that partition all per-server data.
local _, ns = ...

local Rulesets = { DEFAULT = "PVP", ALL = { "PVP", "PVE", "RP", "RPPVP", "HARDCORE" } }
ns.Rulesets = Rulesets

--- Maps free text (realm name, CVar value, saved key) to a ruleset, or nil when it says nothing.
--- `raw` must already be a plain string or nil.
function Rulesets.Normalize(raw)
    local s = type(raw) == "string" and raw:match("^%s*(.-)%s*$"):upper() or ""
    if s == "" then
        return nil
    end
    local function Has(text) return s:find(text, 1, true) ~= nil end
    if Has("RPPVP") or Has("RP-PVP") or Has("RP PVP") or Has("ROLEPLAY-PVP") or Has("ROLEPLAY PVP") then
        return "RPPVP"
    end
    if Has("HARDCORE") or s == "HC" then
        return "HARDCORE"
    end
    if Has("PVP") then
        return "PVP"
    end
    if s == "RP" or Has("ROLEPLAY") or s:find("[%-%s]RP$") or s:find("^RP[%-%s]") then
        return "RP"
    end
    if Has("PVE") or Has("NORMAL") then
        return "PVE"
    end
    return nil
end
