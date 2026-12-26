-- GrudgeHyper UI/SharingWindow.lua
-- Asks at the first login what the user wants to share. Until they save, nothing is shared.
local _, ns = ...

local L = ns.L
local WIDTH, TEXT_LEFT, TEXT_WIDTH = 470, 50, 400
local FIRST_SECONDS, AGAIN_SECONDS = 3, 10 -- after the login, and while a fight goes on

--- deps: widgets, settings, units, clock, bus, log
function ns.CreateSharingWindow(deps)
    local widgets, settings = deps.widgets, deps.settings
    local frame
    local isWaiting = false
    local window = {}

    local function CreateChoice(key, title, description)
        local box = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        box:SetSize(28, 28)
        if box.Text then box.Text:SetText("") end
        box.key = key
        box.title = widgets.CreateText(frame, "GameFontNormal", "LEFT", box, "RIGHT", 4, 0, TEXT_WIDTH)
        box.title:SetText(title)
        box.description = widgets.CreateWrappedText(frame, "GameFontHighlightSmall", TEXT_LEFT, 0, TEXT_WIDTH)
        box.description:SetText(description)
        return box
    end

    local function Save()
        for _, box in ipairs(frame.boxes) do settings.Set(box.key, box:GetChecked() == true) end
        settings.Set("sharingAsked", true)
        frame:Hide()
    end

    local function Create()
        local name = ns.FRAME_PREFIX .. "SharingFrame"
        frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        widgets.MakeDraggable(frame)
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4, bg = { 0.10, 0.07, 0.05, 0.97 }, border = { 0.82, 0.62, 0.24, 0.98 } })
        frame:Hide()
        if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = name end -- closes with Escape
        widgets.CreateText(frame, "GameFontNormalLarge", "TOPLEFT", frame, "TOPLEFT", 18, -16, WIDTH - 70)
            :SetText(L("What do you want to share?"))
        CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
        frame.intro = widgets.CreateWrappedText(frame, "GameFontHighlight", 18, -44, WIDTH - 36)
        frame.intro:SetText(L("GrudgeHyper can exchange a few things with other players who use it. Nothing is shared until you save. You can change this later in the settings, under Guild & Sharing and Bloodbound."))
        frame.boxes = {
            CreateChoice("shareProfile", L("Show my profile to other players"),
                L("Your rank, points and achievements, for players with GrudgeHyper who hover over you.")),
            CreateChoice("shareKindred", L("Kindred warnings"),
                L("Players nearby who also use GrudgeHyper warn each other when an enemy player kills one of them.") .. "\n"
                .. L("Your Kindred see your name, class and level, and after a death who killed you, when, and in which zone. Those you met, "
                .. "your guild and your pact also see the exact place, and are told where you see their killer. Nothing is sent while this is off.")),
        }
        frame.guild = widgets.CreateWrappedText(frame, "GameFontDisableSmall", 18, 0, WIDTH - 36)
        frame.guild:SetText(L("Sharing with your guild is a separate choice. It stays off until you turn it on in the Guild Vendetta tab."))
        widgets.CreateButton(frame, 130, L("Save"), Save, 26):SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 14)
    end

    -- The texts are longer in some languages, so everything moves down with them.
    local function Arrange()
        local y = -44 - frame.intro:GetStringHeight() - 12
        for _, box in ipairs(frame.boxes) do
            box:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, y)
            box.description:SetPoint("TOPLEFT", frame, "TOPLEFT", TEXT_LEFT, y - 28)
            y = y - 28 - box.description:GetStringHeight() - 12
        end
        frame.guild:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, y)
        frame:SetSize(WIDTH, -y + frame.guild:GetStringHeight() + 54)
    end

    --- Before the first answer both boxes are ticked as a suggestion, afterwards they show the settings.
    function window.Open()
        if not frame then Create() end
        local isAnswered = settings.Get("sharingAsked") == true
        for _, box in ipairs(frame.boxes) do box:SetChecked(not isAnswered or settings.Get(box.key) == true) end
        frame:Show()
        Arrange()
    end

    --- Asks a user who has not answered yet, but not during a fight.
    function window.Ask()
        if isWaiting or settings.Get("sharingAsked") == true then return end
        isWaiting = true
        local function Try()
            if deps.units.InCombat() then
                deps.clock.After(AGAIN_SECONDS, Try)
                return
            end
            isWaiting = false
            if settings.Get("sharingAsked") ~= true then
                deps.log.Trace("asks what to share")
                window.Open()
            end
        end
        deps.clock.After(FIRST_SECONDS, Try)
    end

    -- Resetting everything also removes the answer.
    deps.bus.Subscribe(ns.Events.DATA_RESET, window.Ask)

    return window
end
