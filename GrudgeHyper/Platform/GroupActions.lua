-- GrudgeHyper Platform/GroupActions.lua
-- Inviting, asking to join and opening a whisper, with the game's normal functions. All run only directly after a
-- click of the user. Nothing here accepts, leaves or disbands, and the user writes the whisper.
local _, ns = ...

--- deps: safeApi
function ns.CreateGroupActions(deps)
    local api = deps.safeApi
    local groupActions = {}

    -- Returns false when the game does not offer the function or refuses it.
    local function Run(name, playerName)
        if not api.Has(C_PartyInfo, name) then return false end
        local ok = api.Call(C_PartyInfo[name], playerName)
        return ok == true
    end

    --- playerName: "First Surname"
    function groupActions.Invite(playerName) return Run("InviteUnit", playerName) end
    function groupActions.AskToJoin(playerName) return Run("RequestInviteFromUnit", playerName) end

    --- Opens the chat line with the player as receiver.
    function groupActions.OpenWhisper(playerName)
        if not api.Has(ChatFrameUtil, "SendTell") then return false end
        return (api.Call(ChatFrameUtil.SendTell, playerName)) == true
    end

    function groupActions.IsFull()
        return api.Has(C_PartyInfo, "IsPartyFull") and api.QueryBool(C_PartyInfo.IsPartyFull) == true
    end

    return groupActions
end
