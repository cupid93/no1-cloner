--[[
    LoadHouse.lua
    Standalone module – loads an Adopt Me house layout from workspace/HouseCloner/houses/
]]

local HttpService = game:GetService("HttpService")

local LoadHouse = {}

-- ========== Helpers ==========
local function tToCF(t)
    if typeof(t) == "CFrame" then return t end
    if typeof(t) == "Vector3" then return CFrame.new(t) end
    if type(t) == "table" then
        if #t >= 12 then return CFrame.new(table.unpack(t, 1, 12)) end
        if #t == 6 then return CFrame.new(table.unpack(t, 1, 6)) end
        if #t == 3 then return CFrame.new(t[1], t[2], t[3]) end
        local x = t.x or t.X
        local y = t.y or t.Y
        local z = t.z or t.Z
        if x and y and z then return CFrame.new(x, y, z) end
    end
    return nil
end

local function normalizeColors(c)
    if type(c) ~= "table" then return nil end
    local out, any = {}, false
    for k, v in pairs(c) do
        local key = tonumber(k) or k
        if typeof(v) == "Color3" then
            out[key] = v
            any = true
        elseif type(v) == "table" then
            local r = tonumber(v[1] or v.r or v.R)
            local g = tonumber(v[2] or v.g or v.G)
            local b = tonumber(v[3] or v.b or v.B)
            if r and g and b then
                if r > 1 or g > 1 or b > 1 then
                    out[key] = Color3.fromRGB(r, g, b)
                else
                    out[key] = Color3.new(r, g, b)
                end
                any = true
            end
        end
    end
    return any and out or nil
end

-- ========== Core ==========
function LoadHouse.decode(str)
    if type(str) ~= "string" or str == "" then
        return nil, "empty content"
    end

    local ok, root = pcall(function()
        return HttpService:JSONDecode(str)
    end)
    if not ok or type(root) ~= "table" then
        return nil, "invalid JSON"
    end

    local list = root.items
    if type(list) ~= "table" then
        return nil, "no items found"
    end

    local items = {}
    for _, raw in pairs(list) do
        local d = type(raw) == "table" and (raw.data or raw) or nil
        if type(d) == "table" then
            local id = d.id or d.kind
            local cf = tToCF(d.cframe or d.cf or d.position)
            if id and cf then
                items[#items + 1] = {
                    id = tostring(id),
                    cframe = cf,
                    colors = normalizeColors(d.colors or d.color),
                    scale = tonumber(d.scale) or 1,
                }
            end
        end
    end

    if #items == 0 then
        return nil, "no valid pieces"
    end

    return {
        version = 3,
        name = tostring(root.name or "Loaded House"),
        buildingType = root.buildingType or root.building_type,
        textures = root.textures,
        items = items,
    }
end

function LoadHouse.path(name)
    local clean = tostring(name):gsub("[^%w%-_ ]", "_")
    return "HouseCloner/houses/" .. clean .. ".json"
end

function LoadHouse.load(name)
    if not readfile or not isfile then
        return nil, "Executor missing file API"
    end

    local path = LoadHouse.path(name)
    if not isfile(path) then
        return nil, "File not found: " .. path
    end

    local ok, content = pcall(readfile, path)
    if not ok then
        return nil, "Failed to read file"
    end

    local layout, err = LoadHouse.decode(content)
    if layout then
        layout.name = name
    end
    return layout, err
end

function LoadHouse.list()
    if not listfiles or not isfolder then
        return {}
    end

    if not isfolder("HouseCloner/houses") then
        return {}
    end

    local files = listfiles("HouseCloner/houses")
    local names = {}

    for _, file in ipairs(files) do
        local name = tostring(file):match("([^/\\]+)%.[jJ][sS][oO][nN]$")
        if name then
            names[#names + 1] = name
        end
    end

    table.sort(names, function(a, b)
        return a:lower() < b:lower()
    end)
    return names
end

function LoadHouse.delete(name)
    if not delfile then
        return false, "No delete support"
    end
    local path = LoadHouse.path(name)
    if isfile and isfile(path) then
        return pcall(delfile, path)
    end
    return false, "File not found"
end

return LoadHouse
