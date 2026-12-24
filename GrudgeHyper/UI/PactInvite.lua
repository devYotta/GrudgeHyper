-- GrudgeHyper UI/PactInvite.lua
-- The window for inviting a player to the pact by name, with suggestions while typing like in the mailbox. For the first
-- invitation of a new pact it also asks for the pact's name.
local _, ns = ...

local L = ns.L
local PactBoard = ns.PactBoard
local WIDTH, MARGIN, ROWS, ROW_HEIGHT = 390, 16, 6, 22
local NAME_HEIGHT = 74 -- the part for the pact's name

--- deps: widgets, pact, suggestions, units, bus
function ns.CreatePactInvite(deps)
    local widgets, pact, suggestions = deps.widgets, deps.pact, deps.suggestions
    local frame, title, nameEdit, playerEdit, namePart, playerPart, invite, note
    local rows, shown, marked = {}, {}, nil -- suggestions on screen, and the one that Enter takes
    local window = {}

    local function NeedsName() return not pact.Has() and pact.Founding() == nil end
    local function Text(edit) return (edit:GetText() or ""):match("^%s*(.-)%s*$") end

    local function Mark(index)
        marked = shown[index] and index or nil
        for i, row in ipairs(rows) do row:SetSelected(i == marked) end
    end

    local function Update()
        local text = Text(playerEdit)
        shown = suggestions.For(text, ROWS)
        for _, item in ipairs(shown) do
            if item.name:lower() == text:lower() then shown = {} break end -- complete already, so Enter invites
        end
        for i, row in ipairs(rows) do
            local item = shown[i]
            row:SetShown(item ~= nil)
            if item then
                row.text:SetText((item.class and ns.Theme.ClassColor(item.class) or "|cffffffff") .. item.name .. "|r")
                row.source:SetText(item.source)
            end
        end
        note:SetText(#shown == 0 and text == "" and L("Kindred nearby and players you whispered with appear here.") or "")
        Mark(text ~= "" and 1 or nil)
        local isAllowed = pact.CanInvite()
        invite:SetEnabled(isAllowed and suggestions.Read(text) ~= nil and (not NeedsName() or PactBoard.ReadPactName(nameEdit:GetText()) ~= nil))
    end

    local function Take(index)
        if not shown[index] then return end
        playerEdit:SetText(shown[index].name)
        playerEdit:SetFocus()
        Update()
        Mark(nil)
    end

    local function Layout()
        local y = NeedsName() and -44 - NAME_HEIGHT or -44
        namePart:SetShown(NeedsName())
        playerPart:ClearAllPoints()
        playerPart:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, y)
        frame:SetSize(WIDTH, 250 - y)
        title:SetText("|cffcfa6ff" .. (pact.Has() and L("Invite Player to Pact") or L("Found a Pact")) .. "|r")
    end

    local function Submit()
        local name = suggestions.Read(Text(playerEdit))
        if not name then return end
        local class
        for _, item in ipairs(suggestions.For(name, 1)) do
            if item.name:lower() == name:lower() then class = item.class end
        end
        if not pact.Invite(name, class, nameEdit:GetText()) then return end
        if pact.Has() or not pact.CanInvite() then
            frame:Hide()
        else
            playerEdit:SetText("") -- the second co-founder
            Layout()
            Update()
        end
    end

    local function CreateEdit(parent, name, y, letters)
        local edit = CreateFrame("EditBox", ns.FRAME_PREFIX .. name, parent, "InputBoxTemplate")
        edit:SetSize(WIDTH - 2 * MARGIN - 6, 24)
        edit:SetPoint("TOPLEFT", parent, "TOPLEFT", MARGIN + 5, y)
        edit:SetAutoFocus(false)
        edit:SetMaxLetters(letters)
        edit:SetScript("OnTextChanged", Update)
        edit:SetScript("OnEscapePressed", function() frame:Hide() end)
        return edit
    end

    local function Build()
        frame = CreateFrame("Frame", ns.FRAME_PREFIX .. "PactInviteFrame", UIParent, "BackdropTemplate")
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4, bg = { 0.09, 0.065, 0.045, 0.97 }, border = { 0.60, 0.42, 0.86, 0.98 } })
        widgets.MakeDraggable(frame)
        frame:Hide()
        title = widgets.CreateText(frame, "GameFontNormalLarge", "TOPLEFT", frame, "TOPLEFT", MARGIN, -15, WIDTH - 60)
        CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)

        namePart, playerPart = CreateFrame("Frame", nil, frame), CreateFrame("Frame", nil, frame)
        namePart:SetSize(WIDTH, NAME_HEIGHT)
        namePart:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -44)
        playerPart:SetSize(WIDTH, 160)
        note = widgets.CreateWrappedText(playerPart, "GameFontDisableSmall", MARGIN + 4, -50, WIDTH - 2 * MARGIN - 8)
        invite = widgets.CreateButton(frame, 130, L("Invite"), Submit)
        invite:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", MARGIN, 14)
        widgets.CreateButton(frame, 110, L("Close"), function() frame:Hide() end):SetPoint("LEFT", invite, "RIGHT", 10, 0)
        for i = 1, ROWS do
            local row = widgets.CreateSelectButton(playerPart, WIDTH - 2 * MARGIN, ROW_HEIGHT, function() Take(i) end)
            row:SetPoint("TOPLEFT", playerPart, "TOPLEFT", MARGIN, -46 - (i - 1) * (ROW_HEIGHT + 1))
            row.text:SetWidth(240)
            row.source = widgets.CreateText(row, "GameFontDisableSmall", "RIGHT", row, "RIGHT", -8, 0, 80)
            row.source:SetJustifyH("RIGHT")
            row:Hide()
            rows[i] = row
        end

        widgets.CreateText(namePart, "GameFontHighlightSmall", "TOPLEFT", namePart, "TOPLEFT", MARGIN, 0, WIDTH - 2 * MARGIN)
            :SetText(L("Name of your pact"))
        widgets.CreateText(namePart, "GameFontDisableSmall", "TOPLEFT", namePart, "TOPLEFT", MARGIN, -44, WIDTH - 2 * MARGIN)
            :SetText(L("%d to %d letters. Only members ever see it.", PactBoard.MIN_NAME, PactBoard.MAX_NAME))
        widgets.CreateText(playerPart, "GameFontHighlightSmall", "TOPLEFT", playerPart, "TOPLEFT", MARGIN, 0, WIDTH - 2 * MARGIN)
            :SetText(L("Name of the player"))
        -- The fields come last: filling them updates everything above.
        playerEdit = CreateEdit(playerPart, "PactInvitePlayer", -16, 60)
        nameEdit = CreateEdit(namePart, "PactInviteName", -16, PactBoard.MAX_NAME)
        nameEdit:SetScript("OnEnterPressed", function() playerEdit:SetFocus() end)
        nameEdit:SetScript("OnTabPressed", function() playerEdit:SetFocus() end)
        playerEdit:SetScript("OnEnterPressed", function() if marked then Take(marked) else Submit() end end)
        playerEdit:SetScript("OnTabPressed", function() if #shown > 0 then Mark((marked or 0) % #shown + 1) end end)
        playerEdit:SetScript("OnArrowPressed", function(_, key)
            if #shown == 0 or key ~= "UP" and key ~= "DOWN" then return end
            Mark(((marked or (key == "UP" and 1 or 0)) - 1 + (key == "UP" and -1 or 1)) % #shown + 1)
        end)
    end

    --- playerName: optional, already filled in.
    function window.Open(playerName)
        if not frame then Build() end
        nameEdit:SetText("")
        playerEdit:SetText(playerName or "")
        Layout()
        Update()
        Mark(nil)
        frame:Show()
        if NeedsName() then nameEdit:SetFocus() else playerEdit:SetFocus() end
    end

    --- For the slash command: with the targeted player of the user's own faction.
    function window.OpenForTarget()
        local units = deps.units
        local isFriend = units.IsPlayer("target") and units.IsOwnFaction("target") and not units.IsSelf("target")
        window.Open(isFriend and units.FullName("target") or nil)
    end

    --- Invites right away while the pact or its name exists, otherwise asks for the name first.
    function window.Invite(playerName, class)
        if NeedsName() and pact.CanInvite() then window.Open(playerName) else pact.Invite(playerName, class) end
    end

    deps.bus.Subscribe(ns.Events.PACT_CHANGED, function(what)
        if not frame or not frame:IsShown() then return end
        if what == "ended" or what == "members" or what == "invitations" then
            Layout()
            Update()
        end
    end)

    return window
end
