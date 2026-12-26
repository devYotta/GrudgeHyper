-- A small, strict stand-in for the WoW client. Each world is an isolated global environment.
-- Widget methods are an explicit list: calling a method that is not listed is an error, as in game.
local Mock = {}

local NOOP_METHODS = [[ClearAllPoints ClearFocus CreateMaskTexture EnableMouse EnableMouseWheel HighlightText RegisterForClicks
RegisterForDrag SetAllPoints SetAutoFocus SetBlendMode SetClampedToScreen SetFocus SetFontObject
SetFrameLevel SetFrameStrata SetJustifyH SetJustifyV SetMaxLetters SetMovable SetObeyStepOnDrag SetScrollChild
SetStatusBarColor SetStatusBarTexture SetTexCoord SetTextColor SetTextInsets SetValueStep SetVertexColor SetWordWrap
StartMoving StopMovingOrSizing AddMaskTexture SetBackdropColor SetBackdropBorderColor SetPoint
SetChange SetOrder SetDuration SetSmoothing SetStartDelay SetFromAlpha SetToAlpha SetScaleFrom SetScaleTo SetOffset SetLooping SetNormalTexture SetPushedTexture
SetClipsChildren SetDesaturated SetMotionScriptsWhileDisabled SetDisabledTexture SetHighlightTexture SetRotation SetSnapToPixelGrid SetTexelSnappingBias SetMultiLine SetCursorPosition]]

local W = {}
W.__index = W
for name in NOOP_METHODS:gmatch("%S+") do W[name] = function() end end

