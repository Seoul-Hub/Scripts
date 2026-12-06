local GameName = "Anime Champions X [NEW]"
local DISCORD_LINK = "https://discord.gg/ZDb4KUQRwR"

local SCRIPT_URL = "https://raw.githubusercontent.com/Seoul-Hub/Scripts/refs/heads/main/AnimeChampionsXAdmin.lua"

-- Add all your Lobby and Dungeon Place IDs to this list
local ALLOWED_PLACES = {
    [78266264678775] = true, --Anime Champions X
    [79755351995296] = true, --Boss Place
}

if not ALLOWED_PLACES[game.PlaceId] then
    game:GetService("StarterGui"):SetCore("SendNotification", {
        Title = "Seoul Hub - Error",
        Text = "Unauthorized Place ID: " .. tostring(game.PlaceId),
        Duration = 7,
    })
    return
end

local WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()

----------------------------------------------------------------
-- Services
----------------------------------------------------------------
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TeleportService = game:GetService("TeleportService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Terrain = workspace:FindFirstChildOfClass("Terrain")

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------
-- State
----------------------------------------------------------------
local State = {
    Running = true,
    Connections = {},

    -- Player
    WalkSpeed = 30,
    SpeedEnabled = false,
    InfiniteJump = false,

    -- Auto Farm
    AutoFarm = false,
    NeedTravel = false,
    BossMap = "",

    -- Auto Rejoin
    AutoRejoin = false,
    Rejoining = false,
    Queued = false,
    WarnedUrl = false,

    -- Graphics
    AntiLag = false,

    -- Menu / Config
    ToggleKey = "K",
    ConfigName = "",
    SelectedConfig = "",
}

----------------------------------------------------------------
-- Helpers
----------------------------------------------------------------
local function getHumanoid()
    local char = LocalPlayer.Character
    return char and char:FindFirstChildOfClass("Humanoid")
end

-- Stores the game's original WalkSpeed per humanoid (weak keys = auto cleanup on respawn)
local OriginalSpeeds = setmetatable({}, { __mode = "k" })

local function saveOriginal(hum)
    if hum and OriginalSpeeds[hum] == nil then
        OriginalSpeeds[hum] = hum.WalkSpeed
    end
end

local function restoreOriginal()
    local hum = getHumanoid()
    if hum and OriginalSpeeds[hum] ~= nil then
        hum.WalkSpeed = OriginalSpeeds[hum]
        OriginalSpeeds[hum] = nil
    end
end

-- Dropdown (Multi) values can arrive as strings or as tables depending on the WindUI version
local function normalizeList(option)
    local out = {}
    if type(option) == "string" then
        if option ~= "" then table.insert(out, option) end
    elseif type(option) == "table" then
        for _, v in ipairs(option) do
            if type(v) == "string" then
                table.insert(out, v)
            elseif type(v) == "table" then
                local s = v.Title or v.Name or v.Value
                if type(s) == "string" then table.insert(out, s) end
            end
        end
    end
    return out
end

-- Connects to ReplicatedStorage.Network.<name>.OnClientEvent (waits for it to exist)
local function connectNetworkEvent(name, handler)
    task.spawn(function()
        local ok, remote = pcall(function()
            local net = ReplicatedStorage:WaitForChild("Network", 15)
            return net and net:WaitForChild(name, 15)
        end)
        if ok and remote then
            table.insert(State.Connections, remote.OnClientEvent:Connect(handler))
        else
            warn("[Seoul Hub] Network event not found: " .. name)
        end
    end)
end

local function getNetworkRemote(name)
    local net = ReplicatedStorage:FindFirstChild("Network")
    if not net then return nil end
    return net:FindFirstChild(name) or net:FindFirstChild(name, true)
end

-- Waits (retries) until a remote exists in ReplicatedStorage.Network
local function waitNetworkRemote(name, timeout)
    local deadline = tick() + (timeout or 10)
    while State.Running do
        local remote = getNetworkRemote(name)
        if remote then return remote end
        if tick() >= deadline then break end
        task.wait(0.5)
    end
    return nil
end

-- Re-runs this script after the next teleport (queued only once per run)
local function queueReload()
    if State.Queued then return end

    local queue = queue_on_teleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
    if not queue then return end

    if SCRIPT_URL == "YOUR_SCRIPT_RAW_URL" then
        if not State.WarnedUrl then
            State.WarnedUrl = true
            warn("[Seoul Hub] SCRIPT_URL is not set, the hub will not reload itself after teleporting.")
        end
        return
    end

    State.Queued = true
    queue(("loadstring(game:HttpGet(%q))()"):format(SCRIPT_URL))
end

-- Position of a Part / Model / Attachment / Folder (nil if it has none)
local function getInstancePos(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then return inst.Position end
    if inst:IsA("Model") then
        local ok, pivot = pcall(function() return inst:GetPivot() end)
        return ok and pivot.Position or nil
    end
    if inst:IsA("Attachment") then return inst.WorldPosition end
    local part = inst:FindFirstChildWhichIsA("BasePart", true)
    return part and part.Position or nil
end

----------------------------------------------------------------
-- Theme / Window
----------------------------------------------------------------
WindUI:SetNotificationLower(true)

WindUI:AddTheme({
    Name = "Midnight Blue",
    Accent = WindUI:Gradient({
        ["0"] = { Color = Color3.fromHex("#1E325C"), Transparency = 0 },
        ["100"] = { Color = Color3.fromHex("#0C152B"), Transparency = 0 },
    }, { Rotation = 45 }),
    Background = Color3.fromHex("#060A14"),
    BackgroundTransparency = 0,
    WindowBackground = Color3.fromHex("#080D1A"),
    WindowShadow = Color3.fromHex("#000000"),
    Outline = Color3.fromHex("#1F2D4A"),
    Text = Color3.fromHex("#FFFFFF"),
    Hover = Color3.fromHex("#E0E7F5"),
    Placeholder = Color3.fromHex("#6B7C9D"),
    Button = Color3.fromHex("#15203B"),
    Icon = Color3.fromHex("#92A4C4"),
    DialogBackground = Color3.fromHex("#0A1121"),
    DialogBackgroundTransparency = 0,
    DialogTitle = Color3.fromHex("#FFFFFF"),
    DialogContent = Color3.fromHex("#D0D8EA"),
    DialogIcon = Color3.fromHex("#92A4C4"),
    PopupBackground = Color3.fromHex("#0A1121"),
    PopupBackgroundTransparency = 0,
    PopupTitle = Color3.fromHex("#FFFFFF"),
    PopupContent = Color3.fromHex("#D0D8EA"),
    PopupIcon = Color3.fromHex("#92A4C4"),
    WindowTopbarButtonIcon = Color3.fromHex("#92A4C4"),
    WindowTopbarTitle = Color3.fromHex("#FFFFFF"),
    WindowTopbarAuthor = Color3.fromHex("#A4B4D4"),
    WindowTopbarIcon = Color3.fromHex("#FFFFFF"),
    TabBackground = Color3.fromHex("#101930"),
    TabTitle = Color3.fromHex("#FFFFFF"),
    TabIcon = Color3.fromHex("#92A4C4"),
    ElementBackground = Color3.fromHex("#0C152B"),
    ElementTitle = Color3.fromHex("#FFFFFF"),
    ElementDesc = Color3.fromHex("#8597B8"),
    ElementIcon = Color3.fromHex("#92A4C4"),
    Toggle = Color3.fromHex("#15203B"),
    ToggleBar = Color3.fromHex("#4A6BBA"),
    Checkbox = Color3.fromHex("#15203B"),
    CheckboxIcon = Color3.fromHex("#FFFFFF"),
    Slider = Color3.fromHex("#15203B"),
    SliderThumb = Color3.fromHex("#4A6BBA"),
})

WindUI:SetTheme("Midnight Blue")

local Window = WindUI:CreateWindow({
    Title = GameName,
    Icon = "moon",
    Author = "Seoul Hub",
    Folder = "Seoul Hub",
    Size = UDim2.fromOffset(580, 460),
    MinSize = Vector2.new(560, 350),
    MaxSize = Vector2.new(850, 560),
    ToggleKey = Enum.KeyCode.K,
    Transparent = true,
    Theme = "Midnight Blue",
    Resizable = true,
    SideBarWidth = 150,
    HideSearchBar = true,
    ScrollBarEnabled = false,
    User = { Enabled = true, Anonymous = false },
})

Window:EditOpenButton({
    Title = "Seoul Hub",
    Icon = "moon",
    CornerRadius = UDim.new(0, 16),
    StrokeThickness = 2,
    Color = ColorSequence.new(Color3.fromHex("#3498DB"), Color3.fromHex("#0A1931")),
    OnlyMobile = false,
    Enabled = true,
    Draggable = true,
})

Window:CreateTopbarButton("DiscordButton", "link", function()
    setclipboard(DISCORD_LINK)
    WindUI:Notify({
        Title = "Discord Copied!",
        Content = "The Discord invite link has been copied to your clipboard.",
        Duration = 3,
        Icon = "message-square",
    })
end, 990)

Window:Tag({
    Title = "v3.3",
    Icon = "github",
    Color = Color3.fromHex("#191970"),
    Radius = 10,
})

Window:OnClose(function()
    WindUI:Notify({ Title = "Seoul Hub", Content = "Menu hidden! Press your toggle key ( " .. tostring(State.ToggleKey) .. " ) to open it again.", Duration = 3 })
end)

local RestoreAllGraphics = function() end

Window:OnDestroy(function()
    -- stop all loops, restore values, disconnect everything
    State.Running = false
    State.SpeedEnabled = false
    State.AutoRejoin = false
    State.AutoFarm = false
    State.AutoBoss = false
    State.Fight = nil
    restoreOriginal()
    RestoreAllGraphics()
    for _, c in ipairs(State.Connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(State.Connections)

    WindUI:Notify({ Title = "Seoul Hub", Content = "Join my discord server to get more scripts", Duration = 3 })
end)

----------------------------------------------------------------
-- Home tab
----------------------------------------------------------------
local Home = Window:Tab({ Title = "Home", Icon = "house", Locked = false })
Home:Select()

local function confirmDiscord()
    Window:Dialog({
        Icon = "message-square",
        Title = "Join our Discord?",
        Content = "This will copy the Discord invite link to your clipboard so you can paste it in your browser.",
        Buttons = {
            {
                Title = "Cancel",
                Variant = "Secondary",
                Callback = function() end,
            },
            {
                Title = "Copy Link",
                Variant = "Primary",
                Callback = function()
                    if setclipboard then
                        setclipboard(DISCORD_LINK)
                        WindUI:Notify({
                            Title = "Discord Copied!",
                            Content = "Invite link copied to your clipboard.",
                            Duration = 3,
                            Icon = "check",
                        })
                    else
                        WindUI:Notify({
                            Title = "Not supported",
                            Content = "Your executor can't copy to the clipboard. Link: " .. DISCORD_LINK,
                            Duration = 6,
                            Icon = "ban",
                        })
                    end
                end,
            },
        },
    })
end

Home:Section({ Title = "Welcome", Box = false, Opened = true })

Home:Paragraph({
    Title = "Seoul Hub",
    Desc = "Welcome to Seoul Hub for " .. GameName .. ".\nA clean, lightweight script with auto farm, auto boss, player tools, FPS boost and a config system.",
})

Home:Paragraph({
    Title = "Features",
    Desc = "• Auto Farm (pack / army based: one teleport + one engage per pack)\n• Auto Boss (priority: Enemy Tools > Regular Enemies > Boss 2 > Main Boss)\n• Custom Walk Speed\n• Infinite Jump\n• Anti AFK (always on)\n• Auto Rejoin\n• Boost FPS / Low Graphics\n• Save, load and auto-load configs",
})

Home:Paragraph({
    Title = "Tips",
    Desc = "Press K to hide or show the menu (you can change this in Misc). Closing the hub restores your graphics and walk speed to normal.",
})

Home:Section({ Title = "Community", Box = false, Opened = true })

Home:Button({
    Title = "Join our Discord",
    Desc = "Get updates, support and new scripts.",
    Icon = "message-square",
    Locked = false,
    Callback = confirmDiscord,
})

----------------------------------------------------------------
-- Enemy database
----------------------------------------------------------------
local MAP_DATA = {
    { id = "champion_city", display = "Champion City", enemies = {} }, -- home base, no enemies
    { id = "alien", display = "Blue Planet", enemies = {
        { "alien_recruit", "Alien Recruit" },
        { "alien1", "Alien Gunner" },
        { "alien2", "Alien Warrior" },
        { "alien3", "Alien Brute" },
    } },
    { id = "pirate", display = "Pirate Town", enemies = {
        { "marine_grunt", "Marine Grunt" },
        { "marine_medic", "Marine Medic" },
        { "marine_rifleman", "Marine Rifleman" },
        { "marine_cannoneer", "Marine Cannoneer" },
        { "marine_officer", "Marine Officer" },
    } },
    { id = "ninja", display = "Land of Ninjas", enemies = {
        { "fire_kunoichi", "Fire Kunoichi" },
        { "fire_shinobi", "Fire Shinobi" },
        { "fire_jonin", "Fire Jonin" },
        { "lightning_kunoichi", "Lightning Kunoichi" },
        { "lightning_shinobi", "Lightning Shinobi" },
        { "lightning_jonin", "Lightning Jonin" },
        { "nature_kunoichi", "Sand Kunoichi" },
        { "nature_shinobi", "Sand Shinobi" },
        { "nature_jonin", "Sand Jonin" },
        { "water_kunoichi", "Water Kunoichi" },
        { "water_shinobi", "Water Shinobi" },
        { "water_jonin", "Water Jonin" },
    } },
    { id = "city", display = "Curse City", enemies = {
        { "bound_spirit", "Bound Spirit" },
        { "cursed_spirit", "Cursed Spirit" },
        { "vessel", "Vessel" },
        { "weeping_bud", "Weeping Bud" },
        { "malformed_curse", "Malformed Curse" },
        { "spirit_user", "Spirit User" },
        { "veil_vessel_1", "Veil Vessel 1" },
        { "veil_vessel_2", "Veil Vessel 2" },
        { "veil_vessel_3", "Veil Vessel 3" },
    } },
    { id = "ant", display = "Ant Invasion", enemies = {
        { "worker_ant", "Worker Ant" },
        { "spitter_ant", "Ant Spitter" },
        { "soldier_ant", "Soldier Ant" },
        { "spitter_ant_awakened", "Ant Spitter (Awakened)" },
        { "soldier_ant_awakened", "Soldier Ant (Awakened)" },
        { "guard_ant", "Royal Guard" },
    } },
}

-- Strong enemies: a pack that contains one of these (unselected) is skipped entirely
local STRONG = {
    alien3 = true, marine_medic = true,
    fire_jonin = true, lightning_jonin = true, nature_jonin = true, water_jonin = true,
    malformed_curse = true, spitter_ant_awakened = true, soldier_ant_awakened = true, guard_ant = true,
}

local KILL_TIMEOUT = 90       -- seconds to wait for one pack to die
local KILL_GRACE = 0.15       -- after a kill event, wait at most this long for the pack's remaining kills, then move on
local DROP_TIMEOUT = 20       -- seconds to wait for drops to clear

local EnemyById, EnemyMap, MapById, DisplayToId = {}, {}, {}, {}
for _, map in ipairs(MAP_DATA) do
    MapById[map.id] = map
    for _, e in ipairs(map.enemies) do
        EnemyById[e[1]] = e[2]
        EnemyMap[e[1]] = map.id
        DisplayToId[e[2]] = e[1]
    end
end

local function dbg(tag, ...)
    local parts = table.pack(...)
    for i = 1, parts.n do parts[i] = tostring(parts[i]) end
    print(("[Seoul Hub][%s] %s"):format(tag, table.concat(parts, " ")))
end

State.CurrentMap = nil          -- detected map id
State.SelectedIds = {}          -- [internalId] = true
State.Blacklist = {}            -- [model] = expiry tick (kept for cleanup compatibility)
State.PackBlacklist = {}        -- [packKey] = expiry tick

local Enemies = {}              -- [Model] = internalId (live registry, event driven)
local EnemyDropdown             -- set below

local function getRoot()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function isAlive(model)
    if not model or not model.Parent then return false end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then return false end
    return true
end

----------------------------------------------------------------
-- Dropdown helpers
----------------------------------------------------------------
function currentEnemyOptions()
    -- always the enemy list of the map chosen in "Select Map" ({} until a map is selected)
    local out = {}
    local map = State.BossMap and State.BossMap ~= "" and MapById[State.BossMap]
    if map then
        for _, e in ipairs(map.enemies) do table.insert(out, e[2]) end
    end
    return out
end

local function selectedDisplayList()
    local out = {}
    for _, m in ipairs(MAP_DATA) do
        for _, e in ipairs(m.enemies) do
            if State.SelectedIds[e[1]] then table.insert(out, e[2]) end
        end
    end
    return out
end

function describeEnemies()
    local mapName = (State.BossMap and State.BossMap ~= "" and MapById[State.BossMap]) and MapById[State.BossMap].display or "None"
    local sel = selectedDisplayList()
    return ("Map: %s\nSelected Enemies: %s"):format(mapName, #sel > 0 and table.concat(sel, ", ") or "None")
end

local function updateDesc()
    pcall(function()
        if EnemyDropdown and EnemyDropdown.SetDesc then
            EnemyDropdown:SetDesc(describeEnemies())
        end
    end)
end

function setEnemySelection(list)
    State.SelectedIds = {}
    for _, display in ipairs(list) do
        local id = DisplayToId[display]
        if id then
            State.SelectedIds[id] = true
            dbg("Select", "picked", display, "(" .. id .. ")")
        else
            dbg("Select", "unknown display name ignored:", display)
        end
    end
    dbg("Select", "selection now:", table.concat(selectedDisplayList(), ", "))
    updateDesc()
end

local function refreshDropdown()
    local values = currentEnemyOptions()
    dbg("Map", "populating dropdown with", #values, "enemies")
    pcall(function()
        if EnemyDropdown and EnemyDropdown.Refresh then EnemyDropdown:Refresh(values) end
    end)
    -- keep only selections that exist in the new list
    local valid = {}
    for _, v in ipairs(values) do valid[DisplayToId[v]] = true end
    for id in pairs(State.SelectedIds) do
        if not valid[id] then
            State.SelectedIds[id] = nil
            dbg("Select", "dropped (not in this map):", id)
        end
    end
    pcall(function()
        if EnemyDropdown and EnemyDropdown.Select then EnemyDropdown:Select(selectedDisplayList()) end
    end)
    updateDesc()
end

----------------------------------------------------------------
-- Enemy tracking (fast start: cached map + priority scans + budgeted full scan)
----------------------------------------------------------------
local ID_ATTRS = { "EnemyId", "EnemyID", "Id", "ID", "Type", "Name" }
local PRIORITY_CONTAINERS = { "Enemies", "Enemy", "Mobs", "Monsters", "NPCs", "Entities", "Packs" }
local CACHE_FILE = "Seoul Hub/lastmap.txt"

local NameCache = {}   -- [lowerName] = internalId | false  (each distinct name is resolved once)
local MapCounts = {}   -- [mapId] = live enemy count (maintained incrementally)

local function idFromName(n)
    local cached = NameCache[n]
    if cached ~= nil then return cached end
    local id = EnemyById[n] and n or false
    if not id then
        local best
        for eid in pairs(EnemyById) do
            if n:sub(1, #eid) == eid and (not best or #eid > #best) then best = eid end
        end
        id = best or false
    end
    NameCache[n] = id
    return id
end

local function resolveEnemyId(model)
    local id = idFromName(model.Name:lower())
    if id then return id end
    local attrs = model:GetAttributes()
    if next(attrs) then
        for _, a in ipairs(ID_ATTRS) do
            local v = attrs[a]
            if type(v) == "string" and EnemyById[v:lower()] then return v:lower() end
        end
    end
    return nil
end

local function saveMapCache(mapId)
    getgenv().SeoulLastMap = mapId -- survives re-execution after teleports
    pcall(function()
        if writefile then writefile(CACHE_FILE, mapId) end
    end)
end

local function loadMapCache()
    local m = getgenv().SeoulLastMap
    if not m then
        pcall(function()
            if isfile and isfile(CACHE_FILE) then m = readfile(CACHE_FILE) end
        end)
    end
    return MapById[m or ""] and m or nil
end

local function setMap(mapId, source)
    if mapId == State.CurrentMap then return end
    State.CurrentMap = mapId
    dbg("Map", "map set to", MapById[mapId].display, "(" .. mapId .. ") via", source)
    if source ~= "cache" then saveMapCache(mapId) end
    -- the enemy dropdown follows the "Select Map" dropdown now, not the detected map
end

local function tryRegister(inst)
    local cls = inst.ClassName
    if cls ~= "Model" and cls ~= "Actor" then return end
    if Enemies[inst] then return end
    local id = resolveEnemyId(inst)
    if not id then return end
    if Players:GetPlayerFromCharacter(inst) then return end

    Enemies[inst] = id
    local m = EnemyMap[id]
    MapCounts[m] = (MapCounts[m] or 0) + 1
    dbg("Detect", "spawned", inst.Name, "->", EnemyById[id], "(" .. id .. ")")

    if m ~= State.CurrentMap and MapCounts[m] > (MapCounts[State.CurrentMap] or 0) then
        setMap(m, "enemy detection")
    end
end

local function unregister(inst)
    local id = Enemies[inst]
    if not id then return end
    dbg("Detect", "despawned", inst.Name)
    Enemies[inst] = nil
    State.Blacklist[inst] = nil
    local m = EnemyMap[id]
    MapCounts[m] = math.max((MapCounts[m] or 1) - 1, 0)
end

local function countEnemies()
    local c = 0
    for _ in pairs(Enemies) do c += 1 end
    return c
end

-- Called once, AFTER the dropdown exists
function startEnemyTracking()
    table.insert(State.Connections, workspace.DescendantAdded:Connect(tryRegister))
    table.insert(State.Connections, workspace.DescendantRemoving:Connect(unregister))

    local cached = loadMapCache()
    if cached then
        dbg("Map", "provisional map from cache:", MapById[cached].display)
        setMap(cached, "cache")
    end

    task.spawn(function()
        for _, name in ipairs(PRIORITY_CONTAINERS) do
            local c = workspace:FindFirstChild(name)
            if c then
                for _, inst in ipairs(c:GetDescendants()) do tryRegister(inst) end
                dbg("Detect", "priority scan:", name, "| tracked:", countEnemies())
            end
        end

        for _, child in ipairs(workspace:GetChildren()) do
            tryRegister(child)
            for _, inst in ipairs(child:GetChildren()) do tryRegister(inst) end
        end
        dbg("Detect", "shallow scan done | tracked:", countEnemies())

        local t0 = os.clock()
        for _, inst in ipairs(workspace:GetDescendants()) do
            tryRegister(inst)
            if os.clock() - t0 > 0.004 then
                task.wait()
                t0 = os.clock()
                if not State.Running then return end
            end
        end
        dbg("Detect", "full scan done | tracked:", countEnemies())
    end)
end

----------------------------------------------------------------
-- Engage method (same as the working script)
-- The game's own click = EngagePack:FireServer(serverEntityOfPack)
----------------------------------------------------------------
local Mods = { Ready = false }

local function loadMods(timeout)
    if Mods.Ready then return true end
    timeout = timeout or 3
    local ok, err = pcall(function()
        local shared = ReplicatedStorage:WaitForChild("Shared", timeout)
        local client = ReplicatedStorage:WaitForChild("Client", timeout)
        assert(shared and client, "Shared / Client not found")

        local world = shared:WaitForChild("ecs", timeout):WaitForChild("world", timeout)
        local comps = shared:WaitForChild("Components", timeout)
        local packs = shared:WaitForChild("combat", timeout):WaitForChild("Packs", timeout)
        local repl  = client:WaitForChild("replicator", timeout)

        local World      = require(world)
        local Components = require(comps)
        local Packs      = require(packs)
        local Replicator = require(repl)

        local C = Components
        local query = World:query(C.CharacterModel):with(C.Targetable, C.Team):without(C.Sealed):cached()
        assert(query ~= nil, "query is nil")

        Mods.World, Mods.Components, Mods.Packs, Mods.Replicator, Mods.Query = World, Components, Packs, Replicator, query
    end)
    Mods.Ready = ok and Mods.Query ~= nil
    if not ok then Mods.lastErr = tostring(err) end
    return Mods.Ready
end

loadMods(3)
if Mods.Ready then
    dbg("ECS", "game modules loaded")
else
    warn("[Seoul Hub] Game modules not ready yet, retrying in the background...")
    task.spawn(function()
        while State.Running and not Mods.Ready do
            loadMods(5)
            if not Mods.Ready then task.wait(2) end
        end
        if Mods.Ready then dbg("ECS", "game modules loaded (after retry)") end
    end)
end

-- workspace model -> ECS entity (also matches when the entity's model is a child / parent of the model)
local function entityOfModel(model)
    if not (Mods.Ready or loadMods(1)) then return nil end
    local ok, result = pcall(function()
        for entity, m in Mods.Query do
            if m == model then
                return entity
            end
        end
        for entity, m in Mods.Query do
            if typeof(m) == "Instance" and (m:IsDescendantOf(model) or model:IsDescendantOf(m)) then
                return entity
            end
        end
    end)
    return ok and result or nil
end

-- Sends the same remote the game's own click sends (retries while the remote / entity is not ready yet)
local function engagePack(pack)
    if not pack then return false end

    local remote = waitNetworkRemote("EngagePack", 3)
    if not remote then
        dbg("Engage", "EngagePack remote not found")
        return false
    end

    local id
    for _ = 1, 4 do
        local ok, result = pcall(function() return Mods.Replicator:get_server_entity(pack) end)
        if ok and result then
            id = result
            break
        end
        task.wait(0.01)
    end
    if not id then
        dbg("Engage", "get_server_entity returned nothing")
        return false
    end

    if remote:IsA("RemoteFunction") then
        task.spawn(function() pcall(function() remote:InvokeServer(id) end) end)
    else
        remote:FireServer(id)
    end
    dbg("Engage", "EngagePack sent, server entity", id)
    return true
end

-- Last resort only: ClickDetector / ProximityPrompt (these enemies normally have none)
local function firePrompts(model)
    local fired = false
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("ClickDetector") and fireclickdetector then
            pcall(fireclickdetector, d)
            fired = true
        elseif d:IsA("ProximityPrompt") and fireproximityprompt then
            pcall(fireproximityprompt, d)
            fired = true
        end
    end
    return fired
end

-- Attack once: EngagePack on the enemy's pack, then on the entity itself, prompts only as last resort
local function attackEnemy(model)
    local entity = entityOfModel(model)
    if entity then
        local okPack, pack = pcall(function() return Mods.Packs.packOf(entity) end)
        if okPack and pack and engagePack(pack) then
            return true
        end
        if engagePack(entity) then
            return true
        end
    else
        dbg("Engage", "no ECS entity for", model.Name)
    end
    return firePrompts(model)
end

local ENGAGE_RETRY_TIME = 12   -- keep trying to find the remote / pack and engage for this many seconds
local REENGAGE_INTERVAL = 1    -- no kill yet: send the attack order again every N seconds
local TELEPORT_SLEEP = 0     -- sleep after teleporting
local ENGAGE_SLEEP = 0       -- sleep before looking for the remote and engaging

----------------------------------------------------------------
-- Packs / Armies (1 - 4 enemies sharing the same pack)
-- Mods.Packs.packOf(entity) -> pack. Members that share it are one army:
-- one teleport + one EngagePack for the whole army.
----------------------------------------------------------------

-- ONE pass over the ECS query: [model] = entity (cheaper than searching the query once per enemy)
local function buildEntityMap()
    local map = {}
    if not (Mods.Ready or loadMods(1)) then return map end
    pcall(function()
        for entity, m in Mods.Query do
            if typeof(m) == "Instance" then map[m] = entity end
        end
    end)
    return map
end

-- direct match first, then "entity model is a child / parent of this model"
local EntityCache = setmetatable({}, { __mode = "k" }) -- [model] = entity (the slow parent/child search runs once per model)
local function resolveEntity(model, emap)
    local e = emap[model]
    if e then return e end
    local cached = EntityCache[model]
    if cached then return cached end
    for m, entity in pairs(emap) do
        local ok, rel = pcall(function() return m:IsDescendantOf(model) or model:IsDescendantOf(m) end)
        if ok and rel then
            EntityCache[model] = entity
            return entity
        end
    end
    return nil
end

-- blacklist every member of a pack (by model too, so a dead pack whose entity is gone is never re-picked)
local function blacklistPack(group, seconds)
    State.PackBlacklist[group.key] = tick() + seconds
    for _, m in ipairs(group.members) do
        State.Blacklist[m.model] = tick() + seconds
    end
end

local function safePackOf(entity)
    if not (entity and Mods.Ready) then return nil end
    local ok, pack = pcall(function() return Mods.Packs.packOf(entity) end)
    if ok and pack then return pack end
    return nil
end

-- items: { { model = Model, pos = Vector3, ... } }  ->  list of packs { key, pack, members, dist, nearest }
-- Members sharing the same packId end up in the same pack; an enemy with no pack is a pack of one.
local function groupPacks(items, fromPos)
    local emap = buildEntityMap()
    local byKey, list = {}, {}

    for _, it in ipairs(items) do
        local pack = safePackOf(resolveEntity(it.model, emap))
        local key = pack or it.model
        local g = byKey[key]
        if not g then
            g = { key = key, pack = pack, members = {} }
            byKey[key] = g
            table.insert(list, g)
        end
        table.insert(g.members, it)

        local d = (it.pos - fromPos).Magnitude
        if not g.dist or d < g.dist then
            g.dist = d
            g.nearest = it
        end
    end
    return list
end

local function anyAlive(members)
    for _, m in ipairs(members) do
        if isAlive(m.model) then return true end
    end
    return false
end

local function packBlocked(key, now)
    local exp = State.PackBlacklist[key]
    return exp ~= nil and now < exp
end

local function cleanPackBlacklist(now)
    for k, exp in pairs(State.PackBlacklist) do
        if now >= exp then State.PackBlacklist[k] = nil end
    end
end

-- ONE teleport per pack: onto its nearest member
local function teleportToPack(hrp, group)
    local model = group.nearest.model
    local okPivot, pivot = pcall(function() return model:GetPivot() end)
    hrp.CFrame = okPivot and pivot or CFrame.new(group.nearest.pos)
end

-- ONE engage per pack: EngagePack:FireServer(packServerId). Falls back to member-by-member only if the pack is unknown.
local function engageGroup(group)
    if group.pack and engagePack(group.pack) then
        return true
    end
    for _, m in ipairs(group.members) do
        if isAlive(m.model) and attackEnemy(m.model) then
            return true
        end
    end
    return false
end

local function engageGroupWithRetry(group, timeout)
    local deadline = tick() + (timeout or ENGAGE_RETRY_TIME)
    repeat
        if not State.Running or not anyAlive(group.members) then return false end
        if engageGroup(group) then return true end
        task.wait(0.01)
    until tick() >= deadline
    return false
end

local function engagePackGroup(group)
    task.wait(ENGAGE_SLEEP)
    dbg("Farm", "engaging pack of", #group.members, "enemies")
    local ok = engageGroupWithRetry(group, ENGAGE_RETRY_TIME)
    if ok then
        dbg("Farm", "attack order sent")
    else
        dbg("Farm", "could not engage (modules ready:", Mods.Ready, "| pack:", group.pack ~= nil, "| err:", Mods.lastErr, ")")
    end
    return ok
end

local function packNames(group)
    local names = {}
    for _, m in ipairs(group.members) do
        table.insert(names, m.name or (m.id and EnemyById[m.id]) or m.model.Name)
    end
    return table.concat(names, ", ")
end

----------------------------------------------------------------
-- Auto Farm state machine
----------------------------------------------------------------
-- The game tells us the moment a kill happens (before the corpse model is removed from workspace),
-- so Auto Farm can jump to the next pack right away instead of waiting for the models to disappear.
State.KillAt = 0
State.KillCount = 0
connectNetworkEvent("KillXP_Gained", function()
    State.KillAt = tick()
    State.KillCount += 1
    dbg("Farm", "kill event received | total:", State.KillCount)
end)

local skipLogged = {}
local lastIdleLog = 0

-- Valid packs for Auto Farm, nearest first:
--   keep  : at least one member is a selected enemy
--   skip  : any member is a Strong Enemy that is NOT selected (the whole army is skipped)
local function buildFarmPacks(fromPos)
    local now = tick()
    cleanPackBlacklist(now)

    local items = {}
    for model, id in pairs(Enemies) do
        local exp = State.Blacklist[model]
        if isAlive(model) and not (exp and now < exp) then
            local pos = getInstancePos(model)
            if pos then
                table.insert(items, { model = model, id = id, pos = pos, name = EnemyById[id] })
            end
        end
    end
    if #items == 0 then return {} end

    local valid = {}
    for _, g in ipairs(groupPacks(items, fromPos)) do
        if not packBlocked(g.key, now) then
            local hasSelected, strongName = false, nil
            for _, m in ipairs(g.members) do
                if State.SelectedIds[m.id] then
                    hasSelected = true
                elseif STRONG[m.id] then
                    strongName = strongName or m.name
                end
            end

            if hasSelected then
                if strongName then
                    if not skipLogged[g.key] then
                        skipLogged[g.key] = true
                        dbg("Farm", "skipped pack of", #g.members, "- unselected strong enemy inside:", strongName)
                    end
                else
                    skipLogged[g.key] = nil
                    table.insert(valid, g)
                end
            end
        end
    end

    table.sort(valid, function(a, b) return a.dist < b.dist end)
    return valid
end

----------------------------------------------------------------
-- Drops (each drop is its own Model named "ImageDrop": Anchor / Attachments / Trail / Gui / Shadow)
-- Tracked by events, so the moment a drop is removed (collected) the farm reacts and moves on.
----------------------------------------------------------------
local DROP_NAME = "ImageDrop"
local DROP_APPEAR = 0         -- after a kill, wait up to this long for the first drop to appear (0 = no delay)
local DROP_SETTLE = 0      -- after the LAST drop is gone, wait this long for late drops (0 = move on instantly)
local DROP_STUCK = 6          -- give up on a single drop (unreachable / not collecting) after this many seconds

local Drops = {}              -- [Model] = true (live drops)
local DropCount = 0
local DropIgnored = setmetatable({}, { __mode = "k" })

local function addDrop(inst)
    if inst.Name ~= DROP_NAME or Drops[inst] then return end
    if not (inst:IsA("Model") or inst:IsA("BasePart")) then return end
    Drops[inst] = true
    DropCount += 1
    dbg("Drop", "appeared | live drops:", DropCount)
end

local function removeDrop(inst)
    if not Drops[inst] then return end
    Drops[inst] = nil
    DropCount -= 1
    dbg("Drop", "removed | live drops:", DropCount)
end

table.insert(State.Connections, workspace.DescendantAdded:Connect(addDrop))
table.insert(State.Connections, workspace.DescendantRemoving:Connect(removeDrop))
for _, inst in ipairs(workspace:GetChildren()) do addDrop(inst) end

local function dropPos(drop)
    local anchor = drop:FindFirstChild("Anchor")
    if anchor and anchor:IsA("BasePart") then return anchor.Position end
    return getInstancePos(drop)
end

local function nearestDrop(fromPos)
    local best, bestDist
    for drop in pairs(Drops) do
        if drop.Parent and not DropIgnored[drop] then
            local p = dropPos(drop)
            if p then
                local d = (p - fromPos).Magnitude
                if not bestDist or d < bestDist then best, bestDist = drop, d end
            end
        end
    end
    return best, bestDist
end

local function activeDropCount()
    local n = 0
    for drop in pairs(Drops) do
        if drop.Parent and not DropIgnored[drop] then n += 1 end
    end
    return n
end

-- Independent collector: runs on its own while "Auto Collect Drop" is on (with or without Auto Farm).
-- It pauses only while Auto Farm is teleporting / fighting a pack, so the two never fight over your position.
State.AutoCollectDrop = false
State.FarmBusy = false

task.spawn(function()
    local current, currentAt, lastTp = nil, 0, 0
    while State.Running do
        task.wait()

        if not State.AutoCollectDrop or State.FarmBusy then
            current = nil
        else
            local hrp = getRoot()
            if hrp then
                if current and not Drops[current] then
                    dbg("Collect", "drop collected | remaining:", activeDropCount())
                    current = nil
                end

                if not current then
                    local drop = nearestDrop(hrp.Position)
                    if drop then
                        current, currentAt, lastTp = drop, tick(), 0
                        dbg("Collect", "going to drop | remaining:", activeDropCount())
                    end
                end

                if current then
                    if tick() - currentAt > DROP_STUCK then
                        dbg("Collect", "drop stuck, ignoring it")
                        DropIgnored[current] = true
                        current = nil
                    elseif tick() - lastTp >= 0.1 then
                        local p = dropPos(current)
                        if p and (p - hrp.Position).Magnitude > 8 then
                            lastTp = tick()
                            hrp.CFrame = CFrame.new(p + Vector3.new(0, 3, 0))
                        end
                    end
                end
            end
        end
    end
end)

-- Auto Farm helper: after a kill, give the collector a moment to pick everything up,
-- then return the instant the last drop is gone (only used when Auto Collect Drop is on)
local function waitForDropsCleared()
    local appear = tick() + DROP_APPEAR
    while State.Running and State.AutoFarm and State.AutoCollectDrop and activeDropCount() == 0 and tick() < appear do
        task.wait()
    end

    local deadline = tick() + DROP_TIMEOUT
    local emptySince
    while State.Running and State.AutoFarm and State.AutoCollectDrop and tick() < deadline do
        if activeDropCount() == 0 then
            emptySince = emptySince or tick()
            if tick() - emptySince >= DROP_SETTLE then
                dbg("Farm", "all drops gone, next target")
                return
            end
        else
            emptySince = nil
        end
        task.wait()
    end
end

local function farmStep()
    local hrp = getRoot()
    if not hrp then return end

    if next(State.SelectedIds) == nil then
        if tick() - lastIdleLog > 5 then lastIdleLog = tick() dbg("Farm", "no enemies selected") end
        task.wait(0.15)
        return
    end

    local packs = buildFarmPacks(hrp.Position)
    if #packs == 0 then
        if tick() - lastIdleLog > 5 then lastIdleLog = tick() dbg("Farm", "no valid packs, waiting for spawns") end
        task.wait(0.15)
        return
    end

    local group = packs[1]
    State.FarmBusy = true -- pauses the drop collector while we teleport / fight
    dbg("Farm", "pack found:", #group.members, "enemies [" .. packNames(group) .. "]", ("%.0f studs"):format(group.dist), "| valid packs:", #packs)

    -- ONE teleport for the whole pack (onto its nearest member, no offset)
    teleportToPack(hrp, group)
    dbg("Farm", "teleported to pack")
    task.wait(TELEPORT_SLEEP)
    if not anyAlive(group.members) then return end

    -- ONE engage for the whole pack
    if not engagePackGroup(group) then
        blacklistPack(group, 10)
        dbg("Farm", "engage failed, blacklisting pack for 10s, next pack")
        return
    end

    dbg("Farm", "fighting, waiting for the pack to die")
    local total = #group.members
    local deadline = tick() + KILL_TIMEOUT
    local lastAttack = tick()
    local killsAtStart = State.KillCount

    -- the pack counts as cleared as soon as: every kill event arrived, no member is alive any more,
    -- or a kill was seen and no further kill follows within KILL_GRACE (no waiting for corpses to despawn)
    local function packDone()
        local kills = State.KillCount - killsAtStart
        if kills >= total or not anyAlive(group.members) then return true end
        return kills >= 1 and tick() - State.KillAt >= KILL_GRACE
    end

    while State.Running and State.AutoFarm and tick() < deadline and not packDone() do
        if tick() - lastAttack >= REENGAGE_INTERVAL then
            lastAttack = tick()
            dbg("Farm", "no kill yet, re-sending attack order")
            engageGroup(group)
        end
        task.wait()
    end
    if not (State.Running and State.AutoFarm) then return end

    if not packDone() then
        dbg("Farm", "kill timeout, blacklisting pack")
        blacklistPack(group, 10)
        return
    end

    -- pack cleared: never re-pick its corpses while they are still in workspace
    blacklistPack(group, 3)
    dbg("Farm", "pack defeated")

    State.FarmBusy = false
    if State.AutoCollectDrop then waitForDropsCleared() end
    dbg("Farm", "next pack")
end

-- Step 1 of Auto Farm: travel to the selected map, then wait for the map and entities to load
local OVERWORLD_PLACE = 78266264678775
local TRAVEL_LOAD_WAIT = 2

local function travelToSelectedMap()
    local id = State.BossMap
    State.NeedTravel = false
    if id == "" or not MapById[id] then return end
    if game.PlaceId ~= OVERWORLD_PLACE then
        dbg("Farm", "not in the overworld, skipping map travel")
        return
    end

    State.FarmBusy = true -- pause the drop collector while we travel
    local remote = waitNetworkRemote("Overworld_Travel", 5)
    if not remote then
        dbg("Farm", "Overworld_Travel remote not found")
        State.FarmBusy = false
        return
    end

    dbg("Farm", "traveling to", MapById[id].display, "(" .. id .. ")")
    local ok, res = pcall(function()
        if remote:IsA("RemoteFunction") then
            return remote:InvokeServer(id)
        end
        remote:FireServer(id)
    end)
    if ok then
        dbg("Farm", "Overworld_Travel returned:", res)
    else
        dbg("Farm", "Overworld_Travel failed:", res)
    end

    dbg("Farm", "waiting", TRAVEL_LOAD_WAIT, "s for the map and entities to load")
    task.wait(TRAVEL_LOAD_WAIT)
    State.FarmBusy = false
end

task.spawn(function()
    while State.Running do
        task.wait()
        if State.AutoFarm and not State.AutoBoss then
            if State.NeedTravel then
                local ok, err = pcall(travelToSelectedMap)
                State.FarmBusy = false
                if not ok then warn("[Seoul Hub] Travel error: " .. tostring(err)) end
            else
                local ok, err = pcall(farmStep)
                State.FarmBusy = false
                if not ok then warn("[Seoul Hub] AutoFarm error: " .. tostring(err)) task.wait(1) end
            end
        end
    end
end)

----------------------------------------------------------------
-- Auto Boss
----------------------------------------------------------------
local BOSS_LOBBY_PLACE = 78266264678775  -- enter the gate here (ChallengeBoss)
local BOSS_FIGHT_PLACE = 79755351995296  -- boss fight happens here (gate step is skipped)

-- kind -> priority:  tool = 1 (enemy tools), enemy = 2 (regular map enemies), boss2 = 3, boss = 4 (main boss)
local BOSS_PRIORITY = { tool = 1, boss2 = 3, boss = 4 }
local REGULAR_ENEMY_PRIORITY = 2

local BOSS_MAPS = {
    { id = "alien", display = "Blue Planet", targets = {
        { "alien_boss", "Galactic Emperor", "boss" },
    } },
    { id = "pirate", display = "Pirate Town", targets = {
        { "marine_captain", "Marine Captain", "boss" },
        { "marine_lieutenant", "Marine Lieutenant", "boss2" },
        { "marine_phone", "Marine Phone", "tool" },
    } },
    { id = "ninja", display = "Land of Ninjas", targets = {
        { "snake_ninja", "Snake Ninja", "boss" },
        { "fire_coffin", "Fire Coffin", "tool" },
        { "lightning_coffin", "Lightning Coffin", "tool" },
        { "nature_coffin", "Sand Coffin", "tool" },
        { "water_coffin", "Water Coffin", "tool" },
    } },
    { id = "city", display = "Curse City", targets = {
        { "curse_king", "Curse King", "boss" },
    } },
    { id = "ant", display = "Ant Invasion", targets = {} }, -- next update
}

local BossMapById, BossInfo = {}, {}     -- BossInfo[modelName] = { map, name, display, kind, prio }
for _, m in ipairs(BOSS_MAPS) do
    BossMapById[m.id] = m
    for _, t in ipairs(m.targets) do
        BossInfo[t[1]] = { map = m.id, name = t[1], display = t[2], kind = t[3], prio = BOSS_PRIORITY[t[3]] }
    end
end

State.BossMap = ""            -- selected map id (alien / pirate / ninja / city / ant)
State.BossComplete = false

local GATE_COOLDOWN = 12      -- seconds between ChallengeBoss calls
local BOSS_REENGAGE = 1     -- re-send the attack order every N seconds on the current target
local BOSS_TIMEOUT = 900      -- give up on the whole fight after this many seconds
local INTRO_FALLBACK = 12     -- wait this long for the boss spawn intro, then go to the boss anyway
local CHEST_WAIT = 10         -- seconds to wait for a chest after "victory"
local CHEST_GRACE = 6         -- no chest model after this long but we have an id -> open by id anyway
local OPEN_RETRY = 3          -- seconds between OpenChest attempts
local OPEN_MAX_TRIES = 3
local CLICK_INTERVAL = 0.4    -- seconds between taps on the reward popup
local CLICK_MAX = 1
local POPUP_DELAY = 0.5       -- wait this long after ResourcesGet_Show before the first tap
local RETURN_INTERVAL = 6     -- Auto Repeat: seconds between "return to lobby" attempts (no voting, it just teleports back)
local RETURN_MAX = 4          -- Auto Repeat: max attempts before giving up
local CLICK_FALLBACK = Vector2.new(0.5, 0.92) -- where to tap when no "tap to continue" label is found

local Boss = {}
local BossModels = {}         -- [Model] = info  (bosses, boss 2, enemy tools: event driven)
local BossIntroAt = 0

local function resetBoss()
    Boss.stage = "idle"       -- idle -> fighting -> chest -> opening -> completed
    Boss.enterAt = 0
    Boss.start = 0
    Boss.target = nil
    Boss.hadTarget = false
    Boss.noTargetAt = nil
    Boss.bossSeenAt = nil
    Boss.victory = false
    Boss.defeat = false
    Boss.chestStart = 0
    Boss.openAt, Boss.openTries = 0, 0
    Boss.rewardShown, Boss.rewardAt, Boss.clicks, Boss.lastClick = false, 0, 0, 0
    Boss.notified = false
    Boss.returns, Boss.lastReturn = 0, 0
    State.BossComplete = false
    State.FarmBusy = false
end
resetBoss()

----------------------------------------------------------------
-- Boss / enemy tool tracking (events, no constant scanning)
----------------------------------------------------------------
local function registerBossModel(inst)
    if inst.ClassName ~= "Model" or BossModels[inst] then return end
    local info = BossInfo[inst.Name]
    if not info then return end
    BossModels[inst] = info
    dbg("Boss", "detected", info.display, "(" .. info.name .. ")", "| kind:", info.kind, "| priority:", info.prio)
end

local function unregisterBossModel(inst)
    local info = BossModels[inst]
    if not info then return end
    BossModels[inst] = nil
    State.Blacklist[inst] = nil
    dbg("Boss", "despawned", info.display)
end

table.insert(State.Connections, workspace.DescendantAdded:Connect(registerBossModel))
table.insert(State.Connections, workspace.DescendantRemoving:Connect(unregisterBossModel))

task.spawn(function()
    -- what already exists (after a teleport the boss may be there before the script loads)
    for _, child in ipairs(workspace:GetChildren()) do
        registerBossModel(child)
        for _, inst in ipairs(child:GetChildren()) do registerBossModel(inst) end
    end
    local t0 = os.clock()
    for _, inst in ipairs(workspace:GetDescendants()) do
        registerBossModel(inst)
        if os.clock() - t0 > 0.004 then
            task.wait()
            t0 = os.clock()
            if not State.Running then return end
        end
    end
end)

-- the map filter: the selected map, or every map when none is selected (e.g. config not loaded yet)
local function mapAllowed(mapId)
    local sel = State.BossMap
    if sel == "" or not BossMapById[sel] or #BossMapById[sel].targets == 0 then return true end
    return mapId == sel
end

-- Boss packs. Every active enemy / tool / boss is resolved to its pack (Packs.packOf) and grouped by packId.
-- A pack's priority is the best (lowest) priority among its members, so the order stays strict:
--   1 Enemy Tools -> 2 Regular Enemies -> 3 Boss 2 -> 4 Main Boss ; nearest pack first inside a priority.
local function pickBossPack(fromPos)
    local now = tick()
    cleanPackBlacklist(now)

    local items, seen = {}, {}
    local function add(model, prio, name)
        local bexp = State.Blacklist[model]
        if seen[model] or not isAlive(model) or (bexp and tick() < bexp) then return end
        local pos = getInstancePos(model)
        if not pos then return end
        seen[model] = true
        table.insert(items, { model = model, pos = pos, prio = prio, name = name })
    end

    for model, info in pairs(BossModels) do
        if mapAllowed(info.map) then add(model, info.prio, info.display) end
    end
    for model, id in pairs(Enemies) do
        if mapAllowed(EnemyMap[id]) then add(model, REGULAR_ENEMY_PRIORITY, EnemyById[id]) end
    end
    if #items == 0 then return nil end

    local best
    for _, g in ipairs(groupPacks(items, fromPos)) do
        if not packBlocked(g.key, now) then
            for _, m in ipairs(g.members) do
                if not g.prio or m.prio < g.prio then
                    g.prio = m.prio
                    g.name = m.name
                end
            end
            if #g.members > 1 then g.name = g.name .. " +" .. (#g.members - 1) end

            if not best or g.prio < best.prio or (g.prio == best.prio and g.dist < best.dist) then
                best = g
            end
        end
    end
    return best
end

----------------------------------------------------------------
-- Events
----------------------------------------------------------------
-- PlayEffect(..., "EnemySpawnIntroAnimation", ...) = the boss spawn intro
local function hasIntro(value, depth)
    if type(value) == "string" then
        return value:lower():find("enemyspawnintro", 1, true) ~= nil
    elseif type(value) == "table" and depth < 3 then
        for k, v in pairs(value) do
            if hasIntro(k, depth + 1) or hasIntro(v, depth + 1) then return true end
        end
    end
    return false
end

connectNetworkEvent("PlayEffect", function(...)
    if not State.AutoBoss then return end
    local args = table.pack(...)
    for i = 1, args.n do
        if hasIntro(args[i], 0) then
            BossIntroAt = tick()
            return
        end
    end
end)

-- MatchResults_OutcomeBanner("victory") -> boss defeated, go for the chest
connectNetworkEvent("MatchResults_OutcomeBanner", function(outcome)
    if not State.AutoBoss then return end
    local o = tostring(outcome):lower()
    dbg("Boss", "OutcomeBanner:", o)
    if o == "victory" then
        Boss.victory = true
    elseif o:find("defeat") or o:find("lose") or o:find("fail") then
        Boss.defeat = true
    end
end)

-- ResourcesGet_Show: the reward popup (after OpenChest) -> wait POPUP_DELAY, then tap to dismiss
connectNetworkEvent("ResourcesGet_Show", function(items, info)
    if not State.AutoBoss then return end
    local popupId = type(info) == "table" and tostring(info.popupId or "") or ""
    dbg("Boss", "ResourcesGet_Show:", popupId)
    if Boss.stage == "opening" or Boss.stage == "chest" then
        Boss.rewardShown = true
        Boss.rewardAt = tick()
        Boss.clicks, Boss.lastClick = 0, 0
    end
end)

-- MatchResults_Open: the run is over -> BossComplete = true
connectNetworkEvent("MatchResults_Open", function()
    if not State.AutoBoss then return end
    if Boss.stage == "idle" and game.PlaceId ~= BOSS_FIGHT_PLACE then return end
    State.BossComplete = true
    dbg("Boss", "MatchResults_Open -> BossComplete = true")
end)

----------------------------------------------------------------
-- Chest id (UUID) discovery + OpenChest
----------------------------------------------------------------
local UUID_PATTERN = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"
local function isUuid(s)
    return type(s) == "string" and s:match(UUID_PATTERN) ~= nil
end

local SeenIds = {}          -- UUIDs the server sent us through RemoteEvents while Auto Boss is on
local SnifferStarted = false

local function scanForIds(value, src, depth, path)
    if type(value) == "string" then
        if isUuid(value) then
            for _, s in ipairs(SeenIds) do
                if s.id == value and s.src == src and s.path == path then
                    s.at = tick()
                    s.count += 1
                    return
                end
            end
            table.insert(SeenIds, { id = value, src = src, path = path, at = tick(), count = 1 })
            if #SeenIds > 60 then table.remove(SeenIds, 1) end
        end
    elseif type(value) == "table" and depth < 4 then
        for k, v in pairs(value) do
            scanForIds(k, src, depth + 1, path .. ".<key>")
            scanForIds(v, src, depth + 1, path .. "." .. tostring(k))
        end
    end
end

local function startSniffer()
    if SnifferStarted then return end
    SnifferStarted = true
    task.spawn(function()
        local net = ReplicatedStorage:WaitForChild("Network", 15)
        if not net then return end

        local function hook(remote)
            if not remote:IsA("RemoteEvent") then return end
            table.insert(State.Connections, remote.OnClientEvent:Connect(function(...)
                if not (State.Running and State.AutoBoss) then return end
                if remote.Name == "AwardDrops" or remote.Name == "PlayEffect" then return end
                local args = table.pack(...)
                for i = 1, args.n do
                    scanForIds(args[i], remote.Name, 0, "arg" .. i)
                end
            end))
        end

        for _, remote in ipairs(net:GetChildren()) do hook(remote) end
        table.insert(State.Connections, net.ChildAdded:Connect(hook))
    end)
end

local function chestIdsFromEcs()
    local ids = {}
    if not Mods.Ready then return ids end
    for name, comp in pairs(Mods.Components) do
        if type(name) == "string" and name:lower():find("chest") then
            pcall(function()
                for entity in Mods.World:query(comp) do
                    local ok, id = pcall(function() return Mods.Replicator:get_server_entity(entity) end)
                    if ok and id then table.insert(ids, id) end
                end
            end)
        end
    end
    return ids
end

-- workspace.Maps.primary.World1Chest (any WorldXChest)
local function findChest()
    local maps = workspace:FindFirstChild("Maps")
    local primary = maps and maps:FindFirstChild("primary")
    if not primary then return nil end
    local direct = primary:FindFirstChild("World1Chest", true)
    if direct then return direct end
    for _, child in ipairs(primary:GetChildren()) do
        if child.Name:match("^World%d+Chest$") then return child end
    end
    return nil
end

-- every possible OpenChest id, best guess first
local function chestCandidates(chest)
    local out, seen = {}, {}
    local function add(id, src)
        local key = tostring(id)
        if id ~= nil and not seen[key] then
            seen[key] = true
            table.insert(out, { id = id, src = src })
        end
    end

    local function inspect(inst)
        for k, v in pairs(inst:GetAttributes()) do
            if isUuid(v) then add(v, "attribute " .. inst.Name .. "." .. k) end
        end
        if isUuid(inst.Name) then add(inst.Name, "instance name") end
        if inst:IsA("StringValue") and isUuid(inst.Value) then add(inst.Value, "StringValue " .. inst.Name) end
    end
    if chest then
        pcall(function()
            inspect(chest)
            for _, d in ipairs(chest:GetDescendants()) do inspect(d) end
        end)
    end

    local fresh = {}
    for _, s in ipairs(SeenIds) do table.insert(fresh, s) end
    table.sort(fresh, function(a, b) return a.at > b.at end)
    for _, s in ipairs(fresh) do
        if s.src:lower():find("chest") and tick() - s.at < 600 then add(s.id, "event " .. s.src .. " " .. s.path) end
    end
    for _, s in ipairs(fresh) do
        if s.src:find("^MatchResults") and tick() - s.at < 600 then add(s.id, "event " .. s.src .. " " .. s.path) end
    end
    for _, id in ipairs(chestIdsFromEcs()) do add(id, "ecs chest entity") end
    return out
end

local function openChest(chest, attempt)
    local remote = getNetworkRemote("OpenChest")
    if not remote then
        dbg("Boss", "OpenChest remote not found")
        return false
    end

    local cands = chestCandidates(chest)
    if #cands == 0 then
        if attempt == 1 then dbg("Boss", "no chest id found yet") end
        return chest and firePrompts(chest) or false
    end

    local pick = cands[((attempt - 1) % #cands) + 1]
    dbg("Boss", "OpenChest attempt", attempt, "| id:", pick.id, "| from:", pick.src)
    pcall(function() remote:FireServer(pick.id) end)
    return true
end

----------------------------------------------------------------
-- Screen tap (dismiss the reward popup)
----------------------------------------------------------------
local function findTapElement()
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil end
    for _, d in ipairs(pg:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible and d.AbsoluteSize.X > 0 then
            local t = tostring(d.Text):lower()
            if t:find("tap") or t:find("click") or t:find("continue") then
                local shown, p = true, d.Parent
                while p and p ~= pg do
                    if (p:IsA("GuiObject") and not p.Visible) or (p:IsA("LayerCollector") and not p.Enabled) then
                        shown = false
                        break
                    end
                    p = p.Parent
                end
                if shown then return d end
            end
        end
    end
    return nil
end

local function clickAnywhere()
    local x, y
    local el = findTapElement()
    if el then
        local inset = GuiService:GetGuiInset()
        x = el.AbsolutePosition.X + el.AbsoluteSize.X / 2
        y = el.AbsolutePosition.Y + el.AbsoluteSize.Y / 2 + inset.Y
        if el:IsA("TextButton") and firesignal then
            pcall(function() firesignal(el.MouseButton1Click) end)
            pcall(function() firesignal(el.Activated) end)
        end
    else
        local cam = workspace.CurrentCamera
        local size = cam and cam.ViewportSize or Vector2.new(800, 600)
        x, y = size.X * CLICK_FALLBACK.X, size.Y * CLICK_FALLBACK.Y
    end
    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
        task.wait(0.05)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)
    pcall(function()
        VirtualInputManager:SendTouchEvent(1, 0, x, y)
        task.wait(0.05)
        VirtualInputManager:SendTouchEvent(1, 2, x, y)
    end)
end

----------------------------------------------------------------
-- Auto Boss flow
----------------------------------------------------------------
-- True when ChallengeBoss answered "<name> isn't in this world" (the boss belongs to another world/map).
-- Handles the table reply {false, {template = ...}} as well as an error string from pcall.
local WORLD_MISMATCH_TEXT = "isn't in this world"
local function containsMismatch(v, depth)
    if type(v) == "string" then
        return v:find(WORLD_MISMATCH_TEXT, 1, true) ~= nil
    elseif type(v) == "table" and depth < 3 then
        if v.template == "{name} isn't in this world" then return true end
        for _, x in pairs(v) do
            if containsMismatch(x, depth + 1) then return true end
        end
    end
    return false
end

local function isWorldMismatch(ok, res, info)
    if ok then
        -- server reply: res == false, info == { template = ..., args = { name = ... } }
        return res == false and containsMismatch(info, 0)
    end
    -- pcall error (string / table)
    return containsMismatch(res, 0)
end

-- Step 1 (lobby only): ChallengeBoss:InvokeServer(mapId)
-- World mismatch fallback: Overworld_Travel(mapId) -> wait 1.5 s -> ChallengeBoss(mapId) again
local function enterBossGate(mapId)
    queueReload() -- the hub reloads itself in the boss place
    task.spawn(function()
        local remote = waitNetworkRemote("ChallengeBoss", 10)
        if not remote then
            dbg("Boss", "ChallengeBoss remote not found, retrying")
            Boss.enterAt = 0
            return
        end
        dbg("Boss", "entering boss gate:", mapId)

        -- ChallengeBoss:InvokeServer(mapId) -> success (bool), info (table | string)
        -- A refusal looks like: false, { template = "{name} isn't in this world", args = { name = ... } }
        local function callGate()
            local ok, a, b
            if remote:IsA("RemoteFunction") then
                ok, a, b = pcall(function() return remote:InvokeServer(mapId) end)
            else
                ok, a, b = pcall(function() remote:FireServer(mapId) end)
            end
            return ok, a, b
        end

        local ok, res, info = callGate()

        if isWorldMismatch(ok, res, info) then
            dbg("Boss", "boss is not in this world, traveling to", mapId, "first")

            -- a. travel to the selected map, wait 1.5 s
            local travel = waitNetworkRemote("Overworld_Travel", 5)
            if not travel then
                dbg("Boss", "Overworld_Travel remote not found, retrying later")
                Boss.enterAt = tick() - GATE_COOLDOWN + 3
                return
            end
            local tok, tres = pcall(function()
                if travel:IsA("RemoteFunction") then
                    return travel:InvokeServer(mapId)
                end
                travel:FireServer(mapId)
            end)
            dbg("Boss", tok and "Overworld_Travel returned:" or "Overworld_Travel failed:", tres)
            task.wait(1.5)

            -- b. retry ChallengeBoss to enter the boss gate
            dbg("Boss", "retrying ChallengeBoss:", mapId)
            ok, res, info = callGate()
        end

        if ok then
            dbg("Boss", "ChallengeBoss returned:", res, info)
            if res == false then
                -- still refused (e.g. world not ready yet): retry in ~3s
                Boss.enterAt = tick() - GATE_COOLDOWN + 3
            end
        else
            dbg("Boss", "ChallengeBoss failed:", res)
            Boss.enterAt = tick() - GATE_COOLDOWN + 3 -- retry in ~3s
        end
    end)
end

local function finishBoss(failed)
    Boss.stage = "completed"
    State.FarmBusy = false
    Boss.target = nil
    if not Boss.notified then
        Boss.notified = true
        dbg("Boss", failed and "run ended without a clear result" or "boss run complete")
        WindUI:Notify({
            Title = "Auto Boss",
            Content = failed and "Boss run ended without a clear result." or "Boss completed!",
            Duration = 3,
            Icon = "check",
        })
    end
end

local function bossStep()
    local now = tick()
    local hrp = getRoot()

    ------------------------------------------------ idle
    if Boss.stage == "idle" then
        if game.PlaceId == BOSS_LOBBY_PLACE then
            if State.BossMap == "" then return end -- the toggle already warned: "Select a map first."
            local m = BossMapById[State.BossMap]
            if not m or #m.targets == 0 then return end -- Ant Invasion: next update
            if now - Boss.enterAt < GATE_COOLDOWN then return end
            Boss.enterAt = now
            enterBossGate(State.BossMap)
        elseif game.PlaceId == BOSS_FIGHT_PLACE then
            if not hrp then return end
            if Boss.victory then
                Boss.stage = "chest"
                Boss.chestStart = now
                return
            end
            local t = pickBossPack(hrp.Position)
            if t then
                dbg("Boss", "fight started | first pack:", t.name, "| priority:", t.prio)
                Boss.stage = "fighting"
                Boss.start = now
                State.BossComplete = false
            end
        end
        return
    end

    ------------------------------------------------ fighting
    if Boss.stage == "fighting" then
        State.FarmBusy = true -- pauses the drop collector

        if Boss.victory then
            dbg("Boss", "victory -> chest")
            Boss.stage = "chest"
            Boss.chestStart = now
            State.FarmBusy = false
            return
        end
        if Boss.defeat then finishBoss(true) return end
        if now - Boss.start > BOSS_TIMEOUT then
            dbg("Boss", "fight timed out")
            finishBoss(true)
            return
        end
        if not hrp then return end

        local t = pickBossPack(hrp.Position)
        if not t then
            -- nothing left: the "victory" banner should arrive; fall back to the chest after a while
            Boss.target = nil
            if Boss.hadTarget then
                Boss.noTargetAt = Boss.noTargetAt or now
                if now - Boss.noTargetAt >= 8 then
                    dbg("Boss", "no packs left and no victory banner, looking for the chest")
                    Boss.stage = "chest"
                    Boss.chestStart = now
                    State.FarmBusy = false
                end
            end
            return
        end
        Boss.noTargetAt = nil

        -- keep the current pack unless it died or a pack with a higher priority appeared
        local cur = Boss.target
        if cur and anyAlive(cur.members) and cur.prio <= t.prio then
            if now - cur.lastAttack >= BOSS_REENGAGE then
                cur.lastAttack = now
                dbg("Boss", "re-sending attack order on", cur.name)
                engageGroup(cur)
            end
            return
        end

        -- the main boss spawns with an intro animation: wait for it (or the fallback timeout)
        if t.prio == BOSS_PRIORITY.boss and BossIntroAt < Boss.start - 10 then
            Boss.bossSeenAt = Boss.bossSeenAt or now
            if now - Boss.bossSeenAt < INTRO_FALLBACK then return end
        end

        -- ONE teleport to the pack, ONE engage for the whole pack (same as Auto Farm)
        dbg("Boss", "pack:", t.name, "| members:", #t.members, "| priority:", t.prio, ("| %.0f studs"):format(t.dist))
        teleportToPack(hrp, t)
        task.wait(TELEPORT_SLEEP)
        if not anyAlive(t.members) then return end

        if engageGroupWithRetry(t, ENGAGE_RETRY_TIME) then
            Boss.hadTarget = true
            t.lastAttack = tick()
            Boss.target = t
            dbg("Boss", "attack order sent on", t.name)
        else
            blacklistPack(t, 10)
            dbg("Boss", "could not engage", t.name, "- blacklisted for 10s")
        end
        return
    end

    ------------------------------------------------ chest
    if Boss.stage == "chest" then
        local chest = findChest()
        if not chest then
            if now - Boss.chestStart >= CHEST_GRACE and #chestCandidates(nil) > 0 then
                dbg("Boss", "no chest model, opening by id")
                Boss.chest = nil
                Boss.stage = "opening"
                Boss.openAt, Boss.openTries = 0, 0
                return
            end
            if now - Boss.chestStart > CHEST_WAIT then
                dbg("Boss", "chest not found after the victory")
                finishBoss(true)
            end
            return
        end

        dbg("Boss", "chest found:", chest.Name)
        if hrp then pcall(function() hrp.CFrame = chest:GetPivot() end) end
        Boss.chest = chest
        Boss.stage = "opening"
        Boss.openAt, Boss.openTries = 0, 0
        return
    end

    ------------------------------------------------ opening (OpenChest -> reward popup -> tap -> MatchResults_Open)
    if Boss.stage == "opening" then
        if State.BossComplete then finishBoss(false) return end

        if Boss.rewardShown then
            -- step 7: wait POPUP_DELAY after ResourcesGet_Show, then tap to dismiss
            if now - Boss.rewardAt >= POPUP_DELAY and now - Boss.lastClick >= CLICK_INTERVAL then
                Boss.lastClick = now
                Boss.clicks += 1
                dbg("Boss", "tapping to dismiss the reward popup (" .. Boss.clicks .. ")")
                clickAnywhere()
            end
            if Boss.clicks >= CLICK_MAX then finishBoss(false) end
            return
        end

        if now - Boss.openAt < OPEN_RETRY then return end
        if Boss.openTries >= OPEN_MAX_TRIES then
            dbg("Boss", "chest did not open, continuing anyway")
            finishBoss(true)
            return
        end
        Boss.openTries += 1
        Boss.openAt = now
        openChest(Boss.chest, Boss.openTries)
        return
    end

    ------------------------------------------------ completed
    if Boss.stage == "completed" then
        -- Auto Repeat: return to the lobby (no voting); once there, Auto Boss restarts at step 1
        if State.AutoRepeat and game.PlaceId == BOSS_FIGHT_PLACE then
            if Boss.returns < RETURN_MAX and now - Boss.lastReturn >= RETURN_INTERVAL then
                Boss.returns += 1
                Boss.lastReturn = now
                queueReload() -- the hub reloads itself in the lobby
                dbg("Repeat", "returning to the lobby (" .. Boss.returns .. "/" .. RETURN_MAX .. ")")
                task.spawn(function()
                    pcall(function()
                        TeleportService:Teleport(BOSS_LOBBY_PLACE, LocalPlayer)
                    end)
                end)
            end
        end
        return
    end
end

task.spawn(function()
    local lastStage
    while State.Running do
        task.wait(0.1)
        if State.AutoBoss then
            local ok, err = pcall(bossStep)
            if not ok then warn("[Seoul Hub] AutoBoss error: " .. tostring(err)) end
            if Boss.stage ~= lastStage then
                lastStage = Boss.stage
                dbg("Boss", "stage ->", Boss.stage)
            end
        end
    end
end)

----------------------------------------------------------------
-- UI
----------------------------------------------------------------
local MainSection = Window:Section({ Title = "Main", Opened = true })
local AutoTab = MainSection:Tab({ Title = "Auto", Icon = "sparkles", Locked = false })
AutoTab:Section({ Title = "Auto Farm", Box = false, Opened = true })

-- Select Map: single select, always the full list. Shared by Auto Farm AND Auto Boss (State.BossMap).
local MapOptions, MapIdByDisplay = {}, {}
for _, m in ipairs(MAP_DATA) do
    table.insert(MapOptions, m.display)
    MapIdByDisplay[m.display] = m.id
end

local function describeSelectedMap()
    local m = State.BossMap ~= "" and MapById[State.BossMap]
    return "Selected Map : " .. (m and m.display or "None")
end

local MapDropdown
MapDropdown = AutoTab:Dropdown({
    Title = "Select Map",
    Flag = "BossMapDropdown",
    Desc = describeSelectedMap(),
    Values = MapOptions,        -- always the full map list
    Value = "",
    Multi = false,
    Callback = function(option)
        local display = normalizeList(option)[1]
        State.BossMap = display and MapIdByDisplay[display] or ""
        dbg("Map", "selected:", display or "None", "(" .. State.BossMap .. ")")
        pcall(function()
            if MapDropdown and MapDropdown.SetDesc then
                MapDropdown:SetDesc(describeSelectedMap())
            end
        end)

        -- Select Enemies follows the selected map
        refreshDropdown()

        -- Auto Farm already running: travel to the newly selected map
        if State.AutoFarm and State.BossMap ~= "" then State.NeedTravel = true end

        if State.BossMap == "ant" then
            WindUI:Notify({ Title = "Select Map", Content = "Ant Invasion: next update.", Duration = 3, Icon = "info" })
        elseif State.BossMap == "champion_city" then
            WindUI:Notify({ Title = "Select Map", Content = "Champion City is the home base: no enemies or boss.", Duration = 3, Icon = "info" })
        end
    end
})

EnemyDropdown = AutoTab:Dropdown({
    Title = "Select Enemies",
    Flag = "TargetEnemiesDropdown",
    Desc = describeEnemies(),
    Values = currentEnemyOptions(),
    Value = {},
    Multi = true,
    AllowNone = true,
    Callback = function(option)
        setEnemySelection(normalizeList(option))
    end
})

startEnemyTracking()

AutoTab:Toggle({
    Title = "Auto Farm",
    Flag = "AutoFarmToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.AutoFarm = state
        dbg("Farm", state and "enabled" or "disabled")
        if state then
            if State.BossMap == "" then
                State.NeedTravel = false
                WindUI:Notify({ Title = "Auto Farm", Content = "Select a map first.", Duration = 3, Icon = "ban" })
            else
                State.NeedTravel = true -- travel to the selected map first
            end
        else
            State.NeedTravel = false
        end
    end
})

AutoTab:Toggle({
    Title = "Auto Collect Drop",
    Flag = "AutoCollectDropToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.AutoCollectDrop = state
        dbg("Collect", state and "enabled" or "disabled")
    end
})

-- Auto Boss Section (uses the Select Map value above)
AutoTab:Section({ Title = "Auto Boss", Box = false, Opened = true })

AutoTab:Toggle({
    Title = "Auto Boss",
    Flag = "AutoBossToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.AutoBoss = state
        resetBoss()
        dbg("Boss", state and "enabled" or "disabled")
        if state then
            startSniffer()
            if State.BossMap == "" then
                WindUI:Notify({ Title = "Auto Boss", Content = "Select a map first.", Duration = 3, Icon = "ban" })
            elseif not BossMapById[State.BossMap] or #BossMapById[State.BossMap].targets == 0 then
                WindUI:Notify({ Title = "Auto Boss", Content = "This map has no boss yet.", Duration = 3, Icon = "info" })
            end
            if State.AutoFarm then
                WindUI:Notify({ Title = "Auto Boss", Content = "Auto Farm is paused while Auto Boss is on.", Duration = 3, Icon = "info" })
            end
        end
    end
})

AutoTab:Toggle({
    Title = "Auto Repeat",
    Desc = "After a boss run, returns to the lobby (no voting).",
    Flag = "AutoRepeatToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.AutoRepeat = state
        dbg("Repeat", state and "enabled" or "disabled")
    end
})


----------------------------------------------------------------
-- Summon tab
----------------------------------------------------------------
local SUMMON_DELAY = 1.5 -- seconds between two pulls (raise it if the server rejects fast pulls)

-- banner id (sent to PullFromBanner) <-> dropdown display name
local BannerOrder = { "alien", "pirate", "ninja", "city", "ant" }
local BannerDisplay = {
    alien  = "Blue Planet",
    pirate = "Pirate Town",
    ninja  = "Land of Ninjas",
    city   = "Cursed City",
    ant    = "Ant",
}
local BannerOptions = {}
local BannerIdByDisplay = {}
for _, id in ipairs(BannerOrder) do
    table.insert(BannerOptions, BannerDisplay[id])
    BannerIdByDisplay[BannerDisplay[id]] = id
end

State.SummonBanner = ""   -- selected banner id (alien / pirate / ninja / city)
State.SummonAmount = 10   -- Custom How Many (1 - 10)
State.AutoSummon = false

local Summon = MainSection:Tab({ Title = "Summon", Icon = "star", Locked = false })

Summon:Section({ Title = "Banner", Box = false, Opened = true })

local BannerDropdown
BannerDropdown = Summon:Dropdown({
    Title = "Select Banner",
    Flag = "SummonBannerDropdown",
    Desc = "Selected: None",
    Values = BannerOptions,
    Value = "",
    Multi = false,
    Callback = function(option)
        local display = normalizeList(option)[1]
        State.SummonBanner = display and BannerIdByDisplay[display] or ""
        pcall(function()
            if BannerDropdown and BannerDropdown.SetDesc then
                BannerDropdown:SetDesc("Selected: " .. (display or "None"))
            end
        end)
    end
})

Summon:Slider({
    Title = "Custom How Many",
    Flag = "SummonAmountSlider",
    Desc = "How many summons per pull.",
    Step = 1,
    Value = { Min = 1, Max = 10, Default = 10 },
    Callback = function(value)
        local n = tonumber(value)
        if n then
            State.SummonAmount = math.clamp(math.floor(n), 1, 10)
        end
    end
})

Summon:Section({ Title = "Auto Summon", Box = false, Opened = true })

Summon:Toggle({
    Title = "Auto Summon",
    Flag = "AutoSummonToggle",
    Desc = "Keeps pulling from the selected banner.",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.AutoSummon = state
        if state and State.SummonBanner == "" then
            WindUI:Notify({
                Title = "Auto Summon",
                Content = "Select a banner first.",
                Duration = 3,
                Icon = "ban",
            })
        end
    end
})

-- ReplicatedStorage.Network.PullFromBanner:InvokeServer(bannerId, amount, nil)
task.spawn(function()
    while State.Running do
        task.wait(0.25)

        if State.AutoSummon and State.SummonBanner ~= "" then
            local remote = waitNetworkRemote("PullFromBanner", 5) -- retries until the remote exists
            if remote then
                local banner, amount = State.SummonBanner, State.SummonAmount
                local ok, err
                if remote:IsA("RemoteFunction") then
                    ok, err = pcall(function() return remote:InvokeServer(banner, amount, nil) end)
                else
                    ok, err = pcall(function() remote:FireServer(banner, amount, nil) end)
                end

                if ok then
                    task.wait(SUMMON_DELAY)
                else
                    warn("[Seoul Hub] PullFromBanner failed: " .. tostring(err))
                    task.wait(3)
                end
            end
        end
    end
end)

----------------------------------------------------------------
-- Player tab
----------------------------------------------------------------
local Player = Window:Tab({ Title = "Player", Icon = "user", Locked = false })

Player:Section({ Title = "Movement", Box = false, Opened = true })

Player:Input({
    Title = "Custom Walk Speed",
    Flag = "CustomWalkSpeed",
    Value = "30",
    Type = "Input",
    Placeholder = "Enter Speed...",
    Callback = function(input)
        local parsed = tonumber(input)
        if parsed then
            State.WalkSpeed = parsed
        end
    end
})

Player:Toggle({
    Title = "Walk Speed",
    Flag = "WalkSpeedToggle",
    Desc = "Applies custom walk speed.",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.SpeedEnabled = state
        if state then
            saveOriginal(getHumanoid())
        else
            restoreOriginal()
        end
    end
})

task.spawn(function()
    while State.Running and task.wait(0.1) do
        if State.SpeedEnabled then
            local hum = getHumanoid()
            if hum then
                saveOriginal(hum) -- also handles respawns while enabled
                if hum.WalkSpeed ~= State.WalkSpeed then
                    hum.WalkSpeed = State.WalkSpeed
                end
            end
        end
    end
end)

Player:Section({ Title = "Ability", Box = false, Opened = true })

Player:Toggle({
    Title = "Infinite Jump",
    Flag = "InfiniteJumpToggle",
    Desc = "Allows you to jump endlessly in mid-air.",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.InfiniteJump = state
    end
})

table.insert(State.Connections, UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end

    if State.InfiniteJump and input.KeyCode == Enum.KeyCode.Space then
        local hum = getHumanoid()
        if hum then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end))

----------------------------------------------------------------
-- Misc tab
----------------------------------------------------------------
local Misc = Window:Tab({ Title = "Misc", Icon = "settings", Locked = false })
Misc:Section({ Title = "Miscellaneous", Box = false, Opened = true })

-- Hide / Show Menu
Misc:Keybind({
    Title = "Hide / Show Menu",
    Value = "K",
    Callback = function(v)
        State.ToggleKey = v
        pcall(function()
            Window:SetToggleKey(Enum.KeyCode[v] or v)
        end)
    end
})

-- Anti AFK (always on)
table.insert(State.Connections, LocalPlayer.Idled:Connect(function()
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
        task.wait(0.1)
        VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    end)
end))

-- Auto Rejoin
Misc:Toggle({
    Title = "Rejoin",
    Flag = "AutoRejoinToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = State.AutoRejoin,
    Callback = function(state)
        State.AutoRejoin = state
    end
})

local function rejoin()
    if not State.Running or State.Rejoining or not State.AutoRejoin then return end
    State.Rejoining = true

    -- re-run the script after the teleport (queued only once)
    queueReload()

    task.wait(2)

    -- try the same server first, then any server
    local ok = pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
    end)
    if not ok then
        pcall(function()
            TeleportService:Teleport(game.PlaceId, LocalPlayer)
        end)
    end

    -- allow another attempt if the teleport did not go through
    task.wait(15)
    State.Rejoining = false
end

local function hasErrorPrompt()
    local ok, result = pcall(function()
        local gui = CoreGui:FindFirstChild("RobloxPromptGui")
        local overlay = gui and gui:FindFirstChild("promptOverlay")
        return overlay ~= nil and overlay:FindFirstChild("ErrorPrompt") ~= nil
    end)
    return ok and result
end

-- Method 1: error prompt appears
task.spawn(function()
    local ok, overlay = pcall(function()
        return CoreGui:WaitForChild("RobloxPromptGui", 10):WaitForChild("promptOverlay", 10)
    end)
    if ok and overlay then
        table.insert(State.Connections, overlay.ChildAdded:Connect(function(child)
            if child.Name == "ErrorPrompt" then
                rejoin()
            end
        end))
    end
end)

-- Method 2: GuiService error message
table.insert(State.Connections, GuiService.ErrorMessageChanged:Connect(function(msg)
    if msg and msg ~= "" then
        rejoin()
    end
end))

-- Method 3: polling backup
task.spawn(function()
    while State.Running and task.wait(1) do
        if State.AutoRejoin and not State.Rejoining and hasErrorPrompt() then
            rejoin()
        end
    end
end)

-- Retry if the teleport itself fails
table.insert(State.Connections, TeleportService.TeleportInitFailed:Connect(function()
    rejoin()
end))

-- Anti Lag
local SavedProps = setmetatable({}, { __mode = "k" }) -- [instance][property] = original
local SavedGlobals = {}

local function setProp(inst, prop, value)
    pcall(function()
        local props = SavedProps[inst]
        if not props then
            props = {}
            SavedProps[inst] = props
        end
        if props[prop] == nil then
            props[prop] = inst[prop]
        end
        inst[prop] = value
    end)
end

local function antiLagInstance(inst)
    if inst:IsA("BasePart") and not inst:IsA("Terrain") then
        setProp(inst, "Material", Enum.Material.Plastic)
        setProp(inst, "Reflectance", 0)
        setProp(inst, "CastShadow", false)
    elseif inst:IsA("Decal") or inst:IsA("Texture") then
        setProp(inst, "Transparency", 1)
    elseif inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam")
        or inst:IsA("Smoke") or inst:IsA("Fire") or inst:IsA("Sparkles") then
        setProp(inst, "Enabled", false)
    elseif inst:IsA("Explosion") then
        setProp(inst, "BlastPressure", 1)
        setProp(inst, "BlastRadius", 1)
    elseif inst:IsA("PostEffect") then -- Blur, Bloom, SunRays, ColorCorrection, DepthOfField
        setProp(inst, "Enabled", false)
    elseif inst:IsA("Atmosphere") then
        setProp(inst, "Density", 0)
    end
end

local function applyGlobals()
    pcall(function()
        SavedGlobals.GlobalShadows = Lighting.GlobalShadows
        SavedGlobals.FogEnd = Lighting.FogEnd
        SavedGlobals.Quality = settings().Rendering.QualityLevel

        Lighting.GlobalShadows = false
        Lighting.FogEnd = 9e9
        settings().Rendering.QualityLevel = Enum.QualityLevel.Level01

        if Terrain then
            SavedGlobals.WaveSize = Terrain.WaterWaveSize
            SavedGlobals.WaveSpeed = Terrain.WaterWaveSpeed
            SavedGlobals.WaterReflectance = Terrain.WaterReflectance
            SavedGlobals.WaterTransparency = Terrain.WaterTransparency

            Terrain.WaterWaveSize = 0
            Terrain.WaterWaveSpeed = 0
            Terrain.WaterReflectance = 0
            Terrain.WaterTransparency = 0
        end
    end)
end

local function restoreGlobals()
    pcall(function()
        if SavedGlobals.GlobalShadows ~= nil then Lighting.GlobalShadows = SavedGlobals.GlobalShadows end
        if SavedGlobals.FogEnd ~= nil then Lighting.FogEnd = SavedGlobals.FogEnd end
        if SavedGlobals.Quality ~= nil then settings().Rendering.QualityLevel = SavedGlobals.Quality end
        if Terrain and SavedGlobals.WaveSize ~= nil then
            Terrain.WaterWaveSize = SavedGlobals.WaveSize
            Terrain.WaterWaveSpeed = SavedGlobals.WaveSpeed
            Terrain.WaterReflectance = SavedGlobals.WaterReflectance
            Terrain.WaterTransparency = SavedGlobals.WaterTransparency
        end
        table.clear(SavedGlobals)
    end)
end

local function restoreAntiLag()
    for inst, props in pairs(SavedProps) do
        for prop, value in pairs(props) do
            pcall(function() inst[prop] = value end)
        end
    end
    table.clear(SavedProps)
    restoreGlobals()
end

local function setAntiLag(on)
    if State.AntiLag == on then return end
    State.AntiLag = on

    if not on then
        restoreAntiLag()
        return
    end

    applyGlobals()

    task.spawn(function()
        local count = 0
        for _, root in ipairs({ workspace, Lighting }) do
            for _, inst in ipairs(root:GetDescendants()) do
                if not State.AntiLag or not State.Running then return end
                antiLagInstance(inst)
                count += 1
                if count % 400 == 0 then task.wait() end -- avoid freezing
            end
        end
    end)
end

-- apply to anything that spawns later
table.insert(State.Connections, workspace.DescendantAdded:Connect(function(inst)
    if State.AntiLag then
        antiLagInstance(inst)
    end
end))

RestoreAllGraphics = function()
    State.AntiLag = false
    restoreAntiLag()
end

Misc:Toggle({
    Title = "Boost FPS",
    Flag = "AntiLagToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        setAntiLag(state)
    end
})

----------------------------------------------------------------
-- Config
----------------------------------------------------------------
Misc:Section({ Title = "Config", Box = false, Opened = true })

local BasePath = "WindUI/Seoul Hub/config/"
local AutoLoadPath = BasePath .. "autoload.txt"

if not isfolder(BasePath) then
    makefolder(BasePath)
end

local function GetConfig()
    local files = {}
    if listfiles then
        for _, file in ipairs(listfiles(BasePath)) do
            local name = file:match("[/\\]([^/\\]+)$") or file
            if name:match("%.json$") then
                table.insert(files, (name:gsub("%.json$", "")))
            end
        end
    end
    return files
end

local ConfigManager = Window.ConfigManager

Misc:Input({
    Title = "Config Name",
    Value = "",
    Type = "Input",
    Placeholder = "Config Name...",
    Callback = function(input)
        State.ConfigName = input
    end
})

local ConfigSelect = Misc:Dropdown({
    Title = "Select Config",
    Values = GetConfig(),
    Value = "",
    Callback = function(option)
        State.SelectedConfig = option
    end
})

local function refreshConfigs()
    pcall(function()
        ConfigSelect:Refresh(GetConfig())
    end)
end

Misc:Button({
    Title = "Save Config",
    Desc = "Save current settings to the inputted name.",
    Locked = false,
    Callback = function()
        local nameToSave = (State.ConfigName ~= "" and State.ConfigName) or State.SelectedConfig
        if nameToSave and nameToSave ~= "" then
            local currentConfig = ConfigManager:CreateConfig(nameToSave)
            currentConfig:Save()
            refreshConfigs()
            WindUI:Notify({ Title = "Config Saved", Content = "Updated: " .. nameToSave, Duration = 3, Icon = "file-check" })
        else
            WindUI:Notify({ Title = "Error", Content = "Please enter or select a config name.", Duration = 3, Icon = "ban" })
        end
    end
})

Misc:Button({
    Title = "Load Config",
    Desc = "Load settings from the selected config.",
    Locked = false,
    Callback = function()
        if not State.SelectedConfig or State.SelectedConfig == "" then
            WindUI:Notify({ Title = "Error", Content = "You must select a config first!", Duration = 3, Icon = "ban" })
            return
        end

        local currentConfig = ConfigManager:CreateConfig(State.SelectedConfig)
        currentConfig:Load()
        WindUI:Notify({ Title = "Loaded", Content = "Config loaded: " .. State.SelectedConfig, Duration = 3, Icon = "file-check" })
    end
})

Misc:Button({
    Title = "Set Auto Load",
    Desc = "Automatically load this config on script startup.",
    Locked = false,
    Callback = function()
        if not State.SelectedConfig or State.SelectedConfig == "" then
            WindUI:Notify({ Title = "Error", Content = "You must select a config first!", Duration = 3, Icon = "ban" })
            return
        end

        if writefile then
            writefile(AutoLoadPath, State.SelectedConfig)
            WindUI:Notify({ Title = "Auto Load Set", Content = "'" .. State.SelectedConfig .. "' will load on startup.", Duration = 3, Icon = "check" })
        end
    end
})

Misc:Button({
    Title = "Delete Config",
    Desc = "Permanently remove the config file.",
    Locked = false,
    Callback = function()
        if not State.SelectedConfig or State.SelectedConfig == "" then
            WindUI:Notify({ Title = "Error", Content = "You must select a config first!", Duration = 3, Icon = "ban" })
            return
        end

        local currentConfig = ConfigManager:CreateConfig(State.SelectedConfig)
        currentConfig:Delete()

        if isfile and isfile(AutoLoadPath) and readfile(AutoLoadPath) == State.SelectedConfig then
            delfile(AutoLoadPath)
        end

        WindUI:Notify({ Title = "Deleted", Content = "Removed configuration file.", Duration = 3, Icon = "trash-2" })

        State.SelectedConfig = ""
        refreshConfigs()
        pcall(function()
            if ConfigSelect.Select then
                ConfigSelect:Select("")
            elseif ConfigSelect.SetValue then
                ConfigSelect:SetValue("")
            end
        end)
    end
})

-- Auto load on startup (runs last, so every element already exists)
task.spawn(function()
    if isfile and isfile(AutoLoadPath) then
        local autoConfigName = readfile(AutoLoadPath)
        if autoConfigName and autoConfigName ~= "" then
            local currentConfig = ConfigManager:CreateConfig(autoConfigName)
            local success = pcall(function() currentConfig:Load() end)

            if success then
                State.SelectedConfig = autoConfigName
                WindUI:Notify({ Title = "Auto-Loaded", Content = "Automatically loaded config: " .. autoConfigName, Duration = 3, Icon = "zap" })
            end
        end
    end
end)
