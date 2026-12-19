-- GrudgeHyper UI/KillBanner.lua
-- Cinematic banner for a killed Grudge List player. Presentation only: it reacts to KILL_RECORDED, after
-- the kill is stored and scored, and a failure here can never affect tracking.
--  * Built-in Blizzard textures only; decorative layers are optional.
--  * Animation helpers accept both the current and the older method names.
--  * AnimationGroups, no OnUpdate. A bounded queue (2 pending, 10 s freshness) handles close kills.
local _, ns = ...

local TEXTURES = {
    white = "Interface\\Buttons\\WHITE8X8",
    flare = "Interface\\Buttons\\UI-ActionButton-Border",
    spark = "Interface\\CastingBar\\UI-CastingBar-Spark",
    emblem = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
}

local TOTAL_SECONDS = 0.22 + 2.0 + 0.5 -- enter + hold + exit
local MAX_PENDING = 2
local MAX_AGE_SECONDS = 10

-- Sparks rising from the bottom edge: x offset, rise, duration, delay, colour.
local SPARKS = {
    { x = -150, dx = -14, dy = 46, dur = 1.30, delay = 0.05, r = 1.00, g = 0.45, b = 0.18 },
    { x = -100, dx = -8,  dy = 52, dur = 1.45, delay = 0.12, r = 0.98, g = 0.72, b = 0.25 },
    { x = -45,  dx = -4,  dy = 48, dur = 1.25, delay = 0.08, r = 1.00, g = 0.42, b = 0.20 },
    { x = 5,    dx = 3,   dy = 50, dur = 1.40, delay = 0.16, r = 0.98, g = 0.65, b = 0.22 },
    { x = 55,   dx = 8,   dy = 44, dur = 1.35, delay = 0.10, r = 1.00, g = 0.48, b = 0.16 },
    { x = 105,  dx = 14,  dy = 49, dur = 1.50, delay = 0.20, r = 0.95, g = 0.35, b = 0.15 },
    { x = 150,  dx = 18,  dy = 42, dur = 1.30, delay = 0.14, r = 1.00, g = 0.70, b = 0.28 },
    { x = -20,  dx = -2,  dy = 40, dur = 1.20, delay = 0.24, r = 1.00, g = 0.80, b = 0.35 },
}

-- ----------------------------------------------------------------------------
-- Animation helpers (tolerate API differences between client generations)
-- ----------------------------------------------------------------------------

local function SetAlphaRange(anim, from, to)
    if type(anim.SetFromAlpha) == "function" and type(anim.SetToAlpha) == "function" then
        anim:SetFromAlpha(from)
        anim:SetToAlpha(to)
    elseif type(anim.SetChange) == "function" then
        anim:SetChange(to - from)
    end
end

--- Returns false when this client offers no usable scale-animation API (the effect is skipped).
local function SetScaleRange(anim, from, to)
    if type(anim.SetScaleFrom) == "function" and type(anim.SetScaleTo) == "function" then
        anim:SetScaleFrom(from, from)
        anim:SetScaleTo(to, to)
        return true
    elseif type(anim.SetScale) == "function" then
        anim:SetScale(to / from, to / from)
        return true
    end
    return false
end

local function NewAnim(group, kind, order, duration, smoothing, delay)
    local anim = group:CreateAnimation(kind)
    anim:SetOrder(order)
    anim:SetDuration(duration)
    if smoothing and type(anim.SetSmoothing) == "function" then
        anim:SetSmoothing(smoothing)
    end
    if delay and delay > 0 and type(anim.SetStartDelay) == "function" then
        anim:SetStartDelay(delay)
    end
    return anim
end

local function NewGroup(region)
    local group = region:CreateAnimationGroup()
    if type(group.SetLooping) == "function" then
        group:SetLooping("NONE")
    end
    return group
end

