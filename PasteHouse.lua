--[[
    PasteHouse.lua  (Improved)
    Pastes a layout into the house you are standing in.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local LP = Players.LocalPlayer
local API = RS:WaitForChild("API", 10)

local PasteHouse = {}

-- Remotes
local function getRemote(name)
    return API and API:FindFirstChild(name)
end

local R = {
    GetFurniture = getRemote("HousingAPI/GetFurnitureWithinHouse"),
    Buy          = getRemote("HousingAPI/BuyFurnitures"),
    Push         = getRemote("HousingAPI/PushFurnitureChanges"),
    Remove       = getRemote("HousingAPI/SellFurniture"),
    Subscribe    = getRemote("HousingAPI/SubscribeToHouse"),
}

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
    while not done and os.clock() - t0 < (timeout or 25) do
        task.wait(0.05)
    end

    if not done then
        return false, "timeout"
    end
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

    if R.Subscribe then
        pcall(function() R.Subscribe:FireServer(LP) end)
        task.wait(0.5)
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
-- Make buy request
-------------------------------------------------
local function makeBuyRequest(it)
    local colors = nil
    if type(it.colors) == "table" then
        colors = table.clone(it.colors)
    end

    return {
        kind = buyKind(it.id),
        properties = {
            cframe = it.cframe,
            colors = colors,
            scale  = it.scale or 1,
        },
    }
end

-------------------------------------------------
-- Main paste function
-------------------------------------------------
function PasteHouse.paste(layout, options)
    options = options or {}
    local clearLeftovers = options.clearLeftovers ~= false

    if not layout or not layout.items or #layout.items == 0 then
        return false, "No layout loaded"
    end

    -- Must be in your own house
    local existing, houseId = PasteHouse.readCurrentHouse()
    if not existing then
        return false, tostring(houseId)
    end

    print("[PasteHouse] Starting paste of", #layout.items, "pieces into house", houseId)

    -- Clear existing furniture first
    if clearLeftovers and #existing > 0 then
        local uniques = {}
        for _, it in ipairs(existing) do
            if it.unique then
                uniques[#uniques + 1] = it.unique
            end
        end

        if #uniques > 0 and R.Remove then
            print("[PasteHouse] Storing", #uniques, "existing pieces...")
            pcall(function()
                R.Remove:FireServer(true, uniques, "store")
            end)
            task.wait(2) -- give server time
        end
    end

    -- Buy + place in small chunks
    local chunkSize = 25
    local placed = 0
    local failed = 0
    local failReasons = {}

    for i = 1, #layout.items, chunkSize do
        local requests = {}
        local batchSize = 0

        for j = i, math.min(i + chunkSize - 1, #layout.items) do
            local it = layout.items[j]
            if it and it.id and typeof(it.cframe) == "CFrame" then
                requests[#requests + 1] = makeBuyRequest(it)
                batchSize = batchSize + 1
            else
                failed = failed + 1
            end
        end

        if #requests > 0 then
            local ok, res = invoke(R.Buy, 60, requests)

            if ok and type(res) == "table" then
                local results = res.results or res

                if type(results) == "table" then
                    for _, r in ipairs(results) do
                        if type(r) == "table" then
                            local status = r.status
                            if (status == nil or status == "SUCCESS") and r.unique then
                                placed = placed + 1
                            else
                                failed = failed + 1
                                local reason = tostring(status or "UNKNOWN")
                                failReasons[reason] = (failReasons[reason] or 0) + 1
                            end
                        else
                            failed = failed + 1
                        end
                    end
                else
                    failed = failed + batchSize
                    failReasons["NO_RESULTS"] = (failReasons["NO_RESULTS"] or 0) + batchSize
                end
            else
                failed = failed + batchSize
                failReasons["REQUEST_FAILED"] = (failReasons["REQUEST_FAILED"] or 0) + batchSize
                print("[PasteHouse] Buy request failed:", res)
            end
        end

        task.wait(0.4)
    end

    -- Build result message
    local msg = string.format("Placed %d pieces", placed)
    if failed > 0 then
        msg = msg .. string.format(" · %d failed", failed)
        local reasons = {}
        for reason, count in pairs(failReasons) do
            reasons[#reasons + 1] = count .. "x " .. reason
        end
        if #reasons > 0 then
            msg = msg .. " (" .. table.concat(reasons, ", ") .. ")"
        end
    end

    print("[PasteHouse] Finished:", msg)
    return placed > 0, msg
end

return PasteHouse
