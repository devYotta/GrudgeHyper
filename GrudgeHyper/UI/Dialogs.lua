-- GrudgeHyper UI/Dialogs.lua
-- The modal dialogs: write a grudge note, confirm a destructive action, and pick from a few choices before one.
local _, ns = ...

local L = ns.L
local RELOAD_SECONDS = 1 -- after that the game did not do it

--- deps: widgets, grudges, identity, settings, clock, log
function ns.CreateDialogs(deps)
    local widgets, grudges, identity, settings = deps.widgets, deps.grudges, deps.identity, deps.settings
    local noteDialog, confirmDialog, choiceDialog, reasonDialog
    local dialogs = {}
    local created, scale = {}, 1

    --- The size follows the main window.
    function dialogs.SetScale(value)
        scale = value
        for _, dialog in ipairs(created) do dialog:SetScale(scale) end
    end

    --- Background opacity follows the main window's slider.
    function dialogs.ApplyOpacity()
        local alpha = settings.UiAlpha()
        if noteDialog then
            widgets.ApplyBackdrop(noteDialog, { edge = 14, inset = 4,
                bg = { 0.13, 0.09, 0.05, math.min(0.97, alpha + 0.04) }, border = { 0.82, 0.62, 0.24, 0.98 } })
        end
        if choiceDialog then
            widgets.ApplyBackdrop(choiceDialog, { edge = 14, inset = 4,
                bg = { 0.14, 0.08, 0.05, math.min(0.98, alpha + 0.05) }, border = { 0.86, 0.46, 0.20, 0.98 } })
        end
        if reasonDialog then
            widgets.ApplyBackdrop(reasonDialog, { edge = 14, inset = 4,
                bg = { 0.13, 0.09, 0.05, math.min(0.97, alpha + 0.04) }, border = { 0.60, 0.42, 0.86, 0.98 } })
        end
        if confirmDialog then
            widgets.ApplyBackdrop(confirmDialog, { edge = 14, inset = 4,
                bg = { 0.14, 0.08, 0.05, math.min(0.98, alpha + 0.05) }, border = { 0.86, 0.46, 0.20, 0.98 } })
        end
    end

    local function CreateDialog(name, width, height, acceptWidth, cancelWidth)
        local dialog = CreateFrame("Frame", ns.FRAME_PREFIX .. name, UIParent, "BackdropTemplate")
        dialog:SetSize(width, height)
        dialog:SetScale(scale)
        created[#created + 1] = dialog
        dialog:SetPoint("CENTER")
        dialog:SetFrameStrata("DIALOG")
        widgets.MakeDraggable(dialog)
        dialog:Hide()
        dialog.title = widgets.CreateText(dialog, "GameFontNormal", "TOPLEFT", dialog, "TOPLEFT", 16, -14, width - 60)
        local close = CreateFrame("Button", nil, dialog, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", -2, -2)
        dialog.accept = widgets.CreateButton(dialog, acceptWidth, "")
        dialog.accept:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -16, 14)
        local cancel = widgets.CreateButton(dialog, cancelWidth, L("Cancel"), function() dialog:Hide() end)
        cancel:SetPoint("RIGHT", dialog.accept, "LEFT", -8, 0)
        return dialog
    end

    local function CreateNoteDialog()
        local dialog = CreateDialog("NoteDialog", 390, 170, 116, 95)
        dialog.accept:SetText(L("Save Grudge"))
        dialog.player = widgets.CreateText(dialog, "GameFontHighlight", "TOPLEFT", dialog, "TOPLEFT", 16, -38, 355)
        widgets.CreateText(dialog, "GameFontDisableSmall", "TOPLEFT", dialog, "TOPLEFT", 16, -60, 355)
            :SetText(L("What did they do? (optional)"))
        local edit = CreateFrame("EditBox", ns.FRAME_PREFIX .. "NoteEditBox", dialog, "InputBoxTemplate")
        edit:SetSize(354, 24)
        edit:SetPoint("TOPLEFT", dialog, "TOPLEFT", 20, -80)
        edit:SetAutoFocus(true)
        edit:SetMaxLetters(200)
        dialog.edit = edit
        local function Submit()
            dialog:Hide()
            grudges.Add(dialog.record, edit:GetText())
        end
        widgets.OnClick(dialog.accept, Submit)
        edit:SetScript("OnEnterPressed", Submit)
        edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
        return dialog
    end

    --- Adds (or edits the note of) any player record: encounter, death candidate, rival or grudge.
    function dialogs.GrudgeNote(record)
        local allowed, reason = grudges.CanAdd(record)
        if not allowed then
            deps.log.Print(reason)
            return
        end
        noteDialog = noteDialog or CreateNoteDialog()
        dialogs.ApplyOpacity()
        local key = identity.DisplayKey(record)
        local existing = grudges.Find(key, record.name, record.realm)
        noteDialog.record = record
        noteDialog.title:SetText(existing and L("|cfff0d394Edit Grudge|r") or L("|cfff0d394New Grudge|r"))
        noteDialog.player:SetText(L("Player: |cffffc864%s|r", identity.Display(key, record.name, record.realm)))
        noteDialog.edit:SetText(existing and existing.note or "")
        noteDialog:Show()
        noteDialog.edit:SetFocus()
        noteDialog.edit:HighlightText()
    end

    --- A line of text that the pact will read. options: { title, player, value, confirmLabel, onConfirm(text) }. For
    --- something else than a reason about a player, prompt and maxLetters.
    function dialogs.Reason(options)
        if not reasonDialog then
            reasonDialog = CreateDialog("ReasonDialog", 390, 170, 116, 95)
            reasonDialog.player = widgets.CreateText(reasonDialog, "GameFontHighlight", "TOPLEFT", reasonDialog, "TOPLEFT", 16, -38, 355)
            reasonDialog.prompt = widgets.CreateText(reasonDialog, "GameFontDisableSmall", "TOPLEFT", reasonDialog, "TOPLEFT", 16, -60, 355)
            local edit = CreateFrame("EditBox", ns.FRAME_PREFIX .. "ReasonEditBox", reasonDialog, "InputBoxTemplate")
            edit:SetSize(354, 24)
            edit:SetPoint("TOPLEFT", reasonDialog, "TOPLEFT", 20, -80)
            edit:SetAutoFocus(true)
            edit:SetScript("OnEscapePressed", function() reasonDialog:Hide() end)
            reasonDialog.edit = edit
        end
        dialogs.ApplyOpacity()
        local function Submit()
            reasonDialog:Hide()
            options.onConfirm(reasonDialog.edit:GetText() or "")
        end
        widgets.OnClick(reasonDialog.accept, Submit)
        reasonDialog.edit:SetScript("OnEnterPressed", Submit)
        reasonDialog.accept:SetText(options.confirmLabel)
        reasonDialog.title:SetText("|cffcfa6ff" .. options.title .. "|r")
        reasonDialog.player:SetText(options.player and L("Player: |cffffc864%s|r", options.player) or "")
        reasonDialog.prompt:SetText(options.prompt)
        reasonDialog.edit:SetMaxLetters(options.maxLetters)
        reasonDialog.edit:SetText(options.value or "")
        reasonDialog:Show()
        reasonDialog.edit:SetFocus()
        reasonDialog.edit:HighlightText()
    end

    --- options: { title, message, confirmLabel, onConfirm, reloads }. reloads: the interface is reloaded after onConfirm.
    function dialogs.Confirm(options)
        if not confirmDialog then
            confirmDialog = CreateDialog("ConfirmDialog", 420, 174, 124, 96)
            confirmDialog.body = widgets.CreateWrappedText(confirmDialog, "GameFontHighlightSmall", 16, -40, 388)
        end
        dialogs.ApplyOpacity()
        confirmDialog.title:SetText("|cffff6655" .. options.title .. "|r")
        confirmDialog.body:SetText(options.message)
        confirmDialog.accept:SetText(options.confirmLabel)
        deps.log.Trace("question: %s", deps.log.Text(options.title))
        widgets.OnClick(confirmDialog.accept, function()
            if not options.reloads then
                confirmDialog:Hide()
                options.onConfirm()
                return
            end
            -- The game only allows this directly in the click, so the dialog stays open.
            options.onConfirm()
            ReloadUI()
            deps.clock.After(RELOAD_SECONDS, function()
                deps.log.Trace("ERROR the game did not reload the interface")
                confirmDialog.body:SetText(L("The game didn't allow the reload. Type /reload in the chat and press Enter. Your choice is already saved."))
            end)
        end)
        confirmDialog:Show()
    end

    -- Choices ------------------------------------------------------------------------------------------

    local CHOICE_WIDTH, CHOICE_ROW, MAX_GROUPS, MAX_CHOICES = 440, 24, 2, 5

    local function CreateChoiceDialog()
        local dialog = CreateDialog("ChoiceDialog", CHOICE_WIDTH, 200, 124, 96)
        dialog.body = widgets.CreateWrappedText(dialog, "GameFontHighlightSmall", 16, -38, CHOICE_WIDTH - 32)
        dialog.groups = {}
        for g = 1, MAX_GROUPS do
            local group = { rows = {} }
            group.title = widgets.CreateText(dialog, "GameFontNormalSmall", "TOPLEFT", dialog, "TOPLEFT", 16, 0, CHOICE_WIDTH - 32)
            for i = 1, MAX_CHOICES do
                local row = widgets.CreateSelectButton(dialog, CHOICE_WIDTH - 32, CHOICE_ROW, function(self)
                    group.value = self.value
                    dialog.Update()
                end)
                row.text:SetFontObject("GameFontHighlight")
                group.rows[i] = row
            end
            dialog.groups[g] = group
        end
        dialog.summary = widgets.CreateWrappedText(dialog, "GameFontDisableSmall", 16, 0, CHOICE_WIDTH - 32)
        return dialog
    end

    --- options: { title, message, groups = { { title, choices = { { value, label } }, value } }, confirmLabel,
    --- summary(values) -> text, onConfirm(values) }. The button stays off until every group has a choice.
    function dialogs.Choose(options)
        choiceDialog = choiceDialog or CreateChoiceDialog()
        dialogs.ApplyOpacity()
        local dialog = choiceDialog
        dialog.title:SetText("|cffff6655" .. options.title .. "|r")
        dialog.body:SetText(options.message)
        local y = -78
        for g, group in ipairs(dialog.groups) do
            local spec = options.groups[g]
            group.value = spec and spec.value
            group.title:SetShown(spec ~= nil)
            if spec then
                group.title:SetPoint("TOPLEFT", dialog, "TOPLEFT", 16, y)
                group.title:SetText("|cfff0d394" .. spec.title .. "|r")
                y = y - 20
            end
            for i, row in ipairs(group.rows) do
                local choice = spec and spec.choices[i]
                row:SetShown(choice ~= nil)
                if choice then
                    row.value = choice.value
                    row.text:SetText(choice.label)
                    row:SetPoint("TOPLEFT", dialog, "TOPLEFT", 16, y)
                    y = y - CHOICE_ROW - 2
                end
            end
            if spec then y = y - 10 end
        end
        dialog.summary:SetPoint("TOPLEFT", dialog, "TOPLEFT", 16, y)
        dialog:SetHeight(-y + 70)
        function dialog.Update()
            local values, isComplete = {}, true
            for g, group in ipairs(dialog.groups) do
                values[g] = group.value
                if options.groups[g] and group.value == nil then isComplete = false end
                for _, row in ipairs(group.rows) do row:SetSelected(row:IsShown() and row.value == group.value) end
            end
            dialog.accept:SetEnabled(isComplete)
            dialog.summary:SetText(isComplete and options.summary and options.summary(values) or "")
            return values
        end
        dialog.accept:SetText(options.confirmLabel)
        widgets.OnClick(dialog.accept, function()
            local values = dialog.Update()
            dialog:Hide()
            options.onConfirm(values)
        end)
        dialog.Update()
        dialog:Show()
    end

    return dialogs
end
