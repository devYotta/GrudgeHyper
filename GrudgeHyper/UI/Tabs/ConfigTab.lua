-- GrudgeHyper UI/Tabs/ConfigTab.lua
-- "Settings": ruleset, alerts, retention and data management. Settings take effect through
-- SETTING_CHANGED; this file never talks to the features it configures.
local _, ns = ...

local RETENTION_STEP, BADGE_SIZE_STEP, PIN_SIZE_STEP = 30, 5, 10
local BADGE_SIDES = {
    { value = "RIGHT", label = "Right" }, { value = "LEFT", label = "Left" },
    { value = "ABOVE", label = "Above" }, { value = "BELOW", label = "Below" },
}

--- deps: widgets, dialogs, settings, servers, rulesets, sounds, killBanner, badges, maintenance, vengeance
function ns.CreateConfigTab(deps)
    local widgets, dialogs, settings, servers = deps.widgets, deps.dialogs, deps.settings, deps.servers
    local Shared = ns.VengeanceUI
    local rulesets, sounds, killBanner, badges = deps.rulesets, deps.sounds, deps.killBanner, deps.badges
    local maintenance, vengeance = deps.maintenance, deps.vengeance
    local tab = { id = "config" }
    local panel, rulesetStatus, characterStatus, rulesetField, characterList
    local soundField, lifetimeText, retentionSlider, retentionLabel
    local sideField, sizeSlider, sizeLabel, pinSlider, pinLabel
    local checkboxes = {}

    local function AddCheckbox(parent, x, y, key, label, width)
        local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        box:SetSize(24, 24)
        if box.Text then box.Text:SetText("") end
        widgets.CreateText(parent, "GameFontHighlightSmall", "LEFT", box, "RIGHT", 4, 0, width or 320):SetText(label)
        box:SetScript("OnClick", function(self) settings.Set(key, self:GetChecked() == true) end)
        checkboxes[key] = box
        return box
    end

    -- The name of a slider is also the name of its label: returns the slider and the text above it.
    local function CreateSlider(parent, name, x, y, width, key, low, high, step, show)
        name = ns.FRAME_PREFIX .. name
        local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
        slider:SetSize(width, 16)
        slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        slider:SetMinMaxValues(low, high)
        slider:SetValueStep(step)
        if type(slider.SetObeyStepOnDrag) == "function" then slider:SetObeyStepOnDrag(true) end
        -- Start at the saved value, so creating the slider never overwrites the setting.
        slider:SetValue(settings.Number(key))
        slider:SetScript("OnValueChanged", function(_, value)
            local rounded = ns.Util.Round(value / step) * step
            settings.Set(key, rounded)
            show(rounded)
        end)
        return slider, _G[name .. "Text"], _G[name .. "Low"], _G[name .. "High"]
    end

    -- Left pane: ruleset and characters ------------------------------------------------------------

    local function BuildRulesetPane()
        Shared.CreateHeading(widgets, panel, 0, 0, 408, "RULESET & CHARACTERS")
        local pane = Shared.CreatePanel(widgets, panel, 0, -32, 408, 154)
        rulesetStatus = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 14, -10, 380)
        characterStatus = widgets.CreateText(pane, "GameFontDisableSmall", "TOPLEFT", pane, "TOPLEFT", 14, -26, 380)

        local options = {}
        for i, ruleset in ipairs(ns.Rulesets.ALL) do
            options[i] = { value = ruleset, label = ruleset }
        end
        rulesetField = widgets.CreateDropdown(pane, {
            width = 184, caption = "Ruleset:", options = options, current = servers.ActiveKey,
            onSelect = function(ruleset) rulesets.Select(ruleset, true) end,
        })
        rulesetField:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -45)
        widgets.CreateButton(pane, 186, "Detect Automatically", rulesets.Redetect)
            :SetPoint("LEFT", rulesetField, "RIGHT", 8, 0)

        widgets.CreateText(pane, "GameFontNormalSmall", "TOPLEFT", pane, "TOPLEFT", 14, -77, 380)
            :SetText("|cfff0d394Your Characters on This Ruleset|r")
        characterList = widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 14, -92, 380)
    end

    -- Left pane: target badge ----------------------------------------------------------------------

    local function ShowBadgeSize(percent)
        if sizeLabel then sizeLabel:SetText(string.format("Size: %d%%", percent)) end
    end

    local function BuildBadgePane()
        Shared.CreateHeading(widgets, panel, 0, -194, 408, "BADGE BESIDE YOUR TARGET")
        local pane = Shared.CreatePanel(widgets, panel, 0, -226, 408, 68)
        AddCheckbox(pane, 12, -5, "showTargetBadge", "For grudges", 90)
        AddCheckbox(pane, 140, -5, "vhTargetStatus", "For rivals", 90)
        widgets.CreateButton(pane, 100, "Preview", function() badges.Preview() end)
            :SetPoint("TOPLEFT", pane, "TOPLEFT", 296, -5)
        sideField = widgets.CreateDropdown(pane, {
            width = 184, caption = "Position:", options = BADGE_SIDES,
            current = function() return settings.Get("targetBadgeSide") end,
            onSelect = function(side) settings.Set("targetBadgeSide", side) end,
        })
        sideField:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -38)
        local low, high
        sizeSlider, sizeLabel, low, high = CreateSlider(pane, "BadgeSizeSlider", 216, -48, 178, "targetBadgeSize",
            settings.Number("minTargetBadgeSize"), settings.Number("maxTargetBadgeSize"), BADGE_SIZE_STEP, ShowBadgeSize)
        if low then low:SetText("") end
        if high then high:SetText("") end
    end

    -- Right pane: alerts and sound -----------------------------------------------------------------

    local function ShowPinSize(percent)
        if pinLabel then pinLabel:SetText(string.format("Map markers: %d%%", percent)) end
    end

    local function BuildAlertsPane()
        Shared.CreateHeading(widgets, panel, 420, 0, 408, "ALERTS & SOUNDS")
        local pane = Shared.CreatePanel(widgets, panel, 420, -32, 408, 262)
        AddCheckbox(pane, 12, -6, "playTargetSound", "Play a sound when you target a grudge (30s cooldown)")
        AddCheckbox(pane, 12, -32, "announceTargetInChat", "Chat message when you target a grudge (30s cooldown)")
        AddCheckbox(pane, 12, -58, "announceMouseoverInChat", "Chat message when you mouse over a grudge (30s cooldown)")
        AddCheckbox(pane, 12, -84, "showMinimapButton", "Minimap button", 100)
        AddCheckbox(pane, 150, -84, "shareKindred", "Kindred warnings", 110)
        AddCheckbox(pane, 292, -84, "pactInvites", "Pact invites", 80)
        AddCheckbox(pane, 12, -110, "killBannerEnabled", "Banner for grudge, revenge and Hunt kills", 250)
        AddCheckbox(pane, 12, -136, "killBannerSound", "Play a sound with the kill banner", 250)
        AddCheckbox(pane, 292, -136, "killBannerVoice", "With voice", 80)
        AddCheckbox(pane, 12, -162, "deathSound", "Play a sound when a grudge kills you", 250)
        AddCheckbox(pane, 292, -162, "vhRankSound", "Rank-up sound", 90)
        widgets.CreateButton(pane, 100, "Preview", killBanner.Preview)
            :SetPoint("TOPLEFT", pane, "TOPLEFT", 296, -110)

        local options = {}
        for i, preset in ipairs(ns.SOUND_PRESETS) do
            options[i] = { value = preset.id, label = preset.label }
        end
        soundField = widgets.CreateDropdown(pane, {
            width = 256, caption = "Alert sound:", options = options,
            current = function() return sounds.Preset().id end,
            onSelect = function(presetId)
                settings.Set("soundPreset", presetId)
                sounds.Play()
            end,
        })
        soundField:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -192)
        widgets.CreateButton(pane, 112, "Test Sound", function() sounds.Play() end)
            :SetPoint("LEFT", soundField, "RIGHT", 10, 0)
        local low, high
        pinSlider, pinLabel, low, high = CreateSlider(pane, "MapPinSizeSlider", 14, -238, 170, "mapPinSize",
            settings.Number("minMapPinSize"), settings.Number("maxMapPinSize"), PIN_SIZE_STEP, ShowPinSize)
        if low then low:SetText("") end
        if high then high:SetText("") end
        lifetimeText = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 198, -239, 204)
    end

    -- Bottom pane: retention and data --------------------------------------------------------------

    local function ShowRetention(seconds)
        if retentionLabel then
            retentionLabel:SetText(string.format("Remember seen players for %g min", seconds / 60))
        end
    end

    local function BuildRetentionSlider(pane)
        local low, high
        retentionSlider, retentionLabel, low, high = CreateSlider(pane, "RetentionSlider", 22, -32, 250,
            "historyRetentionSeconds", 60, 1800, RETENTION_STEP, ShowRetention)
        if low then low:SetText("1 min") end
        if high then high:SetText("30 min") end
    end

    -- message: %s is the active ruleset
    local DATA_ACTIONS = {
        {
            label = "Clear History", width = 188, run = maintenance.ClearLogs,
            title = "Clear your history?", confirmLabel = "Clear It",
            message = "This clears your PvP history, kill log and death recaps on %s. Lifetime totals, your Grudge List and the Vengeance Hall stay.",
        },
        {
            label = "Fresh Start (Keep Grudges)", width = 218, run = maintenance.FreshStart,
            title = "Make a fresh start?", confirmLabel = "Start Over",
            message = "This deletes logs, totals, characters and settings on every ruleset, not just %s. Your Grudge List and Vengeance Hall stay.",
        },
        {
            label = "Delete Everything", width = 166, run = maintenance.PurgeAll,
            title = "Delete everything?", confirmLabel = "Delete It All",
            message = "This deletes your Grudge List, Vengeance Hall, logs, totals and settings on every ruleset, not just %s. You can't undo this.",
        },
        {
            label = "Reset Vengeance Hall", width = 190, run = vengeance.Reset,
            title = "Reset the Vengeance Hall?", confirmLabel = "Reset It",
            message = "This deletes your points, rank, Blood Debts, rivals, achievements, challenges and Chronicle on %s. Your Grudge List, logs and totals stay. You can't undo this.",
        },
    }

    local function BuildDataPane()
        Shared.CreateHeading(widgets, panel, 0, -304, 828, "HISTORY, VENGEANCE HALL & SAVED DATA")
        local pane = Shared.CreatePanel(widgets, panel, 0, -336, 828, 126)
        BuildRetentionSlider(pane)
        AddCheckbox(pane, 316, -8, "vhNotifications", "Pop-ups (ranks, debts, achievements)", 236)
        local guildBox = AddCheckbox(pane, 316, -36, "shareGuild", "Guild sharing (hunt, rallies, rewards)", 236)
        widgets.AddTooltip(guildBox, "ANCHOR_RIGHT", function(_, tooltip)
            tooltip:SetText("Guild Sharing", 1.00, 0.78, 0.39)
            tooltip:AddLine("Shares your nominations, kills from The Hunt, rallies and guild points with guildmates who turned this on as well. "
                .. "The Guild Vendetta tab explains it in full while this is off.", 0.9, 0.9, 0.9, true)
        end)
        AddCheckbox(pane, 580, -8, "vhShowChallenges", "Daily and weekly challenges", 236)
        AddCheckbox(pane, 580, -36, "shareProfile", "Show my profile to other players", 236)
        local x = 14
        for _, action in ipairs(DATA_ACTIONS) do
            widgets.CreateButton(pane, action.width, action.label, function()
                dialogs.Confirm({
                    title = action.title, message = string.format(action.message, servers.ActiveKey()),
                    confirmLabel = action.confirmLabel, onConfirm = action.run,
                })
            end):SetPoint("TOPLEFT", pane, "TOPLEFT", x, -74)
            x = x + action.width + 12
        end
        widgets.CreateText(pane, "GameFontDisableSmall", "TOPLEFT", pane, "TOPLEFT", 14, -108, 796)
            :SetText("These buttons only touch GrudgeHyper. Blizzard's damage meter keeps its own data.")
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        BuildRulesetPane()
        BuildBadgePane()
        BuildAlertsPane()
        BuildDataPane()
        return panel
    end

    local function CharacterLines(ruleset)
        local characters, lines = servers.Characters(), {}
        for i = 1, math.min(#characters, 5) do
            local character = characters[i]
            lines[i] = string.format("%s, %s", character.name, ns.Theme.LevelAndClass(character.level, character.class))
        end
        return #lines > 0 and table.concat(lines, "\n") or ("No characters on " .. ruleset .. " yet.")
    end

    function tab.Refresh()
        local ruleset, lifetime = servers.ActiveKey(), servers.Stats()
        rulesetStatus:SetText(string.format("Playing on |cffe8b85a%s|r (%s)", ruleset,
            rulesets.IsManual() and "your choice" or "detected"))
        characterStatus:SetText("Current character: " .. servers.CharacterLabel(servers.OwnCharacterName()))
        rulesetField.SetLabel(ruleset)
        characterList:SetText(CharacterLines(ruleset))
        for key, box in pairs(checkboxes) do
            box:SetChecked(settings.Get(key) == true)
        end
        soundField.SetLabel(sounds.Preset().label)
        for _, option in ipairs(BADGE_SIDES) do
            if option.value == settings.Get("targetBadgeSide") then sideField.SetLabel(option.label) end
        end
        sizeSlider:SetValue(settings.Number("targetBadgeSize"))
        ShowBadgeSize(settings.Number("targetBadgeSize"))
        pinSlider:SetValue(settings.Number("mapPinSize"))
        ShowPinSize(settings.Number("mapPinSize"))
        lifetimeText:SetText(string.format("Lifetime record: %s", ns.Theme.ColoredRecord(lifetime.totalKills, lifetime.totalDeaths)))
        local retention = settings.Number("historyRetentionSeconds")
        retentionSlider:SetValue(retention)
        ShowRetention(retention)
        panel.statusText:SetText(string.format("Ruleset: %s  |  Version %s", ruleset, ns.VERSION))
    end

    return tab
end
