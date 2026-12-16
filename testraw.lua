--[[
    House Cloner
    UI: Visual Command UI Library v3.1
    Prefix: ;
    Auto-loads after serverhop
]]

-- Auto-load after teleport / serverhop
local SCRIPT_URL = "https://raw.githubusercontent.com/cupid93/no1-cloner/refs/heads/main/testraw.lua"

local queue = queue_on_teleport or (syn and syn.queue_on_teleport) or queueonteleport
if queue then
    queue([[
        loadstring(game:HttpGet("]] .. SCRIPT_URL .. [["))()
    ]])
end

-- Load UI library (upload the NEW library.lua to GitHub: it has tabs, configs and the font picker)
local Library = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/cupid93/no1-cloner/refs/heads/main/testlibrary.lua",
    true
))()

local Window = Library:CreateWindow({
    Name = "TEST House Cloner",
    IntroText = "House Cloner",
    IntroIcon = "rbxassetid://10618644218",
    IntroBlur = true,
    IntroBlurIntensity = 12,
    Theme = "midnight",
    Position = "center",
    Draggable = true,
    Prefix = ";"
})

-------------------------------------------------
-- Modules
-------------------------------------------------
local SAVE_URL  = "https://raw.githubusercontent.com/cupid93/no1-cloner/refs/heads/main/SaveHouse.lua"
local LOAD_URL  = "https://raw.githubusercontent.com/cupid93/no1-cloner/refs/heads/main/LoadHouse.lua"
local PASTE_URL = "https://raw.githubusercontent.com/cupid93/no1-cloner/refs/heads/main/PasteHouse.lua"

local SaveHouse  = loadstring(game:HttpGet(SAVE_URL))()
local LoadHouse  = loadstring(game:HttpGet(LOAD_URL))()
local PasteHouse = loadstring(game:HttpGet(PASTE_URL))()

-- Services
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local ClientData = require(RS.ClientModules.Core.ClientData)

-------------------------------------------------
-- State
-------------------------------------------------
local State = {
    layout = nil,
    lastName = nil -- name of the last saved/loaded house (stored in configs)
}

local function notify(title, text, kind)
    Window:CreateNotification(title, text, 5, kind or "info")
    print("[House Cloner]", title, "-", text)
end

-------------------------------------------------
-- UI tabs
-------------------------------------------------
local HousesTab
local HelpTab

local function hasTabs()
    if Window.CreateTab then
        return true
    end

    notify("Update needed", "Re-upload the newest library.lua (tab support)", "error")
    return false
end

