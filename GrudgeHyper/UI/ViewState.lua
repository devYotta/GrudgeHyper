-- GrudgeHyper UI/ViewState.lua
-- What the user is looking at: current tab, section and selections. Session only, never saved.
local _, ns = ...

--- deps: bus
function ns.CreateViewState(deps)
    local bus = deps.bus
    local view = { tab = "vengeance", vengeanceSection = "overview", historyPage = "encounters", guildPage = "overview",
        bloodboundPage = "overview", pactPage = "targets", configPage = "general" } -- the tab that opens first

    --- Opens a tab from inside another one. The main window puts its own function here.
    function view.ShowTab() end

    --- Closes the main window. Also filled in by it.
    function view.HideWindow() end

    local function ClearLogSelections()
        -- of the recap pages: character shown, selected record, selected person, and whether the damage log is open
        view.recaps = { deaths = { character = "ALL" }, kills = { character = "ALL" } }
    end

    local function ClearSelections()
        ClearLogSelections()
        view.grudgeKey = nil
    end
    ClearSelections()

    bus.Subscribe(ns.Events.LOGS_CLEARED, ClearLogSelections, 50)
    bus.SubscribeMany({ ns.Events.RULESET_CHANGED, ns.Events.DATA_RESET }, ClearSelections, 50)
    bus.Subscribe(ns.Events.GRUDGE_CHANGED, function(change, key)
        if change == "added" then
            view.grudgeKey = key
        elseif view.grudgeKey == key then
            view.grudgeKey = nil
        end
    end, 50)

    return view
end
