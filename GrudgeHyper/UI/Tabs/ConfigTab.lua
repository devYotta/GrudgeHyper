-- GrudgeHyper UI/Tabs/ConfigTab.lua
-- "Settings", laid out like the game's own options: sections on the left, the chosen one on the right. Settings take
-- effect through SETTING_CHANGED; this file never talks to the features it configures. The rows of a page are a list, so
-- a new setting is one more entry in BuildPages.
local _, ns = ...

local L = ns.L
local MENU_WIDTH, MENU_ROW = 190, 34
local PAGE_X, PAGE_WIDTH, PAGE_HEIGHT = 202, 626, 430
local CONTROL_X, CONTROL_WIDTH = 384, 216 -- every control starts at the same place
local ROW_HEIGHT, TALL_ROW_HEIGHT, ONE_LINE_HEIGHT = 44, 56, 16 -- with one or two lines of description
local BADGE_SIDES = {
    { value = "RIGHT", label = L("Right") }, { value = "LEFT", label = L("Left") },
    { value = "ABOVE", label = L("Above") }, { value = "BELOW", label = L("Below") },
}

local ABOUT = {
    L("GrudgeHyper remembers who killed you in world PvP, and keeps score until you get even."),
    L("Every death shows who did it. Every killer owes you a Blood Debt, and settling it earns Vengeance Points, ranks and "
        .. "achievements. Keep notes on your worst enemies, hunt them together with your guild, or swear a pact with a few "
        .. "friends and answer each other's rallies."),
}
-- what: its pages and features, up to two lines. why: how it helps, one or two lines.
local TAB_GUIDE = {
    { id = "vengeance", title = L("Vengeance Hall"),
        what = L("Your rank and Vengeance Points, every open Blood Debt, your worst nemeses, achievements, challenges, and a Chronicle of it all."),
        why = L("Shows who still owes you, and gives you a reason to go after them.") },
    { id = "guild", title = L("Guild Vendetta"),
        what = L("The Hunt for enemies your guild wants dead, rallies when somebody was killed, a monthly leaderboard with rewards, and "
            .. "Guild Scout to find other guilds."),
        why = L("Turns your revenge into a guild effort: everybody knows whom to kill and who needs help.") },
    { id = "bloodbound", title = L("Bloodbound"),
        what = L("Kindred are players near you who also use GrudgeHyper. A pact is a sworn group of friends with shared targets and its own rallies."),
        why = L("Warns you of killers nearby and brings friends to your side, even without a guild.") },
    { id = "history", title = L("PvP History"),
        what = L("Encounters lists enemies you came across. Death Recaps and Kill Recaps show each fight with its damage and everybody involved."),
        why = L("Find out who really killed you and who helped, and put them on your Grudge List with one click.") },
    { id = "grudge", title = L("Grudge List"),
        what = L("Everybody you haven't forgiven, each with a dossier: your notes, your record against them, and where you met."),
        why = L("Never forget a name. You are alerted when one of them shows up, and can make them a pact or guild target.") },
    { id = "config", title = L("Settings"),
        what = L("Alerts, sounds, the target badge, the kill banner, what you share with other players, and your saved data."),
        why = L("Make GrudgeHyper as loud or as quiet as you like, and move every alert to where you want it.") },
}
local ABOUT_WIDTH, GUIDE_X, GUIDE_HEIGHT = 590, 62, 82
local ABOUT_FACTS = {
    { L("Fair play"), L("GrudgeHyper only watches and takes notes. It never targets, attacks, casts or moves for you, and it pauses in "
        .. "battlegrounds and arenas.") },
    { L("Your data"), L("Everything is saved on this computer. What other players can see is up to you: look under Guild & Sharing "
        .. "and Bloodbound.") },
    { L("Commands"), L("/ghyper opens this window. %s \"note\" puts your target on the Grudge List. /ghyper help lists the rest.") },
}

