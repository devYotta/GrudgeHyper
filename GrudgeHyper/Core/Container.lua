-- GrudgeHyper Core/Container.lua
-- Small dependency-injection container. The wiring lives in App/Bootstrap.lua as data:
--   container.Register("kills", ns.CreateKillService, { "bus", "clock", log = "logger" })
-- Array entries inject a service under its own name; keyed entries rename it. A factory receives one
-- plain `deps` table, so any module can be constructed in a test with hand-written fakes.
local _, ns = ...

function ns.CreateContainer()
    local definitions, instances, resolving, order = {}, {}, {}, {}
    local container = {}

    local function CheckFree(name)
        if definitions[name] or instances[name] ~= nil then
            error("service registered twice: " .. tostring(name), 3)
        end
    end

    function container.Value(name, value)
        CheckFree(name)
        instances[name] = value
    end

    function container.Register(name, factory, deps)
        CheckFree(name)
        if type(factory) ~= "function" then
            error("missing factory for service: " .. tostring(name), 2)
        end
        definitions[name] = { factory = factory, deps = deps or {} }
        order[#order + 1] = name
    end

    --- Builds (once) and returns a service. Unknown names and cycles raise a readable error.
    function container.Get(name)
        if instances[name] ~= nil then
            return instances[name]
        end
        local definition = definitions[name]
        if not definition then
            error("unknown service: " .. tostring(name), 2)
        end
        if resolving[name] then
            error("circular dependency at service: " .. tostring(name), 2)
        end
        resolving[name] = true
        local deps = {}
        for key, serviceName in pairs(definition.deps) do
            deps[type(key) == "number" and serviceName or key] = container.Get(serviceName)
        end
        local instance = definition.factory(deps)
        resolving[name] = nil
        if instance == nil then
            error("factory returned nothing for service: " .. tostring(name), 2)
        end
        instances[name] = instance
        return instance
    end

    --- Builds everything in registration order, so wiring mistakes surface at load and bus
    --- subscriptions always happen in the same sequence.
    function container.ResolveAll()
        for _, name in ipairs(order) do
            container.Get(name)
        end
    end

    return container
end
