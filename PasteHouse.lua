--[[
    PasteHouse.lua
    Pastes a loaded layout into the house you are currently standing in.
    Requires the game to be Adopt Me and that you are inside one of your own houses.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
local API = RS:WaitForChild("API", 10)

local PasteHouse = {}

-- Remotes
local function getRemote(name)
    return API:FindFirstChild(name)
end

local R = {
    GetFurniture = getRemote("HousingAPI/GetFurnitureWithinHouse"),
    Buy          = getRemote("HousingAPI/BuyFurnitures"),
    Push         = getRemote("HousingAPI/PushFurnitureChanges"),
    Remove       = getRemote("HousingAPI/SellFurniture"),
    Subscribe    = getRemote("HousingAPI/SubscribeToHouse"),
}

-- Client modules
local ClientData  = require(RS.ClientModules.Core.ClientData)
local FurnitureDB = require(RS.ClientDB.Housing.FurnitureDB)

-------------------------------------------------
-- Helpers
-------------------------------------------------
local function buyKind(id)
    local db = FurnitureDB[id]
    if type(db) == "table" and db.interactable_kind and FurnitureDB[db.interactable_kind] then
        return FurnitureDB[db.interactable_kind].kind or db.interactable_kind
    end
    return (type(db) == "table" and db.kind) or id
end

local function invoke(remote, timeout, ...)
    if not remote then return false, "remote missing" end
    local args = table.pack(...)
    local done, ok, res = false, false, nil
    task.spawn(function()
        ok, res = pcall(function()
            return remote:InvokeServer(table.unpack(args, 1, args.n))
        end)
        done = true
    end)
    local t0 = os.clock()
    while not done and os.clock() - t0 < (timeout or 20) do
        task.wait(0.05)
    end
    if not done then return false, "timeout" end
    return ok, res
end

-------------------------------------------------
-- Read current house
-------------------------------------------------
function PasteHouse.readCurrentHouse()
    local hi = ClientData.get("house_interior")
    if not (hi and hi.house_id and hi.player == LP) then
        return nil, "You must be standing inside one of your own houses"
    end

    -- Subscribe just in case
    if R.Subscribe then
        pcall(function() R.Subscribe:FireServer(LP) end)
        task.wait(0.4)
    end

    local ok, res = invoke(R.GetFurniture, 15, hi.house_id)
    if not ok or type(res) ~= "table" then
        return nil, "Failed to read house"
    end

    local items = {}
    for _, w in pairs(res) do
        local d = type(w) == "table" and (w.data or w) or nil
        if type(d) == "table" and d.id and typeof(d.cframe) == "CFrame" then
            items[#items + 1] = {
                id = d.id,
                unique = d.unique,
                cframe = d.cframe,
                colors = d.colors,
                scale = tonumber(d.scale) or 1,
            }
        end
    end
    return items, hi.house_id
end

-------------------------------------------------
-- Build buy requests
-------------------------------------------------
local function makeBuyRequest(it)
    return {
        kind = buyKind(it.id),
        properties = {
            cframe = it.cframe,
            colors = type(it.colors) == "table" and table.clone(it.colors) or nil,
            scale  = it.scale or 1,
        },
    }
end

-------------------------------------------------
-- Main paste function
-------------------------------------------------
function PasteHouse.paste(layout, options)
    options = options or {}
    local clearLeftovers = options.clearLeftovers ~= false  -- default true

    if not layout or not layout.items or #layout.items == 0 then
        return false, "No layout loaded"
    end

    -- Make sure we are inside our own house
    local existing, houseId = PasteHouse.readCurrentHouse()
    if not existing then
        return false, houseId  -- houseId contains the error message here
    end

    -- Simple approach: clear everything first (optional), then buy + place everything
    if clearLeftovers and #existing > 0 then
        local uniques = {}
        for _, it in ipairs(existing) do
            if it.unique then
                uniques[#uniques + 1] = it.unique
            end
        end
        if #uniques > 0 and R.Remove then
            -- Store them (mode = "store")
            pcall(function()
                R.Remove:FireServer(true, uniques, "store")
            end)
            task.wait(1.2)
        end
    end

    -- Buy + place in chunks
    local chunkSize = 40
    local placed = 0
    local failed = 0

    for i = 1, #layout.items, chunkSize do
        local batch = {}
        local requests = {}

        for j = i, math.min(i + chunkSize - 1, #layout.items) do
            local it = layout.items[j]
            batch[#batch + 1] = it
            requests[#requests + 1] = makeBuyRequest(it)
        end

        local ok, res = invoke(R.Buy, 45, requests)
        if ok and type(res) == "table" and type(res.results) == "table" then
            for _, r in ipairs(res.results) do
                if type(r) == "table" and (r.status == nil or r.status == "SUCCESS") and r.unique then
                    placed = placed + 1
                else
                    failed = failed + 1
                end
            end
        else
            failed = failed + #batch
        end

        task.wait(0.35)
    end

    return true, string.format("Placed %d pieces%s", placed, failed > 0 and (" · " .. failed .. " failed") or "")
end

return PasteHouse
