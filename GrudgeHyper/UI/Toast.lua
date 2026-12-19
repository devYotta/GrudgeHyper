-- GrudgeHyper UI/Toast.lua
-- One small notification at a time (rank-ups, achievements, challenges, new debts). Timer-driven.
local _, ns = ...

local SHOW_SECONDS, GAP_SECONDS, MAX_QUEUED = 4.5, 0.25, 5
local DEFAULT_RGB = { 0.94, 0.76, 0.29 }

--- deps: widgets, settings, clock, bus
function ns.CreateToast(deps)
    local widgets, settings, clock, bus = deps.widgets, deps.settings, deps.clock, deps.bus
    local frame
    local queue, busy = {}, false
    local toast = {}

    local function CreateToastFrame()
        local f = CreateFrame("Frame", ns.FRAME_PREFIX .. "Toast", UIParent, "BackdropTemplate")
        f:SetSize(340, 52)
        f:SetPoint("TOP", UIParent, "TOP", 0, -196) -- below the kill banner (-90 .. -184)
        f:SetFrameStrata("HIGH")
        f:EnableMouse(false)
        f:Hide()
        widgets.ApplyBackdrop(f, { bg = { 0.10, 0.06, 0.04, 0.94 } })
        f.title = widgets.CreateText(f, "GameFontNormal", "TOPLEFT", f, "TOPLEFT", 12, -9, 316)
        f.text = widgets.CreateText(f, "GameFontHighlightSmall", "TOPLEFT", f, "TOPLEFT", 12, -28, 316)
        return f
    end

    local function ShowNext()
        local item = table.remove(queue, 1)
        busy = item ~= nil
        if not item then
            return
        end
        frame = frame or CreateToastFrame()
        local r, g, b = unpack(item.rgb)
        frame.title:SetText(item.title)
        frame.title:SetTextColor(r, g, b)
        frame.text:SetText(item.text)
        widgets.SetBorderColor(frame, { r, g, b, 0.95 })
        frame:Show()
        clock.After(SHOW_SECONDS, function()
            frame:Hide()
            clock.After(GAP_SECONDS, ShowNext)
        end)
    end

    function toast.Show(title, text, rgb)
        if not settings.Get("vhNotifications") or not clock.HasTimers() or #queue >= MAX_QUEUED then
            return
        end
        queue[#queue + 1] = { title = tostring(title), text = tostring(text), rgb = rgb or DEFAULT_RGB }
        if not busy then
            ShowNext()
        end
    end

    bus.Subscribe(ns.Events.TOAST, toast.Show)
    return toast
end
