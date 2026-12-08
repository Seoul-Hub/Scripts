local GameName = "Anime Champions X"
local DISCORD_LINK = "https://discord.gg/ZDb4KUQRwR"

local SCRIPT_URL = "https://raw.githubusercontent.com/Seoul-Hub/Scripts/refs/heads/main/AnimeChampionX.lua"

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
    Title = "v1.0",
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
-- FarmPatch.lua
-- Patched "Enemy database -> Auto Boss UI" block of the Seoul Hub script.
--
-- CHANGES
--  1. Vessel / Veil Vessel 1-3 stay as four separate dropdown entries. They all share the
--     model name "vessel", so the variant is resolved from the folder the model stands in:
--       workspace.Maps.city.Enemies.VeilVessels.veil_vessel_1/2/3  -> Veil Vessel 1/2/3
--       workspace.Maps.city.Enemies (not inside VeilVessels)        -> Vessel
--     Auto Farm only attacks the variants that are checked in Select Enemies.
--  2. Spirit User (spirit_user) rare chest: while Auto Farm is on, Curse City is the selected
--     map and Spirit User is selected, workspace.Maps.city.World1ChestRare is monitored and
--     claimed remotely (OpenChest:FireServer(uuid)).
--  3. No teleport to chests anywhere (World1ChestRare in Auto Farm, World1Chest in Auto Boss).
--     Chests are claimed remotely only.
----------------------------------------------------------------

