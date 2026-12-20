-- GrudgeHyper UI/TargetBadgeView.lua
-- Look and motion of the target badge: a round emblem beside the target's portrait with a small name plate behind
-- it. What it says comes from Domain/TargetMarks.lua.
local _, ns = ...

local Assets, Icons = ns.Assets, ns.Icons

-- The plate image is 512 x 128 and shown at 232 x 58. The opening of its socket is 34 wide and 29.5 from the left;
-- the emblem is a little larger, so it covers the inner edge and leaves the ring visible.
local WIDTH, HEIGHT, EMBLEM, EMBLEM_X, SOCKET = 232, 58, 41, 29.5, 48
local TEXT_X, TEXT_WIDTH = 60, 142
-- Space the game keeps for its own elements: the target of the target below the frame, buffs shown above it.
local TARGET_OF_TARGET_HEIGHT, BUFFS_HEIGHT = 46, 46

-- Where the middle of the socket goes, measured from a corner of the 232 x 100 target frame. The portrait's middle
-- is 55 from its right edge. radius: of the socket at the chosen size. flipped: the plate points to the left.
local SIDES = {
    -- Beside the portrait, above the PvP and level circles.
    RIGHT = { corner = "TOPRIGHT", at = function(radius) return radius - 16, -38 end },
    LEFT = { corner = "TOPLEFT", flipped = true, at = function(radius) return 18 - radius, -47 end },
    -- The socket stands on the portrait, the plate lies over the name.
    ABOVE = { corner = "TOPRIGHT", flipped = true, at = function(radius, space)
        return -55, radius - 4 + (space.buffsAbove and BUFFS_HEIGHT or 0)
    end },
    -- Right of the buffs and the cast bar.
    BELOW = { corner = "TOPRIGHT", at = function(radius, space)
        return radius - 39, -97 - radius - (space.targetOfTarget and TARGET_OF_TARGET_HEIGHT or 0)
    end },
}

