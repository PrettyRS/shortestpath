local Requirements = require("src/transports/requirements")

local Registry = {}

local providers = {}
local providersByID = {}

local function validateProvider(provider)
    assert(type(provider) == "table", "a transport provider must be a table")
    assert(type(provider.id) == "string" and provider.id ~= "", "a transport provider requires a non-empty id")
    assert(type(provider.GetSources) == "function", "transport provider '" .. provider.id .. "' requires GetSources")
end

function Registry.Register(provider)
    validateProvider(provider)
    assert(not providersByID[provider.id], "transport provider '" .. provider.id .. "' is already registered")
    providers[#providers + 1] = provider
    providersByID[provider.id] = provider
    return provider
end

function Registry.Get(providerID)
    return providersByID[providerID]
end

function Registry.GetSources(context)
    local sources = {}
    local request
    for _, provider in ipairs(providers) do
        if not provider.IsEnabled or provider.IsEnabled(context) then
            if not request then
                request = {}
                for key, value in pairs(context) do
                    request[key] = value
                end
                request.requirements = Requirements.ForRequest(context.options)
            end
            local provided = provider.GetSources(request) or {}
            for _, source in ipairs(provided) do
                assert(
                    type(source.x) == "number" and type(source.z) == "number" and type(source.level) == "number",
                    "transport provider '" .. provider.id .. "' returned a source without coordinates"
                )
                source.cost = math.max(0, tonumber(source.cost) or 0)
                source.transport = source.transport or {}
                source.transport.id = source.transport.id or provider.id
                sources[#sources + 1] = source
            end
        end
    end
    return sources
end

return Registry
