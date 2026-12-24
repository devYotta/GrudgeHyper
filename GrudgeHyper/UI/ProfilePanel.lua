-- GrudgeHyper UI/ProfilePanel.lua
-- Window with another player's rank and achievements. Opened by a button on the game's inspect window or with
-- /ghyper profile.
local _, ns = ...

local L = ns.L
local Theme, Rules, Shared, Icons = ns.Theme, ns.VengeanceRules, ns.VengeanceUI, ns.Icons
local WIDTH, HEIGHT, MARGIN = 400, 512, 16
local INNER = WIDTH - 2 * MARGIN
local INSPECT_TABS_WIDTH = 66 -- the tabs on the right side of the inspect window
local ANSWER_SECONDS = 8

--- deps: widgets, profiles, units, safeApi, clock, log, bus
function ns.CreateProfilePanel(deps)
    local widgets, profiles, units = deps.widgets, deps.profiles, deps.units
    local api, clock, log = deps.safeApi, deps.clock, deps.log
    local frame, title, emblem, rankText, pointsText, bar, barText, heading, list, emptyText
    local inspectButton
    local shown, request = nil, 0 -- the displayed profile; number of the last time the window was opened or closed
    local panel = {}

    local function FillTooltip(row, tooltip)
        local item = row.item
        tooltip:SetText(item.definition.title)
        tooltip:AddLine(item.definition.desc, 1, 1, 1, true)
        tooltip:AddLine(L("Progress: %d / %d", item.current, item.definition.target), 0.9, 0.9, 0.9)
    end

    local function MakeRow(row)
        row.medal = row:CreateTexture(nil, "ARTWORK")
        row.medal:SetSize(26, 26)
        row.medal:SetPoint("LEFT", row, "LEFT", 10, 0)
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", 46, 0)
        row.text:SetWidth(190)
        row.status = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 80)
        row.status:SetJustifyH("RIGHT")
    end

    local function Build()
        local name = ns.FRAME_PREFIX .. "ProfileFrame"
        frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        frame:SetSize(WIDTH, HEIGHT)
        frame:SetFrameStrata("HIGH")
        frame:SetClampedToScreen(true)
        widgets.ApplyBackdrop(frame, { edge = 16, inset = 4, bg = { 0.09, 0.065, 0.045, 0.97 }, border = { 0.78, 0.58, 0.22, 0.95 } })
        widgets.MakeDraggable(frame)
        tinsert(UISpecialFrames, name) -- Escape closes it
        CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)

        emblem = frame:CreateTexture(nil, "ARTWORK")
        emblem:SetSize(84, 84)
        emblem:SetPoint("TOPLEFT", frame, "TOPLEFT", MARGIN, -MARGIN)
        title = widgets.CreateText(frame, "GameFontNormalLarge", "TOPLEFT", frame, "TOPLEFT", 112, -20, WIDTH - 152)
        rankText = widgets.CreateText(frame, "GameFontHighlight", "TOPLEFT", frame, "TOPLEFT", 112, -43, 120)
        pointsText = widgets.CreateText(frame, "GameFontHighlightSmall", "TOPRIGHT", frame, "TOPRIGHT", -MARGIN - 2, -45, 150)
        pointsText:SetJustifyH("RIGHT")
        bar = Shared.CreateBar(frame, WIDTH - 112 - MARGIN, 16)
        bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 112, -66)
        barText = widgets.CreateText(bar, "GameFontHighlightSmall", "CENTER", bar, "CENTER", 0, 0, WIDTH - 136)
        barText:SetJustifyH("CENTER")

        heading = widgets.CreateText(frame, "GameFontNormal", "TOPLEFT", frame, "TOPLEFT", MARGIN + 2, -114, INNER)
        list = widgets.CreateList(frame, "ProfileScroll", MARGIN, -134, INNER, HEIGHT - 150, 32, nil, FillTooltip)
        emptyText = widgets.CreateWrappedText(list.inset, "GameFontDisableSmall", 14, -14, INNER - 28, 60)
        frame:Hide()
        frame:SetScript("OnHide", function() shown, request = nil, request + 1 end)
    end

    local function Refresh()
        local rank, _, nextRank = Rules.RankFor(shown.points)
        title:SetText("|cfff0d394" .. shown.displayName .. "|r")
        rankText:SetText(rank.color .. rank.label .. "|r")
        pointsText:SetText(L("%s Vengeance Points", Theme.Number(shown.points)))
        Icons.Apply(emblem, Icons.Rank(rank.id))
        bar:SetStatusBarColor(rank.rgb[1], rank.rgb[2], rank.rgb[3], 1)
        bar:SetValue(nextRank and ns.Util.Clamp((shown.points - rank.min) / (nextRank.min - rank.min), 0, 1) or 1)
        barText:SetText(nextRank and L("%d VP to %s", nextRank.min - shown.points, nextRank.label) or L("Highest rank reached"))
        heading:SetText(L("|cfff0d394Achievements|r  %d of %d unlocked", shown.unlocked, #Rules.ACHIEVEMENTS))

        local items = {}
        if shown.achievements then
            for i, definition in ipairs(Rules.ACHIEVEMENTS) do
                local achievement = shown.achievements[i]
                items[i] = { definition = definition, current = achievement.current, unlocked = achievement.unlocked }
            end
        end
        emptyText:SetShown(#items == 0)
        list.Set(items, function(row, item)
            if not row.medal then MakeRow(row) end
            row.activeBar:SetShown(item.unlocked)
            Icons.Apply(row.medal, item.unlocked and Icons.MEDAL.unlocked or Icons.MEDAL.locked)
            row.text:SetText((item.unlocked and "|cffffc864" or "|cffb9a58c") .. item.definition.title .. "|r")
            row.status:SetText(item.unlocked and L("|cffa3e635Unlocked|r")
                or string.format("|cffc4b28e%d / %d|r", item.current, item.definition.target))
        end)
    end

    -- ask: asks the player for the achievements and returns whether it could, nil when nobody needs to be asked.
    local function Open(profile, ask)
        if not profile then
            return
        end
        if not frame then Build() end
        frame:ClearAllPoints()
        if InspectFrame and InspectFrame:IsShown() then
            frame:SetPoint("TOPLEFT", InspectFrame, "TOPRIGHT", INSPECT_TABS_WIDTH, 0)
        else
            frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        end
        request = request + 1
        shown = profile
        emptyText:SetText("")
        if ask then
            local number = request
            local function GiveUp()
                if number == request then
                    emptyText:SetText(L("No answer yet. They may be busy, so try again in a moment."))
                end
            end
            if ask() then
                emptyText:SetText(L("Waiting for their achievements..."))
                clock.After(ANSWER_SECONDS, GiveUp)
            else
                GiveUp()
            end
        end
        Refresh()
        frame:Show()
    end

    local function OpenUnit(profile, unit)
        Open(profile, function() return profiles.Ask(unit, true) end)
    end

    --- A profile that is known already. isExample: nobody is asked for a newer one.
    function panel.Show(profile, isExample)
        Open(profile, not isExample and function() return profiles.AskPlayer(profile.displayName) end or nil)
    end

    --- /ghyper profile: the target's profile, otherwise the user's own.
    function panel.Run()
        local profile = profiles.For("target")
        if profile then
            OpenUnit(profile, "target")
        elseif units.IsPlayer("target") and units.IsOwnFaction("target") and not units.IsSelf("target") then
            log.Print(L("No profile from your target yet. They may not have GrudgeHyper, or they don't share their profile."))
        else
            Open(profiles.Own())
        end
    end

    -- Inspect window -------------------------------------------------------------------------------

    local function InspectedUnit()
        return InspectFrame and api.ToString(InspectFrame.unit) or nil
    end

    local function UpdateInspectButton()
        local unit = InspectedUnit()
        inspectButton:SetShown(unit ~= nil and profiles.For(unit) ~= nil)
    end

    --- The game loads its inspect window the first time it is needed.
    function panel.AttachToInspect()
        if inspectButton or not InspectFrame then
            return
        end
        inspectButton = widgets.CreateButton(InspectFrame, 160, L("GrudgeHyper Profile"), function()
            local unit = InspectedUnit()
            local profile = unit and profiles.For(unit)
            if profile then OpenUnit(profile, unit) end
        end)
        inspectButton:SetPoint("TOPRIGHT", InspectFrame, "BOTTOMRIGHT", -4, -2)
        inspectButton:Hide()
        InspectFrame:HookScript("OnShow", function()
            UpdateInspectButton()
            local unit = InspectedUnit()
            if unit and not profiles.For(unit) then profiles.Ask(unit) end
        end)
        InspectFrame:HookScript("OnHide", function()
            if shown and not shown.isOwn then frame:Hide() end
        end)
    end

    deps.bus.Subscribe(ns.Events.PROFILE_RECEIVED, function(entry)
        if inspectButton and InspectFrame:IsShown() then UpdateInspectButton() end
        if shown == entry then Refresh() end
    end)
    deps.bus.Subscribe(ns.Events.SETTING_CHANGED, function(setting)
        if setting == "shareProfile" and shown and not shown.isOwn then frame:Hide() end
    end)

    return panel
end
