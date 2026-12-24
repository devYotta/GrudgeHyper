-- GrudgeHyper UI/NoticeGroups.lua
-- The places on screen where alerts appear: those that need an answer, warnings, achievements and the kill banner.
-- Answers and warnings stand in a column: a new one goes below the others, and they close up when one leaves. In the
-- lower half of the screen the column grows upwards. Achievements and kill banners are shown one after the other. The
-- user moves each group (UI/NoticeEditor.lua).
local _, ns = ...

local L = ns.L
local WIDTH, HEIGHT, GAP = 330, 58, 8
local SNAP, SLIDE_SPEED = 12, 12
-- place: middle of the upper edge, measured from the middle of the screen's upper edge. max: shown at once, others wait their turn.
local GROUPS = {
    { id = "action", frameName = "ActionNotices", label = L("Needs Your Answer"), text = L("Rallies, invitations, rewards and questions."),
        place = { -440, -150 }, max = 4 },
    { id = "warning", frameName = "WarningNotices", label = L("Warnings"), text = L("Enemies nearby, enemies near your corpse and deaths of your Kindred."),
        place = { 340, -236 }, max = 5 },
    { id = "popup", frameName = "PopupNotices", label = L("Achievements"), text = L("Achievements, new ranks, challenges and Blood Debts."),
        place = { 0, -236 }, max = 1 },
    { id = "banner", frameName = "BannerNotices", label = L("Kill Banner"), text = L("Your revenge, grudges and other special kills."),
        place = { 0, -46 }, max = 1 },
}