----------------------------------------------------------------
-- Enemy database
----------------------------------------------------------------
local MAP_DATA = {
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
        { "queen_ant", "Ant Queen" },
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
        end
    end
    updateDesc()
end

local function refreshDropdown()
    local values = currentEnemyOptions()
    pcall(function()
        if EnemyDropdown and EnemyDropdown.Refresh then EnemyDropdown:Refresh(values) end
    end)
    -- keep only selections that exist in the new list
    local valid = {}
    for _, v in ipairs(values) do valid[DisplayToId[v]] = true end
    for id in pairs(State.SelectedIds) do
        if not valid[id] then
            State.SelectedIds[id] = nil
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

-- PATCH 1: Vessel / Veil Vessel 1-3 all use the model name "vessel".
-- The variant comes from the ancestor folder:
--   ...Enemies.VeilVessels.veil_vessel_N.<vessel model>  -> veil_vessel_N
--   ...Enemies.<vessel model>                            -> vessel
local VEIL_FOLDER = "VeilVessels"
local SHARED_VESSEL_NAME = "vessel"
local VESSEL_FAMILY = { vessel = true, veil_vessel_1 = true, veil_vessel_2 = true, veil_vessel_3 = true }

local function resolveVesselVariant(model)
    local insideVeil = false
    local p = model
    while p and p ~= workspace and p ~= game do
        local lname = p.Name:lower()
        if lname ~= SHARED_VESSEL_NAME and lname:find("^veil_vessel_") and EnemyById[lname] then
            return lname -- veil_vessel_1 / 2 / 3
        end
        if p.Name == VEIL_FOLDER then insideVeil = true end
        p = p.Parent
    end
    if insideVeil then return nil end -- inside VeilVessels but unknown N: never plain Vessel
    return SHARED_VESSEL_NAME
end

-- re-checks the hierarchy at use time (models can be moved after they were registered)
local function liveEnemyId(model, id)
    if VESSEL_FAMILY[id] then return resolveVesselVariant(model) end
    return id
end

local function resolveEnemyId(model)
    local id = idFromName(model.Name:lower())
    if id then
        if id == SHARED_VESSEL_NAME then
            return resolveVesselVariant(model)
        end
        return id
    end
    local attrs = model:GetAttributes()
    if next(attrs) then
        for _, a in ipairs(ID_ATTRS) do
            local v = attrs[a]
            if type(v) == "string" and EnemyById[v:lower()] then
                local lv = v:lower()
                if lv == SHARED_VESSEL_NAME then return resolveVesselVariant(model) end
                return lv
            end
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

    if m ~= State.CurrentMap and MapCounts[m] > (MapCounts[State.CurrentMap] or 0) then
        setMap(m, "enemy detection")
    end
end

local function unregister(inst)
    local id = Enemies[inst]
    if not id then return end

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
        setMap(cached, "cache")
    end

    task.spawn(function()
        for _, name in ipairs(PRIORITY_CONTAINERS) do
            local c = workspace:FindFirstChild(name)
            if c then
                for _, inst in ipairs(c:GetDescendants()) do tryRegister(inst) end
            end
        end

        for _, child in ipairs(workspace:GetChildren()) do
            tryRegister(child)
            for _, inst in ipairs(child:GetChildren()) do tryRegister(inst) end
        end

        local t0 = os.clock()
        for _, inst in ipairs(workspace:GetDescendants()) do
            tryRegister(inst)
            if os.clock() - t0 > 0.004 then
                task.wait()
                t0 = os.clock()
                if not State.Running then return end
            end
        end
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
if not Mods.Ready then
    task.spawn(function()
        while State.Running and not Mods.Ready do
            loadMods(5)
            if not Mods.Ready then task.wait(2) end
        end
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
        return false
    end

    if remote:IsA("RemoteFunction") then
        task.spawn(function() pcall(function() remote:InvokeServer(id) end) end)
    else
        remote:FireServer(id)
    end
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
    local ok = engageGroupWithRetry(group, ENGAGE_RETRY_TIME)
    return ok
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
end)

-- Farm state log: prints ONLY when the state changes to a new one (never on repeated loop ticks).
-- Allowed states:
--   Idle - no enemies selected
--   Traveling to map
--   Finding target: no valid pack is available.
--   Teleporting to target
--   Attacking
--   Target defeated
--   Collecting drops
--   Engage failed, finding next target
--   Kill timeout, finding next target
local FarmStateName
local function setFarmState(name)
    if FarmStateName == name then return end
    FarmStateName = name
    print("[Seoul Hub] " .. name)
end

-- Valid packs for Auto Farm, nearest first:
--   keep  : at least one member is a selected enemy (variant-aware: Vessel / Veil Vessel 1-3 are separate ids)
--   skip  : any member is a Strong Enemy that is NOT selected (the whole army is skipped)
local function buildFarmPacks(fromPos)
    local now = tick()
    cleanPackBlacklist(now)

    local items = {}
    for model, regId in pairs(Enemies) do
        local id = liveEnemyId(model, regId)
        local exp = State.Blacklist[model]
        if id and isAlive(model) and not (exp and now < exp) then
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
                -- an unselected Strong Enemy inside the pack skips the whole army
                if not strongName then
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
end

local function removeDrop(inst)
    if not Drops[inst] then return end
    Drops[inst] = nil
    DropCount -= 1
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
                    current = nil
                end

                if not current then
                    local drop = nearestDrop(hrp.Position)
                    if drop then
                        current, currentAt, lastTp = drop, tick(), 0
                        setFarmState("Collecting drops")
                    end
                end

                if current then
                    if tick() - currentAt > DROP_STUCK then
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
    setFarmState("Collecting drops")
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
        setFarmState("Idle - no enemies selected")
        task.wait(0.15)
        return
    end

    local packs = buildFarmPacks(hrp.Position)
    if #packs == 0 then
        setFarmState("Finding target: no valid pack is available.")
        task.wait(0.15)
        return
    end

    local group = packs[1]
    State.FarmBusy = true -- pauses the drop collector while we teleport / fight

    -- ONE teleport for the whole pack (onto its nearest member, no offset)
    setFarmState("Teleporting to target")
    teleportToPack(hrp, group)
    task.wait(TELEPORT_SLEEP)
    if not anyAlive(group.members) then return end

    -- ONE engage for the whole pack
    setFarmState("Attacking")
    if not engagePackGroup(group) then
        setFarmState("Engage failed, finding next target")
        blacklistPack(group, 10)
        return
    end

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
            engageGroup(group)
        end
        task.wait()
    end
    if not (State.Running and State.AutoFarm) then return end

    if not packDone() then
        setFarmState("Kill timeout, finding next target")
        blacklistPack(group, 10)
        return
    end

    -- pack cleared: never re-pick its corpses while they are still in workspace
    blacklistPack(group, 3)
    setFarmState("Target defeated")

    State.FarmBusy = false
    if State.AutoCollectDrop then waitForDropsCleared() end
end

-- Step 1 of Auto Farm: travel to the selected map, then wait for the map and entities to load
local OVERWORLD_PLACE = 78266264678775
local TRAVEL_LOAD_WAIT = 2

local function travelToSelectedMap()
    local id = State.BossMap
    State.NeedTravel = false
    if id == "" or not MapById[id] then return end
    if game.PlaceId ~= OVERWORLD_PLACE then return end

    State.FarmBusy = true -- pause the drop collector while we travel
    setFarmState("Traveling to map")
    local remote = waitNetworkRemote("Overworld_Travel", 5)
    if not remote then
        State.FarmBusy = false
        return
    end

    pcall(function()
        if remote:IsA("RemoteFunction") then
            return remote:InvokeServer(id)
        end
        remote:FireServer(id)
    end)
    task.wait(TRAVEL_LOAD_WAIT)
    State.FarmBusy = false
end

task.spawn(function()
    while State.Running do
        task.wait()
        if State.AutoFarm and not State.AutoBoss and not State.AutoRaid then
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

-- kind -> priority:  tool = 1 (enemy tools), enemy = 2 (regular map enemies), boss2 = 3,
--                    egg = 4 (ant_egg, attacked before the main boss), boss = 5 (main boss)
-- kind "ignore" is never registered and never targeted (ant_egg_sac)
local BOSS_PRIORITY = { tool = 1, boss2 = 3, egg = 4, boss = 5 }
local REGULAR_ENEMY_PRIORITY = 2

-- models that must never be targeted or counted (excluded from every scan)
local BossIgnoreNames = { ant_egg_sac = true }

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
    { id = "ant", display = "Ant Invasion", targets = {
        { "king_ant", "Ant King", "boss" },
        { "ant_egg", "Ant Egg", "egg" },
        { "ant_egg_awakened", "Ant Egg Awakened", "egg" },
        { "ant_egg_sac", "Ant Egg", "ignore" },
    } },
}

local BossMapById, BossInfo = {}, {}     -- BossInfo[modelName] = { map, name, display, kind, prio }
for _, m in ipairs(BOSS_MAPS) do
    BossMapById[m.id] = m
    for _, t in ipairs(m.targets) do
        if t[3] == "ignore" then
            BossIgnoreNames[t[1]] = true
        else
            BossInfo[t[1]] = { map = m.id, name = t[1], display = t[2], kind = t[3], prio = BOSS_PRIORITY[t[3]] }
        end
    end
end

State.BossMap = ""            -- selected map id (alien / pirate / ninja / city / ant)
State.BossComplete = false

local GATE_COOLDOWN = 12      -- seconds between ChallengeBoss calls
local BOSS_REENGAGE = 1     -- re-send the attack order every N seconds on the current target
local BOSS_TIMEOUT = 900      -- give up on the whole fight after this many seconds
local INTRO_FALLBACK = 1     -- wait this long for the boss spawn intro, then go to the boss anyway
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
end

local function unregisterBossModel(inst)
    local info = BossModels[inst]
    if not info then return end
    BossModels[inst] = nil
    State.Blacklist[inst] = nil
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
    local sel = (State.AutoRaid and State.RaidMapId ~= "") and State.RaidMapId or State.BossMap  -- was: local sel = State.BossMap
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
        if BossIgnoreNames[model.Name] then return end -- ant_egg_sac: never a target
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
    if o == "victory" then
        Boss.victory = true
    elseif o:find("defeat") or o:find("lose") or o:find("fail") then
        Boss.defeat = true
    end
end)

-- ResourcesGet_Show: the reward popup (after OpenChest) -> wait POPUP_DELAY, then tap to dismiss
connectNetworkEvent("ResourcesGet_Show", function()
    if not State.AutoBoss then return end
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
end)

----------------------------------------------------------------
-- Chest id (UUID) discovery + OpenChest
----------------------------------------------------------------
local UUID_PATTERN = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"
local function isUuid(s)
    return type(s) == "string" and s:match(UUID_PATTERN) ~= nil
end

local SeenIds = {}          -- UUIDs the server sent us through RemoteEvents while Auto Boss / Auto Farm is on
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
                -- PATCH 2: Auto Farm also needs the sniffer (Spirit User rare chest UUID)
                if not (State.Running and (State.AutoBoss or State.AutoRaid or State.AutoFarm)) then return end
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

-- Remote claim: OpenChest:FireServer(uuid). NEVER teleports to the chest.
local function openChest(chest, attempt)
    local remote = getNetworkRemote("OpenChest")
    if not remote then
        return false
    end

    local cands = chestCandidates(chest)
    if #cands == 0 then
        return chest and firePrompts(chest) or false
    end

    local pick = cands[((attempt - 1) % #cands) + 1]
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
-- PATCH 2: Spirit User rare chest (Auto Farm, Curse City)
-- Watches workspace.Maps.city.World1ChestRare while Auto Farm is on, Curse City is the selected
-- map and Spirit User (spirit_user) is selected. The chest is claimed remotely with
-- OpenChest:FireServer(uuid): the player is NOT teleported to it.
----------------------------------------------------------------
local RARE_CHEST_NAME = "World1ChestRare"
local RARE_CLAIM_TIMEOUT = 15   -- seconds to find a UUID and get the reward popup
local RARE_RETRY_DELAY = 5      -- seconds before trying the same chest again after a failed claim
local RARE_MAX_ATTEMPTS = 8     -- max OpenChest calls per claim round

local RareClaimed = setmetatable({}, { __mode = "k" })
local RareRewardAt = 0

connectNetworkEvent("ResourcesGet_Show", function()
    RareRewardAt = tick()
end)

-- workspace.Maps.city.World1ChestRare (falls back to a recursive search under Maps.city)
local function findRareChest()
    local maps = workspace:FindFirstChild("Maps")
    local city = maps and maps:FindFirstChild("city")
    if not city then return nil end
    return city:FindFirstChild(RARE_CHEST_NAME) or city:FindFirstChild(RARE_CHEST_NAME, true)
end

local function rareChestActive()
    return State.AutoFarm
        and not State.AutoBoss
        and not State.AutoRaid
        and State.BossMap == "city"
        and State.SelectedIds.spirit_user == true
end

local function claimRareChest(chest)
    local deadline = tick() + RARE_CLAIM_TIMEOUT
    local attempt = 0

    while State.Running and rareChestActive() and chest.Parent and tick() < deadline and attempt < RARE_MAX_ATTEMPTS do
        local cands = chestCandidates(chest)
        if #cands > 0 then
            attempt += 1
            local before = RareRewardAt
            openChest(chest, attempt) -- remote only, no teleport

            local t0 = tick()
            while tick() - t0 < 2 and RareRewardAt == before and chest.Parent and State.Running do
                task.wait(0.1)
            end

            if RareRewardAt ~= before then
                -- reward popup is up: wait, then tap to dismiss
                task.wait(POPUP_DELAY)
                clickAnywhere()
                return true
            end
            if not chest.Parent then return true end -- chest vanished = claimed
        else
            task.wait(0.5) -- UUID not discovered yet (attributes / events / ecs)
        end
    end
    return not chest.Parent
end

task.spawn(function()
    local retryAt = 0
    while State.Running do
        task.wait(0.5)
        if rareChestActive() and tick() >= retryAt then
            local chest = findRareChest()
            if chest and not RareClaimed[chest] then
                local ok, res = pcall(claimRareChest, chest)
                if ok and res then
                    RareClaimed[chest] = true
                else
                    retryAt = tick() + RARE_RETRY_DELAY
                    if not ok then warn("[Seoul Hub] Rare chest error: " .. tostring(res)) end
                end
            end
        end
    end
end)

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
            Boss.enterAt = 0
            return
        end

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
            -- a. travel to the selected map, wait 1.5 s
            local travel = waitNetworkRemote("Overworld_Travel", 5)
            if not travel then
                Boss.enterAt = tick() - GATE_COOLDOWN + 3
                return
            end
            pcall(function()
                if travel:IsA("RemoteFunction") then
                    return travel:InvokeServer(mapId)
                end
                travel:FireServer(mapId)
            end)
            task.wait(1.5)

            -- b. retry ChallengeBoss to enter the boss gate
            ok, res, info = callGate()
        end

        if ok then
            if res == false then
                -- still refused (e.g. world not ready yet): retry in ~3s
                Boss.enterAt = tick() - GATE_COOLDOWN + 3
            end
        else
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
            if not m or #m.targets == 0 then return end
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
            Boss.stage = "chest"
            Boss.chestStart = now
            State.FarmBusy = false
            return
        end
        if Boss.defeat then finishBoss(true) return end
        if now - Boss.start > BOSS_TIMEOUT then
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
        teleportToPack(hrp, t)
        task.wait(TELEPORT_SLEEP)
        if not anyAlive(t.members) then return end

        if engageGroupWithRetry(t, ENGAGE_RETRY_TIME) then
            Boss.hadTarget = true
            t.lastAttack = tick()
            Boss.target = t
        else
            blacklistPack(t, 10)
        end
        return
    end

    ------------------------------------------------ chest
    if Boss.stage == "chest" then
        local chest = findChest()
        if not chest then
            if now - Boss.chestStart >= CHEST_GRACE and #chestCandidates(nil) > 0 then
                Boss.chest = nil
                Boss.stage = "opening"
                Boss.openAt, Boss.openTries = 0, 0
                return
            end
            if now - Boss.chestStart > CHEST_WAIT then
                finishBoss(true)
            end
            return
        end

        -- PATCH 3: no teleport to the chest, it is claimed remotely (OpenChest:FireServer(uuid))
        Boss.chest = chest
        Boss.stage = "opening"
        Boss.openAt, Boss.openTries = 0, 0
        return
    end

    ------------------------------------------------ opening (OpenChest -> reward popup -> tap -> MatchResults_Open)
    if Boss.stage == "opening" then
        if State.BossComplete then finishBoss(false) return end

        if Boss.rewardShown then
            -- wait POPUP_DELAY after ResourcesGet_Show, then tap to dismiss
            if now - Boss.rewardAt >= POPUP_DELAY and now - Boss.lastClick >= CLICK_INTERVAL then
                Boss.lastClick = now
                Boss.clicks += 1
                clickAnywhere()
            end
            if Boss.clicks >= CLICK_MAX then finishBoss(false) end
            return
        end

        if now - Boss.openAt < OPEN_RETRY then return end
        if Boss.openTries >= OPEN_MAX_TRIES then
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
    while State.Running do
        task.wait(0.1)
        if State.AutoBoss and not State.AutoRaid then
            local ok, err = pcall(bossStep)
            if not ok then warn("[Seoul Hub] AutoBoss error: " .. tostring(err)) end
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
        pcall(function()
            if MapDropdown and MapDropdown.SetDesc then
                MapDropdown:SetDesc(describeSelectedMap())
            end
        end)

        -- Select Enemies follows the selected map
        refreshDropdown()

        -- Auto Farm already running: travel to the newly selected map
        if State.AutoFarm and State.BossMap ~= "" then State.NeedTravel = true end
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
        FarmStateName = nil -- so the first state after enabling is printed again
        if state then
            startSniffer() -- chest UUID discovery (Spirit User rare chest)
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
    Flag = "AutoRepeatToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.AutoRepeat = state
    end
})

----------------------------------------------------------------
-- Raid tab
----------------------------------------------------------------
do
    ------------------------------------------------------------
    -- Data
    ------------------------------------------------------------
    -- raid id -> display name, and the MAP_DATA / BOSS_MAPS id whose enemies & tools it uses
    local RAID_DATA = {
        { id = "marines",    display = "Marines",    mapId = "pirate" }, -- marine_phone, marine_lieutenant
        { id = "fire_clan",  display = "Fire Clan",  mapId = "ninja"  }, -- fire/lightning/nature/water coffins
        { id = "curse_city", display = "Curse City", mapId = "city"   },
        { id = "ant_hive",   display = "Ant Hive",   mapId = "ant"    }, -- ant_egg (ant_egg_sac stays ignored)
    }
    local RaidById, RaidIdByDisplay, RaidOptions = {}, {}, {}
    for _, r in ipairs(RAID_DATA) do
        RaidById[r.id] = r
        RaidIdByDisplay[r.display] = r.id
        table.insert(RaidOptions, r.display)
    end

    local CARD_PRIORITY_12 = {
        "overload", "killer_instinct", "elemental_fury", "quickcast", "finisher", "hold_the_line",
        "behind_the_shield", "double_dose", "second_wind", "triage", "mend", "no_respite", "grievous_wounds",
    }
    local CARD_PRIORITY_3 = { "giant_slayer", "showdown" }
    local SUPPORTED_CARDS = {}
    for _, id in ipairs({
        "giant_slayer", "showdown", "overload", "killer_instinct", "elemental_fury", "quickcast", "finisher",
        "hold_the_line", "behind_the_shield", "double_dose", "second_wind", "triage", "mend", "no_respite",
        "grievous_wounds",
    }) do SUPPORTED_CARDS[id] = true end

    State.RaidId = ""
    State.RaidMapId = ""        -- MAP_DATA id of the selected raid (used by mapAllowed)
    State.RaidTier = 1
    State.AutoRaid = false
    State.AutoRetry = false
    State.AutoNextTier = false
    State.ClaimRareChest = false
    State.RaidCompleted = false

    local R = {}                -- runtime state of Auto Solo Raid
    local function resetRun()
        R.stage = nil
        R.target = nil
        R.hadTarget = false
        R.noTargetAt = nil
        R.victory = false
        R.voted = false
        R.voteAt = 0
        R.lastReady = 0
        R.lastLobby = 0
        R.lastVote = 0
        R.votes = 0
        R.gone = nil
        R.rewardAt = R.rewardAt or 0
        R.tpKey, R.tpAt = nil, 0
        R.claiming = false
        State.RaidCompleted = false
    end
    resetRun()

    ------------------------------------------------------------
    -- Helpers
    ------------------------------------------------------------
    local function describeRaid()
        local r = RaidById[State.RaidId]
        return "Selected Raid Map: " .. (r and r.display or "None")
    end

    local function describeTier()
        return "Selected Tier: " .. tostring(State.RaidTier)
    end

    local function getPlayerGui()
        return LocalPlayer:FindFirstChildOfClass("PlayerGui")
    end

    local function findPath(root, ...)
        local cur = root
        for _, name in ipairs({ ... }) do
            if not cur then return nil end
            cur = cur:FindFirstChild(name)
        end
        return cur
    end

    -- true when the object and all its parents are visible / enabled
    local function isShown(obj)
        local p = obj
        while p and p:IsA("Instance") do
            if p:IsA("GuiObject") and not p.Visible then return false end
            if p:IsA("LayerCollector") then return p.Enabled end
            p = p.Parent
        end
        return true
    end

    local function getPrimaryMap()
        local maps = workspace:FindFirstChild("Maps")
        return maps and maps:FindFirstChild("primary")
    end

    local function fireNetwork(name, ...)
        local remote = waitNetworkRemote(name, 5)
        if not remote then
            warn("[Seoul Hub] Remote not found: " .. name)
            return false
        end
        local args = table.pack(...)
        if remote:IsA("RemoteFunction") then
            task.spawn(function() pcall(function() remote:InvokeServer(table.unpack(args, 1, args.n)) end) end)
        else
            remote:FireServer(table.unpack(args, 1, args.n))
        end
        return true
    end

    ------------------------------------------------------------
    -- Lobby
    ------------------------------------------------------------
    local function createLobby()
        if State.RaidId == "" then
            WindUI:Notify({ Title = "Raid", Content = "Select a raid first.", Duration = 3, Icon = "ban" })
            return false
        end
        -- Lobby_SetChosenChallenge:FireServer(raidId, tier)
        return fireNetwork("Lobby_SetChosenChallenge", State.RaidId, State.RaidTier)
    end

    local function enterRaid()
        queueReload() -- the hub reloads itself in the raid place after the teleport
        -- Lobby_SetReady:FireServer(true, 1)
        return fireNetwork("Lobby_SetReady", true, 1)
    end

    ------------------------------------------------------------
    -- Stage tracking
    -- PlayerGui.HUD.StageGameplayHUD.Content.Header.StageLabel = "Raid - Stage 1" / "Raid - Boss"
    ------------------------------------------------------------
    local function getStage()
        local pg = getPlayerGui()
        local lbl = findPath(pg, "HUD", "StageGameplayHUD", "Content", "Header", "StageLabel")
        if not (lbl and lbl:IsA("TextLabel")) then return nil end
        local l = lbl.Text:lower()
        if l:find("boss", 1, true) then return "boss" end
        local n = l:match("stage%s*(%d+)")
        return n and tonumber(n) or nil
    end

    ------------------------------------------------------------
    -- Intermission vote cards
    -- PlayerGui.RaidIntermission.RaidIntermission.Vote.Overlay.Cards.<CARD_ID>
    --   .Deal.Fade.ClipFrame.Content.Press.Button.Face.Voters (Frame)
    ------------------------------------------------------------
    local function getCardsFolder()
        return findPath(getPlayerGui(), "RaidIntermission", "RaidIntermission", "Vote", "Overlay", "Cards")
    end

    -- returns active, availableById
    local function readIntermission()
        local cards = getCardsFolder()
        if not cards or not isShown(cards) then return false, {} end
        local available, anyVoters = {}, false
        for _, card in ipairs(cards:GetChildren()) do
            if card:IsA("GuiObject") and SUPPORTED_CARDS[card.Name] then
                available[card.Name] = true
                local voters = findPath(card, "Deal", "Fade", "ClipFrame", "Content", "Press", "Button", "Face", "Voters")
                if voters and voters:IsA("GuiObject") and voters.Visible then anyVoters = true end
            end
        end
        -- the vote overlay is open when its cards are shown (or a Voters frame turned visible)
        return next(available) ~= nil or anyVoters, available
    end

    local function pickCard(available, stage)
        local lists = {}
        if stage == 3 then table.insert(lists, CARD_PRIORITY_3) end
        table.insert(lists, CARD_PRIORITY_12)
        for _, list in ipairs(lists) do
            for _, id in ipairs(list) do
                if available[id] then return id end
            end
        end
        return next(available) -- nothing in the priority lists: take any supported card
    end

    -- PlayerGui.RaidIntermission.RaidIntermission.NextStage.Action.Ready.Button.ContentFrame.Label
    -- shows "Next Stage" once the card vote is done and the stage can be advanced
    local function nextStageReady()
        local lbl = findPath(getPlayerGui(), "RaidIntermission", "RaidIntermission", "NextStage", "Action", "Ready", "Button", "ContentFrame", "Label")
        return lbl ~= nil
            and lbl:IsA("TextLabel")
            and isShown(lbl)
            and lbl.Text:lower():find("next stage", 1, true) ~= nil
    end

    ------------------------------------------------------------
    -- Raid keys
    ------------------------------------------------------------
    ------------------------------------------------------------
    -- Combat (Auto Farm stages 1-3 and Auto Boss stage share the pack engine)
    -- Priority: Enemy Tools > Regular Enemies > Boss 2 > Egg > Main Boss (pickBossPack),
    -- filtered to the selected raid's map through mapAllowed (State.RaidMapId).
    ------------------------------------------------------------
    local TELEPORT_SKIP_DIST = 12   -- already this close to the army: no teleport
    local TELEPORT_SAME_TIME = 5    -- do not teleport to the same army again within this many seconds

    -- Army = every member entity that shares one pack (Packs.packOf), 1-4 enemies.
    -- groupPacks() runs ONE pass over Mods.Query (entity -> model), resolves each entity's pack with
    -- Mods.Packs.packOf(entity) and groups the members of the same pack into a single army.
    -- Armies are sorted by priority (Tools > Enemies > Boss 2 > Egg > Boss), then by distance to the player.
    local function pickArmy(fromPos)
        local now = tick()
        cleanPackBlacklist(now)

        local items, seen = {}, {}
        local function add(model, prio, name)
            if seen[model] or BossIgnoreNames[model.Name] or not isAlive(model) then return end
            local exp = State.Blacklist[model]
            if exp and now < exp then return end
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

        local armies = {}
        for _, g in ipairs(groupPacks(items, fromPos)) do
            if not packBlocked(g.key, now) then
                g.prio = math.huge
                for _, m in ipairs(g.members) do
                    if m.prio < g.prio then g.prio = m.prio end
                end
                table.insert(armies, g)
            end
        end
        table.sort(armies, function(a, b)
            if a.prio ~= b.prio then return a.prio < b.prio end
            return a.dist < b.dist
        end)
        return armies[1]
    end

    -- ONE teleport + ONE EngagePack (pack server id) per army, then straight on to the next army
    -- the moment it is done: every kill event arrived, nobody alive, or a kill was seen and no further
    -- kill follows within KILL_GRACE. No sleeps after a kill unless Auto Collect Drop is on.
    local function combat(hrp)
        local t = pickArmy(hrp.Position)
        if not t then
            R.target = nil
            State.FarmBusy = false
            return false
        end

        State.FarmBusy = true

        -- ONE teleport per army: skip it when we are already standing on the army, or when this same
        -- army was teleported to a moment ago (e.g. re-picked after the kill-grace / blacklist expired)
        local nearArmy = (hrp.Position - t.nearest.pos).Magnitude <= TELEPORT_SKIP_DIST
        local sameArmy = R.tpKey == t.key and tick() - R.tpAt < TELEPORT_SAME_TIME
        if not (nearArmy or sameArmy) then
            teleportToPack(hrp, t)
            R.tpKey, R.tpAt = t.key, tick()
            task.wait(TELEPORT_SLEEP)
        end
        if not anyAlive(t.members) then return true end

        if not engageGroupWithRetry(t, ENGAGE_RETRY_TIME) then
            blacklistPack(t, 10)
            return true
        end
        R.hadTarget = true
        R.target = t

        local killsAtStart, total = State.KillCount, #t.members
        local function done()
            local kills = State.KillCount - killsAtStart
            if kills >= total or not anyAlive(t.members) then return true end
            return kills >= 1 and tick() - State.KillAt >= KILL_GRACE
        end

        local deadline = tick() + KILL_TIMEOUT
        local lastAttack, lastCheck = tick(), tick()
        while State.Running and State.AutoRaid and tick() < deadline and not done() do
            local n = tick()
            if n - lastAttack >= BOSS_REENGAGE then
                lastAttack = n
                engageGroup(t)
            end
            if n - lastCheck >= 0.3 then
                lastCheck = n
                if R.victory or nextStageReady() or readIntermission() then break end
                local h = getRoot()
                local better = h and pickArmy(h.Position)
                if better and better.prio < t.prio then break end -- a higher-priority army appeared
            end
            task.wait()
        end

        R.target = nil
        if done() then
            blacklistPack(t, 3) -- never re-pick its corpses
        elseif tick() >= deadline then
            blacklistPack(t, 10)
        end

        -- drops: only wait when Auto Collect Drop is on
        if State.AutoCollectDrop and State.Running and State.AutoRaid then
            State.FarmBusy = false
            local limit = tick() + 6
            while State.Running and State.AutoRaid and tick() < limit and activeDropCount() > 0 do
                task.wait()
            end
        end
        return true
    end

    ------------------------------------------------------------
    -- Chests
    ------------------------------------------------------------
    connectNetworkEvent("ResourcesGet_Show", function()
        if State.AutoRaid then R.rewardAt = tick() end
    end)

    connectNetworkEvent("MatchResults_OutcomeBanner", function(outcome)
        if not State.AutoRaid then return end
        if tostring(outcome):lower() == "victory" then R.victory = true end
    end)

    local function findNamedChest(name)
        local primary = getPrimaryMap()
        return primary and primary:FindFirstChild(name, true)
    end

    local function waitForChest(name, timeout)
        local deadline = tick() + timeout
        while State.Running and State.AutoRaid and tick() < deadline do
            local chest = findNamedChest(name)
            if chest then return chest end
            task.wait(0.25)
        end
        return nil
    end

    -- OpenChest by UUID (resolved by openChest -> chestCandidates), confirmed by the reward popup
    local function claimChest(chest)
        -- no teleport: wait until the chest's UUID is detected, then claim it remotely
        -- (OpenChest:FireServer(uuid), sent by openChest)
        local detectUntil = tick() + 5
        while State.Running and State.AutoRaid and tick() < detectUntil and #chestCandidates(chest) == 0 do
            task.wait(0.2)
        end

        for attempt = 1, 3 do
            if not (State.Running and State.AutoRaid) then return false end
            local before = R.rewardAt
            openChest(chest, attempt)

            local t0 = tick()
            while tick() - t0 < 3 and R.rewardAt == before and State.Running and State.AutoRaid do
                task.wait(0.1)
            end
            if R.rewardAt ~= before then
                -- reward popup is up: wait POPUP_DELAY, then tap to dismiss (same as Auto Boss)
                task.wait(POPUP_DELAY)
                local taps = 0
                repeat
                    clickAnywhere()
                    taps += 1
                    task.wait(CLICK_INTERVAL)
                -- keep tapping while a "tap / click / continue" element is still on screen
                until taps >= math.max(CLICK_MAX, 1) and (findTapElement() == nil or taps >= 5)
                    or not (State.Running and State.AutoRaid)
                return true
            end
        end
        return false
    end

    local function claimRewards()
        R.claiming = true
        State.FarmBusy = true

        -- Standard chest first
        local std = waitForChest("World1Chest", 10)
        if std then claimChest(std) end

        -- Rare chest only when the "Claim Rare Chest" toggle is on
        if State.ClaimRareChest then
            local rare = waitForChest("World1ChestRare", 4)
            if rare then claimChest(rare) end
        end

        State.FarmBusy = false
        R.claiming = false
        R.target = nil
        R.votes = 0
        R.lastVote = 0
        State.RaidCompleted = true -- Auto Retry / Auto Next Tier take over from here
    end

    ------------------------------------------------------------
    -- Retry / Next tier vote
    ------------------------------------------------------------
    local function handleVote(now, primary)
        if not (State.AutoRetry or State.AutoNextTier) then return end

        if State.AutoNextTier then
            fireNetwork("MatchResults_SetVote", "next", 2)
        else
            fireNetwork("MatchResults_SetVote", "retry", 1)
        end

        -- vote sent: reset the whole raid state so the next run starts clean
        -- (stage, target, victory flag, card vote, chest state, RaidCompleted = false)
        resetRun()
        State.FarmBusy = false
        R.lastLobby = now -- grace period: do not create a lobby while the game reloads the raid
    end

    ------------------------------------------------------------
    -- Auto Solo Raid loop
    ------------------------------------------------------------
    local function raidStep()
        local now = tick()
        local primary = getPrimaryMap()

        -- 0. match finished: vote retry / next tier
        if State.RaidCompleted then
            handleVote(now, primary)
            return
        end
        if R.claiming then return end

        -- 1. lobby & map check
        if not primary then
            R.stage, R.target, R.hadTarget, R.victory, R.voted = nil, nil, false, false, false
            State.FarmBusy = false
            if now - R.lastLobby >= 10 then
                R.lastLobby = now
                if createLobby() then
                    task.wait(1)
                    enterRaid()
                end
            end
            return
        end

        -- 2. track the current stage
        local stage = getStage()
        if stage ~= nil then
            if stage ~= R.stage then R.target, R.hadTarget, R.noTargetAt = nil, false, nil end
            R.stage = stage
        end
        stage = R.stage

        -- 3. intermission: pause farming, vote a card, advance
        local active, available = readIntermission()
        local nextReady = nextStageReady()
        if active or nextReady then
            State.FarmBusy = true -- farming stays paused for the whole intermission
            if active and not R.voted then
                -- 1. vote a card
                local card = pickCard(available, stage)
                if card then
                    R.voted = true
                    R.voteAt = now
                    fireNetwork("Raid_VoteCard", card)
                end
            elseif nextReady and now - R.lastReady >= 2 then
                -- 2. the "Next Stage" button is visible: advance
                R.lastReady = now
                fireNetwork("Raid_ReadyNextStage")
            end
            return
        end
        R.voted = false

        local hrp = getRoot()
        if not hrp then return end

        -- 4. boss stage: fight, then claim chests when it is over
        if stage == "boss" then
            if R.victory then
                claimRewards()
                return
            end
            local fighting = combat(hrp)
            if fighting then
                R.noTargetAt = nil
            elseif R.hadTarget then
                R.noTargetAt = R.noTargetAt or now
                if now - R.noTargetAt >= 8 then -- nothing left and no banner: go for the chests anyway
                    claimRewards()
                end
            end
            return fighting
        end

        -- 5. stages 1-3: auto farm
        R.victory = false
        return combat(hrp)
    end

    task.spawn(function()
        while State.Running do
            local busy = false
            if State.AutoRaid and not State.AutoBoss then
                local ok, res = pcall(raidStep)
                busy = ok and res == true -- just fought an army: go straight to the next one
                local err = res
                if not ok then
                    State.FarmBusy = false
                    R.claiming = false
                    warn("[Seoul Hub] AutoRaid error: " .. tostring(err))
                    task.wait(1)
                end
            end
            task.wait(busy and 0 or 0.2)
        end
    end)

    ------------------------------------------------------------
    -- UI
    ------------------------------------------------------------
    local RaidTab = MainSection:Tab({ Title = "Raid", Icon = "swords", Locked = false })
    RaidTab:Section({ Title = "Raid", Box = false, Opened = true })

    local RaidDropdown
    RaidDropdown = RaidTab:Dropdown({
        Title = "Select Raid",
        Flag = "TargetRaidDropdown",
        Desc = describeRaid(),
        Values = RaidOptions, -- always the full list
        Value = "",
        Multi = false,
        Callback = function(option)
            local display = normalizeList(option)[1]
            State.RaidId = display and RaidIdByDisplay[display] or ""
            local r = RaidById[State.RaidId]
            State.RaidMapId = r and r.mapId or ""
            pcall(function()
                if RaidDropdown and RaidDropdown.SetDesc then
                    RaidDropdown:SetDesc(describeRaid())
                end
            end)
        end
    })

    local TierSlider
    TierSlider = RaidTab:Slider({
        Title = "Custom Tier",
        Flag = "RaidTierSlider",
        Desc = describeTier(),
        Step = 1,
        Value = { Min = 1, Max = 10, Default = 1 },
        Callback = function(value)
            local n = tonumber(value)
            if n then
                State.RaidTier = math.clamp(math.floor(n), 1, 10)
                pcall(function()
                    if TierSlider and TierSlider.SetDesc then TierSlider:SetDesc(describeTier()) end
                end)
            end
        end
    })

    RaidTab:Section({ Title = "Auto Raid", Box = false, Opened = true })

    RaidTab:Button({
        Title = "Create Lobby",
        Flag = "CreateLobbyButton",
        Locked = false,
        Callback = function()
            createLobby()
        end
    })

    local RetryToggle, NextToggle

    RaidTab:Toggle({
        Title = "Auto Solo Raid",
        Flag = "AutoSoloRaidToggle",
        Icon = "circle-check-big",
        Type = "Checkbox",
        Value = false,
        Callback = function(state)
            State.AutoRaid = state
            resetRun()
            State.FarmBusy = false
            if state then
                startSniffer() -- chest UUID discovery
                if State.RaidId == "" then
                    WindUI:Notify({ Title = "Auto Solo Raid", Content = "Select a raid first.", Duration = 3, Icon = "ban" })
                end
                if State.AutoBoss then
                    WindUI:Notify({ Title = "Auto Solo Raid", Content = "Turn Auto Boss off, it blocks Auto Solo Raid.", Duration = 4, Icon = "info" })
                end
            end
        end
    })

    RaidTab:Toggle({
        Title = "Claim Rare Chest",
        Flag = "ClaimRareChestToggle",
        Desc = "Also claims World1ChestRare after the standard chest.",
        Icon = "circle-check-big",
        Type = "Checkbox",
        Value = false,
        Callback = function(state)
            State.ClaimRareChest = state
        end
    })

    RetryToggle = RaidTab:Toggle({
        Title = "Auto Retry",
        Flag = "AutoRetryToggle",
        Icon = "circle-check-big",
        Type = "Checkbox",
        Value = false,
        Callback = function(state)
            State.AutoRetry = state
            if state and State.AutoNextTier then
                State.AutoNextTier = false -- mutual exclusion
                pcall(function() NextToggle:Set(false) end)
            end
        end
    })

    NextToggle = RaidTab:Toggle({
        Title = "Auto Next Tier",
        Flag = "AutoNextTierToggle",
        Icon = "circle-check-big",
        Type = "Checkbox",
        Value = false,
        Callback = function(state)
            State.AutoNextTier = state
            if state and State.AutoRetry then
                State.AutoRetry = false -- mutual exclusion
                pcall(function() RetryToggle:Set(false) end)
            end
        end
    })
end

----------------------------------------------------------------
-- Summon tab
----------------------------------------------------------------
do
    local SUMMON_DELAY = 0.5 -- seconds between two pulls (raise it if the server rejects fast pulls)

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

    -- luck booster: display option -> booster id (sent as the 3rd argument of PullFromBanner)
    -- "None" maps to nil (a nil table value simply means "no booster")
    local BoosterOptions = { "None", "Luck Booster", "Super Luck Booster", "Ultra Luck Booster" }
    local BoosterIdByDisplay = {
        ["None"]               = nil,
        ["Luck Booster"]       = "luck_booster",
        ["Super Luck Booster"] = "super_luck_booster",
        ["Ultra Luck Booster"] = "ultra_luck_booster",
    }

    local SUMMON_COST = 50       -- Gems per single summon (5x = 250, 10x = 500, 20x = 1,000)
    local SUMMON_MAX_PULL = 20  -- highest pull size (Custom How Many slider)
    local SUMMON_FAIL_LIMIT = 5 -- consecutive failed requests before Auto Summon stops itself

    State.SummonBanner = ""     -- selected banner id (alien / pirate / ninja / city / ant)
    State.SummonAmount = 10     -- Custom How Many (1 - 20) = customPull, never modified by the downshift
    State.SummonBooster = nil   -- selected booster id (nil = None)
    State.SummonBoosterName = "None"
    State.SummonLimit = 1       -- Custom Summon: 0 = unlimited, N >= 1 = N requests per activation
    State.SummonDone = 0        -- completed requests in the current activation
    State.AutoSummon = false

    local function describeBooster()
        return "Selected Booster: " .. State.SummonBoosterName
    end

    local function describeSummonLimit()
        return "Custom Summon: " .. tostring(State.SummonLimit) .. " (0 = Unlimited)"
    end

    -- Players.<PlayerName>.leaderstats.Gems (IntValue); nil when it can't be found
    local function getGems()
        local stats = LocalPlayer:FindFirstChild("leaderstats")
        local gems = stats and stats:FindFirstChild("Gems")
        if gems and (gems:IsA("IntValue") or gems:IsA("NumberValue")) then
            return gems.Value
        end
        return nil
    end

    -- how many requests of `pull` summons the current Gems can pay for
    local function maxReachableSummons(gems, pull)
        return math.floor(gems / (pull * SUMMON_COST))
    end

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
        Value = { Min = 1, Max = SUMMON_MAX_PULL, Default = 10 },
        Callback = function(value)
            local n = tonumber(value)
            if n then
                State.SummonAmount = math.clamp(math.floor(n), 1, SUMMON_MAX_PULL)
            end
        end
    })

    Summon:Section({ Title = "Auto Summon", Box = false, Opened = true })

    -- Use Luck Booster: single select, default None (nil)
    local BoosterDropdown
    BoosterDropdown = Summon:Dropdown({
        Title = "Use Luck Booster",
        Flag = "SummonBoosterDropdown",
        Desc = describeBooster(),
        Values = BoosterOptions,
        Value = "None",
        Multi = false,
        Callback = function(option)
            local display = normalizeList(option)[1]
            if not display or BoosterIdByDisplay[display] == nil and display ~= "None" then
                display = "None" -- empty / unknown option falls back to None
            end

            State.SummonBoosterName = display
            State.SummonBooster = BoosterIdByDisplay[display] -- nil when "None"

            pcall(function()
                if BoosterDropdown and BoosterDropdown.SetDesc then
                    BoosterDropdown:SetDesc(describeBooster())
                end
            end)
        end
    })

    -- Custom Summon: numeric input, non-negative integer, 0 = unlimited, default 1
    local SummonLimitInput
    SummonLimitInput = Summon:Input({
        Title = "Custom Summon",
        Flag = "CustomSummonInput",
        Desc = describeSummonLimit(),
        Value = "1",
        Type = "Input",
        Placeholder = "0 = Unlimited",
        Callback = function(input)
            local text = tostring(input or ""):gsub("^%s+", ""):gsub("%s+$", "")
            local n = text:match("^%d+$") and tonumber(text) or 1 -- empty / invalid -> default 1
            State.SummonLimit = n
            pcall(function()
                if SummonLimitInput and SummonLimitInput.SetDesc then
                    SummonLimitInput:SetDesc(describeSummonLimit())
                end
            end)
        end
    })

    local AutoSummonToggle
    AutoSummonToggle = Summon:Toggle({
        Title = "Auto Summon",
        Flag = "AutoSummonToggle",
        Icon = "circle-check-big",
        Type = "Checkbox",
        Value = false,
        Callback = function(state)
            State.AutoSummon = state
            State.SummonDone = 0 -- every activation starts a fresh count
            if not state then return end

            if State.SummonBanner == "" then
                WindUI:Notify({
                    Title = "Auto Summon",
                    Content = "Select a banner first.",
                    Duration = 3,
                    Icon = "ban",
                })
                return
            end

            -- Fixed Count Mode: compare the target with what the current Gems can pay for
            if State.SummonLimit >= 1 then
                local gems = getGems()
                if gems then
                    local reachable = maxReachableSummons(gems, State.SummonAmount)
                    if State.SummonLimit > reachable then
                        WindUI:Notify({
                            Title = "Auto Summon",
                            Content = "Insufficient Gems: You can only perform up to " .. reachable .. " summons.",
                            Duration = 4,
                            Icon = "info",
                        })
                    end
                end
            end
        end
    })

    -- stops Auto Summon and resets the toggle to false
    local function stopAutoSummon(reason, icon)
        State.AutoSummon = false
        pcall(function()
            if AutoSummonToggle and AutoSummonToggle.Set then AutoSummonToggle:Set(false) end
        end)
        if reason then
            WindUI:Notify({ Title = "Auto Summon", Content = reason, Duration = 4, Icon = icon or "info" })
        end
    end

    ----------------------------------------------------------------
    -- SetSetting helpers (Auto Trash / Auto Lock / Auto Skip)
    -- Nothing fires on startup: a setting is only sent when the user selects an option.
    ----------------------------------------------------------------
    -- Remote strings (change here if the game uses different ones)
    local REMOTE_SHINY     = "Shinies"   -- Auto Trash / Auto Lock : Shiny
    local REMOTE_NON_SHINY = "NonShiny"  -- Auto Skip : Non-Shiny (only used by Auto Skip)

    -- display option -> remote value
    local TRASH_REMOTE = { ["None"] = "All", ["Shiny"] = REMOTE_SHINY, ["All"] = "None" } -- None = dismantle nothing, All = dismantle everything
    local LOCK_REMOTE  = { ["None"] = "None", ["Shiny"] = REMOTE_SHINY, ["All"] = "All" }
    local SKIP_REMOTE  = { ["None"] = "None", ["Non-Shiny"] = REMOTE_NON_SHINY, ["All"] = "All" }

    -- dropdown values (advanced style: Title + Icon). A fresh table per dropdown.
    local function trashValues()
        return {
            { Title = "None"},
            { Title = "Shiny"},
            { Title = "All"},
        }
    end
    local function lockValues()
        return {
            { Title = "None"},
            { Title = "Shiny"},
            { Title = "All"},
        }
    end
    local function skipValues()
        return {
            { Title = "None"},
            { Title = "Non-Shiny"},
            { Title = "All"},
        }
    end

    -- ReplicatedStorage.Network.SetSetting:FireServer(settingName, remoteValue)
    local function fireSetting(settingName, remoteValue)
        task.spawn(function()
            local remote = waitNetworkRemote("SetSetting", 5)
            if not remote then
                warn("[Seoul Hub] SetSetting remote not found")
                return
            end
            local ok, err = pcall(function()
                if remote:IsA("RemoteFunction") then
                    remote:InvokeServer(settingName, remoteValue)
                else
                    remote:FireServer(settingName, remoteValue)
                end
            end)
            if not ok then
                warn("[Seoul Hub] SetSetting failed (" .. settingName .. "): " .. tostring(err))
            end
        end)
    end

    -- advanced dropdowns give a table ({ Title, Icon }), plain ones a string
    local function optionTitle(option)
        if type(option) == "table" then
            return option.Title or option[1]
        end
        if type(option) == "string" and option ~= "" then return option end
        return nil
    end

    -- Updates "Selected: X" and fires the setting
    local function onSettingPicked(dropdown, settingName, remoteMap, option)
        local title = optionTitle(option)
        local remoteValue = title and remoteMap[title]
        if not remoteValue then return end -- empty / unknown: do nothing
        pcall(function()
            if dropdown and dropdown.SetDesc then
                dropdown:SetDesc("Selected: " .. title)
            end
        end)
        fireSetting(settingName, remoteValue)
    end

    Summon:Section({ Title = "Auto Trash", Box = false, Opened = true })

    local DismantleRareDropdown
    DismantleRareDropdown = Summon:Dropdown({
        Title = "Rare",
        Flag = "DismantleRareDropdown",
        Desc = "Selected: ",
        Values = trashValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(DismantleRareDropdown, "AutoDismantleRare", TRASH_REMOTE, option)
        end
    })

    local DismantleEpicDropdown
    DismantleEpicDropdown = Summon:Dropdown({
        Title = "Epic",
        Flag = "DismantleEpicDropdown",
        Desc = "Selected: ",
        Values = trashValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(DismantleEpicDropdown, "AutoDismantleEpic", TRASH_REMOTE, option)
        end
    })

    local DismantleLegendaryDropdown
    DismantleLegendaryDropdown = Summon:Dropdown({
        Title = "Legendary",
        Flag = "DismantleLegendaryDropdown",
        Desc = "Selected: ",
        Values = trashValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(DismantleLegendaryDropdown, "AutoDismantleLegendary", TRASH_REMOTE, option)
        end
    })

    local DismantleMythicDropdown
    DismantleMythicDropdown = Summon:Dropdown({
        Title = "Mythic",
        Flag = "DismantleMythicDropdown",
        Desc = "Selected: ",
        Values = trashValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(DismantleMythicDropdown, "AutoDismantleMythic", TRASH_REMOTE, option)
        end
    })

    Summon:Section({ Title = "Auto Lock", Box = false, Opened = true })

    local LockRareDropdown
    LockRareDropdown = Summon:Dropdown({
        Title = "Rare",
        Flag = "LockRareDropdown",
        Desc = "Selected: ",
        Values = lockValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(LockRareDropdown, "AutoLockRare", LOCK_REMOTE, option)
        end
    })

    local LockEpicDropdown
    LockEpicDropdown = Summon:Dropdown({
        Title = "Epic",
        Flag = "LockEpicDropdown",
        Desc = "Selected: ",
        Values = lockValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(LockEpicDropdown, "AutoLockEpic", LOCK_REMOTE, option)
        end
    })

    local LockLegendaryDropdown
    LockLegendaryDropdown = Summon:Dropdown({
        Title = "Legendary",
        Flag = "LockLegendaryDropdown",
        Desc = "Selected: ",
        Values = lockValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(LockLegendaryDropdown, "AutoLockLegendary", LOCK_REMOTE, option)
        end
    })

    local LockMythicDropdown
    LockMythicDropdown = Summon:Dropdown({
        Title = "Mythic",
        Flag = "LockMythicDropdown",
        Desc = "Selected: ",
        Values = lockValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(LockMythicDropdown, "AutoLockMythic", LOCK_REMOTE, option)
        end
    })

    local LockCosmicDropdown
    LockCosmicDropdown = Summon:Dropdown({
        Title = "Cosmic",
        Flag = "LockCosmicDropdown",
        Desc = "Selected: ",
        Values = lockValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(LockCosmicDropdown, "AutoLockSecret", LOCK_REMOTE, option)
        end
    })

    Summon:Section({ Title = "Auto Skip", Box = false, Opened = true })

    local SkipRareDropdown
    SkipRareDropdown = Summon:Dropdown({
        Title = "Rare",
        Flag = "SkipRareDropdown",
        Desc = "Selected: ",
        Values = skipValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(SkipRareDropdown, "AutoSkipRare", SKIP_REMOTE, option)
        end
    })

    local SkipEpicDropdown
    SkipEpicDropdown = Summon:Dropdown({
        Title = "Epic",
        Flag = "SkipEpicDropdown",
        Desc = "Selected: ",
        Values = skipValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(SkipEpicDropdown, "AutoSkipEpic", SKIP_REMOTE, option)
        end
    })

    local SkipLegendaryDropdown
    SkipLegendaryDropdown = Summon:Dropdown({
        Title = "Legendary",
        Flag = "SkipLegendaryDropdown",
        Desc = "Selected: ",
        Values = skipValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(SkipLegendaryDropdown, "AutoSkipLegendary", SKIP_REMOTE, option)
        end
    })

    local SkipMythicDropdown
    SkipMythicDropdown = Summon:Dropdown({
        Title = "Mythic",
        Flag = "SkipMythicDropdown",
        Desc = "Selected: ",
        Values = skipValues(),
        Value = "",
        Multi = false,
        Callback = function(option)
            onSettingPicked(SkipMythicDropdown, "AutoSkipMythic", SKIP_REMOTE, option)
        end
    })

    -- ReplicatedStorage.Network.PullFromBanner:InvokeServer(bannerId, amount, boosterId | nil)
    --   Luck booster selected: InvokeServer("ant", 1, "luck_booster")
    --   None selected:         InvokeServer("ant", 1, nil)
    --
    -- Custom Summon = 0  -> unlimited: pulls until toggled off / Gems < 50 (downshifts the pull size near the end)
    -- Custom Summon = N  -> N requests per activation, then the toggle resets to false
    task.spawn(function()
        local fails, warnedGems = 0, false

        while State.Running do
            task.wait(0.25)

            if not (State.AutoSummon and State.SummonBanner ~= "") then
                fails = 0
            else
                local limit = State.SummonLimit

                -- Fixed Count Mode: target reached
                if limit >= 1 and State.SummonDone >= limit then
                    stopAutoSummon("Done: " .. State.SummonDone .. " summon(s) completed.", "check")
                    continue
                end

                local gems = getGems()
                if gems == nil then
                    if not warnedGems then
                        warnedGems = true
                        warn("[Seoul Hub] leaderstats.Gems not found, Auto Summon is waiting for it.")
                    end
                    task.wait(1)
                    continue
                end
                warnedGems = false

                -- pull size: customPull (slider value, never modified) unless Gems can't pay for it
                local customPull = State.SummonAmount
                local pull = customPull
                if gems < customPull * SUMMON_COST then
                    if limit == 0 and gems >= SUMMON_COST then
                        -- Unlimited Mode downshift: 950 Gems -> 19, 500 -> 10, 50 -> 1
                        pull = math.min(customPull, math.floor(gems / SUMMON_COST))
                    else
                        stopAutoSummon("Not enough Gems to summon.", "ban")
                        continue
                    end
                end

                local remote = waitNetworkRemote("PullFromBanner", 5) -- retries until the remote exists
                if remote and State.AutoSummon then
                    -- snapshot once per pull so the three arguments always match each other
                    local banner, booster = State.SummonBanner, State.SummonBooster
                    local ok, err
                    if remote:IsA("RemoteFunction") then
                        ok, err = pcall(function() return remote:InvokeServer(banner, pull, booster) end)
                    else
                        ok, err = pcall(function() remote:FireServer(banner, pull, booster) end)
                    end

                    if ok then
                        fails = 0
                        State.SummonDone += 1
                        task.wait(SUMMON_DELAY)
                    else
                        fails += 1
                        warn("[Seoul Hub] PullFromBanner failed: " .. tostring(err))
                        if fails >= SUMMON_FAIL_LIMIT then
                            fails = 0
                            stopAutoSummon("Summon failed " .. SUMMON_FAIL_LIMIT .. " times in a row, stopped.", "ban")
                        else
                            task.wait(3)
                        end
                    end
                end
            end
        end
    end)
end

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
