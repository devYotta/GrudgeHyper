-- GrudgeHyper UI/LanguageChoice.lua
-- Which language the user reads GrudgeHyper in. All texts are set up while loading, so a change reloads the interface.
local _, ns = ...

local L = ns.L
local AUTO = "auto"

--- deps: settings, dialogs, log
function ns.CreateLanguageChoice(deps)
    local settings = deps.settings
    local choice = {}

    local function NameOf(id)
        for _, language in ipairs(ns.LANGUAGES) do
            if language.id == id then return language.label end
        end
    end

    -- "de" or "deDE" -> "deDE"
    local function Find(text)
        text = text:lower()
        if text == AUTO then return AUTO end
        for _, language in ipairs(ns.LANGUAGES) do
            local id = language.id:lower()
            if id == text or id:sub(1, 2) == text then return language.id end
        end
    end

    --- For a dropdown.
    function choice.Options()
        local options = { { value = AUTO, label = L("Same as the game") } }
        for i, language in ipairs(ns.LANGUAGES) do options[i + 1] = { value = language.id, label = language.label } end
        return options
    end

    function choice.Current() return NameOf(settings.Get("language")) and settings.Get("language") or AUTO end

    --- Asks before the interface is reloaded. text: "auto", "de" or "deDE"; without a known language it lists them.
    function choice.Select(text)
        local id = Find(text or "")
        if not id then
            deps.log.Print(L("GrudgeHyper is in %s. To change it, type /ghyper language and one of these: auto, en, de, fr, es, pt, ru, ko",
                NameOf(ns.language)))
            return
        end
        local wanted = id == AUTO and (ns.gameLanguage or "enUS") or id
        if wanted == ns.language then
            settings.Set("language", id)
            deps.log.Print(L("GrudgeHyper is in %s.", NameOf(wanted)))
            return
        end
        deps.dialogs.Confirm({
            title = L("Change the language?"),
            message = L("GrudgeHyper will be in %s. The interface reloads for this, which takes a few seconds.", NameOf(wanted)),
            confirmLabel = L("Reload Now"),
            reloads = true,
            onConfirm = function() settings.Set("language", id) end,
        })
    end

    return choice
end
