-- GrudgeHyper UI/KillBannerView.lua
-- Look and motion of the kill banner, shared by every kind of kill. The emblem drops in and hits, the plate
-- unrolls from behind it, the points count up while the rank bar fills, then a light sweeps over the plate.
-- The whole motion is a function of the time since the start: Render(t) draws any moment of it. It runs only
-- while the banner is visible, and the banner never takes mouse clicks.
local _, ns = ...

local Assets = ns.Assets
local WIDTH, HEIGHT = 526, 166
local STILL_AT = 1.15 -- the moment shown while the user moves the banner
local CENTER_X, CENTER_Y = 82, -83 -- middle of the emblem
local EMBLEM, CREST, BURST = 120, 164, 250
local PLATE_WIDTH, PLATE_HEIGHT = 500, 125
local SOCKET = 57 -- middle of the plate's round socket, which holds the emblem
-- The calm leather of the plate, to the right of the crest and left of the corner fittings.
local TEXT_X, TEXT_WIDTH, BAR_WIDTH, BAR_HEIGHT = 140, 298, 298, 5
local LEATHER_BOTTOM = -36 -- below the middle of the plate
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local SOFT_RING = "Interface\\Buttons\\UI-ActionButton-Border"

-- Seconds since the start.
local HIT, UNROLL, COUNT, SWEEP = 0.16, 0.20, 0.55, 1.20
local UNROLL_SECONDS, COUNT_SECONDS, SWEEP_SECONDS, EXIT_SECONDS = 0.45, 0.60, 0.65, 0.45
local SHORTEST = 1.35 -- a banner that has to make room is shown at least this long
local LONGEST_FRAME = 0.1 -- a stutter slows the motion down instead of skipping it

-- Rising embers: start x from the middle of the emblem, drift, rise, life in seconds, delay, size.
local EMBERS = {
    { 34, -10, 66, 1.5, 0.00, 13 }, { 70, 12, 58, 1.8, 0.10, 10 }, { 112, -6, 74, 1.6, 0.35, 12 },
    { 158, 9, 52, 1.9, 0.60, 9 }, { 204, -12, 68, 1.7, 0.25, 11 }, { 250, 8, 60, 1.5, 0.75, 13 },
    { 296, -8, 70, 1.9, 0.45, 9 }, { 340, 14, 56, 1.6, 0.15, 12 }, { 384, -10, 64, 1.8, 0.55, 10 },
}

-- Easing ---------------------------------------------------------------------------------------------

-- Progress from 0 to 1 of a step that begins at `start`.
local function Step(t, start, duration)
    return math.max(0, math.min(1, (t - start) / duration))
end

local function Out(p, power)
    return 1 - (1 - p) ^ power
end

-- Runs a little too far, then settles.
local function OutBack(p)
    return 1 + 2.4 * (p - 1) ^ 3 + 1.4 * (p - 1) ^ 2
end

-- 0 before `start`, 1 at it, then fading.
local function Flash(t, start, speed)
    return t < start and 0 or math.exp(-speed * (t - start))
end

-- Optional methods: a client without them shows the banner without that detail.
local function Try(region, method, ...)
    if type(region[method]) == "function" then
        region[method](region, ...)
    end
end

