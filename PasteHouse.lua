--[[
    PasteHouse.lua (Fixed + Textures)
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local LP = Players.LocalPlayer
local API = RS:WaitForChild("API", 10)

local PasteHouse = {}

local function getRemote(name)
    return API and API:FindFirstChild(name)
end

local R = {
    GetFurniture = getRemote("HousingAPI/GetFurnitureWithinHouse"),
    Buy          = getRemote("HousingAPI/BuyFurnitures"),
    Remove       = getRemote("HousingAPI/SellFurniture"),
    Subscribe    = getRemote("HousingAPI/SubscribeToHouse"),
    BuyTexture   = getRemote("HousingAPI/BuyTexture"),
}

local ClientData  = require(RS.ClientModules.Core.ClientData)
local FurnitureDB = require(RS.ClientDB.Housing.FurnitureDB)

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
    while not done and os.clock() - t0 < (timeout or 30) do
        task.wait(0.05)
    end
    if not done then return false, "timeout" end
    return ok, res
end

function PasteHouse.readCurrentHouse()
    local hi = ClientData.get("house_interior")
    if not (hi and hi.house_id and hi.player == LP) then
        return nil, "You must be standing inside one of your own houses"
    end

    if R.Subscribe then
        pcall(function() R.Subscribe:FireServer(LP) end)
        task.wait(0.6)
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
    return items, hi.house_id, hi
end

local function makeBuyRequest(it)
    local colors = nil
    if type(it.colors) == "table" then
        colors = {}
        for k, v in pairs(it.colors) do
            if typeof(v) == "Color3" then
                colors[k] = v
            end
        end
        if next(colors) == nil then colors = nil end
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

function PasteHouse.paste(layout, options)
    options = options or {}
    local clearLeftovers = options.clearLeftovers ~= false

    if not layout or not layout.items or #layout.items == 0 then
        return false, "No layout loaded"
    end

    local existing, houseId, hi = PasteHouse.readCurrentHouse()
    if not existing then
        return false, tostring(houseId)
    end

    print("[Paste] Starting paste:", #layout.items, "pieces")

    -- Clear existing
    if clearLeftovers and #existing > 0 and R.Remove then
        local uniques = {}
        for _, it in ipairs(existing) do
            if it.unique then uniques[#uniques + 1] = it.unique end
        end
        if #uniques > 0 then
            print("[Paste] Storing", #uniques, "existing pieces")
            pcall(function()
                R.Remove:FireServer(true, uniques, "store")
            end)
            task.wait(2.5)
        end
    end

    -- Apply textures
    if layout.textures and R.BuyTexture then
        print("[Paste] Applying textures...")
        for room, t in pairs(layout.textures) do
            if type(t) == "table" then
                if t.floors then
                    pcall(function() R.BuyTexture:FireServer(room, "floors", t.floors) end)
                    task.wait(0.15)
                end
                if t.walls then
                    pcall(function() R.BuyTexture:FireServer(room, "walls", t.walls) end)
                    task.wait(0.15)
                end
            end
        end
    end

    -- Buy + place
    local chunkSize = 20
    local placed, failed = 0, 0
    local failReasons = {}

    for i = 1, #layout.items, chunkSize do
        local requests = {}

        for j = i, math.min(i + chunkSize - 1, #layout.items) do
            local it = layout.items[j]
            if it and it.id and typeof(it.cframe) == "CFrame" then
                requests[#requests + 1] = makeBuyRequest(it)
            else
                failed += 1
            end
        end

        if #requests > 0 then
            local ok, res = invoke(R.Buy, 60, requests)

            if ok and type(res) == "table" then
                local results = res.results or res
                if type(results) == "table" then
                    for _, r in ipairs(results) do
                        if type(r) == "table" and (r.status == nil or r.status == "SUCCESS") and r.unique then
                            placed += 1
                        else
                            failed += 1
                            local reason = tostring((type(r) == "table" and r.status) or "UNKNOWN")
                            failReasons[reason] = (failReasons[reason] or 0) + 1
                        end
                    end
                else
                    failed += #requests
                    failReasons["BAD_REPLY"] = (failReasons["BAD_REPLY"] or 0) + #requests
                end
            else
                failed += #requests
                failReasons["CALL_FAILED"] = (failReasons["CALL_FAILED"] or 0) + #requests
                print("[Paste] Buy failed:", res)
            end
        end

        task.wait(0.45)
    end

    local msg = string.format("Placed %d / %d pieces", placed, #layout.items)
    if failed > 0 then
        msg ..= " · " .. failed .. " failed"
        local parts = {}
        for reason, count in pairs(failReasons) do
            parts[#parts + 1] = count .. "x " .. reason
        end
        if #parts > 0 then
            msg ..= " (" .. table.concat(parts, ", ") .. ")"
        end
    end

    print("[Paste] Done:", msg)
    return placed > 0, msg
end

return PasteHouse
