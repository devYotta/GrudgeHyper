-- GrudgeHyper Domain/PactBoard.lua
-- The rules of a pact. Every member keeps one record for each player and up to five targets for each member. Roles,
-- cooldowns and the list of targets follow from these alone, so all members reach the same result. No WoW API here.
local _, ns = ...

local L = ns.L

local WireFormat, GuildBoard = ns.WireFormat, ns.GuildBoard

local PactBoard = {
    MIN = 3, MAX = 15, CO_FOUNDERS = 2, SLOTS = 5,
    INVITE_SECONDS = 600,          -- to answer an invitation, and to found a pact
    VACANCY_SECONDS = 7 * 86400,   -- then a co-founder's empty place is filled by itself
    COOLDOWN_SECONDS = 86400,      -- after a pact kill
    KEEP_SECONDS = 30 * 86400,     -- players who left are remembered, so members who were away learn it
    CLOCK_TOLERANCE = 120,
    FREE_REMOVALS = 2, REMOVAL_SECONDS = 3600, -- the founder removes so many players per hour alone, then a co-founder must agree
    MIN_NAME = 3, MAX_NAME = 24,   -- letters in the pact's name
}
ns.PactBoard = PactBoard

local HASH = 999999937

--- A server time written with 10 digits, or nil.
function PactBoard.ReadTime(text)
    return type(text) == "string" and tonumber(text:match("^%d%d%d%d%d%d%d%d%d%d$")) or nil
end

local function Hash(texts)
    local hash = 7
    for _, text in ipairs(texts) do
        for i = 1, #text do hash = (hash * 31 + text:byte(i)) % HASH end
    end
    return hash
end

-- Name -----------------------------------------------------------------------------------------------

--- A checked name for a pact, or nil. Letters outside of A to Z take more than one byte.
function PactBoard.ReadPactName(text)
    local name = (tostring(text or ""):gsub("[%c|;]", ""):gsub("%s+", " ")):match("^%s*(.-)%s*$")
    local _, letters = name:gsub("[^\128-\191]", "")
    if letters < PactBoard.MIN_NAME or letters > PactBoard.MAX_NAME or not name:find("[%a\128-\255]") then return nil end
    return name
end

local TAG_LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