--- deps: widgets, notices
function ns.CreateKillBannerView(deps)
    local widgets = deps.widgets
    local view = {}
    local isStill, placeX, placeY = false, 0, 0
    local ui, content, onFinished
    local now, fadeAt = 0, 0

    -- Construction -----------------------------------------------------------------------------------

    -- Returns the texture and whether it shows `path`; otherwise it shows `standIn`, if there is one.
    local function CreateArt(parent, layer, subLevel, path, isLight, standIn)
        local art = parent:CreateTexture(nil, layer, nil, subLevel)
        -- Without this, slowly moving art jumps from pixel to pixel.
        Try(art, "SetSnapToPixelGrid", false)
        Try(art, "SetTexelSnappingBias", 0)
        local exists = path ~= nil and art:SetTexture(path) ~= false
        if not exists and standIn then art:SetTexture(standIn) end
        if isLight then art:SetBlendMode("ADD") end
        return art, exists
    end

    local function CreateLayer(parent, level)
        local layer = CreateFrame("Frame", nil, parent)
        layer:SetAllPoints()
        layer:SetFrameLevel(ui.root:GetFrameLevel() + level)
        return layer
    end

    local function BuildPlate(root)
        -- Cuts off everything beyond its width, so growing it unrolls the plate together with its text.
        local clip = CreateFrame("Frame", nil, root)
        clip:SetFrameLevel(root:GetFrameLevel() + 1)
        Try(clip, "SetClipsChildren", true)
        local plate = CreateFrame("Frame", nil, clip)
        plate:SetSize(PLATE_WIDTH, PLATE_HEIGHT)
        ui.clip, ui.plate = clip, plate
        local art, exists = CreateArt(plate, "BACKGROUND", 1, Assets.KB_PLATE)
        art:SetAllPoints()
        if not exists then
            art:Hide()
            local box = CreateFrame("Frame", nil, plate, "BackdropTemplate")
            box:SetPoint("TOPLEFT", plate, "TOPLEFT", 0, -10)
            box:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", 0, 10)
            box:SetFrameLevel(root:GetFrameLevel() + 2)
            widgets.ApplyBackdrop(box, { edge = 14, inset = 4, bg = { 0.09, 0.05, 0.04, 0.94 }, border = { 0.72, 0.50, 0.22, 0.95 } })
        end

        local face = CreateFrame("Frame", nil, plate)
        face:SetAllPoints()
        face:SetFrameLevel(root:GetFrameLevel() + 3)
        ui.glow, exists = CreateArt(face, "BACKGROUND", 2, Assets.KB_PLATE_GLOW, true, "Interface\\Buttons\\WHITE8X8")
        ui.glowStrength = exists and 1 or 0.2
        ui.glow:SetPoint("TOPLEFT", plate, "TOPLEFT", exists and 0 or 4, exists and 0 or -14)
        ui.glow:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", exists and 0 or -4, exists and 0 or 14)
        -- Light and embers stay behind the text.
        ui.sweep = CreateArt(face, "BORDER", 1, Assets.KB_SHINE, true, SPARK)
        ui.sweep:SetSize(96, PLATE_HEIGHT - 20)
        ui.embers = {}
        for i in ipairs(EMBERS) do
            ui.embers[i] = CreateArt(face, "BORDER", 2, Assets.KB_EMBER, true, SPARK)
        end

        -- { text, y, time it appears }
        ui.lines = {
            { widgets.CreateText(face, "GameFontNormalLarge", "TOPLEFT", face, "TOPLEFT", TEXT_X, -30, 218), -30, 0.30 },
            { widgets.CreateText(face, "GameFontHighlight", "TOPLEFT", face, "TOPLEFT", TEXT_X, -50, TEXT_WIDTH), -50, 0.37 },
            { widgets.CreateText(face, "GameFontHighlightSmall", "TOPLEFT", face, "TOPLEFT", TEXT_X, -67, TEXT_WIDTH), -67, 0.44 },
        }
        ui.points = widgets.CreateText(face, "GameFontNormalLarge", "TOPRIGHT", face, "TOPRIGHT", TEXT_X + TEXT_WIDTH - PLATE_WIDTH, -30, 80)
        ui.points:SetJustifyH("RIGHT")
        root.titleText, root.victimText, root.subText = ui.lines[1][1], ui.lines[2][1], ui.lines[3][1]
        root.pointsText = ui.points

        ui.track = face:CreateTexture(nil, "ARTWORK", nil, 1)
        ui.track:SetPoint("TOPLEFT", face, "TOPLEFT", TEXT_X, -84)
        ui.track:SetSize(BAR_WIDTH, BAR_HEIGHT)
        ui.track:SetColorTexture(0.02, 0.015, 0.01, 0.9)
        ui.fill = CreateArt(face, "ARTWORK", 2, Assets.VH_BAR_FILL, false, "Interface\\TargetingFrame\\UI-StatusBar")
        ui.fill:SetPoint("LEFT", ui.track, "LEFT", 0, 0)
        ui.tip = CreateArt(face, "ARTWORK", 3, SPARK, true)
        ui.tip:SetSize(14, 20)
        ui.tip:SetPoint("CENTER", ui.fill, "RIGHT", 0, 0)
    end

    local function BuildEmblem(root)
        local front = CreateLayer(root, 6)
        ui.burst = CreateArt(root, "BACKGROUND", 1, Assets.KB_BURST, true, Assets.VH_RANK_GLOW)
        -- Over the plate, behind the emblem.
        ui.crest, ui.hasCrest = CreateArt(CreateLayer(root, 4), "ARTWORK", 1, Assets.KB_CREST)
        ui.ring = CreateArt(front, "BACKGROUND", 1, Assets.KB_RING, true, SOFT_RING)
        ui.emblem = CreateArt(front, "ARTWORK", 1)
        for _, art in ipairs({ ui.burst, ui.crest, ui.ring, ui.emblem }) do
            art:SetPoint("CENTER", root, "TOPLEFT", CENTER_X, CENTER_Y)
        end
    end

    local function BuildEdge(root)
        ui.edge = CreateArt(CreateLayer(root, 5), "OVERLAY", 1, Assets.KB_SHINE, true, SPARK)
        ui.edge:SetSize(48, PLATE_HEIGHT)
        ui.edge:SetPoint("CENTER", ui.clip, "RIGHT", 0, 0)
    end

    local function Build()
        local root = CreateFrame("Frame", ns.FRAME_PREFIX .. "KillBanner", UIParent)
        root:SetSize(WIDTH, HEIGHT)
        root:SetFrameStrata("HIGH")
        root:SetFrameLevel(22)
        root:EnableMouse(false)
        root:Hide()
        ui = { root = root }
        BuildPlate(root)
        BuildEmblem(root)
        BuildEdge(root)
        root:SetClampedToScreen(true)
        root:SetScript("OnUpdate", function(_, elapsed)
            if isStill then return end
            now = now + math.min(elapsed, LONGEST_FRAME)
            if now >= fadeAt + EXIT_SECONDS then
                view.Stop()
                onFinished()
            else
                view.Render(now)
            end
        end)
    end

    -- Motion -----------------------------------------------------------------------------------------

    local function Place(art, size, alpha)
        art:SetSize(size, size)
        art:SetAlpha(alpha)
    end

    local function RenderEmblem(t)
        local drop, sinceHit = Step(t, 0, HIT), math.max(0, t - HIT)
        -- Falls faster and faster, then gives way and springs back.
        local scale = drop < 1 and 1.7 - 0.7 * drop * drop or 1 - 0.09 * math.exp(-8 * sinceHit) * math.sin(24 * sinceHit)
        Place(ui.emblem, EMBLEM * scale, Out(drop, 2))
        local ring = Step(t, HIT, 0.5)
        Place(ui.ring, 90 + 160 * Out(ring, 3), ring > 0 and 0.85 * (1 - ring) ^ 2 or 0)
        -- A flash that calms down to a slow, quiet pulse.
        Place(ui.burst, BURST * (0.75 + 0.25 * Out(ring, 3)), Step(t, HIT - 0.04, 0.08)
            * (0.34 + 0.55 * math.exp(-4 * sinceHit) + 0.06 * math.sin(2.4 * sinceHit)))
        Try(ui.burst, "SetRotation", 0.14 * t)
        local crest = content.grand and ui.hasCrest and Step(t, UNROLL, 0.42) or 0
        Place(ui.crest, CREST * (0.65 + 0.35 * OutBack(crest)), crest)
    end

    local function RenderPlate(t)
        local open = Out(Step(t, UNROLL, UNROLL_SECONDS), 4)
        -- Opens from the socket to both sides while the plate itself stays in place.
        ui.clip:SetSize(math.max(1, PLATE_WIDTH * open), PLATE_HEIGHT)
        ui.clip:SetPoint("TOPLEFT", ui.root, "TOPLEFT", CENTER_X - SOCKET * open, CENTER_Y + PLATE_HEIGHT / 2)
        ui.plate:SetPoint("TOPLEFT", ui.clip, "TOPLEFT", SOCKET * (open - 1), 0)
        ui.clip:SetAlpha(open > 0 and 1 or 0)
        ui.edge:SetAlpha(open > 0 and 0.95 * (1 - open) ^ 0.7 or 0)
        ui.glow:SetAlpha(ui.glowStrength * math.min(1, 0.30 + 0.60 * Flash(t, UNROLL, 3) + 0.45 * Flash(t, SWEEP, 4)))
        for _, row in ipairs(ui.lines) do
            local shown = Out(Step(t, row[3], 0.28), 3)
            row[1]:SetPoint("TOPLEFT", TEXT_X - 16 * (1 - shown), row[2])
            row[1]:SetAlpha(shown)
        end
        local sweep = Step(t, SWEEP, SWEEP_SECONDS)
        ui.sweep:SetPoint("LEFT", -96 + (PLATE_WIDTH + 96) * sweep * sweep * (3 - 2 * sweep), 0)
        ui.sweep:SetAlpha(0.40 * math.max(0, math.sin(math.pi * sweep)))
    end

    local function RenderPoints(t)
        if not content.points then
            return
        end
        local counted = Out(Step(t, COUNT, COUNT_SECONDS), 3)
        ui.points:SetText(string.format("+%d VP", ns.Util.Round(content.points * counted)))
        ui.points:SetAlpha(Step(t, COUNT - 0.05, 0.12))
        Try(ui.points, "SetTextScale", 1 + 0.22 * Flash(t, COUNT + COUNT_SECONDS - 0.12, 9))
        local value = content.from + (content.to - content.from) * counted
        ui.fill:SetSize(math.max(1, BAR_WIDTH * value), BAR_HEIGHT)
        ui.fill:SetTexCoord(0, math.max(0.01, value), 0, 1)
        ui.tip:SetAlpha(0.9 * Step(t, COUNT, 0.1) * (1 - Step(t, COUNT + COUNT_SECONDS, 0.4)))
    end

    local function RenderEmbers(t)
        local strength = 0.34 + 0.41 * Flash(t, HIT, 0.9)
        for i, spec in ipairs(EMBERS) do
            local x, drift, rise, life, delay, size = unpack(spec)
            local age = t - HIT - delay
            local part = age > 0 and age % life / life or 0
            local ember = ui.embers[i]
            ember:SetPoint("CENTER", ui.root, "TOPLEFT", CENTER_X + x + drift * math.sin(3 * part),
                CENTER_Y + LEATHER_BOTTOM + rise * Out(part, 1.6))
            Place(ember, size * (1 - 0.5 * part), strength * math.max(0, math.sin(math.pi * part)))
        end
    end

    --- Draws the banner as it is `t` seconds after its start.
    function view.Render(t)
        RenderEmblem(t)
        RenderPlate(t)
        RenderPoints(t)
        RenderEmbers(t)
        local exit = Step(t, fadeAt, EXIT_SECONDS)
        ui.root:SetAlpha(1 - exit * exit)
        if not isStill then ui.root:SetPoint("TOP", UIParent, "TOP", placeX, placeY + 14 * exit * exit) end
    end

    -- Use --------------------------------------------------------------------------------------------

    local function Colorize(r, g, b)
        for _, art in ipairs({ ui.burst, ui.ring, ui.glow, ui.edge, ui.fill, ui.tip }) do
            art:SetVertexColor(r, g, b)
        end
        for _, ember in ipairs(ui.embers) do
            ember:SetVertexColor((r + 1) / 2, (g + 0.55) / 2, (b + 0.2) / 2)
        end
        -- Lighter than the glow, to stay readable on the dark plate.
        ui.lines[1][1]:SetTextColor(r + (1 - r) * 0.3, g + (1 - g) * 0.3, b + (1 - b) * 0.3)
    end

    --- moment: { id, rgb, seconds, grand, heading, line, victim, points, from, to }. points is nil for a kill that
    --- earned none; from and to are the rank progress (0 to 1) before and after. `finished` is called at the end,
    --- but not after Stop. Returns the longest time it can take.
    function view.Play(moment, finished)
        if not ui then Build() end
        isStill = false
        view.Arrange()
        content, onFinished = moment, finished
        now, fadeAt = 0, moment.seconds
        ns.Icons.Apply(ui.emblem, ns.Icons.KILL_EMBLEMS[moment.id])
        Colorize(unpack(moment.rgb))
        ui.lines[1][1]:SetText(moment.heading)
        ui.lines[2][1]:SetText(moment.victim)
        ui.lines[3][1]:SetText("|cffead4a5" .. moment.line .. "|r")
        for _, part in ipairs({ ui.points, ui.track, ui.fill, ui.tip }) do
            part:SetShown(moment.points ~= nil)
        end
        view.Render(0)
        ui.root:Show()
        return moment.seconds + EXIT_SECONDS
    end

    --- Lets the running banner leave early, because another one is waiting.
    function view.Hurry()
        fadeAt = math.min(fadeAt, math.max(now, SHORTEST))
    end

    function view.Stop()
        if ui then ui.root:Hide() end
    end

    -- Edit mode --------------------------------------------------------------------------------------

    function view.Frame() return ui and ui.root end

    --- Puts the banner where the user wants it.
    function view.Arrange()
        placeX, placeY = deps.notices.Place("banner")
        if not ui then return end
        ui.root:ClearAllPoints()
        ui.root:SetPoint("TOP", UIParent, "TOP", placeX, placeY)
    end

    --- Shows one moment of the banner without motion, until Stop.
    function view.ShowStill(moment)
        view.Play(moment, function() end)
        view.Render(STILL_AT)
        isStill = true
    end

    return view
end