--- deps: widgets, players, rivals, identity, environment, settings, sounds, clock, bus, log
function ns.CreateKillBanner(deps)
    local widgets, players, rivals, identity = deps.widgets, deps.players, deps.rivals, deps.identity
    local environment, settings, sounds = deps.environment, deps.settings, deps.sounds
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local killBanner = {}

    -- ----------------------------------------------------------------------------
    -- State
    -- ----------------------------------------------------------------------------

    local state = { busy = false, token = 0, resetting = false }
    local queue = {}
    local bannerFrame, buildFailed
    local FinishPlayback

    -- ----------------------------------------------------------------------------
    -- Banner construction (lazy, contained)
    -- ----------------------------------------------------------------------------

    local function StopGroup(group)
        if group and type(group.Stop) == "function" then
            group:Stop()
        end
    end

    local function ResetBannerVisuals(banner)
        if not banner then
            return
        end
        state.resetting = true
        StopGroup(banner.rootAnim)
        StopGroup(banner.glowAnim)
        StopGroup(banner.flareAnim)
        StopGroup(banner.emblemAnim)
        for _, p in ipairs(banner.particles or {}) do
            StopGroup(p.group)
            p.texture:SetAlpha(0)
        end
        state.resetting = false
        -- Restore every animated region to its idle state before the next play.
        banner.glow:SetAlpha(0)
        banner.flare:SetAlpha(0)
        banner.emblemFrame:SetScale(1)
        banner:SetScale(1)
        banner:SetAlpha(0)
        banner:Hide()
    end

    local function BuildParticle(banner, spec)
        local tex = banner:CreateTexture(nil, "OVERLAY", nil, 3)
        tex:SetSize(18, 18)
        tex:SetPoint("BOTTOM", banner, "BOTTOM", spec.x, 6)
        tex:SetTexture(TEXTURES.spark)
        tex:SetBlendMode("ADD")
        tex:SetVertexColor(spec.r, spec.g, spec.b)
        tex:SetAlpha(0)

        local group = NewGroup(tex)
        local fadeIn = NewAnim(group, "Alpha", 1, 0.22, nil, spec.delay)
        SetAlphaRange(fadeIn, 0, 0.95)
        local move = NewAnim(group, "Translation", 1, spec.dur, "OUT", spec.delay)
        move:SetOffset(spec.dx, spec.dy)
        local fadeOut = NewAnim(group, "Alpha", 2, 0.5, "IN")
        SetAlphaRange(fadeOut, 0.95, 0)
        return { texture = tex, group = group, spec = spec }
    end

    local function BuildBanner()
        local banner = CreateFrame("Frame", ns.FRAME_PREFIX .. "KillBanner", UIParent, "BackdropTemplate")
        banner:SetSize(410, 94)
        -- Sits above the Vengeance toast (which is anchored lower) so the two never overlap.
        banner:SetPoint("TOP", UIParent, "TOP", 0, -90)
        banner:SetFrameStrata("HIGH")
        banner:SetFrameLevel(22)
        banner:EnableMouse(false)
        banner:SetAlpha(0)
        banner:Hide()

        widgets.ApplyBackdrop(banner, { edge = 14, inset = 4, bg = { 0.09, 0.04, 0.03, 0.92 }, border = { 0.72, 0.44, 0.18, 0.85 } })

        -- Ambient ember backlight (additive tint over the whole banner).
        local glow = banner:CreateTexture(nil, "BACKGROUND", nil, 2)
        glow:SetPoint("TOPLEFT", banner, "TOPLEFT", 4, -4)
        glow:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT", -4, 4)
        glow:SetTexture(TEXTURES.white)
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(0.95, 0.36, 0.10, 0.34)
        glow:SetAlpha(0)
        banner.glow = glow

        -- Emblem (skull icon) with a thin gold ring.
        local emblemFrame = CreateFrame("Frame", nil, banner, "BackdropTemplate")
        emblemFrame:SetSize(54, 54)
        emblemFrame:SetPoint("LEFT", banner, "LEFT", 16, 1)
        emblemFrame:EnableMouse(false)
        widgets.ApplyBackdrop(emblemFrame, { border = { 0.96, 0.68, 0.22, 0.9 } })
        local emblem = emblemFrame:CreateTexture(nil, "ARTWORK")
        emblem:SetPoint("TOPLEFT", emblemFrame, "TOPLEFT", 5, -5)
        emblem:SetPoint("BOTTOMRIGHT", emblemFrame, "BOTTOMRIGHT", -5, 5)
        emblem:SetTexture(TEXTURES.emblem)
        emblem:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        banner.emblemFrame = emblemFrame

        -- Impact flare behind the emblem.
        local flare = banner:CreateTexture(nil, "OVERLAY", nil, 2)
        flare:SetSize(104, 104)
        flare:SetPoint("CENTER", emblemFrame, "CENTER", 0, 0)
        flare:SetTexture(TEXTURES.flare)
        flare:SetBlendMode("ADD")
        flare:SetVertexColor(1.0, 0.62, 0.22)
        flare:SetAlpha(0)
        banner.flare = flare

        -- Divider rule and text.
        local rule = banner:CreateTexture(nil, "ARTWORK", nil, 3)
        rule:SetSize(310, 1)
        rule:SetPoint("TOPLEFT", emblemFrame, "TOPRIGHT", 14, -27)
        rule:SetColorTexture(0.96, 0.68, 0.22, 0.72)

        banner.titleText = widgets.CreateText(banner, "GameFontNormalLarge", "TOPLEFT", emblemFrame, "TOPRIGHT", 14, -4, 310)
        banner.titleText:SetJustifyH("LEFT")
        banner.victimText = widgets.CreateText(banner, "GameFontHighlight", "TOPLEFT", rule, "BOTTOMLEFT", 0, -5, 310)
        banner.victimText:SetJustifyH("LEFT")
        banner.subText = widgets.CreateText(banner, "GameFontDisableSmall", "TOPLEFT", banner.victimText, "BOTTOMLEFT", 0, -3, 310)
        banner.subText:SetJustifyH("LEFT")

        -- Sparks (optional decoration; each is isolated).
        banner.particles = {}
        for _, spec in ipairs(SPARKS) do
            local ok, particle = pcall(BuildParticle, banner, spec)
            if ok and particle then
                banner.particles[#banner.particles + 1] = particle
            end
        end

        -- Root timeline: enter (fade + small pop) -> hold -> exit (fade + drift).
        local root = NewGroup(banner)
        local enter = NewAnim(root, "Alpha", 1, 0.22, "OUT")
        SetAlphaRange(enter, 0, 1)
        local pop = NewAnim(root, "Scale", 1, 0.22, "OUT")
        if not SetScaleRange(pop, 0.92, 1.0) then
            pop:SetDuration(0.01)
        end
        local hold = NewAnim(root, "Alpha", 2, 2.0)
        SetAlphaRange(hold, 1, 1)
        local exitFade = NewAnim(root, "Alpha", 3, 0.5, "IN")
        SetAlphaRange(exitFade, 1, 0)
        local drift = NewAnim(root, "Translation", 3, 0.5, "IN")
        drift:SetOffset(0, 12)
        root:SetScript("OnFinished", function(_, requested)
            if requested or state.resetting then
                return
            end
            FinishPlayback()
        end)
        banner.rootAnim = root

        -- Ambient glow pulse.
        local glowAnim = NewGroup(glow)
        local glowUp = NewAnim(glowAnim, "Alpha", 1, 0.35)
        SetAlphaRange(glowUp, 0, 1)
        local glowDown = NewAnim(glowAnim, "Alpha", 2, 1.9)
        SetAlphaRange(glowDown, 1, 0.35)
        local glowOut = NewAnim(glowAnim, "Alpha", 3, 0.45)
        SetAlphaRange(glowOut, 0.35, 0)
        banner.glowAnim = glowAnim

        -- Impact flare: quick flash that expands and fades.
        local flareAnim = NewGroup(flare)
        local flashIn = NewAnim(flareAnim, "Alpha", 1, 0.14)
        SetAlphaRange(flashIn, 0, 1)
        local flashGrow = NewAnim(flareAnim, "Scale", 1, 0.5, "OUT")
        if not SetScaleRange(flashGrow, 0.6, 1.25) then
            flashGrow:SetDuration(0.01)
        end
        local flashOut = NewAnim(flareAnim, "Alpha", 2, 0.45)
        SetAlphaRange(flashOut, 1, 0)
        banner.flareAnim = flareAnim

        -- Emblem punch.
        local emblemAnim = NewGroup(emblemFrame)
        local punchUp = NewAnim(emblemAnim, "Scale", 1, 0.2, "OUT")
        local okUp = SetScaleRange(punchUp, 1.0, 1.16)
        local punchDown = NewAnim(emblemAnim, "Scale", 2, 0.2, "IN_OUT")
        local okDown = SetScaleRange(punchDown, 1.16, 1.0)
        if not (okUp and okDown) then
            punchUp:SetDuration(0.01)
            punchDown:SetDuration(0.01)
        end
        banner.emblemAnim = emblemAnim

        return banner
    end

    local function GetBanner()
        if bannerFrame or buildFailed then
            return bannerFrame
        end
        local ok, result = pcall(BuildBanner)
        if ok and result then
            bannerFrame = result
            return result
        end
        buildFailed = true
        log.ReportError("Kill banner build", result)
        return nil
    end

    -- ----------------------------------------------------------------------------
    -- Playback + queue
    -- ----------------------------------------------------------------------------

    local PlayNext

    FinishPlayback = function()
        if not state.busy then
            return
        end
        state.busy = false
        state.token = state.token + 1
        ResetBannerVisuals(bannerFrame)
        PlayNext()
    end

    local function StartPlayback(payload)
        local banner = GetBanner()
        if not banner then
            -- Banner unavailable: fall back to the text toast so the kill is still acknowledged.
            bus.Publish(ns.Events.TOAST, payload.heading, payload.victim, { 0.96, 0.68, 0.22 })
            return
        end

        ResetBannerVisuals(banner)
        banner.titleText:SetText("|cffffaa33" .. payload.heading .. "|r")
        banner.victimText:SetText(payload.victim)
        banner.subText:SetText(payload.sub)

        state.busy = true
        state.token = state.token + 1
        local myToken = state.token

        banner:SetAlpha(0)
        banner:Show()
        banner.rootAnim:Play()
        banner.glowAnim:Play()
        banner.flareAnim:Play()
        banner.emblemAnim:Play()
        for _, p in ipairs(banner.particles) do
            p.group:Play()
        end

        if settings.Get("killBannerSound") then
            sounds.Play()
        end

        -- Safety net: if the client never reports the animation as finished, clean up anyway.
        clock.After(TOTAL_SECONDS + 1.5, function()
            if state.busy and state.token == myToken then
                FinishPlayback()
            end
        end)
    end

    PlayNext = function()
        while #queue > 0 do
            local payload = table.remove(queue, 1)
            if (clock.Now() - payload.t) <= MAX_AGE_SECONDS then
                StartPlayback(payload)
                return
            end
        end
    end

    local function Enqueue(payload)
        if state.busy then
            queue[#queue + 1] = payload
            while #queue > MAX_PENDING do
                table.remove(queue, 1) -- keep the newest; stale notices are worthless
            end
        else
            StartPlayback(payload)
        end
    end

    -- ----------------------------------------------------------------------------
    -- Text from an already-saved kill record
    -- ----------------------------------------------------------------------------

    local function EscapePipes(text)
        return (tostring(text):gsub("|", "||"))
    end

    -- nil when the victim is not on the Grudge List.
    local function BuildPayload(kill)
        local key, name, realm = identity.Split(kill.victim)
        local grudge = players.FindGrudge(key, name, realm)
        if not grudge then
            return nil
        end
        local victim = identity.Display(identity.DisplayKey(grudge), grudge.name, grudge.realm)
        -- Read after the kill was counted; a count that cannot be backed up is not shown.
        local count = players.Tally(victim).kills
        local countText = count >= 1
            and string.format("  |cffe2ccaa(%d %s)|r", count, ns.Util.Plural(count, "kill", "kills")) or ""

        local heading, sub
        local event = rivals.KillEvent(kill)
        if event and event.revenge then
            heading, sub = "BLOOD DEBT SETTLED", "Revenge taken"
            if type(event.vp) == "number" and event.vp ~= 0 then
                sub = sub .. string.format(" (%+d VP)", event.vp)
            end
        else
            heading = count > 1 and "THE GRUDGE IS SETTLED" or "VENGEANCE FULFILLED"
            sub = "Your enemy has fallen. The debt is paid."
            if grudge.note and grudge.note ~= "" then
                sub = "\"" .. EscapePipes(ns.Util.Truncate((grudge.note:gsub("[%c]", " ")), 70)) .. "\""
            end
        end
        return {
            t = clock.Now(), heading = heading,
            victim = "|cffff5544" .. EscapePipes(victim) .. "|r" .. countText,
            sub = "|cffead4a5" .. sub .. "|r",
        }
    end

    function killBanner.OnKill(kill)
        if settings.Get("killBannerEnabled") and not environment.IsPaused() then
            local payload = BuildPayload(kill)
            if payload then
                Enqueue(payload)
            end
        end
    end

    --- Config button or /ghyper banner. Ignores the enable setting.
    function killBanner.Preview()
        Enqueue({
            t = clock.Now(),
            heading = "VENGEANCE FULFILLED",
            victim = "|cffff5544Preview Target|r  |cffe2ccaa(3 kills)|r",
            sub = "|cffead4a5This is a preview of the kill banner.|r",
        })
    end

    -- Below VengeanceService (100), which decides whether this kill settled a Blood Debt.
    bus.Subscribe(ns.Events.KILL_RECORDED, killBanner.OnKill, 50)

    return killBanner
end
