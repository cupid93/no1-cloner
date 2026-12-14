--[[
    SaveHouse.lua
    Standalone module – saves an Adopt Me house layout to workspace/HouseCloner/houses/
]]

local HttpService = game:GetService("HttpService")

local SaveHouse = {}

-- ========== Helpers ==========
local function r4(x)
    return math.floor(x * 10000 + 0.5) / 10000
end

local function cfToT(cf)
    return { cf:GetComponents() }
end

local function colorsOut(c)
    if type(c) ~= "table" then return nil end
    local out, n = {}, 0
    for k, v in pairs(c) do
        if type(k) == "number" and typeof(v) == "Color3" then
            out[k] = { r4(v.R), r4(v.G), r4(v.B) }
            if k > n then n = k end
        end
    end
    if n == 0 then return nil end
    for i = 1, n do
        if out[i] == nil then out[i] = false end
    end
    return out
end

-- ========== Core ==========
function SaveHouse.serialize(layout)
    local out = {
        version = 3,
        name = layout.name,
        buildingType = layout.buildingType,
        savedAt = os.time(),
        textures = layout.textures,
        items = {},
    }

    for _, it in ipairs(layout.items or {}) do
        out.items[#out.items + 1] = {
            id = it.id,
            cframe = cfToT(it.cframe),
            colors = colorsOut(it.colors),
            scale = it.scale or 1,
        }
    end
    return out
end

function SaveHouse.encode(layout)
    return HttpService:JSONEncode(SaveHouse.serialize(layout))
end

function SaveHouse.ensureFolders()
    if not writefile or not isfolder or not makefolder then
        return false, "Executor missing file API"
    end
    if not isfolder("HouseCloner") then
        makefolder("HouseCloner")
    end
    if not isfolder("HouseCloner/houses") then
        makefolder("HouseCloner/houses")
    end
    return true
end

function SaveHouse.path(name)
    local clean = tostring(name):gsub("[^%w%-_ ]", "_")
    return "HouseCloner/houses/" .. clean .. ".json"
end

function SaveHouse.freeName(name)
    name = tostring(name or "House"):gsub("[^%w%-_ ]", "_")
    local candidate, n = name, 1
    while isfile and isfile(SaveHouse.path(candidate)) do
        n = n + 1
        candidate = name .. " " .. n
    end
    return candidate
end

function SaveHouse.save(name, layout)
    local okFolders, err = SaveHouse.ensureFolders()
    if not okFolders then
        return false, err
    end

    name = SaveHouse.freeName(name or layout.name or "House")
    local json = SaveHouse.encode(layout)

    local success, result = pcall(function()
        writefile(SaveHouse.path(name), json)
    end)

    if success then
        return true, name
    else
        return false, tostring(result)
    end
end

return SaveHouse
