-- GrudgeHyper UI/LogRecorderWindow.lua
-- The Log Recorder: a page to start it, a small bar while it records, and the finished text to copy. The game lets no
-- addon write to the clipboard, so the text is selected and the user presses Ctrl+C.
local _, ns = ...

local L = ns.L
local WIDTH, START_HEIGHT, TEXT_HEIGHT = 560, 246, 440
local BAR_WIDTH, BAR_HEIGHT = 400, 38
local PART_SIZE = 40000 -- characters shown at once. Much more makes the game slow.

--- deps: widgets, recorder, bus
function ns.CreateLogRecorderWindow(deps)
    local widgets, recorder = deps.widgets, deps.recorder
    local frame, bar
    local parts, part = {}, 1
    local isRecent = false -- the text is the recent log, not a recording
    local window = {}

    local function Time(seconds) return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60) end

    -- Text page --------------------------------------------------------------------------------------

    -- Lines stay whole.
    local function Split(text)
        local list, from = {}, 1
        while #text - from >= PART_SIZE do
            local to = from + PART_SIZE - 1
            while to > from and text:byte(to) ~= 10 do to = to - 1 end
            if to == from then to = from + PART_SIZE - 1 end
            list[#list + 1], from = text:sub(from, to), to + 1
        end
        list[#list + 1] = text:sub(from)
        return list
    end

    local function SelectAll()
        frame.edit:SetFocus()
        frame.edit:HighlightText()
    end

    local function ShowPart(number)
        part = number
        frame.edit:SetText(parts[part])
        if type(frame.edit.SetCursorPosition) == "function" then frame.edit:SetCursorPosition(0) end
        frame.pager:SetShown(#parts > 1)
        frame.pager.Set(part, #parts)
        frame.hint:SetText(L("Press Ctrl+C to copy the text, then paste it where you want to share it.")
            .. (#parts > 1 and " " .. L("It's long, so copy each page.") or ""))
        SelectAll()
    end

    local function ShowPage(isText)
        frame.start:SetShown(not isText)
        frame.text:SetShown(isText)
        frame:SetHeight(isText and TEXT_HEIGHT or START_HEIGHT)
    end

    local function ShowStart()
        frame.title:SetText(L("Log Recorder"))
        ShowPage(false)
    end

    local function ShowText(text, recent)
        isRecent, parts = recent, Split(text)
        local seconds, lines = recorder.Progress()
        frame.title:SetText(recent and L("Recent Log") or L("Your Recording")
            .. "  |cff9c907a" .. L("%s minutes, %d lines", Time(seconds), lines) .. "|r")
        frame.again:SetText(recent and L("Back") or L("Record Again"))
        frame.delete:SetShown(not recent)
        ShowPage(true)
        ShowPart(1)
    end

    -- Building ---------------------------------------------------------------------------------------

    local function CreateStart()
        local page = CreateFrame("Frame", nil, frame)
        page:SetAllPoints()
        widgets.CreateWrappedText(page, "GameFontHighlight", 18, -44, WIDTH - 36):SetText(
            L("Something isn't working? Start the recording, do what you want to check, then stop it. You get a text that shows what GrudgeHyper did and why, and can send it to whoever helps you."))
        widgets.CreateText(page, "GameFontNormalSmall", "TOPLEFT", page, "TOPLEFT", 18, -108, WIDTH - 36)
            :SetText(L("What are you testing? (optional)"))
        local note = CreateFrame("EditBox", ns.FRAME_PREFIX .. "RecorderNote", page, "InputBoxTemplate")
        note:SetSize(WIDTH - 44, 24)
        note:SetPoint("TOPLEFT", page, "TOPLEFT", 24, -124)
        note:SetAutoFocus(false)
        note:SetMaxLetters(recorder.MAX_NOTE)
        local function Start()
            note:ClearFocus()
            recorder.Start(note:GetText() or "")
        end
        note:SetScript("OnEnterPressed", Start)
        note:SetScript("OnEscapePressed", function() note:ClearFocus() end)
        frame.note = note
        widgets.CreateWrappedText(page, "GameFontDisableSmall", 18, -156, WIDTH - 36):SetText(
            L("Nothing is sent to anyone. You read the text first and share it yourself. The names of players are replaced, except those you type here. Your notes and your chats are left out."))
        local start = widgets.CreateButton(page, 170, L("Start Recording"), Start, 26)
        start:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -16, 14)
        local recent = widgets.CreateButton(page, 170, L("Copy Recent Log"), function() ShowText(recorder.RecentText(), true) end, 26)
        recent:SetPoint("RIGHT", start, "LEFT", -8, 0)
        widgets.AddTooltip(recent, "ANCHOR_TOP", function(_, tooltip)
            tooltip:SetText(L("Copy Recent Log"), 1.00, 0.78, 0.39)
            tooltip:AddLine(L("What just happened, without a new recording. It has fewer details."), 0.9, 0.9, 0.9, true)
        end)
        return page
    end

    local function CreateTextPage()
        local page = CreateFrame("Frame", nil, frame)
        page:SetAllPoints()
        frame.hint = widgets.CreateWrappedText(page, "GameFontHighlightSmall", 18, -40, WIDTH - 36)
        local inset = widgets.CreateInset(page, 14, -70, WIDTH - 28, TEXT_HEIGHT - 122)
        local scroll = CreateFrame("ScrollFrame", ns.FRAME_PREFIX .. "RecorderScroll", inset, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -8)
        scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -28, 8)
        local edit = CreateFrame("EditBox", ns.FRAME_PREFIX .. "RecorderText", scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject("GameFontHighlightSmall")
        edit:SetWidth(WIDTH - 72)
        -- The text is for reading and copying only.
        edit:SetScript("OnTextChanged", function(_, isUser)
            if isUser then ShowPart(part) end
        end)
        edit:SetScript("OnEscapePressed", function() frame:Hide() end)
        scroll:SetScrollChild(edit)
        frame.edit = edit
        local select = widgets.CreateButton(page, 120, L("Select All"), SelectAll, 26)
        select:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 16, 14)
        frame.pager = widgets.CreatePager(page, 150, ShowPart)
        frame.pager:SetPoint("LEFT", select, "RIGHT", 8, 0)
        frame.delete = widgets.CreateButton(page, 100, L("Delete"), function() recorder.Delete() end, 26)
        frame.delete:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -16, 14)
        frame.again = widgets.CreateButton(page, 130, L("Record Again"), ShowStart, 26)
        frame.again:SetPoint("RIGHT", frame.delete, "LEFT", -8, 0)
        return page
    end

    local function Create()
        local name = ns.FRAME_PREFIX .. "RecorderFrame"
        frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        frame:SetSize(WIDTH, START_HEIGHT)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        widgets.MakeDraggable(frame)
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4, bg = { 0.10, 0.07, 0.05, 0.97 }, border = { 0.82, 0.62, 0.24, 0.98 } })
        frame:Hide()
        if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = name end -- closes with Escape
        frame.title = widgets.CreateText(frame, "GameFontNormal", "TOPLEFT", frame, "TOPLEFT", 18, -15, WIDTH - 70)
        CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
        frame.start, frame.text = CreateStart(), CreateTextPage()
    end

    -- Bar --------------------------------------------------------------------------------------------

    local function ShowProgress()
        local seconds, lines = recorder.Progress()
        bar.label:SetText(L("Recording") .. "  |cffffd27a" .. Time(seconds) .. "|r  " .. L("%d of %d lines", lines, recorder.MAX_LINES))
    end

    local function CreateBar()
        bar = CreateFrame("Frame", ns.FRAME_PREFIX .. "RecorderBar", UIParent, "BackdropTemplate")
        bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
        bar:SetPoint("TOP", UIParent, "TOP", 0, -8)
        bar:SetFrameStrata("HIGH")
        bar:SetClampedToScreen(true)
        widgets.MakeDraggable(bar)
        widgets.ApplyBackdrop(bar, { edge = 12, bg = { 0.10, 0.05, 0.04, 0.94 }, border = { 0.86, 0.32, 0.22, 0.95 } })
        bar:Hide()
        local dot = bar:CreateTexture(nil, "ARTWORK")
        dot:SetSize(12, 12)
        dot:SetPoint("LEFT", bar, "LEFT", 14, 0)
        dot:SetTexture("Interface\\COMMON\\Indicator-Red")
        local blink = dot:CreateAnimationGroup()
        blink:SetLooping("BOUNCE")
        local fade = blink:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.2)
        fade:SetDuration(0.8)
        blink:Play()
        bar.label = widgets.CreateText(bar, "GameFontHighlight", "LEFT", bar, "LEFT", 34, 0, BAR_WIDTH - 130)
        widgets.CreateButton(bar, 80, L("Stop"), function()
            recorder.Stop()
            window.Open()
        end):SetPoint("RIGHT", bar, "RIGHT", -8, 0)
        local elapsed = 0
        bar:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed < 1 then return end
            elapsed = 0
            ShowProgress()
        end)
    end

    --- Shows the last recording if there is one, otherwise the page to start one.
    function window.Open()
        local status = recorder.Status()
        if status == "recording" then return end -- the bar is there
        if not frame then Create() end
        frame:Show()
        if status == "done" then ShowText(recorder.Text(), false) else ShowStart() end
    end

    deps.bus.Subscribe(ns.Events.RECORDING_CHANGED, function()
        local isRecording = recorder.Status() == "recording"
        if isRecording and not bar then CreateBar() end
        if bar then
            bar:SetShown(isRecording)
            if isRecording then ShowProgress() end
        end
        if frame and isRecording then frame:Hide() end
        if frame and frame:IsShown() and recorder.Status() == "off" and not isRecent then ShowStart() end
    end)

    return window
end
