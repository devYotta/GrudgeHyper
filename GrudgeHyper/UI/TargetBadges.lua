-- GrudgeHyper UI/TargetBadges.lua
-- Decides what the badge beside the target frame says. It only ever describes the player the user selected, from
-- local records (Services/EnemyMarks.lua). Look and motion: UI/TargetBadgeView.lua.
local _, ns = ...

local L = ns.L
local Theme = ns.Theme
local PREVIEW_SECONDS = 6

--- deps: widgets, players, queries, enemyMarks, settings, database, safeApi, clock, bus
function ns.CreateTargetBadges(deps)
    local players, queries, settings = deps.players, deps.queries, deps.settings
    local OneLine = deps.enemyMarks.OneLine
    local database, clock, bus = deps.database, deps.clock, deps.bus
    local view = ns.CreateTargetBadgeView({ widgets = deps.widgets, safeApi = deps.safeApi })
    local badges = {}
    local current -- what is on screen: { id, mark, key, name, grudge, rival }
    local previewIndex, previewToken, isPreview = 0, 0, false

    local function FillTooltip(_, tooltip)
        if not current then return end
        local mark, grudge, rival = current.mark, current.grudge, current.rival
        tooltip:SetText(mark.heading, mark.rgb[1], mark.rgb[2], mark.rgb[3])
        tooltip:AddLine(current.name, 1, 1, 1)
        if not current.key then
            tooltip:AddLine(L("This is a preview."), 0.7, 0.7, 0.7)
            return
        end
        local tier, count = queries.Title(current.key)
        local tally = players.Tally(current.key)
        tooltip:AddLine(L("%s%s|r, named in %s", tier.color, tier.label, ns.Util.CountOf(count, "death recap")), 0.9, 0.9, 0.9)
        tooltip:AddLine(L("Your record: %s", ns.Util.Record(tally.kills, tally.deaths)), 0.9, 0.78, 0.45)
        if rival then
            if rival.titleId ~= "" then tooltip:AddLine(L("Rival title: %s", rival.titleLabel), 0.9, 0.9, 0.9) end
            if rival.activeCount > 0 then
                tooltip:AddLine(L("Bounty: %d VP (%s)", rival.activeValue, ns.Util.CountOf(rival.activeCount, "open Blood Debt")), 1, 0.45, 0.35)
            end
            if rival.lastAt > 0 then tooltip:AddLine(L("Last fight: %s", Theme.Clock(rival.lastAt)), 0.7, 0.7, 0.7) end
        end
        local hunted, pactTarget = current.hunted, current.pactTarget
        if hunted then tooltip:AddLine(L("On The Hunt, nominated by %s", hunted.by), 0.36, 0.90, 0.52) end
        if pactTarget then
            tooltip:AddLine(L("Pact target, nominated by %s%s", pactTarget.by,
                pactTarget.reason ~= "" and L(". Reason: %s", OneLine(L(pactTarget.reason))) or ""), 0.72, 0.50, 1.00, true)
        end
        if grudge then
            tooltip:AddLine(L("On your Grudge List"), 1, 0.4, 0.33)
            if grudge.note and grudge.note ~= "" then
                tooltip:AddLine(L("Reason: %s", OneLine(grudge.note)), 1, 0.85, 0.35, true)
            end
        end
        tooltip:AddLine(L("Only you can see this."), 0.55, 0.55, 0.55)
    end

    local function Display(next)
        next.id = (next.key or next.name) .. ":" .. next.mark.id
        local isNew = not current or current.id ~= next.id
        current = next
        local size = ns.Util.Clamp(settings.Number("targetBadgeSize"), settings.Number("minTargetBadgeSize"), settings.Number("maxTargetBadgeSize"))
        view.Show(next.mark, isNew, settings.Get("targetBadgeSide"), size / 100, FillTooltip)
    end

    local function Clear()
        current = nil
        view.Hide()
    end

    -- The badge for the current target, or nil. Each half of the facts has its own setting.
    local function FromTarget()
        return deps.enemyMarks.Of("target", not settings.Get("showTargetBadge"), not settings.Get("vhTargetStatus"))
    end

    --- Re-evaluates the badge for the current target.
    function badges.Refresh()
        if not database.IsOpen() or isPreview then return end
        local next = FromTarget()
        if next then Display(next) else Clear() end
    end

    --- Settings button or /ghyper badge: shows another kind each time for a few seconds. Ignores the settings.
    function badges.Preview(number)
        local kinds = ns.TargetMarks.KINDS
        previewIndex = type(number) == "number" and kinds[number] and number or previewIndex % #kinds + 1
        previewToken, isPreview = previewToken + 1, true
        local token = previewToken
        Display({ mark = ns.TargetMarks.Describe(kinds[previewIndex].sample), name = "Some Ganker" })
        clock.After(PREVIEW_SECONDS, function()
            if token == previewToken and isPreview then
                isPreview = false
                badges.Refresh()
            end
        end)
    end

    local E = ns.Events
    bus.Subscribe(E.TARGET_CHANGED, function()
        isPreview = false
        badges.Refresh()
    end, 10)
    bus.SubscribeMany({
        E.TARGET_STALE, E.GRUDGE_CHANGED, E.VENGEANCE_CHANGED, E.RULESET_CHANGED, E.DATA_RESET, E.WORLD_ENTERED,
        E.GUILD_DATA_CHANGED, E.HUNT_STATUS_CHANGED, E.PACT_CHANGED,
    }, badges.Refresh, 10)
    bus.Subscribe(E.SETTING_CHANGED, function(setting)
        if setting == "showTargetBadge" or setting == "vhTargetStatus" then
            badges.Refresh()
        elseif setting == "targetBadgeSide" or setting == "targetBadgeSize" then
            -- Without a badge on screen a preview shows the change.
            if current and not isPreview then badges.Refresh() else badges.Preview(math.max(1, previewIndex)) end
        end
    end)

    return badges
end
