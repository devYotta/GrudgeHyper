-- GrudgeHyper UI/Tabs/ConfigTab.lua
-- "Settings": ruleset, alerts, retention and data management. Settings take effect through
-- SETTING_CHANGED; this file never talks to the features it configures.
local _, ns = ...

local RETENTION_STEP = 30

--- deps: widgets, dialogs, settings, servers, rulesets, sounds, killBanner, maintenance, vengeance
function ns.CreateConfigTab(deps)
    local widgets, dialogs, settings, servers = deps.widgets, deps.dialogs, deps.settings, deps.servers
    local rulesets, sounds, killBanner = deps.rulesets, deps.sounds, deps.killBanner
    local maintenance, vengeance = deps.maintenance, deps.vengeance
    local tab = { id = "config" }
    local panel, rulesetStatus, characterStatus, rulesetField, characterList
    local soundField, lifetimeText, retentionSlider, retentionLabel
    local checkboxes = {}

    local function AddCheckbox(parent, x, y, key, label, width)
        local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        box:SetSize(24, 24)
        if box.Text then box.Text:SetText("") end
        widgets.CreateText(parent, "GameFontHighlightSmall", "LEFT", box, "RIGHT", 4, 0, width or 320):SetText(label)
        box:SetScript("OnClick", function(self) settings.Set(key, self:GetChecked() == true) end)
        checkboxes[key] = box
    end

    -- Left pane: ruleset and characters ------------------------------------------------------------

    local function BuildRulesetPane()
        widgets.CreateSectionHeader(panel, 0, 0, 408, "Ruleset & Characters")
        local pane = widgets.CreateInset(panel, 0, -28, 408, 266)
        rulesetStatus = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 14, -14, 380)
        characterStatus = widgets.CreateText(pane, "GameFontDisableSmall", "TOPLEFT", pane, "TOPLEFT", 14, -36, 380)

        local options = {}
        for i, ruleset in ipairs(ns.Rulesets.ALL) do
            options[i] = { value = ruleset, label = ruleset }
        end
        rulesetField = widgets.CreateDropdown(pane, {
            width = 184, caption = "Ruleset:", options = options, current = servers.ActiveKey,
            onSelect = function(ruleset) rulesets.Select(ruleset, true) end,
        })
        rulesetField:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -66)
        widgets.CreateButton(pane, 186, "Detect Automatically", rulesets.Redetect)
            :SetPoint("LEFT", rulesetField, "RIGHT", 8, 0)

        widgets.CreateText(pane, "GameFontNormalSmall", "TOPLEFT", pane, "TOPLEFT", 14, -108, 380)
            :SetText("|cfff0d394Your Characters on This Ruleset|r")
        characterList = widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 14, -130, 380)
    end

    -- Right pane: alerts and sound -----------------------------------------------------------------

    local function BuildAlertsPane()
        widgets.CreateSectionHeader(panel, 420, 0, 408, "Alerts & Sounds")
        local pane = widgets.CreateInset(panel, 420, -28, 408, 266)
        AddCheckbox(pane, 12, -8, "showTargetBadge", "GRUDGE badge next to the target frame")
        AddCheckbox(pane, 12, -33, "playTargetSound", "Play a sound when you target a grudge (30s cooldown)")
        AddCheckbox(pane, 12, -58, "announceTargetInChat", "Chat message when you target a grudge (30s cooldown)")
        AddCheckbox(pane, 12, -83, "announceMouseoverInChat", "Chat message when you mouse over a grudge (30s cooldown)")
        AddCheckbox(pane, 12, -108, "showMinimapButton", "Minimap button")
        AddCheckbox(pane, 12, -133, "killBannerEnabled", "Banner for grudge and revenge kills", 250)
        AddCheckbox(pane, 12, -158, "killBannerSound", "Play a sound with the kill banner", 250)
        AddCheckbox(pane, 292, -158, "killBannerVoice", "With voice", 80)
        AddCheckbox(pane, 12, -183, "deathSound", "Play a sound when a grudge kills you")
        widgets.CreateButton(pane, 100, "Preview", killBanner.Preview)
            :SetPoint("TOPLEFT", pane, "TOPLEFT", 296, -133)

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
        soundField:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -214)
        widgets.CreateButton(pane, 112, "Test Sound", function() sounds.Play() end)
            :SetPoint("LEFT", soundField, "RIGHT", 10, 0)
        lifetimeText = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 14, -246, 380)
    end

    -- Bottom pane: retention and data --------------------------------------------------------------

    local function ShowRetention(seconds)
        if retentionLabel then
            retentionLabel:SetText(string.format("Remember seen players for %g min", seconds / 60))
        end
    end

    local function BuildRetentionSlider(pane)
        local name = ns.FRAME_PREFIX .. "RetentionSlider"
        retentionSlider = CreateFrame("Slider", name, pane, "OptionsSliderTemplate")
        retentionSlider:SetSize(250, 16)
        retentionSlider:SetPoint("TOPLEFT", pane, "TOPLEFT", 22, -32)
        retentionSlider:SetMinMaxValues(60, 1800)
        retentionSlider:SetValueStep(RETENTION_STEP)
        if type(retentionSlider.SetObeyStepOnDrag) == "function" then retentionSlider:SetObeyStepOnDrag(true) end
        if _G[name .. "Low"] then _G[name .. "Low"]:SetText("1 min") end
        if _G[name .. "High"] then _G[name .. "High"]:SetText("30 min") end
        retentionLabel = _G[name .. "Text"]
        -- Start at the saved value, so creating the slider never overwrites the setting.
        retentionSlider:SetValue(settings.Number("historyRetentionSeconds"))
        retentionSlider:SetScript("OnValueChanged", function(_, value)
            local seconds = ns.Util.Round(value / RETENTION_STEP) * RETENTION_STEP
            settings.Set("historyRetentionSeconds", seconds)
            ShowRetention(seconds)
        end)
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
        widgets.CreateSectionHeader(panel, 0, -306, 828, "History, Vengeance Hall & Saved Data")
        local pane = widgets.CreateInset(panel, 0, -334, 828, 128)
        BuildRetentionSlider(pane)
        AddCheckbox(pane, 316, -8, "vhNotifications", "Pop-ups (ranks, debts, achievements)", 236)
        AddCheckbox(pane, 316, -36, "vhRankSound", "Rank-up sound", 236)
        AddCheckbox(pane, 580, -8, "vhTargetStatus", "Rival status next to the target frame", 236)
        AddCheckbox(pane, 580, -36, "vhShowChallenges", "Daily and weekly challenges", 236)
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
        lifetimeText:SetText(string.format("Lifetime record (%s): %s", ruleset,
            ns.Theme.ColoredRecord(lifetime.totalKills, lifetime.totalDeaths)))
        local retention = settings.Number("historyRetentionSeconds")
        retentionSlider:SetValue(retention)
        ShowRetention(retention)
        panel.statusText:SetText(string.format("Ruleset: %s  |  Version %s", ruleset, ns.VERSION))
    end

    return tab
end