local function NewWidget(world, kind, parent, template)
    local widget = setmetatable({
        world = world, kind = kind, parent = parent, template = template, shown = true, children = {},
        scripts = {}, hooks = {}, shownText = nil, width = 0, height = 0, alpha = 1,
    }, W)
    if parent then parent.children[#parent.children + 1] = widget end
    world.widgets[#world.widgets + 1] = widget
    return widget
end

function W:IsVisible()
    local w = self
    while w do
        if not w.shown then return false end
        w = w.parent
    end
    return true
end
function W:Run(script, ...)
    if self.scripts[script] then self.scripts[script](self, ...) end
    for _, hook in ipairs(self.hooks[script] or {}) do hook(self, ...) end
end
local function Notify(widget, script)
    for _, child in ipairs(widget.children) do
        if child.shown then Notify(child, script) end
    end
    widget:Run(script)
end
function W:Show()
    if self.shown then return end
    self.shown = true
    if self:IsVisible() then Notify(self, "OnShow") end
end
function W:Hide()
    if not self.shown then return end
    local visible = self:IsVisible()
    self.shown = false
    if visible then Notify(self, "OnHide") end
end
function W:SetShown(shown) assert(type(shown) == "boolean", "SetShown needs a boolean"); if shown then self:Show() else self:Hide() end end
function W:IsShown() return self.shown end
function W:GetScript(name) return self.scripts[name] end
function W:IsOwned(owner) return self.shown and self.owner == owner end
function W:IsMouseOver() return self.world.over == self end
function W:SetScript(name, fn)
    if name == "OnUpdate" and not self.scripts[name] then table.insert(self.world.updated, self) end
    self.scripts[name] = fn
end
function W:HookScript(name, fn) self.hooks[name] = self.hooks[name] or {}; table.insert(self.hooks[name], fn) end
function W:SetSize(w, h) self.width, self.height = w, h end
function W:SetWidth(w) self.width = w end
function W:SetHeight(h) self.height = h end
function W:GetWidth() return self.width end
function W:GetHeight() return self.height end
-- As if every letter was 5 wide and 12 high.
function W:GetUnboundedStringWidth()
    return #tostring(self.shownText or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\128-\191]", "") * 5
end
function W:GetStringHeight()
    return self.wraps and math.max(1, math.ceil(self:GetUnboundedStringWidth() / math.max(1, self.width))) * 12 or 12
end
function W:SetWordWrap(wraps) self.wraps = wraps end
function W:CanWordWrap() return self.wraps == true end
function W:SetTextScale(scale) self.textScale = scale end
function W:GetFontString()
    local button = self
    return { GetUnboundedStringWidth = function() return button:GetUnboundedStringWidth() end, SetTextScale = function(_, scale) button.textScale = scale end }
end
function W:SetAlpha(a) self.alpha = a end
-- place: { middle, top }, where a test dropped the frame
function W:GetCenter() if self.place then return self.place[1], self.place[2] - 20 end return 100, 100 end
function W:GetTop() return self.place and self.place[2] or 100 end
function W:SetUserPlaced(isPlaced) assert(isPlaced == false) end
function W:SetScale(scale) self.scale = scale end
function W:GetScale() return self.scale or 1 end
function W:GetEffectiveScale() return self:GetScale() * (self.parent and self.parent:GetEffectiveScale() or 1) end
function W:GetFrameLevel() return 1 end
function W:SetBackdrop(backdrop) assert(self.template and self.template:find("BackdropTemplate"), "SetBackdrop needs BackdropTemplate"); self.backdrop = backdrop end
function W:SetColorTexture() self.texture = nil end
function W:SetButtonState(state) self.state = state end
-- Returns false for a missing file, like the client. world.HasFile(path) knows the addon's own files.
function W:SetTexture(path)
    self.texture = path
    if type(path) == "string" and path:find("^Interface\\AddOns\\") and self.world.HasFile then return self.world.HasFile(path) end
    return true
end
function W:SetText(text)
    assert(type(text) == "string" or type(text) == "number", "SetText got " .. type(text))
    local changed = self.shownText ~= tostring(text)
    self.shownText = tostring(text)
    if self.kind == "EditBox" and changed then self:Run("OnTextChanged", false) end
end
function W:GetText() return self.shownText end
function W:SetEnabled(enabled) assert(type(enabled) == "boolean", "SetEnabled needs a boolean"); self.disabled = not enabled end
function W:SetChecked(checked) assert(type(checked) == "boolean", "SetChecked needs a boolean"); self.checked = checked end
function W:GetChecked() return self.checked end
function W:SetMinMaxValues(low, high) self.low, self.high = low, high end
function W:GetValue() return self.value end
function W:SetValue(value)
    value = math.max(self.low, math.min(self.high, value))
    if value ~= self.value then
        self.value = value
        self:Run("OnValueChanged", value)
    end
end
function W:CreateTexture(_, layer)
    local texture = NewWidget(self.world, "Texture", self)
    texture.layer = layer
    return texture
end
W.CreateMaskTexture = W.CreateTexture
function W:CreateFontString(_, _, template)
    assert(template, "font string needs a template")
    return NewWidget(self.world, "FontString", self)
end
function W:CreateAnimationGroup() return NewWidget(self.world, "AnimationGroup", self) end
function W:CreateAnimation() return NewWidget(self.world, "Animation", self) end
function W:Play() self.playing = true; self.world.played = (self.world.played or 0) + 1 end
function W:Stop() self.playing = false end
function W:RegisterEvent(event)
    if self.world.unknownEvents[event] then error("unknown event " .. event) end
    self.world.registered[event] = self.world.registered[event] or {}
    table.insert(self.world.registered[event], self)
end
function W:AddMessage(message) table.insert(self.world.chat, message) end
function W:SetOwner(owner) self.owner, self.lines = owner, {} end
function W:AddLine(line) assert(type(line) == "string", "tooltip line must be text"); self.lines = self.lines or {}; table.insert(self.lines, line) end
function W:Click(button)
    if self.disabled then return false end
    if self.kind == "CheckButton" then self.checked = not self.checked end
    self:Run("OnClick", button or "LeftButton")
    return true
end

-- A secret value: using it for anything except passing it around raises an error. Lua cannot trap a bare
-- truth test (`if secret then`) or a comparison with another type, so those still need code review.
local function Forbidden() error("attempt to use a secret value", 2) end
local SECRET = { __index = Forbidden, __newindex = Forbidden, __concat = Forbidden, __eq = Forbidden, __lt = Forbidden,
    __le = Forbidden, __len = Forbidden, __tostring = Forbidden, __call = Forbidden, __add = Forbidden, __sub = Forbidden }
local secrets = setmetatable({}, { __mode = "k" })
function Mock.Secret()
    local value = setmetatable({}, SECRET)
    secrets[value] = true
    return value
end

-- The mock clock runs in UTC, so results do not depend on the computer's time zone.
local function UtcTime(parts)
    local y, month = parts.year, parts.month
    if month <= 2 then y, month = y - 1, month + 12 end
    local days = 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
        + math.floor((153 * (month - 3) + 2) / 5) + parts.day - 719469
    return days * 86400 + (parts.hour or 12) * 3600 + (parts.min or 0) * 60 + (parts.sec or 0)
end

--- units: world.units[token] = { name, realm, class, level, faction, guid, player, enemy, dead, secret }
function Mock.NewWorld(start)
    local world = {
        widgets = {}, updated = {}, registered = {}, unknownEvents = {}, chat = {}, timers = {}, tickers = {}, sounds = {}, errors = {},
        now = start or 1760000000, units = {}, recap = {}, meter = {}, instance = { false, "none" }, pvp = {}, byGUID = {},
        restrictions = {},
    }
    local env = setmetatable({}, { __index = _G })
    env._G = env
    world.env = env

    env.UIParent = NewWidget(world, "Frame")
    env.Minimap = NewWidget(world, "Frame")
    env.Minimap.width = 140
    env.TargetFrame = NewWidget(world, "Frame")
    env.GameTooltip = NewWidget(world, "GameTooltip")
    env.DEFAULT_CHAT_FRAME = NewWidget(world, "ChatFrame")
    env.UISpecialFrames = {}
    env.SlashCmdList = {}
    env.tinsert = table.insert
    env.wipe = function(t) for key in pairs(t) do t[key] = nil end return t end
    env.SOUNDKIT = { PVP_ENTERQUEUE = 8458, READY_CHECK = 8960 }
    env.COMBATLOG_HONORGAIN = "%s dies, honorable kill Rank: %s (Estimated Honor Points: %d)"
    env.SELFKILLOTHER = "You have slain %s!"
    env.date = function(format, t) return os.date("!" .. format:gsub("^!", ""), t or world.now) end
    env.time = function(parts) return parts and UtcTime(parts) or world.now end
    env.CreateFrame = function(kind, name, parent, template)
        local frame = NewWidget(world, kind, parent, template)
        if name then env[name] = frame end
        if template == "UICheckButtonTemplate" then frame.Text = frame:CreateFontString(nil, nil, "x") end
        if template == "OptionsSliderTemplate" then
            for _, part in ipairs({ "Low", "High", "Text" }) do env[name .. part] = frame:CreateFontString(nil, nil, "x") end
        end
        if template == "UIPanelCloseButton" then frame:SetScript("OnClick", function() parent:Hide() end) end
        return frame
    end
    env.geterrorhandler = function() return function(message) table.insert(world.errors, message) end end
    env.GetCursorPosition = function() return 200, 100 end

    env.issecretvalue = function(value) return secrets[value] == true end
    env.canaccessvalue = function(value) return not secrets[value] end
    env.C_Secrets = {
        ShouldUnitIdentityBeSecret = function(unit) return world.units[unit] ~= nil and world.units[unit].secret == true end,
        CanCompareUnitTokens = function() return true end,
        HasSecretRestrictions = function() return false end,
    }
    env.Enum = { DamageMeterType = { DamageTaken = 8, EnemyDamageTaken = 10 }, AddOnRestrictionType = { PvPMatch = 3, Map = 4 } }
    env.C_RestrictedActions = {
        GetAddOnRestrictionState = function(kind) return world.restrictions[kind] or 0 end,
        IsAddOnRestrictionActive = function(kind) return (world.restrictions[kind] or 0) ~= 0 end,
    }

    local function Unit(token) return world.units[token] or {} end
    env.UnitExists = function(token) return world.units[token] ~= nil end
    env.UnitIsPlayer = function(token) return Unit(token).player ~= false and world.units[token] ~= nil end
    env.UnitName = function(token) return Unit(token).name, Unit(token).realm end
    env.UnitNameUnmodified = env.UnitName
    env.UnitGUID = function(token) return Unit(token).guid end
    env.UnitClass = function(token) return Unit(token).class, Unit(token).class end
    env.UnitLevel = function(token) return Unit(token).level end
    env.UnitFactionGroup = function(token) return Unit(token).faction end
    env.GetGuildInfo = function(token) return Unit(token).guild, "Member", 1 end
    env.UnitIsDead = function(token) return Unit(token).dead == true end
    -- world.dead and world.ghost: the state of the user. world.Plate(n, unit) shows or hides a nameplate.
    env.UnitIsDeadOrGhost = function() return world.dead == true or world.ghost == true end
    env.UnitIsGhost = function() return world.ghost == true end
    world.plates = {}
    env.C_NamePlate = { GetNamePlateForUnit = function(token) return world.units[token] and world.plates[token] or nil end }
    function world.Plate(n, unit)
        local token = "nameplate" .. n
        world.plates[token] = world.plates[token] or NewWidget(world, "Frame", env.UIParent)
        if world.units[token] then world:Fire("NAME_PLATE_UNIT_REMOVED", token) end
        world.units[token] = unit
        if unit then world:Fire("NAME_PLATE_UNIT_ADDED", token) end
    end
    env.UnitIsEnemy = function(_, token) return Unit(token).enemy == true end
    env.UnitCanAttack = env.UnitIsEnemy
    env.GetPlayerInfoByGUID = function(guid)
        local p = world.byGUID[guid]
        if p then return "Class", p.class or "CLASS", "Race", p.race or "RACE", 2, p.name, p.realm end
    end
    env.GetRealZoneText = function() return world.zone or "Duskwood" end
    env.GetSubZoneText = function() return "" end
    env.GetRealmName = function() return "Forever PvP" end
    env.GetCVar = function() return nil end
    env.IsInInstance = function() return world.instance[1], world.instance[2] end
    env.C_PvP = {
        IsBattleground = function() return world.pvp.battleground == true end,
        IsArena = function() return world.pvp.arena == true end,
        IsMatchActive = function() return world.pvp.match == true end,
        GetZonePVPInfo = function() return "contested" end,
        IsWarModeActive = function() return false end,
        CanDisplayHonorableKills = function() return true end,
    }
    env.C_DeathRecap = {
        HasRecapEvents = function() return #world.recap > 0 end,
        GetRecapEvents = function() return world.recap end,
    }
    env.C_DamageMeter = {
        GetAvailableCombatSessions = function() return world.meter end,
        -- world.enemyDamage: list of { name, sourceGUID, spells = { { spellID, totalAmount, ... } } }, the enemies who took damage
        GetCombatSessionFromID = function(_, kind)
            if type(world.enemyDamage) == "table" and kind == 10 then return { combatSources = world.enemyDamage, durationSeconds = 23 } end
            return world.enemyDamage or { combatSources = {} }
        end,
        -- world.damageTaken: list of { unitName, unitClassFilename, ... } that damaged the player
        GetCombatSessionSourceFromID = function(_, kind, guid)
            if kind == 10 then
                for _, enemy in ipairs(world.enemyDamage) do
                    if enemy.sourceGUID == guid then return { combatSpells = enemy.spells } end
                end
                error("unknown enemy")
            end
            assert(kind == 8 and guid == world.units.player.guid, "wrong damage meter query")
            local spells = {}
            for i, details in ipairs(world.damageTaken or {}) do spells[i] = { spellID = i, combatSpellDetails = details } end
            return { combatSpells = spells }
        end,
    }
    env.C_AddOns = { GetAddOnMetadata = function() return "1.8.0" end }
    env.PlaySound = function(id) table.insert(world.sounds, id); world.handle = (world.handle or 0) + 1; return true, world.handle end
    env.PlaySoundFile = function(path, channel)
        assert(channel == "SFX", "wrong sound channel")
        table.insert(world.sounds, path:match("([^\\]+)$")); world.handle = (world.handle or 0) + 1; return true, world.handle
    end
    env.StopSound = function(handle) table.insert(world.sounds, "stop" .. handle) end
    env.C_Timer = {
        After = function(delay, fn) table.insert(world.timers, { at = world.now + delay, fn = fn }) end,
        NewTicker = function(seconds, fn) local t = { every = seconds, at = world.now + seconds, fn = fn }; table.insert(world.tickers, t); return t end,
    }

    -- world.place = { mapId, x, y }; world.invited and world.asked record what a click did.
    world.markers, world.invited, world.asked = {}, {}, {}
    env.C_Map = {
        GetBestMapForUnit = function(token) assert(token == "player"); return world.place and world.place[1] end,
        GetPlayerMapPosition = function(_, token)
            assert(token == "player")
            local place = world.place
            return place and place[2] and { GetXY = function() return place[2], place[3] end } or nil
        end,
        CanSetUserWaypointOnMap = function() return world.noMarkers ~= true end,
        SetUserWaypoint = function(point) table.insert(world.markers, point) return true end,
    }
    -- world.maps[id] = { mapType, parentMapID, name }
    if world.maps then env.C_Map.GetMapInfo = function(id) return world.maps[id] end end
    env.UnitTokenFromGUID = function(guid) for token, unit in pairs(world.units) do if unit.guid == guid then return token end end end
    world.whispers = {}
    env.ChatFrameUtil = { SendTell = function(name) table.insert(world.whispers, name) end }
    env.UiMapPoint = { CreateFromCoordinates = function(mapId, x, y) return { uiMapID = mapId, x = x, y = y } end }
    env.C_PartyInfo = {
        InviteUnit = function(name) table.insert(world.invited, name) end,
        RequestInviteFromUnit = function(name) table.insert(world.asked, name) end,
        IsPartyFull = function() return world.fullGroup == true end,
    }

    env.UnitIsUnit = function(a, b) return world.units[a] ~= nil and world.units[a] == world.units[b] end
    env.UnitAffectingCombat = function() return world.combat == true end
    env.UnitPhaseReason = function(token) return Unit(token).phase end
    env.GetNumGuildMembers = function() return #(world.roster or {}) end
    -- The first name in the list is the guild master, the second an officer. world.ranks[name] overrides it.
    env.GetGuildRosterInfo = function(index)
        local name = world.roster[index]
        return name, "Rank", (world.ranks or {})[name] or math.min(index - 1, 2), 60
    end
    env.C_GuildInfo = { GuildRoster = function() end }
    env.Enum.TooltipDataType = { Unit = 2 }
    env.TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) assert(kind == 2); world.unitTooltip = fn end }
    -- world.send(text, channel, target) returns a result code. Without it, every message is accepted and lost.
    world.outbox = {}
    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function(prefix) world.prefix = prefix; return 0 end,
        InChatMessagingLockdown = function() return world.lockdown == true end,
        SendAddonMessage = function(prefix, text, channel, target)
            assert(#prefix <= 16 and #text <= 255, "message too long")
            table.insert(world.outbox, { text = text, channel = channel, target = target })
            return world.send and world.send(text, channel, target) or 0
        end,
    }

    function world:Load(root, files, addonName, ns)
        for _, file in ipairs(files) do
            local chunk = assert(loadfile(root .. "/" .. file))
            setfenv(chunk, env)
            chunk(addonName, ns)
        end
    end
    function world:Fire(event, ...)
        for _, frame in ipairs(self.registered[event] or {}) do frame:Run("OnEvent", event, ...) end
    end
    --- Moves time forward in quarter seconds, running timers, tickers and OnUpdate of visible frames.
    function world:Advance(seconds)
        for _ = 1, seconds * 4 do
            self.now = self.now + 0.25
            local due -- run in the order they were started, like messages of one sender in the game
            for i = #self.timers, 1, -1 do
                if self.timers[i].at <= self.now then
                    due = due or {}
                    due[#due + 1] = table.remove(self.timers, i)
                end
            end
            for i = due and #due or 0, 1, -1 do due[i].fn() end
            for _, ticker in ipairs(self.tickers) do
                if ticker.at <= self.now then ticker.at = ticker.at + ticker.every; ticker.fn() end
            end
            for _, widget in ipairs(self.updated) do
                if widget.scripts.OnUpdate and widget:IsVisible() then widget.scripts.OnUpdate(widget, 0.25) end
            end
        end
        self.now = math.floor(self.now)
    end
    function world:Slash(command, message)
        for id, handler in pairs(env.SlashCmdList) do
            local i = 1
            while env["SLASH_" .. id .. i] do
                if env["SLASH_" .. id .. i] == command then handler(message or ""); return end
                i = i + 1
            end
        end
        error("no slash command " .. command)
    end
    --- Text of every visible label and button below `root`, sorted.
    function world:VisibleText(root)
        local texts = {}
        local function Walk(widget)
            if not widget.shown then return end
            if widget.shownText and widget.shownText ~= "" and widget.kind ~= "EditBox" then texts[#texts + 1] = widget.shownText end
            for _, child in ipairs(widget.children) do Walk(child) end
        end
        Walk(root)
        table.sort(texts)
        return texts
    end
    --- First visible button labelled `text`; without an exact match, the first one containing it.
    --- Labels are the button's own text or one of its font strings.
    function world:Button(text)
        local partial
        local function Walk(widget)
            if not widget.shown then return nil end
            if widget.scripts.OnClick then
                local labels = { widget.shownText or type(widget.label) == "string" and widget.label or "" } -- icon buttons only have a label
                for _, child in ipairs(widget.children) do
                    if child.kind == "FontString" then labels[#labels + 1] = child.shownText end
                end
                for _, label in ipairs(labels) do
                    if label == text then return widget end
                    if label:find(text, 1, true) then partial = partial or widget end
                end
            end
            for _, child in ipairs(widget.children) do
                local found = Walk(child)
                if found then return found end
            end
        end
        return Walk(env.UIParent) or partial
    end
    --- Runs every OnEnter / OnLeave below root, to prove that no tooltip raises an error.
    function world:HoverAll(root)
        local count = 0
        local function Walk(widget)
            if not widget.shown then return end
            if widget.scripts.OnEnter then
                count = count + 1
                widget:Run("OnEnter")
                widget:Run("OnLeave")
            end
            for _, child in ipairs(widget.children) do Walk(child) end
        end
        Walk(root)
        return count
    end
    return world
end

return Mock