--- Four letters that belong to a pact's ID. They tell two pacts with the same name apart.
function PactBoard.Tag(id)
    local hash, tag = Hash({ id, "tag" }), ""
    for _ = 1, 4 do
        local i = hash % #TAG_LETTERS + 1
        tag, hash = tag .. TAG_LETTERS:sub(i, i), math.floor(hash / #TAG_LETTERS)
    end
    return tag
end

--- What a member tells about themselves: { points, kills, told, helped }, or nil. points "-" means not shown.
function PactBoard.ReadStats(points, kills, rallies)
    local told, helped = tostring(rallies or ""):match("^(%d+):(%d+)$")
    kills, told, helped = WireFormat.ReadNumber(kills, 9999), WireFormat.ReadNumber(told, 9999), WireFormat.ReadNumber(helped, 9999)
    local known = WireFormat.ReadNumber(points, 9999999)
    if not kills or not told or not helped or helped > told or not known and points ~= "-" then return nil end
    return { points = known, kills = kills, told = told, helped = helped }
end

-- Players --------------------------------------------------------------------------------------------

-- record: { key, name, class, role, joinedAt, at }. role is F (founder), C (co-founder) or M (member), and small
-- once the player left. at is the time of the last change.
function PactBoard.IsActive(record) return record.role == record.role:upper() end

function PactBoard.WriteRecord(record)
    return table.concat({ record.name, record.class or "", record.role, record.joinedAt, record.at }, ";")
end

--- A checked record, or nil. canonical(name) gives the key.
function PactBoard.ReadRecord(text, canonical, now)
    local name, class, role, joinedAt, at = tostring(text or ""):match("^([^;]+);(%u*);([FCMfcm]);(%d+);(%d+)$")
    joinedAt, at = PactBoard.ReadTime(joinedAt), PactBoard.ReadTime(at)
    if not GuildBoard.ReadName(name) or #name > 60 or not joinedAt or not at or at > now + PactBoard.CLOCK_TOLERANCE then return nil end
    return { key = canonical(name), name = name, class = GuildBoard.ReadClass(class), role = role, joinedAt = joinedAt, at = at }
end

--- Whether a record replaces the known one: the later change does. At the same moment, leaving does.
function PactBoard.Wins(record, known)
    if not known or record.at ~= known.at then return not known or record.at > known.at end
    if PactBoard.IsActive(record) ~= PactBoard.IsActive(known) then return not PactBoard.IsActive(record) end
    return PactBoard.WriteRecord(record) < PactBoard.WriteRecord(known)
end

local function ByJoined(a, b)
    if a.joinedAt ~= b.joinedAt then return a.joinedAt < b.joinedAt end
    return a.key < b.key
end

local ORDER = { F = 1, C = 2, M = 3 }

--- The members with the roles they have now: { key, name, class, joinedAt, role }, leaders first. Also returns the
--- records of players beyond the last place. Without a founder the longest-standing co-founder takes over.
function PactBoard.Members(records, now)
    local list, beyond, vacantAt = {}, {}, 0
    for _, record in pairs(records) do
        if PactBoard.IsActive(record) then
            list[#list + 1] = { key = record.key, name = record.name, class = record.class, joinedAt = record.joinedAt, saved = record.role }
        elseif record.role ~= "m" then
            vacantAt = math.max(vacantAt, record.at)
        end
    end
    table.sort(list, ByJoined)
    for i = #list, PactBoard.MAX + 1, -1 do beyond[#beyond + 1] = records[table.remove(list, i).key] end

    local founder, leaders
    for _, saved in ipairs({ "F", "C", "M" }) do
        for _, member in ipairs(list) do
            if not founder and member.saved == saved then founder = member end
        end
    end
    if founder then founder.role = "F" end
    leaders = 0
    for _, member in ipairs(list) do
        if not member.role and member.saved ~= "M" and leaders < PactBoard.CO_FOUNDERS then
            member.role, leaders = "C", leaders + 1
        end
    end
    local isFilling = #list <= PactBoard.MIN or now - vacantAt >= PactBoard.VACANCY_SECONDS
    for _, member in ipairs(list) do
        if not member.role and isFilling and leaders < PactBoard.CO_FOUNDERS then
            member.role, leaders = "C", leaders + 1
        end
    end
    for _, member in ipairs(list) do member.role = member.role or "M" end
    table.sort(list, function(a, b)
        if a.role ~= b.role then return ORDER[a.role] < ORDER[b.role] end
        return ByJoined(a, b)
    end)
    return list, beyond, leaders < PactBoard.CO_FOUNDERS and #list > 0 and vacantAt + PactBoard.VACANCY_SECONDS or nil
end

--- Records that are still worth keeping and sending.
function PactBoard.Kept(records, now)
    local list = {}
    for _, record in pairs(records) do
        if PactBoard.IsActive(record) or now - record.at < PactBoard.KEEP_SECONDS then list[#list + 1] = record end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

--- A number that is the same for members with the same records and the same name of the pact.
function PactBoard.RecordDigest(records, now, name)
    local texts = {}
    for i, record in ipairs(PactBoard.Kept(records, now)) do texts[i] = PactBoard.WriteRecord(record) end
    texts[#texts + 1] = name
    return Hash(texts)
end

-- Targets --------------------------------------------------------------------------------------------

-- Why an enemy is a target. Only the number is sent, so nobody can write something else.
PactBoard.REASONS = { L.Mark("Camps the same place"), L.Mark("Kills low levels"), L.Mark("Killed me many times"), L.Mark("Attacks with a group") }

--- One of these reasons, or "" for any other text.
function PactBoard.ReadReason(text)
    for _, reason in ipairs(PactBoard.REASONS) do
        if reason == text then return reason end
    end
    return ""
end

local function ReasonNumber(text)
    for i, reason in ipairs(PactBoard.REASONS) do
        if reason == text then return i end
    end
    return 0
end

--- A member who took back a kill of their target ends it in the same second in which it began.
function PactBoard.IsTakenBack(kill) return kill.endedAt == kill.at end

-- targets: member key -> { [slot] = { version, since, enemy, class, level, reason } }. version grows with every change
-- and is a time; since is the version that brought this enemy. An empty slot has the enemy "".
-- kills: enemy key -> { enemy, class, level, at, by, endedAt, ownerKey, reason }. endedAt: the enemy killed a member after
-- that. ownerKey and reason: who had named the enemy and why, where that is known.

--- Fields of a slot in sending order.
function PactBoard.SlotFields(owner, index, slot)
    return owner, index, slot.version, slot.since, slot.enemy, slot.class or "", slot.level or 0, ReasonNumber(slot.reason)
end

--- owner name, index, slot - or nil.
function PactBoard.ReadSlot(fields, now)
    local owner, index = GuildBoard.ReadName(fields[1]), WireFormat.ReadNumber(fields[2], PactBoard.SLOTS)
    local version, since = PactBoard.ReadTime(fields[3]), PactBoard.ReadTime(fields[4])
    local enemy = fields[5] == "" and "" or GuildBoard.ReadName(fields[5])
    if not owner or not index or index < 1 or not version or not since or since > version or not enemy
        or version > now + PactBoard.CLOCK_TOLERANCE then
        return nil
    end
    return owner, index, {
        version = version, since = since, enemy = enemy, class = GuildBoard.ReadClass(fields[6]),
        level = WireFormat.ReadNumber(fields[7], 99) or 0, reason = PactBoard.REASONS[WireFormat.ReadNumber(fields[8], 99)] or "",
    }
end

--- Seconds until an enemy can be named again, or nil.
function PactBoard.CooldownLeft(kill, now)
    local left = kill and not kill.endedAt and kill.at + PactBoard.COOLDOWN_SECONDS - now or 0
    return left > 0 and left or nil
end

-- "killed" or "cooldown" when a kill takes this enemy out of the slot, else nil.
local function StoppedBy(kill, since)
    if not kill then return nil end
    if kill.at >= since then return "killed" end
    local endedAt = math.min(kill.endedAt or math.huge, kill.at + PactBoard.COOLDOWN_SECONDS)
    return since < endedAt and "cooldown" or nil
end

--- Every target of the pact, the newest first, and the reason why other filled slots do not count:
--- dropped[member key][slot] is "killed", "cooldown" or "taken". The first nomination of an enemy counts.
function PactBoard.Targets(members, targets, kills, canonical)
    local list, dropped, first = {}, {}, {}
    for _, member in ipairs(members) do
        dropped[member.key] = {}
        for index, slot in pairs(targets[member.key] or {}) do
            if slot.enemy ~= "" and slot.since >= member.joinedAt then
                local key = canonical(slot.enemy)
                local why = StoppedBy(kills[key], slot.since)
                if why then
                    dropped[member.key][index] = why
                else
                    list[#list + 1] = {
                        key = key, enemy = slot.enemy, class = slot.class, level = slot.level, reason = slot.reason,
                        by = member.name, byKey = member.key, slot = index, since = slot.since,
                    }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.since ~= b.since then return a.since < b.since end
        if a.byKey ~= b.byKey then return a.byKey < b.byKey end
        return a.slot < b.slot
    end)
    local kept = {}
    for _, target in ipairs(list) do
        if first[target.key] then
            dropped[target.byKey][target.slot] = "taken"
        else
            first[target.key] = target
            table.insert(kept, 1, target)
        end
    end
    return kept, dropped, first
end

--- A number that is the same for members who hold the same slots of one member.
function PactBoard.SlotDigest(slots)
    local texts = {}
    for i = 1, PactBoard.SLOTS do texts[i] = tostring(slots and slots[i] and slots[i].version or 0) .. "," end
    return Hash(texts)
end

--- The same for everybody's slots and the kills that still matter.
function PactBoard.TargetDigest(members, targets, kills, now)
    local texts = {}
    for _, member in ipairs(members) do texts[#texts + 1] = member.key .. PactBoard.SlotDigest(targets[member.key]) end
    for key, kill in pairs(kills) do
        if now - kill.at < PactBoard.COOLDOWN_SECONDS then texts[#texts + 1] = key .. kill.at .. (kill.endedAt and "x" or "") end
    end
    table.sort(texts)
    return Hash(texts)
end