local function loadHouseByName(name)
    local layout, err = LoadHouse.load(name)

    if layout then
        State.layout = layout
        State.lastName = name
        notify("Loaded", layout.name .. " | " .. #layout.items .. " pieces", "success")
    else
        notify("Load Failed", tostring(err), "error")
    end
end

-- Fills the "Saved Houses" tab. Clicking a house loads it.
local function refreshHouses(show)
    if not hasTabs() then
        return
    end

    HousesTab = HousesTab or Window:CreateTab("Saved Houses")
    HousesTab:Clear()
    HousesTab:SetEmptyText("No saved houses yet. Use ;clone then ;save")

    local list = LoadHouse.list()

    for _, name in ipairs(list) do
        HousesTab:AddRow(name, "Click to load this house", function()
            loadHouseByName(name)
        end)
    end

    HousesTab:SetInfo(#list .. (#list == 1 and " house" or " houses"))

    if show then
        HousesTab:Show()
    end
end

-- Fills the "Help" tab.
local function showHelp()
    if not hasTabs() then
        return
    end

    if not HelpTab then
        HelpTab = Window:CreateTab("Help")

        local rows = {
            { ";clone", "Clone the house you are standing in" },
            { ";save [name]", "Save the current house" },
            { ";list", "Open the Saved Houses tab" },
            { ";load [name]", "Load a saved house" },
            { ";delete [name]", "Delete a saved house" },
            { ";paste", "Paste the loaded house into your current house" },
            { ";serverhop", "Rejoin the game (the script auto-loads again)" },
            { ";status", "Show the currently loaded house" },
            { ";configs", "Open the Configs tab" },
            { ";saveconfig [name]", "Save UI settings as a config" },
            { ";loadconfig [name]", "Load a saved config" },
            { ";help", "Open this tab" },
        }

        for _, row in ipairs(rows) do
            HelpTab:AddRow(row[1], row[2])
        end

        HelpTab:SetInfo(#rows .. " commands")
    end

    HelpTab:Show()
end

-------------------------------------------------
-- Commands
-------------------------------------------------

-- ;clone
Window:AddCommand("clone", {}, "Clone the house you are standing in", function(Arguments, Speaker)
    local hi = ClientData.get("house_interior")

    if not (hi and hi.house_id and hi.player) then
        return notify("Error", "Stand inside a house first", "error")
    end

    notify("Cloning", "Reading furniture...", "info")

    task.spawn(function()
        local success, result = pcall(function()
            local interior = ClientData.get("house_interior")
            if not (interior and interior.furniture) then
                error("Could not read furniture")
            end

            local items = {}
            for _, d in pairs(interior.furniture) do
                if type(d) == "table" and d.id and typeof(d.cframe) == "CFrame" then
                    items[#items + 1] = {
                        id = d.id,
                        cframe = d.cframe,
                        colors = d.colors,
                        scale = tonumber(d.scale) or 1,
                    }
                end
            end

            if #items == 0 then
                error("No furniture found (house still loading?)")
            end

            local ownerName = interior.player and interior.player.Name or "Unknown"

            return {
                version = 3,
                name = ownerName .. "'s House",
                buildingType = interior.building_type,
                textures = interior.textures,
                items = items,
            }
        end)

        if success and result then
            State.layout = result
            notify("Cloned", result.name .. " | " .. #result.items .. " pieces", "success")
        else
            notify("Clone Failed", tostring(result), "error")
        end
    end)
end)

-- ;save [name]
Window:AddCommand("save", {"Name"}, "Save the currently cloned/loaded house", function(Arguments, Speaker)
    if not State.layout then
        return notify("Error", "Clone a house first (;clone)", "error")
    end

    local name = Arguments[1] or State.layout.name or "House"
    local ok, result = SaveHouse.save(name, State.layout)

    if ok then
        State.lastName = name
        notify("Saved", result .. ".json", "success")

        -- keep the Saved Houses tab up to date if it has been opened
        if HousesTab then
            refreshHouses(false)
        end
    else
        notify("Save Failed", tostring(result), "error")
    end
end)

-- ;list
Window:AddCommand("list", {}, "Show all saved houses", function(Arguments, Speaker)
    refreshHouses(true)
end)

-- ;load [name]
Window:AddCommand("load", {"Name"}, "Load a saved house by name", function(Arguments, Speaker)
    local name = Arguments[1]
    if not name or name == "" then
        return notify("Error", "Usage: ;load housename", "error")
    end

    loadHouseByName(name)
end)

-- ;delete [name]
Window:AddCommand("delete", {"Name"}, "Delete a saved house", function(Arguments, Speaker)
    local name = Arguments[1]
    if not name or name == "" then
        return notify("Error", "Usage: ;delete housename", "error")
    end

    local ok, err = LoadHouse.delete(name)
    if ok then
        notify("Deleted", name, "success")

        if HousesTab then
            refreshHouses(false)
        end
    else
        notify("Delete Failed", tostring(err), "error")
    end
end)

-- ;paste
Window:AddCommand("paste", {}, "Paste the loaded house into your current house", function(Arguments, Speaker)
    if not State.layout then
        return notify("Error", "Clone or load a house first", "error")
    end

    notify("Pasting", "Please wait...", "info")

    task.spawn(function()
        local ok, result = PasteHouse.paste(State.layout, {
            clearLeftovers = true
        })

        if ok then
            notify("Paste Complete", result, "success")
        else
            notify("Paste Failed", tostring(result), "error")
        end
    end)
end)

-- ;serverhop
Window:AddCommand("serverhop", {}, "Rejoin the game (hop to another server)", function(Arguments, Speaker)
    notify("Serverhop", "Rejoining...", "info")

    task.spawn(function()
        local ok, err = pcall(function()
            TeleportService:Teleport(game.PlaceId, LP)
        end)

        if not ok then
            notify("Serverhop Failed", tostring(err), "error")
        end
    end)
end)

-- ;status
Window:AddCommand("status", {}, "Show currently loaded house", function(Arguments, Speaker)
    if State.layout then
        notify("Status", State.layout.name .. " | " .. #State.layout.items .. " pieces", "info")
    else
        notify("Status", "No house loaded", "warn")
    end
end)

-- ;help
Window:AddCommand("help", {}, "Show all House Cloner commands", function(Arguments, Speaker)
    showHelp()
end)

-------------------------------------------------
-- Configs
-------------------------------------------------

-- Stored inside every config: reloads your last house when the config is loaded
-- (works with the Auto button, so it comes back after a serverhop)
Window:RegisterConfig("lastHouse", function()
    return State.lastName
end, function(name)
    if name then
        task.defer(loadHouseByName, name)
    end
end)

-- ;configs
Window:AddCommand("configs", {}, "Open the Configs tab", function(Arguments, Speaker)
    Window:ShowTab("Configs")
end)

-- ;saveconfig [name]
Window:AddCommand("saveconfig", {"Name"}, "Save UI settings as a config", function(Arguments, Speaker)
    local ok, res = Window:SaveConfig(Arguments[1])
    notify(ok and "Config Saved" or "Save Failed", tostring(res), ok and "success" or "error")
end)

-- ;loadconfig [name]
Window:AddCommand("loadconfig", {"Name"}, "Load a saved config", function(Arguments, Speaker)
    local ok, res = Window:LoadConfig(Arguments[1])
    notify(ok and "Config Loaded" or "Load Failed", tostring(res), ok and "success" or "error")
end)

-------------------------------------------------
-- Ready
-------------------------------------------------
notify("House Cloner", "Loaded | Press ; to open", "success")
print("[House Cloner] Ready - Press ; then type a command")
