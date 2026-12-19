-- GrudgeHyper Data/Database.lua
-- The only module that reads or writes the SavedVariables globals.
local _, ns = ...

local DeepCopy = ns.Util.DeepCopy

--- deps.globals: the table holding SavedVariables (_G in game, a plain table in tests).
function ns.CreateDatabase(deps)
    local globals = deps.globals
    local root
    local database = {}

    local function Adopt(db)
        globals[ns.DB_NAME] = db
        root = ns.Schema.EnsureRoot(db)
        return root
    end

    function database.HasLegacyData()
        return type(globals[ns.LEGACY_DB_NAME]) == "table"
    end

    --- Opens the saved data. On the very first run, CamelGrudge data (if present) is copied in.
    --- Returns true when an import happened.
    function database.Open()
        if type(globals[ns.DB_NAME]) == "table" then
            Adopt(globals[ns.DB_NAME])
            return false
        end
        local imported = database.HasLegacyData()
        -- An imported copy keeps its own schema number, so Schema.Migrate can still upgrade it.
        Adopt(imported and DeepCopy(globals[ns.LEGACY_DB_NAME]) or ns.Schema.NewRoot())
        return imported
    end

    --- The live root table, or nil before Open().
    function database.Root()
        return root
    end

    function database.IsOpen()
        return root ~= nil
    end

    --- Replaces everything with an empty, current-schema database.
    function database.Reset()
        return Adopt(ns.Schema.NewRoot())
    end

    --- Replaces everything with a copy of the CamelGrudge data. The original is never modified.
    function database.ImportLegacy()
        return Adopt(DeepCopy(globals[ns.LEGACY_DB_NAME]))
    end

    return database
end
