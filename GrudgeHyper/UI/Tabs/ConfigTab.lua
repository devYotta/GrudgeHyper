-- GrudgeHyper UI/Tabs/ConfigTab.lua
-- "Grimoire Config": ruleset, alerts, retention and data management. Settings take effect through
-- SETTING_CHANGED; this file never talks to the features it configures.
local _, ns = ...

local RETENTION_STEP = 30

--- deps: widgets, dialogs, settings, servers, rulesets, sounds, killBanner, maintenance, vengeance
function ns.CreateConfigTab(deps)
    local widgets, dialogs, settings, servers = deps.widgets, deps.dialogs, deps.settings, deps.servers
    local rulesets, sounds, killBanner = deps.rulesets, deps.sounds, deps.killBanner
    local maintenance, vengeance = deps.maintenance, deps.vengeance
    local tab = { id = "config" }
    local panel, rulesetStatus, characterStatus, rulesetButton, characterList
    local soundButton, lifetimeText, retentionSlider, retentionLabel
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
        widgets.CreateSectionHeader(panel, 0, 0, 408, "Server Ruleset & Character Ledger")
        local pane = widgets.CreateInset(panel, 0, -28, 408, 266)
        rulesetStatus = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 14, -14, 380)
        characterStatus = widgets.CreateText(pane, "GameFontDisableSmall", "TOPLEFT", pane, "TOPLEFT", 14, -36, 380)

        rulesetButton = widgets.CreateButton(pane, 184, "Ruleset: PVP")
        rulesetButton:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -66)
        local menu, options = widgets.CreateDropdown(rulesetButton), {}
        for i, ruleset in ipairs(ns.Rulesets.ALL) do
            options[i] = { value = ruleset, label = ruleset }
        end
        rulesetButton:SetScript("OnClick", function()
            menu.Open(options, servers.ActiveKey(), function(ruleset) rulesets.Select(ruleset, true) end)
        end)
        widgets.CreateButton(pane, 186, "Auto-Detect Ruleset", rulesets.Redetect)
            :SetPoint("LEFT", rulesetButton, "RIGHT", 8, 0)

        widgets.CreateText(pane, "GameFontNormalSmall", "TOPLEFT", pane, "TOPLEFT", 14, -108, 380)
            :SetText("|cfff0d394Characters on Active Ruleset|r")
        characterList = widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 14, -130, 380)
    end

    -- Right pane: alerts and sound -----------------------------------------------------------------

    local function ShowSoundPreset()
        soundButton:SetText("Alert Sound: " .. sounds.Preset().label .. "  v")
    end

    local function BuildAlertsPane()
        widgets.CreateSectionHeader(panel, 420, 0, 408, "Target Alerts, Sound & UI")
        local pane = widgets.CreateInset(panel, 420, -28, 408, 266)
        AddCheckbox(pane, 12, -10, "showTargetBadge", "Show GRUDGE badge next to target frame")
        AddCheckbox(pane, 12, -38, "playTargetSound", "Play brief alert sound on grudged target (<= 3s)")
        AddCheckbox(pane, 12, -66, "announceTargetInChat", "Announce grudged target in chat (30s cooldown)")
        AddCheckbox(pane, 12, -94, "announceMouseoverInChat", "Announce grudged mouseover in chat (30s cooldown)")
        AddCheckbox(pane, 12, -122, "showMinimapButton", "Show minimap rim button")
        AddCheckbox(pane, 12, -150, "killBannerEnabled", "Kill banner when a Grudge player dies", 250)
        AddCheckbox(pane, 12, -178, "killBannerSound", "Kill banner sound (uses alert sound preset)")
        widgets.CreateButton(pane, 100, "Preview", killBanner.Preview)
            :SetPoint("TOPLEFT", pane, "TOPLEFT", 296, -150)

        soundButton = widgets.CreateButton(pane, 256, "")
        soundButton:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -214)
        local menu, options = widgets.CreateDropdown(soundButton), {}
        for i, preset in ipairs(ns.SOUND_PRESETS) do
            options[i] = { value = preset.id, label = preset.label }
        end
        soundButton:SetScript("OnClick", function()
            menu.Open(options, sounds.Preset().id, function(presetId)
                settings.Set("soundPreset", presetId)
                ShowSoundPreset()
                sounds.Play()
            end)
        end)
        widgets.CreateButton(pane, 112, "Test Sound", function() sounds.Play() end)
            :SetPoint("LEFT", soundButton, "RIGHT", 10, 0)
        lifetimeText = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 14, -246, 380)
    end

    -- Bottom pane: retention and data --------------------------------------------------------------

    local function ShowRetention(seconds)
        if retentionLabel then
            retentionLabel:SetText(string.format("Candidate History Retention: %d min (%ds)", math.floor(seconds / 60), seconds))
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
        if _G[name .. "Low"] then _G[name .. "Low"]:SetText("1m") end
        if _G[name .. "High"] then _G[name .. "High"]:SetText("30m") end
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
            label = "Clear Logs & Sessions", width = 188, run = maintenance.ClearLogs,
            title = "Clear Logs & Addon Combat Sessions", confirmLabel = "Clear Logs",
            message = "Clear inspected history, PvP kill log, death recaps, and GrudgeHyper combat sessions on %s? Lifetime tallies, Grudge List entries and Vengeance Hall progression are kept (Blizzard's damage meter is not reset).",
        },
        {
            label = "Fresh Start (Keep Grudge List)", width = 218, run = maintenance.FreshStart,
            title = "Fresh Start (Keep Grudge List)", confirmLabel = "Fresh Start",
            message = "Reset characters, logs, tallies, addon combat sessions, and settings on every ruleset (active: %s) while preserving your Grudge List entries and Vengeance Hall progression? (Blizzard's damage meter is not reset.)",
        },
        {
            label = "Purge All Data", width = 166, run = maintenance.PurgeAll,
            title = "Purge ALL GrudgeHyper Data", confirmLabel = "Purge Everything",
            message = "WARNING: This permanently deletes ALL GrudgeHyper Grudge List entries, Vengeance Hall progression, logs, tallies, addon combat sessions, characters, minimap angle, and settings across all rulesets (active: %s).",
        },
        {
            label = "Reset Vengeance Hall", width = 190, run = vengeance.Reset,
            title = "Reset Vengeance Hall Progression", confirmLabel = "Reset Vengeance",
            message = "Permanently reset Vengeance Points, ranks, Blood Debts, rivals, achievements, challenges and the Chronicle on %s? Grudge List, kill/death logs and tallies are NOT affected. Other rulesets are untouched.",
        },
    }

    local function BuildDataPane()
        widgets.CreateSectionHeader(panel, 0, -306, 828, "Retention, Vengeance Hall & Data Management")
        local pane = widgets.CreateInset(panel, 0, -334, 828, 128)
        BuildRetentionSlider(pane)
        AddCheckbox(pane, 316, -8, "vhNotifications", "Vengeance toasts (rank-ups, achievements)", 236)
        AddCheckbox(pane, 316, -36, "vhRankSound", "Rank-up sound (uses alert sound preset)", 236)
        AddCheckbox(pane, 580, -8, "vhTargetStatus", "Vengeance status beside target frame", 236)
        AddCheckbox(pane, 580, -36, "vhShowChallenges", "Show daily / weekly challenges", 236)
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
            :SetText("Only GrudgeHyper data is affected; Blizzard's damage meter is never reset. Clear Logs keeps Vengeance progression.")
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
            lines[i] = string.format("- %s (Lv %s %s)", character.name, tostring(character.level), tostring(character.class))
        end
        return #lines > 0 and table.concat(lines, "\n") or ("No characters recorded yet on " .. ruleset .. ".")
    end

    function tab.Refresh()
        local ruleset, lifetime = servers.ActiveKey(), servers.Stats()
        rulesetStatus:SetText(string.format("Active Ruleset: |cffe8b85a%s|r  (%s)", ruleset,
            rulesets.IsManual() and "Manual Override" or "Detected / Saved"))
        characterStatus:SetText("Current Character: " .. servers.OwnCharacterName())
        rulesetButton:SetText("Ruleset: " .. ruleset)
        characterList:SetText(CharacterLines(ruleset))
        for key, box in pairs(checkboxes) do
            box:SetChecked(settings.Get(key) == true)
        end
        ShowSoundPreset()
        lifetimeText:SetText(string.format("Lifetime (%s): |cffa3e635%d PvP Kill(s)|r / |cffff6655%d Death(s)|r",
            ruleset, lifetime.totalKills, lifetime.totalDeaths))
        local retention = settings.Number("historyRetentionSeconds")
        retentionSlider:SetValue(retention)
        ShowRetention(retention)
        panel.statusText:SetText(string.format("Ruleset: %s | Version: %s", ruleset, ns.VERSION))
    end

    return tab
end
