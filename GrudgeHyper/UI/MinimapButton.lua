-- GrudgeHyper UI/MinimapButton.lua
-- Round button on the minimap rim: left-click toggles the window, right-drag moves the button.
local _, ns = ...

local L = ns.L
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local RING = "Interface\\Minimap\\MiniMap-TrackingBorder"
local HOVER = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight" -- the usual glow of minimap buttons

--- deps: window, servers, settings, safeApi, bus
function ns.CreateMinimapButton(deps)
    local window, servers, settings, api, bus = deps.window, deps.servers, deps.settings, deps.safeApi, deps.bus
    local button
    local minimap = {}

    function minimap.UpdatePosition()
        if not button then
            return
        end
        local ok, width = api.Call(Minimap.GetWidth, Minimap)
        width = ok and api.ToNumber(width) or 0
        local radius = (width > 0 and width * 0.5 or 70) + settings.Number("minimapRimOffset")
        local angle = math.rad(settings.MinimapAngle())
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end

    function minimap.ApplyVisibility()
        if button then
            minimap.UpdatePosition()
            button:SetShown(settings.Get("showMinimapButton") == true)
        end
    end

    local function FollowCursor()
        local centerX, centerY = Minimap:GetCenter()
        local cursorX, cursorY = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        if centerX and centerY and scale and scale > 0 then
            settings.SetMinimapAngle(math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)))
            minimap.UpdatePosition()
        end
    end

    local function AddTexture(layer, size, path, r, g, b, a)
        local texture = button:CreateTexture(nil, layer)
        texture:SetSize(size, size)
        if path == RING then
            texture:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        else
            texture:SetPoint("CENTER", button, "CENTER", 0, 0)
        end
        texture:SetTexture(path)
        texture:SetVertexColor(r, g, b, a)
    end

    --- Creates the button once the database is open.
    function minimap.Create()
        if button or not Minimap then
            return
        end
        button = CreateFrame("Button", ns.FRAME_PREFIX .. "MinimapButton", Minimap)
        button:SetSize(31, 31)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
        button:SetMovable(true)
        button:EnableMouse(true)
        button:RegisterForClicks("LeftButtonUp")
        button:RegisterForDrag("RightButton")
        AddTexture("BACKGROUND", 22, ROUND, 0.10, 0.07, 0.04, 0.94)
        AddTexture("ARTWORK", 20, ns.Assets.ADDON_ICON, 1, 1, 1, 1)
        AddTexture("OVERLAY", 53, RING, 1, 1, 1, 1)
        button:SetHighlightTexture(HOVER, "ADD")

        button:SetScript("OnClick", window.Toggle)
        button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", FollowCursor) end)
        button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        button:SetScript("OnEnter", function(self)
            if GameTooltip then
                local stats = servers.Stats()
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText(ns.DISPLAY_NAME .. " (" .. servers.ActiveKey() .. ")")
                GameTooltip:AddLine(L("Lifetime record: %s", ns.Util.Record(stats.totalKills, stats.totalDeaths)), 0.92, 0.76, 0.36)
                GameTooltip:AddLine(L("Left-click to open or close"), 1, 1, 1)
                GameTooltip:AddLine(L("Right-drag to move this button"), 0.8, 0.8, 0.8)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        minimap.ApplyVisibility()
    end

    bus.SubscribeMany({ ns.Events.WORLD_ENTERED, ns.Events.DATA_RESET }, minimap.ApplyVisibility)
    bus.Subscribe(ns.Events.SETTING_CHANGED, function(key)
        if key == "showMinimapButton" then minimap.ApplyVisibility() end
    end)

    return minimap
end