--- deps: widgets, settings, bus
function ns.CreateNoticeGroups(deps)
    local widgets, settings = deps.widgets, deps.settings
    local list, byId = {}, {}
    local mover
    local groups = { WIDTH = WIDTH, HEIGHT = HEIGHT }

    for i, info in ipairs(GROUPS) do
        local group = { id = info.id, label = info.label, text = info.text, isSingle = info.max == 1, info = info, shown = {}, waiting = {}, examples = {} }
        list[i], byId[info.id] = group, group
    end

    --- All groups: { id, label, text, isSingle, examples }. isSingle: shows one at a time.
    function groups.List() return list end

    --- Size of the cards, 1 is normal.
    function groups.Scale()
        return ns.Util.Clamp(settings.Number("noticeSize"), settings.Number("minNoticeSize"), settings.Number("maxNoticeSize")) / 100
    end

    --- Where the middle of the first alert's upper edge belongs, from the middle of the screen's upper edge.
    function groups.Place(id)
        local x, y = settings.NoticePlace(id)
        if x then return x, y end
        return byId[id].info.place[1], byId[id].info.place[2]
    end

    -- An empty frame at the place of the first card. Everything in the group hangs on it.
    local function PlaceAnchor(group)
        local scale, x, y = groups.Scale(), groups.Place(group.id)
        group.anchor:SetScale(scale)
        group.anchor:ClearAllPoints()
        group.anchor:SetPoint("TOP", UIParent, "TOP", x / scale, y / scale)
    end

    --- The frame that alerts of a group are attached to.
    function groups.Anchor(id)
        local group = byId[id]
        if not group.anchor then
            local anchor = CreateFrame("Frame", ns.FRAME_PREFIX .. group.info.frameName, UIParent)
            anchor:SetSize(WIDTH, HEIGHT)
            anchor:SetFrameStrata("HIGH")
            anchor:SetClampedToScreen(true)
            anchor:SetMovable(true)
            anchor:EnableMouse(false)
            group.anchor = anchor
            group.more = widgets.CreateText(anchor, "GameFontDisableSmall", "TOP", anchor, "TOP", 0, 0, WIDTH)
            group.more:SetJustifyH("CENTER")
            PlaceAnchor(group)
        end
        return group.anchor
    end

    -- Layout ---------------------------------------------------------------------------------------

    -- Moves every alert towards its place. Runs only while something is on its way.
    local function Slide(_, delta)
        local isMoving = false
        for _, group in ipairs(list) do
            for _, item in ipairs(group.column or group.shown) do
                if item.offset ~= item.target then
                    local step = (item.target - item.offset) * math.min(1, delta * SLIDE_SPEED)
                    item.offset = math.abs(item.target - item.offset) < 1 and item.target or item.offset + step
                    item.Move(item.offset)
                    isMoving = isMoving or item.offset ~= item.target
                end
            end
        end
        mover:SetShown(isMoving)
    end

    -- isAtOnce: without sliding.
    local function Layout(group, isAtOnce)
        groups.Anchor(group.id)
        local scale, screen = groups.Scale(), UIParent:GetHeight()
        local _, y = groups.Place(group.id)
        local isUpwards = screen > 0 and -y > screen / 2
        local edge = isUpwards and -HEIGHT * scale or 0 -- where the next alert begins, from the top of the first card
        local width, low, high, isMoving = 0, edge, edge, false
        for _, item in ipairs(group.column or group.shown) do
            local height = item.Height()
            item.target = isUpwards and edge + height or edge
            low, high = math.min(low, item.target - height), math.max(high, item.target)
            edge = isUpwards and high + GAP or low - GAP
            width = math.max(width, item.width or WIDTH * scale)
            if isAtOnce or not item.offset then
                item.offset = item.target
                item.Move(item.offset)
            end
            isMoving = isMoving or item.offset ~= item.target
        end
        if isMoving then
            if not mover then
                mover = CreateFrame("Frame", nil, UIParent)
                mover:SetScript("OnUpdate", Slide)
            end
            mover:Show()
        end
        local waiting = (group.column or group.isSingle) and 0 or #group.waiting
        group.more:SetText(waiting > 0 and L("+%d more", waiting) or "")
        group.more:ClearAllPoints()
        group.more:SetPoint(isUpwards and "BOTTOM" or "TOP", group.anchor, "TOP", 0, edge / scale)
        if group.cover then
            group.cover:SetSize(width, high - low)
            group.cover:ClearAllPoints()
            group.cover:SetPoint("TOP", group.anchor, "TOP", 0, high)
        end
    end

    -- Alerts ---------------------------------------------------------------------------------------

    local function Remove(from, item)
        for i, other in ipairs(from) do
            if other == item then
                table.remove(from, i)
                return true
            end
        end
        return false
    end

    --- Gives an alert its place below the others. item: { group, Height(), Move(offset), Admit(), isForced, width }
    --- Height, offset and width are in units of the screen; the offset is from the top of the group's anchor.
    --- Returns false when the group is full. Admit is called once there is room. isForced: never waits.
    function groups.Enter(item)
        local group = byId[item.group]
        for _, other in ipairs(group.shown) do
            if other == item then
                Layout(group)
                return true
            end
        end
        for _, other in ipairs(group.waiting) do
            if other == item and not item.isForced then return false end
        end
        Remove(group.waiting, item)
        local hasRoom = item.isForced or #group.shown < group.info.max
        table.insert(hasRoom and group.shown or group.waiting, item)
        Layout(group)
        return hasRoom
    end

    --- Takes an alert out. The others close up, and the next one that waits gets its turn.
    function groups.Leave(item)
        local group = byId[item.group]
        local wasShown = Remove(group.shown, item)
        if not wasShown and not Remove(group.waiting, item) then return end
        item.offset = nil
        while #group.shown < group.info.max and #group.waiting > 0 do
            local nextItem = table.remove(group.waiting, 1)
            table.insert(group.shown, nextItem)
            nextItem.Admit()
        end
        Layout(group)
    end

    -- Moving ---------------------------------------------------------------------------------------

    local function Arrange(group)
        if not group.anchor then return end
        PlaceAnchor(group)
        Layout(group, true)
    end

    --- Lets the user drag a whole group by this frame. The place is saved when they let go; near the middle of the
    --- screen it snaps to it.
    function groups.MakeMovable(handle, id)
        local group, anchor = byId[id], groups.Anchor(id)
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", function() anchor:StartMoving() end)
        handle:SetScript("OnDragStop", function()
            anchor:StopMovingOrSizing()
            if type(anchor.SetUserPlaced) == "function" then anchor:SetUserPlaced(false) end -- the addon saves the place itself
            local scale, x, top = anchor:GetScale(), anchor:GetCenter(), anchor:GetTop()
            if x and top then
                x, top = x * scale - UIParent:GetWidth() / 2, top * scale - UIParent:GetHeight()
                settings.SetNoticePlace(id, math.abs(x) < SNAP and 0 or ns.Util.Round(x), math.min(0, ns.Util.Round(top)))
            end
            Arrange(group)
        end)
    end

    --- id: one group, or nil for all.
    function groups.ResetPlace(id)
        for _, group in ipairs(list) do
            if not id or group.id == id then
                settings.SetNoticePlace(group.id, nil)
                Arrange(group)
            end
        end
    end

    -- Edit mode ------------------------------------------------------------------------------------

    --- Adds an example for the edit mode. example: { label, sound, SetEditing(isEditing) }, which returns the item to show.
    function groups.AddExample(id, example)
        table.insert(byId[id].examples, example)
    end

    --- Shows the examples of a group instead of its alerts. cover: a frame that is laid over all of them.
    function groups.SetEditing(id, isEditing, cover)
        local group = byId[id]
        groups.Anchor(id)
        for _, item in ipairs(group.column or {}) do item.offset = nil end
        group.column, group.cover = isEditing and {} or nil, isEditing and cover or nil
        for _, example in ipairs(group.examples) do
            local ok, item = pcall(example.SetEditing, isEditing) -- one that can't be drawn doesn't stop the others
            if isEditing and ok and item then table.insert(group.column, item) end
        end
        Layout(group, true)
    end

    deps.bus.Subscribe(ns.Events.SETTING_CHANGED, function(key)
        if key ~= "noticeSize" then return end
        for _, group in ipairs(list) do Arrange(group) end
    end)
    deps.bus.Subscribe(ns.Events.DATA_RESET, function()
        for _, group in ipairs(list) do Arrange(group) end
    end)

    return groups
end