--- deps: widgets, dialogs, view, settings, servers, rulesets, sounds, killBanner, badges, nearbyWindow, nameplateIcons, noticeEditor, recorderWindow,
---       maintenance, languageChoice, vengeance, log
function ns.CreateConfigTab(deps)
    local widgets, dialogs, view, settings, servers = deps.widgets, deps.dialogs, deps.view, deps.settings, deps.servers
    local Shared = ns.VengeanceUI
    local rulesets, sounds, killBanner, badges = deps.rulesets, deps.sounds, deps.killBanner, deps.badges
    local maintenance, vengeance = deps.maintenance, deps.vengeance
    local tab = { id = "config" }
    local panel
    local pages, frames, menuRows = {}, {}, {}
    local refreshers = {} -- page ID -> functions that show the saved values

    -- Controls. Each gets its row and entry, and returns a function that shows the saved value. ------

    local function Place(control, row, x)
        control:SetPoint("LEFT", row, "LEFT", CONTROL_X + (x or 0), 0)
    end

    local controls = {}

    -- needs: keys of settings without which this one has no effect
    function controls.check(row, entry)
        local box = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        box:SetSize(28, 28)
        Place(box, row, -4)
        if box.Text then box.Text:SetText("") end
        box:SetScript("OnClick", function(self)
            settings.Set(entry.key, self:GetChecked() == true)
            tab.Refresh()
        end)
        if entry.tip then
            widgets.AddTooltip(box, "ANCHOR_RIGHT", function(_, tooltip)
                tooltip:SetText(entry.label, 1.00, 0.78, 0.39)
                tooltip:AddLine(entry.tip, 0.9, 0.9, 0.9, true)
            end)
        end
        return function()
            local isUsable = true
            for _, key in ipairs(entry.needs or {}) do isUsable = isUsable and settings.Get(key) == true end
            box:SetChecked(settings.Get(entry.key) == true)
            box:SetEnabled(isUsable)
            row:SetAlpha(isUsable and 1 or 0.45)
        end
    end

    -- name, low, high, step, format(value). isLate: takes effect when the mouse button is released, for a setting that
    -- moves the slider itself.
    function controls.slider(row, entry)
        local name = ns.FRAME_PREFIX .. entry.name
        local slider = CreateFrame("Slider", name, row, "OptionsSliderTemplate")
        slider:SetSize(CONTROL_WIDTH - 56, 16)
        Place(slider, row)
        slider:SetMinMaxValues(entry.low, entry.high)
        slider:SetValueStep(entry.step)
        if type(slider.SetObeyStepOnDrag) == "function" then slider:SetObeyStepOnDrag(true) end
        for _, part in ipairs({ "Text", "Low", "High" }) do
            if _G[name .. part] then _G[name .. part]:SetText("") end
        end
        local shown = widgets.CreateText(row, "GameFontHighlight", "LEFT", slider, "RIGHT", 8, 0, 54)
        -- Start at the saved value, so creating the slider never overwrites the setting.
        slider:SetValue(settings.Number(entry.key))
        slider:SetScript("OnValueChanged", function(_, value)
            local rounded = ns.Util.Round(value / entry.step) * entry.step
            if not entry.isLate then settings.Set(entry.key, rounded) end
            shown:SetText(entry.format(rounded))
        end)
        if entry.isLate then
            slider:SetScript("OnMouseUp", function(self)
                settings.Set(entry.key, ns.Util.Round(self:GetValue() / entry.step) * entry.step)
            end)
        end
        return function()
            local value = settings.Number(entry.key)
            slider:SetValue(value)
            shown:SetText(entry.format(value))
        end
    end

    -- options, current(), onSelect(value)
    function controls.choice(row, entry)
        local field = widgets.CreateDropdown(row, {
            width = CONTROL_WIDTH, height = 26, options = entry.options, current = entry.current, onSelect = entry.onSelect,
        })
        Place(field, row)
        return function()
            for _, option in ipairs(entry.options) do
                if option.value == entry.current() then field.SetLabel(option.label) end
            end
        end
    end

    -- button: its text, onClick()
    function controls.button(row, entry)
        Place(widgets.CreateButton(row, CONTROL_WIDTH, entry.button, function() entry.onClick() end, 26), row)
    end

    -- Pages ----------------------------------------------------------------------------------------

    local function Percent(value) return string.format("%d%%", value) end

    -- An action that asks first. message: %s is the active ruleset
    local function Action(label, text, button, title, message, confirmLabel, run)
        return { kind = "button", label = label, text = text, button = button, isTall = true, onClick = function()
            dialogs.Confirm({
                title = title, message = L.Format(message, servers.ActiveKey()), confirmLabel = confirmLabel, onConfirm = run,
            })
        end }
    end

    local function CharacterLines()
        local characters, lines = servers.Characters(), {}
        for i = 1, math.min(#characters, 6) do
            lines[i] = string.format("%s, %s", characters[i].name, ns.Theme.LevelAndClass(characters[i].level, characters[i].class))
        end
        return #lines > 0 and table.concat(lines, "\n") or (L("No characters on %s yet.", servers.ActiveKey()))
    end

    -- Below the rows of the General page.
    local function BuildCharacters(page, y)
        Shared.CreateHeading(widgets, page, 14, y - 10, PAGE_WIDTH - 28, L("Your Characters on This Ruleset"))
        local current = widgets.CreateText(page, "GameFontHighlight", "TOPLEFT", page, "TOPLEFT", 18, y - 42, 340)
        local record = widgets.CreateText(page, "GameFontHighlight", "TOPLEFT", page, "TOPLEFT", CONTROL_X, y - 42, PAGE_WIDTH - CONTROL_X - 14)
        local list = widgets.CreateWrappedText(page, "GameFontHighlightSmall", 18, y - 64, 580)
        return function()
            local lifetime = servers.Stats()
            current:SetText(L("Current character: %s", servers.CharacterLabel(servers.OwnCharacterName())))
            record:SetText(L("Lifetime record: %s", ns.Theme.ColoredRecord(lifetime.totalKills, lifetime.totalDeaths)))
            list:SetText(CharacterLines())
        end
    end

    -- Longer than the page, so it scrolls.
    local function BuildAbout(page)
        local scroll = CreateFrame("ScrollFrame", ns.FRAME_PREFIX .. "AboutScroll", page, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -6)
        scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -28, 6)
        local child = CreateFrame("Frame", nil, scroll)
        scroll:SetScrollChild(child)
        local function Icon(texture, size, y)
            local icon = child:CreateTexture(nil, "ARTWORK")
            icon:SetSize(size, size)
            icon:SetPoint("TOPLEFT", child, "TOPLEFT", 14, y)
            ns.Icons.Apply(icon, texture)
        end
        Icon(ns.Assets.ADDON_ICON, 72, -12)
        widgets.CreateText(child, "GameFontNormalLarge", "TOPLEFT", child, "TOPLEFT", 102, -22, 440)
            :SetText("|cffe8364fGrudge|r|cffffb347Hyper|r")
        widgets.CreateText(child, "GameFontDisable", "TOPLEFT", child, "TOPLEFT", 102, -48, 440)
            :SetText(L("Version %s for WoW Forever", ns.VERSION))
        widgets.CreateWrappedText(child, "GameFontNormal", 14, -98, ABOUT_WIDTH - 28):SetText(ABOUT[1])
        widgets.CreateWrappedText(child, "GameFontHighlight", 14, -124, ABOUT_WIDTH - 28):SetText(ABOUT[2])

        local y = -196
        Shared.CreateHeading(widgets, child, 10, y, ABOUT_WIDTH - 20, L("Something Isn't Working?"))
        widgets.CreateWrappedText(child, "GameFontHighlight", 14, y - 34, ABOUT_WIDTH - 230)
            :SetText(L("Record what GrudgeHyper does while it happens, then copy the text for whoever helps you."))
        widgets.CreateButton(child, 180, L("Log Recorder"), function() deps.recorderWindow.Open() end, 26)
            :SetPoint("TOPRIGHT", child, "TOPLEFT", ABOUT_WIDTH - 16, y - 34)
        y = y - 84
        Shared.CreateHeading(widgets, child, 10, y, ABOUT_WIDTH - 20, L("What You Find in Each Tab"))
        y = y - 34
        for _, guide in ipairs(TAB_GUIDE) do
            Icon(ns.Icons.TABS[guide.id], 36, y - 2)
            widgets.CreateText(child, "GameFontNormal", "TOPLEFT", child, "TOPLEFT", GUIDE_X, y, ABOUT_WIDTH - GUIDE_X - 14):SetText(guide.title)
            local what = widgets.CreateWrappedText(child, "GameFontHighlightSmall", GUIDE_X, y - 17, ABOUT_WIDTH - GUIDE_X - 14)
            what:SetText(guide.what)
            local why = widgets.CreateText(child, "GameFontHighlightSmall", "TOPLEFT", what, "BOTTOMLEFT", 0, -4, ABOUT_WIDTH - GUIDE_X - 14)
            why:SetWordWrap(true)
            why:SetText(guide.why)
            why:SetTextColor(0.86, 0.70, 0.42)
            y = y - GUIDE_HEIGHT
        end
        for _, fact in ipairs(ABOUT_FACTS) do
            Shared.CreateHeading(widgets, child, 10, y - 4, ABOUT_WIDTH - 20, fact[1])
            widgets.CreateWrappedText(child, "GameFontHighlight", 14, y - 36, ABOUT_WIDTH - 28):SetText(fact[2]:format(ns.ADD_COMMAND))
            y = y - 76
        end
        child:SetSize(ABOUT_WIDTH, -y)
    end

    local function BuildPages()
        local rulesetOptions, soundOptions = {}, {}
        for i, ruleset in ipairs(ns.Rulesets.ALL) do rulesetOptions[i] = { value = ruleset, label = ruleset } end
        for i, preset in ipairs(ns.SOUND_PRESETS) do soundOptions[i] = { value = preset.id, label = preset.label } end
        pages = {
            { id = "general", label = L("General"), rows = {
                { kind = "choice", label = L("Language"), text = L("Changing it reloads the interface."), options = deps.languageChoice.Options(),
                    current = deps.languageChoice.Current, onSelect = function(language)
                        deps.languageChoice.Select(language)
                        tab.Refresh() -- the old one stays until the user agrees
                    end },
                { kind = "choice", label = L("Ruleset"), text = function()
                    return L("Playing on |cffe8b85a%s|r (%s)", servers.ActiveKey(), rulesets.IsManual() and L("your choice") or L("detected"))
                end, options = rulesetOptions, current = servers.ActiveKey, onSelect = function(ruleset) rulesets.Select(ruleset, true) end },
                { kind = "button", label = L("Ruleset detection"), text = L("Goes back to the ruleset of your character's server."),
                    button = L("Detect Automatically"), onClick = rulesets.Redetect },
                { kind = "check", key = "showMinimapButton", label = L("Minimap button"), text = L("Click it to open GrudgeHyper.") },
                { kind = "slider", key = "windowSize", name = "WindowSizeSlider", label = L("Window size"), isLate = true,
                    text = L("This window with its menus and dialogs, as far as it fits on your screen."), low = settings.Number("minWindowSize"),
                    high = settings.Number("maxWindowSize"), step = 5, format = Percent },
                { kind = "slider", key = "mapPinSize", name = "MapPinSizeSlider", label = L("Size of map markers"),
                    text = L("For deaths, sightings and pact targets on the world map."), low = settings.Number("minMapPinSize"),
                    high = settings.Number("maxMapPinSize"), step = 10, format = Percent },
            }, extra = BuildCharacters },
            { id = "alerts", label = L("Alerts & Sounds"), rows = {
                { kind = "choice", label = L("Alert sound"), text = L("Plays when you target a grudge."), options = soundOptions,
                    current = function() return sounds.Preset().id end, onSelect = function(presetId)
                        settings.Set("soundPreset", presetId)
                        sounds.Play()
                    end },
                { kind = "button", label = L("Listen to it"), text = L("Plays the chosen sound once."), button = L("Test Sound"),
                    onClick = function() sounds.Play() end },
                { kind = "check", key = "playTargetSound", label = L("Sound when you target a grudge"), text = L("At most every 30 seconds for each player.") },
                { kind = "check", key = "announceTargetInChat", label = L("Chat message when you target a grudge"),
                    text = L("At most every 30 seconds for each player.") },
                { kind = "check", key = "announceMouseoverInChat", label = L("Chat message when you mouse over a grudge"),
                    text = L("At most every 30 seconds for each player.") },
                { kind = "check", key = "deathSound", label = L("Sound when a grudge kills you"), text = L("Also when they only took part in it.") },
                { kind = "check", key = "grudgePrompt", label = L("Ask about your killer"),
                    text = L("After a death, when the killer isn't on your Grudge List yet.") },
            } },
            { id = "notices", label = L("Notifications"), rows = {
                { kind = "button", label = L("Position"), text = L("Drag the four groups of alerts: answers, warnings, achievements and the kill banner. Also opens with the game's Edit Mode."),
                    button = L("Open Edit Mode"), isTall = true, onClick = function() deps.noticeEditor.Open("config") end },
                { kind = "slider", key = "noticeSize", name = "NoticeSizeSlider", label = L("Size"), text = L("Of every alert except the kill banner."),
                    low = settings.Number("minNoticeSize"), high = settings.Number("maxNoticeSize"), step = 5, format = Percent },
                { kind = "check", key = "quietCombat", label = L("Quiet in combat"), text = L("Pop-ups, invitations and rewards wait until the fight is over.") },
                { kind = "check", key = "nearbySound", label = L("Enemy sound"), text = L("For enemies nearby and near your corpse.") },
                { kind = "check", key = "rallySound", label = L("Rally sound"), text = L("When a guildmate or pact member on your map needs help."), needs = { "assistWindow" } },
                { kind = "check", key = "kindredSound", label = L("Kindred sound"), text = L("When somebody near you was killed."), needs = { "shareKindred" } },
                { kind = "check", key = "pactSound", label = L("Pact sound"), text = L("For sightings of pact targets and invitations.") },
                { kind = "check", key = "popupSound", label = L("Pop-up sound"), text = L("For ranks, achievements, rewards and the question about your killer.") },
            } },
            { id = "nearby", label = L("Nearby Enemies"), rows = {
                { kind = "check", key = "nearbyAlert", label = L("Nearby alert"), isTall = true,
                    text = L("A small window when the nameplate of a grudge, nemesis, Hunt target or pact target appears.") },
                { kind = "check", key = "nameplateIcons", label = L("Icons above nameplates"), text = L("Shows what an enemy is to you, also Blood Debts.") },
                { kind = "slider", key = "nameplateIconSize", name = "NameplateIconSizeSlider", label = L("Size of the icons"),
                    text = L("Applies right away."), low = settings.Number("minNameplateIconSize"),
                    high = settings.Number("maxNameplateIconSize"), step = 10, format = Percent },
                { kind = "check", key = "corpseWarning", label = L("Corpse warning"), isTall = true,
                    text = L("While you are a ghost: enemies seen near your corpse, by you, your Kindred or your rally.") },
                { kind = "button", label = L("Try it out"), text = L("Shows examples, also above every nameplate on screen."), button = L("Preview"),
                    onClick = function()
                        deps.nearbyWindow.Preview()
                        if deps.nameplateIcons.Preview() == 0 then deps.log.Print(L("No nameplates on screen right now, so you only see the window.")) end
                    end },
            } },
            { id = "badge", label = L("Target Badge"), rows = {
                { kind = "check", key = "showTargetBadge", label = L("Badge for grudges"), text = L("An emblem beside your target who is on your Grudge List.") },
                { kind = "check", key = "vhTargetStatus", label = L("Badge for rivals"), text = L("The same for Blood Debts, rivals and nemeses.") },
                { kind = "choice", label = L("Position"), text = L("Where it stands beside the target's portrait."), options = BADGE_SIDES,
                    current = function() return settings.Get("targetBadgeSide") end,
                    onSelect = function(side) settings.Set("targetBadgeSide", side) end },
                { kind = "slider", key = "targetBadgeSize", name = "BadgeSizeSlider", label = L("Size"), text = L("Without a target, moving it shows an example."),
                    low = settings.Number("minTargetBadgeSize"), high = settings.Number("maxTargetBadgeSize"), step = 5, format = Percent },
                { kind = "button", label = L("Try it out"), text = L("Shows another badge each time."), button = L("Preview"),
                    onClick = function() badges.Preview() end },
            } },
            { id = "banner", label = L("Kill Banner"), rows = {
                { kind = "check", key = "killBannerEnabled", label = L("Show the kill banner"), text = L("For grudge, revenge, Hunt and pact kills.") },
                { kind = "check", key = "killBannerSound", label = L("Sound"), text = L("Plays together with the banner."), needs = { "killBannerEnabled" } },
                { kind = "check", key = "killBannerTheme", label = L("Kill theme"), text = L("A short piece of music for each kind of kill."),
                    needs = { "killBannerEnabled", "killBannerSound" } },
                { kind = "button", label = L("Try it out"), text = L("Shows another kind of kill each time."), button = L("Preview"),
                    onClick = function() killBanner.Preview() end },
                { kind = "check", key = "killScreenshot", label = L("Trophy screenshots"), text = L("Takes a picture of your Hunt and pact kills.") },
                { kind = "button", label = L("Try a screenshot"), text = L("Saves one picture in the game's Screenshots folder."),
                    button = L("Take a Test Picture"), onClick = function() killBanner.TestScreenshot() end },
            } },
            { id = "vengeance", label = L("Vengeance Hall"), rows = {
                { kind = "check", key = "vhNotifications", label = L("Pop-ups"), text = L("For new ranks, Blood Debts and achievements.") },
                { kind = "check", key = "vhShowChallenges", label = L("Daily and weekly challenges"), text = L("Shown on the Overview of the Vengeance Hall.") },
            } },
            { id = "guild", label = L("Guild & Sharing"), rows = {
                { kind = "check", key = "shareGuild", label = L("Guild sharing"), isTall = true,
                    text = L("The Hunt, rallies, guild points and rewards, together with guildmates who turned this on as well."),
                    tip = L("Shares your nominations, kills from The Hunt, rallies and guild points with guildmates who turned this on as well. "
                        .. "The Guild Vendetta tab explains it in full while this is off.") },
                { kind = "check", key = "assistWindow", label = L("Rally window"), isTall = true,
                    text = L("Opens after you were killed, and when a guildmate or pact member on your map needs help.") },
                { kind = "check", key = "shareProfile", label = L("Show my profile to other players"), isTall = true,
                    text = L("Your rank, points and achievements, for players with GrudgeHyper who hover over you.") },
            } },
            { id = "bloodbound", label = L("Bloodbound"), rows = {
                { kind = "check", key = "shareKindred", label = L("Kindred warnings"), isTall = true,
                    text = L("Players nearby who also use GrudgeHyper warn each other when an enemy player kills one of them."),
                    tip = L("Your Kindred see your name, class and level, and after a death who killed you, when, and in which zone. Those you met, "
                        .. "your guild and your pact also see the exact place, and are told where you see their killer. Nothing is sent while this is off.") },
                { kind = "check", key = "kindredWindow", label = L("Window for warnings"), text = L("A small window for each warning."), needs = { "shareKindred" } },
                { kind = "check", key = "pactInvites", label = L("Pact invitations"), text = L("Other players may invite you to their pact.") },
            } },
            { id = "data", label = L("Saved Data"), rows = {
                { kind = "slider", key = "historyRetentionSeconds", name = "RetentionSlider", label = L("Remember seen players"),
                    text = L("How long players you met stay in PvP History."), low = 60, high = 1800, step = 30,
                    format = function(seconds) return L("%g min", seconds / 60) end },
                Action(L("History"), L("PvP history, kill log and death recaps. Totals, Grudge List and Vengeance Hall stay."), L("Clear History"),
                    L("Clear your history?"), L("This clears your PvP history, kill log and death recaps on %s. Lifetime totals, your Grudge "
                    .. "List and the Vengeance Hall stay."), L("Clear It"), maintenance.ClearLogs),
                Action(L("Vengeance Hall"), L("Points, rank, Blood Debts, rivals, achievements and Chronicle of this ruleset."), L("Reset Vengeance Hall"),
                    L("Reset the Vengeance Hall?"), L("This deletes your points, rank, Blood Debts, rivals, achievements, challenges and "
                    .. "Chronicle on %s. Your Grudge List, logs and totals stay. You can't undo this."), L("Reset It"), vengeance.Reset),
                Action(L("Fresh start"), L("Logs, totals, characters and settings of every ruleset. Grudge List and Vengeance Hall stay."),
                    L("Fresh Start (Keep Grudges)"), L("Make a fresh start?"), L("This deletes logs, totals, characters and settings on every "
                    .. "ruleset, not just %s. Your Grudge List and Vengeance Hall stay."), L("Start Over"), maintenance.FreshStart),
                Action(L("Everything"), L("All of the above and your Grudge List, on every ruleset. You can't undo this."), L("Delete Everything"),
                    L("Delete everything?"), L("This deletes your Grudge List, Vengeance Hall, logs, totals and settings on every ruleset, "
                    .. "not just %s. You can't undo this."), L("Delete It All"), maintenance.PurgeAll),
            }, extra = function(page, y)
                widgets.CreateText(page, "GameFontDisableSmall", "TOPLEFT", page, "TOPLEFT", 18, y - 16, 590)
                    :SetText(L("These buttons only touch GrudgeHyper. Blizzard's damage meter keeps its own data."))
            end },
            { id = "about", label = L("About"), rows = {}, extra = BuildAbout },
        }
    end

    local function BuildRow(page, entry, y)
        local row = CreateFrame("Frame", nil, page)
        row:SetPoint("TOPLEFT", page, "TOPLEFT", 6, y)
        widgets.CreateText(row, "GameFontNormal", "TOPLEFT", row, "TOPLEFT", 12, -7, 360):SetText(entry.label)
        local text = widgets.CreateWrappedText(row, "GameFontHighlightSmall", 12, -24, 360)
        text:SetTextColor(0.72, 0.67, 0.58)
        local line = row:CreateTexture(nil, "BORDER")
        line:SetSize(PAGE_WIDTH - 36, 1)
        line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 12, 0)
        line:SetColorTexture(0.76, 0.58, 0.24, 0.16)
        local isDynamic = type(entry.text) == "function"
        if not isDynamic then text:SetText(entry.text) end
        -- A translation can need a second line where the English text does not.
        local height = (entry.isTall or (text:GetStringHeight() or 0) > ONE_LINE_HEIGHT) and TALL_ROW_HEIGHT or ROW_HEIGHT
        row:SetSize(PAGE_WIDTH - 12, height)
        local show = controls[entry.kind](row, entry)
        return y - height, function()
            if isDynamic then text:SetText(entry.text()) end
            if show then show() end
        end
    end

    local function BuildPage(page)
        local frame = CreateFrame("Frame", nil, panel)
        frame:SetSize(PAGE_WIDTH, PAGE_HEIGHT + 32)
        frame:SetPoint("TOPLEFT", panel, "TOPLEFT", PAGE_X, 0)
        Shared.CreateHeading(widgets, frame, 0, 0, PAGE_WIDTH, ns.Util.Upper(page.label))
        local inset = Shared.CreatePanel(widgets, frame, 0, -32, PAGE_WIDTH, PAGE_HEIGHT)
        local y, list = -6, {}
        for _, entry in ipairs(page.rows) do
            y, list[#list + 1] = BuildRow(inset, entry, y)
        end
        if page.extra then list[#list + 1] = page.extra(inset, y) end
        frames[page.id], refreshers[page.id] = frame, list
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        BuildPages()
        Shared.CreateHeading(widgets, panel, 0, 0, MENU_WIDTH, L("SETTINGS"))
        local menu = Shared.CreatePanel(widgets, panel, 0, -32, MENU_WIDTH, PAGE_HEIGHT)
        for i, page in ipairs(pages) do
            local row = widgets.CreateSelectButton(menu, MENU_WIDTH - 12, MENU_ROW, function()
                view.configPage = page.id
                tab.Refresh()
            end)
            row:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -8 - (i - 1) * (MENU_ROW + 4))
            row.text:SetFontObject("GameFontNormal")
            row.text:SetText(page.label)
            menuRows[page.id] = row
            BuildPage(page)
        end
        return panel
    end

    function tab.Refresh()
        for id, frame in pairs(frames) do
            local isShown = id == view.configPage
            frame:SetShown(isShown)
            menuRows[id]:SetSelected(isShown)
            if isShown then menuRows[id].text:SetTextColor(1, 0.95, 0.80) else menuRows[id].text:SetTextColor(0.94, 0.76, 0.40) end
        end
        for _, show in ipairs(refreshers[view.configPage]) do show() end
        panel.statusText:SetText(L("Ruleset: %s  |  Version %s", servers.ActiveKey(), ns.VERSION))
    end

    return tab
end
