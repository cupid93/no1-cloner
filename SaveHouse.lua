--[[
    SaveHouse.lua (Fixed)
]]

local HttpService = game:GetService("HttpService")

local SaveHouse = {}

local function r4(x)
    return math.floor(x * 10000 + 0.5) / 10000
end

local function cfToT(cf)
    if typeof(cf) ~= "CFrame" then return nil end
    return { cf:GetComponents() }
end

local function colorsOut(c)
    if type(c) ~= "table" then return nil end
    local out, n = {}, 0
    for k, v in pairs(c) do
        if typeof(v) == "Color3" then
            local key = tonumber(k) or k
            out[key] = { r4(v.R), r4(v.G), r4(v.B) }
            if type(key) == "number" and key > n then n = key end
        end
    end
    if n == 0 and next(out) == nil then return nil end
    -- make sure it's a proper array for JSON
    if n > 0 then
        for i = 1, n do
            if out[i] == nil then out[i] = false end
        end
    end
    return out
end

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
        local cf = cfToT(it.cframe)
        if it.id and cf then
            out.items[#out.items + 1] = {
                id = it.id,
                cframe = cf,
                colors = colorsOut(it.colors),
                scale = it.scale or 1,
            }
        end
    end
    return out
end

function SaveHouse.encode(layout)
    return HttpService:JSONEncode(SaveHouse.serialize(layout))
end

function SaveHouse.ensureFolders()
    if not (writefile and isfolder and makefolder) then
        return false, "Executor missing file API (writefile/isfolder/makefolder)"
    end
    pcall(function()
        if not isfolder("HouseCloner") then makefolder("HouseCloner") end
        if not isfolder("HouseCloner/houses") then makefolder("HouseCloner/houses") end
    end)
    return true
end

function SaveHouse.path(name)
    local clean = tostring(name):gsub("[^%w%-_ ]", "_")
    return "HouseCloner/houses/" .. clean .. ".json"
end

function SaveHouse.freeName(name)
    name = tostring(name or "House"):gsub("[^%w%-_ ]", "_")
    if not isfile then return name end
    local candidate, n = name, 1
    while isfile(SaveHouse.path(candidate)) do
        n += 1
        candidate = name .. " " .. n
    end
    return candidate
end

function SaveHouse.save(name, layout)
    local okFolders, err = SaveHouse.ensureFolders()
    if not okFolders then return false, err end

    if not layout or not layout.items or #layout.items == 0 then
        return false, "Nothing to save (empty layout)"
    end

    name = SaveHouse.freeName(name or layout.name or "House")
    local json = SaveHouse.encode(layout)

    local success, result = pcall(writefile, SaveHouse.path(name), json)
    if success then
        return true, name
    else
        return false, tostring(result)
    end
end

return SaveHouse
