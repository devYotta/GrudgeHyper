-- GrudgeHyper Domain/Version.lua
-- Reads and compares version numbers such as "1.2.0" and "1.2.0-beta". A version with a stage comes before the same
-- version without one.
local _, ns = ...

local STAGES = { alpha = 1, beta = 2, rc = 3 }
local RELEASE = 4

local Version = {}
ns.Version = Version

--- { major, minor, patch, stage, text }, or nil for anything else. The text is safe to show.
function Version.Read(text)
    local major, minor, patch, rest = tostring(text or ""):match("^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)(.*)$")
    local name = rest and rest:match("^%-(%l+)$")
    if not major or (rest ~= "" and not STAGES[name]) then return nil end
    return { tonumber(major), tonumber(minor), tonumber(patch), name and STAGES[name] or RELEASE, text = text }
end

--- Whether an update from version b to version a could be real. Edited addons can tell any number.
function Version.IsPlausible(a, b)
    if a[1] ~= b[1] then return a[1] == b[1] + 1 and a[2] <= 5 end
    return a[2] - b[2] <= 20
end

--- Whether version a is newer than version b. Both come from Read.
function Version.IsNewer(a, b)
    for i = 1, 4 do
        if a[i] ~= b[i] then return a[i] > b[i] end
    end
    return false
end