--- deps: widgets, safeApi
function ns.CreateTargetBadgeView(deps)
    local widgets, api = deps.widgets, deps.safeApi
    local view = {}
    local badge

    -- Follows the size the user gave the target frame.
    local function EffectiveScale(frame)
        local ok, scale = api.Call(frame.GetEffectiveScale, frame)
        return ok and api.ToNumber(scale) or nil
    end

    local function Place(side, size)
        badge:ClearAllPoints()
        if not TargetFrame then
            badge:SetScale(size)
            badge:SetPoint("CENTER", UIParent, "CENTER", 140, 120)
            return
        end
        local target, parent = EffectiveScale(TargetFrame), EffectiveScale(UIParent)
        badge:SetScale(size * (target and parent and target > 0 and parent > 0 and target / parent or 1))
        local x, y = side.at(SOCKET / 2 * size, {
            targetOfTarget = api.QueryBool(GetCVarBool, "showTargetOfTarget") == true,
            buffsAbove = TargetFrame.buffsOnTop == true,
        })
        -- Offsets count in the badge's own, scaled units.
        badge:SetPoint(side.flipped and "RIGHT" or "LEFT", TargetFrame, side.corner,
            x / size + (side.flipped and EMBLEM_X or -EMBLEM_X), y / size)
    end

    -- Mirrors everything that is not symmetric, so the socket is always next to the target frame.
    local function Arrange(flipped)
        if badge.flipped == flipped then return end
        badge.flipped = flipped
        local edge, sign = flipped and "RIGHT" or "LEFT", flipped and -1 or 1
        for _, texture in ipairs({ badge.plate, badge.glow }) do
            texture:SetTexCoord(flipped and 1 or 0, flipped and 0 or 1, 0, 1)
        end
        for _, texture in ipairs({ badge.halo, badge.emblem }) do
            texture:ClearAllPoints()
            texture:SetPoint("CENTER", badge, edge, EMBLEM_X * sign, 0)
        end
        badge.mark:ClearAllPoints()
        badge.mark:SetPoint("CENTER", badge.emblem, "CENTER", 16 * sign, -16)
        for text, y in pairs({ [badge.heading] = 6, [badge.line] = -7 }) do
            text:ClearAllPoints()
            text:SetPoint(edge, badge, edge, TEXT_X * sign, y)
            text:SetJustifyH(edge)
        end
        if badge.strip then
            badge.strip:ClearAllPoints()
            badge.strip:SetPoint("TOPLEFT", badge, "TOPLEFT", flipped and 0 or EMBLEM_X, -11)
            badge.strip:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", flipped and -EMBLEM_X or 0, 11)
        end
    end

    local function Texture(layer, sublevel, path)
        local texture = badge:CreateTexture(nil, layer, nil, sublevel)
        return texture, path == nil or texture:SetTexture(path) ~= false
    end

    -- Shown until the plate's image exists: a dark strip between two colored lines.
    local function CreatePlainPlate()
        local strip = Texture("BACKGROUND", 0)
        badge.strip = strip
        strip:SetColorTexture(0.06, 0.045, 0.035, 0.88)
        badge.lines = {}
        for i, side in ipairs({ "TOP", "BOTTOM" }) do
            local line = Texture("BORDER", 0)
            line:SetHeight(1)
            line:SetPoint(side .. "LEFT", strip, side .. "LEFT", 0, 0)
            line:SetPoint(side .. "RIGHT", strip, side .. "RIGHT", 0, 0)
            badge.lines[i] = line
        end
    end

    local function CreateMotion()
        badge.appear = badge:CreateAnimationGroup()
        local fade = badge.appear:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        fade:SetDuration(0.18)
        badge.breathe = badge.halo:CreateAnimationGroup()
        badge.breathe:SetLooping("BOUNCE")
        local pulse = badge.breathe:CreateAnimation("Alpha")
        pulse:SetFromAlpha(1)
        pulse:SetToAlpha(0.35)
        pulse:SetDuration(1.1)
        pulse:SetSmoothing("IN_OUT")
    end

    local function Create(fillTooltip)
        badge = CreateFrame("Frame", ns.FRAME_PREFIX .. "TargetBadge", UIParent)
        badge:SetSize(WIDTH, HEIGHT)
        badge:SetFrameStrata("MEDIUM")
        badge:SetClampedToScreen(true)
        badge:Hide()

        local plate, hasPlate = Texture("BACKGROUND", 0, Assets.TB_PLATE)
        plate:SetAllPoints()
        plate:SetShown(hasPlate)
        if not hasPlate then CreatePlainPlate() end
        local glow, hasGlow = Texture("BORDER", 1, Assets.TB_PLATE_GLOW)
        glow:SetAllPoints()
        glow:SetBlendMode("ADD")
        glow:SetShown(hasPlate and hasGlow)
        local halo, hasHalo = Texture("ARTWORK", 0, Assets.VH_RANK_GLOW)
        halo:SetSize(SOCKET * 1.5, SOCKET * 1.5)
        halo:SetBlendMode("ADD")
        halo:SetShown(hasHalo)
        badge.plate, badge.glow, badge.halo = plate, glow, halo

        badge.emblem = Texture("ARTWORK", 1)
        badge.emblem:SetSize(EMBLEM, EMBLEM)
        badge.mark = Texture("OVERLAY", 1)
        badge.mark:SetSize(20, 20)
        Icons.Apply(badge.mark, Icons.GRUDGE_MARK)

        badge.heading = widgets.CreateText(badge, "GameFontNormal", "LEFT", badge, "LEFT", TEXT_X, 6, TEXT_WIDTH)
        badge.line = widgets.CreateText(badge, "GameFontHighlightSmall", "LEFT", badge, "LEFT", TEXT_X, -7, TEXT_WIDTH)
        CreateMotion()
        badge:EnableMouse(true)
        widgets.AddTooltip(badge, "ANCHOR_RIGHT", fillTooltip)
        -- Only the tooltip needs the mouse; clicks go through to the world.
        if type(badge.SetMouseClickEnabled) == "function" then badge:SetMouseClickEnabled(false) end
    end

    --- mark: from TargetMarks.Describe. isNew: another player or another kind, so it fades in. sideId: a key of
    --- SIDES. size: 1 is the full size.
    function view.Show(mark, isNew, sideId, size, fillTooltip)
        if not badge then Create(fillTooltip) end
        local side = SIDES[sideId] or SIDES.RIGHT
        Arrange(side.flipped == true)
        Place(side, size)
        local r, g, b = mark.rgb[1], mark.rgb[2], mark.rgb[3]
        Icons.Apply(badge.emblem, Icons.TargetEmblem(mark.id))
        badge.mark:SetShown(mark.marked)
        badge.heading:SetText(mark.heading)
        badge.heading:SetTextColor(r, g, b)
        badge.line:SetText(mark.line)
        badge.glow:SetVertexColor(r, g, b, 0.9)
        badge.halo:SetVertexColor(r, g, b, 0.5)
        for _, line in ipairs(badge.lines or {}) do line:SetColorTexture(r, g, b, 0.75) end
        badge:Show()
        if isNew then
            badge.appear:Stop()
            badge.appear:Play()
            badge.breathe:Stop()
            if mark.pulse then badge.breathe:Play() end
        end
    end

    function view.Hide()
        if badge then
            badge.breathe:Stop()
            badge:Hide()
        end
    end

    return view
end
