-- GrudgeHyper UI/Dialogs.lua
-- The two modal dialogs: write a grudge note, and confirm a destructive action.
local _, ns = ...

--- deps: widgets, grudges, identity, settings, log
function ns.CreateDialogs(deps)
    local widgets, grudges, identity, settings = deps.widgets, deps.grudges, deps.identity, deps.settings
    local noteDialog, confirmDialog
    local dialogs = {}

    --- Background opacity follows the main window's slider.
    function dialogs.ApplyOpacity()
        local alpha = settings.UiAlpha()
        if noteDialog then
            widgets.ApplyBackdrop(noteDialog, { edge = 14, inset = 4,
                bg = { 0.13, 0.09, 0.05, math.min(0.97, alpha + 0.04) }, border = { 0.82, 0.62, 0.24, 0.98 } })
        end
        if confirmDialog then
            widgets.ApplyBackdrop(confirmDialog, { edge = 14, inset = 4,
                bg = { 0.14, 0.08, 0.05, math.min(0.98, alpha + 0.05) }, border = { 0.86, 0.46, 0.20, 0.98 } })
        end
    end

    local function CreateDialog(name, width, height, acceptWidth, cancelWidth)
        local dialog = CreateFrame("Frame", ns.FRAME_PREFIX .. name, UIParent, "BackdropTemplate")
        dialog:SetSize(width, height)
        dialog:SetPoint("CENTER")
        dialog:SetFrameStrata("DIALOG")
        widgets.MakeDraggable(dialog)
        dialog:Hide()
        dialog.title = widgets.CreateText(dialog, "GameFontNormal", "TOPLEFT", dialog, "TOPLEFT", 16, -14, width - 60)
        local close = CreateFrame("Button", nil, dialog, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", -2, -2)
        dialog.accept = widgets.CreateButton(dialog, acceptWidth, "")
        dialog.accept:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -16, 14)
        local cancel = widgets.CreateButton(dialog, cancelWidth, "Cancel", function() dialog:Hide() end)
        cancel:SetPoint("RIGHT", dialog.accept, "LEFT", -8, 0)
        return dialog
    end

    local function CreateNoteDialog()
        local dialog = CreateDialog("NoteDialog", 390, 170, 116, 95)
        dialog.accept:SetText("Save Grudge")
        dialog.player = widgets.CreateText(dialog, "GameFontHighlight", "TOPLEFT", dialog, "TOPLEFT", 16, -38, 355)
        widgets.CreateText(dialog, "GameFontDisableSmall", "TOPLEFT", dialog, "TOPLEFT", 16, -60, 355)
            :SetText("What did they do? (optional)")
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
        dialog.accept:SetScript("OnClick", Submit)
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
        noteDialog.title:SetText(existing and "|cfff0d394Edit Grudge|r" or "|cfff0d394New Grudge|r")
        noteDialog.player:SetText("Player: |cffffc864" .. identity.Display(key, record.name, record.realm) .. "|r")
        noteDialog.edit:SetText(existing and existing.note or "")
        noteDialog:Show()
        noteDialog.edit:SetFocus()
        noteDialog.edit:HighlightText()
    end

    --- options: { title, message, confirmLabel, onConfirm }
    function dialogs.Confirm(options)
        if not confirmDialog then
            confirmDialog = CreateDialog("ConfirmDialog", 420, 174, 124, 96)
            confirmDialog.body = widgets.CreateWrappedText(confirmDialog, "GameFontHighlightSmall", 16, -40, 388)
        end
        dialogs.ApplyOpacity()
        confirmDialog.title:SetText("|cffff6655" .. options.title .. "|r")
        confirmDialog.body:SetText(options.message)
        confirmDialog.accept:SetText(options.confirmLabel)
        confirmDialog.accept:SetScript("OnClick", function()
            confirmDialog:Hide()
            options.onConfirm()
        end)
        confirmDialog:Show()
    end

    return dialogs
end
