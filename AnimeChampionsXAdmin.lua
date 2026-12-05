local GameName = "Anime Champions X [NEW]"
local DISCORD_LINK = "https://discord.gg/ZDb4KUQRwR"

-- Raw URL of THIS script. Needed so the hub reloads itself after a teleport
-- (entering a boss gate, auto rejoin). Leave the placeholder to disable that.
local SCRIPT_URL = "https://raw.githubusercontent.com/Seoul-Hub/Scripts/refs/heads/main/AnimeChampionsXAdmin.lua"

-- Add all your Lobby and Dungeon Place IDs to this list
local ALLOWED_PLACES = {
    [78266264678775] = true, --Anime Champions X [NEW]
    [79755351995296] = true, --Boss 1
}

-- The overworld / lobby: ChallengeBoss ONLY works here ("You can only start this in the Overworld")
local LOBBY_PLACE = 78266264678775

-- Places where the boss fight happens (everywhere else = lobby -> enter the gate)
local BOSS_PLACES = {
    [79755351995296] = true, --Boss 1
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
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local Terrain = workspace:FindFirstChildOfClass("Terrain")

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
    TargetNames = {},   -- [internalName] = true  (alien1, alien2, ...)
    TypeOrder = {},     -- selected internal names, in dropdown order (rotation list)
    TypeCursor = 1,     -- which type to try next
    LastTypeIdx = 1,    -- index (in TypeOrder) of the type currently being fought
    Fight = nil,        -- active fight data, nil = mobs defeated / ready for next target
    Skipped = setmetatable({}, { __mode = "k" }), -- [model] = tick() when it had no prompt

    -- Auto Boss
    AutoBoss = false,
    BossMap = "",       -- internal map id: alien / pirate / ninja / city
    Boss = {
        stage = "idle", -- idle -> fighting -> chest -> opening -> completed
        enterAt = 0,
        idleSince = 0,
        lastId = nil,   -- boss id of the last fight (from workspace.<id>_boss)
        lastModel = nil,
    },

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
    Title = "v3.2",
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
    Desc = "• Auto Farm (enemy list follows the map you are in)\n• Auto Boss (returns to the overworld after each boss)\n• Custom Walk Speed\n• Infinite Jump\n• Anti AFK (always on)\n• Auto Rejoin\n• Boost FPS / Low Graphics\n• Save, load and auto-load configs",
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
-- Maps + enemy data
----------------------------------------------------------------
-- workspace.Maps.<id>.Waypoints.spawn decides which map you are standing in
-- (city = Curse City: workspace.Maps.city.Waypoints.WorldSpawn)
local MapDisplay = {
    alien  = "Blue Planet",
    pirate = "Pirate Town",
    ninja  = "Land of Ninjas",
    city   = "Curse City",
}
local MapOrder = { "alien", "pirate", "ninja", "city" }

-- { dropdown display name, workspace model name }  -> add new enemies here per map
local MapEnemies = {
    alien = {
        { "Alien Recruit", "alien_recruit" },
        { "Alien Gunner",  "alien1" },
        { "Alien Warrior", "alien2" },
        { "Alien Brute",   "alien3" },
    },
    pirate = {
        { "Marine Grunt",      "marine_grunt" },
        { "Marine Medic",      "marine_medic" },
        { "Marine Rifleman",   "marine_rifleman" },
        { "Marine Cannoneer",  "marine_cannoneer" },
        { "Marine Officer",    "marine_officer" },
    },
    ninja  = {
        { "Fire Kunoichi",      "fire_kunoichi" },
        { "Fire Shinobi",       "fire_shinobi" },
        { "Fire Jonin",         "fire_jonin" },
        { "Lightning Kunoichi", "lightning_kunoichi" },
        { "Lightning Shinobi",  "lightning_shinob" },
        { "Lightning Jonin",    "lightning_jonin" },
        { "Sand Kunoichi",      "nature_kunoichi" },
        { "Sand Shinobi",       "nature_shinobi" },
        { "Sand Jonin",         "nature_jonin" },
        { "Water Kunoichi",     "water_kunoichi" },
        { "Water Shinobi",      "water_shinobi" },
        { "Water Jonin",        "water_jonin" },
    },
    city   = {
        { "Bound Spirit",    "bound_spirit" },
        { "Cursed Spirit",   "cursed_spirit" },
        { "Vessel",          "vessel" },
        { "Weeping Bud",     "weeping_bud" },
        { "Malformed Curse", "malformed_curse" },
        { "Spirit User",     "spirit_user" },
        -- these three live in workspace.Maps.city.Enemies.VeilVessels (see getVeilFolder)
        { "Veil Vessel 1",   "veil_vessel_1" },
        { "Veil Vessel 2",   "veil_vessel_2" },
        { "Veil Vessel 3",   "veil_vessel_3" },
    },
}

-- Boss map dropdown: display name <-> internal id
local BossMapOptions = {}
local BossIdByDisplay = {}
for _, id in ipairs(MapOrder) do
    table.insert(BossMapOptions, MapDisplay[id])
    BossIdByDisplay[MapDisplay[id]] = id
end

-- flat list { display, internal, mapId } (rotation order = map order, then list order)
local AllEnemyList = {}
local KnownEnemyNames = {}
for _, mapId in ipairs(MapOrder) do
    for _, e in ipairs(MapEnemies[mapId]) do
        table.insert(AllEnemyList, { e[1], e[2], mapId })
        KnownEnemyNames[e[2]] = true
    end
end

-- Not in the Select Enemies list, but still a known mob (counts as an unselected enemy nearby)
KnownEnemyNames["marine_lieutenant"] = true

-- Which map is the player standing in? = the map with the closest point.
-- Every point under workspace.Maps.<id>.Waypoints counts (spawn, WorldSpawn, camps, ...), not only
-- the spawn: a big map (like the ninja map) can have its farm areas much closer to another map's spawn.
local SPAWN_NAMES = { "spawn", "WorldSpawn" }

-- every point of one map: spawns first, then every part / attachment inside Waypoints
local function getMapPoints(map)
    local points = {}
    local waypoints = map and map:FindFirstChild("Waypoints")
    if not waypoints then return points end

    local seen = {}
    local function add(inst)
        if inst and not seen[inst] then
            seen[inst] = true
            local pos = getInstancePos(inst)
            if pos then table.insert(points, pos) end
        end
    end

    for _, name in ipairs(SPAWN_NAMES) do
        add(waypoints:FindFirstChild(name))
    end
    add(waypoints) -- a Part / Model used directly as the waypoints holder
    for _, d in ipairs(waypoints:GetDescendants()) do
        if d:IsA("BasePart") or d:IsA("Attachment") then add(d) end
    end
    return points
end

local function detectMap()
    local ok, result = pcall(function()
        local maps = workspace:FindFirstChild("Maps")
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not (maps and root) then return nil end

        local best, bestDist
        for _, mapId in ipairs(MapOrder) do
            for _, pos in ipairs(getMapPoints(maps:FindFirstChild(mapId))) do
                local dist = (pos - root.Position).Magnitude
                if not bestDist or dist < bestDist then
                    best, bestDist = mapId, dist
                end
            end
        end
        return best
    end)
    return ok and result or nil
end

----------------------------------------------------------------
-- Auto Farm: logic
----------------------------------------------------------------
local ENGAGE_TIMEOUT = 45     -- safety: give up on a fight after this many seconds
local TELEPORT_MIN_DIST = 5   -- don't re-teleport when already this close
local DROP_WAIT = 3           -- after a kill, wait this long for AwardDrops before moving on
local DROP_SETTLE = 0.8       -- after the last AwardDrops, wait this long for more drops
local KILL_GRACE = 8          -- after a kill, don't wait longer than this for the target to die
local SKIP_TIME = 10          -- seconds to ignore an enemy that could not be attacked
local TELEPORT_SLEEP = 0.5    -- sleep after teleporting, before the attack order
local NEAR_RADIUS = 5         -- studs: an unselected enemy this close to the target makes us skip it
local ENGAGE_SLEEP = 0.8      -- sleep after teleporting, before looking for the remote and engaging

-- Targets that are attacked even when an unselected enemy stands within NEAR_RADIUS studs
-- (Alien Brute, Jonin, Malformed Curse). Every other selected enemy is skipped in that case.
local IGNORE_NEARBY = {
    alien3 = true,           -- Alien Brute
    fire_jonin = true,       -- Jonin (all four)
    lightning_jonin = true,
    nature_jonin = true,
    water_jonin = true,
    malformed_curse = true,  -- Malformed Curse (Curse City)
}

-- Where the enemies live: "Enemies" folder -> workspace:GetChildren()[70] (if it is a Folder) -> workspace itself
local function getEnemiesRoot()
    local byName = workspace:FindFirstChild("Enemies")
    if byName then return byName end

    local byIndex = workspace:GetChildren()[70]
    if byIndex and byIndex:IsA("Folder") then return byIndex end

    return workspace
end

-- Curse City: the Veil Vessels are not in the normal enemies root,
-- they live in workspace.Maps.city.Enemies.VeilVessels
local function getVeilFolder()
    local maps = workspace:FindFirstChild("Maps")
    local city = maps and maps:FindFirstChild("city")
    local enemies = city and city:FindFirstChild("Enemies")
    return enemies and enemies:FindFirstChild("VeilVessels")
end

local function isAlive(model)
    if not model or not model.Parent then return false end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then return false end
    return true
end

local function isSkipped(model)
    local t = State.Skipped[model]
    if not t then return false end
    if tick() - t > SKIP_TIME then
        State.Skipped[model] = nil
        return false
    end
    return true
end

-- Collect selected enemies (checks the root and one level of sub folders), sorted by distance
local function collectEnemies(fromPos)
    local root = getEnemiesRoot()
    local found = {}

    local function consider(inst)
        if State.TargetNames[inst.Name] and inst:IsA("Model") and isAlive(inst) and not isSkipped(inst) then
            local ok, pivot = pcall(function() return inst:GetPivot() end)
            if ok then
                table.insert(found, {
                    model = inst,
                    name = inst.Name,
                    pos = pivot.Position,
                    dist = (pivot.Position - fromPos).Magnitude,
                })
            end
        end
    end

    for _, child in ipairs(root:GetChildren()) do
        consider(child)
        if child:IsA("Folder") then
            for _, sub in ipairs(child:GetChildren()) do
                consider(sub)
            end
        end
    end

    -- Curse City: veil_vessel_1 / 2 / 3
    local veil = getVeilFolder()
    if veil then
        for _, child in ipairs(veil:GetChildren()) do
            consider(child)
        end
    end

    table.sort(found, function(a, b) return a.dist < b.dist end)
    return found
end

-- Collect living enemies that are NOT selected (e.g. an Alien Brute standing next to the targets).
-- If the enemies live in a real folder, every non-player Model there counts.
-- If the script had to fall back to the whole workspace, only known enemy names count.
local function collectForeign()
    local root = getEnemiesRoot()
    local strict = (root == workspace)
    local found = {}

    local function consider(inst)
        if not inst:IsA("Model") then return end
        if State.TargetNames[inst.Name] then return end
        if Players:GetPlayerFromCharacter(inst) then return end
        if strict and not KnownEnemyNames[inst.Name] then return end
        if not isAlive(inst) then return end

        local ok, pivot = pcall(function() return inst:GetPivot() end)
        if ok then
            table.insert(found, { model = inst, name = inst.Name, pos = pivot.Position })
        end
    end

    for _, child in ipairs(root:GetChildren()) do
        consider(child)
        if child:IsA("Folder") then
            for _, sub in ipairs(child:GetChildren()) do
                consider(sub)
            end
        end
    end

    -- Curse City: unselected Veil Vessels also count as nearby enemies
    local veil = getVeilFolder()
    if veil then
        for _, child in ipairs(veil:GetChildren()) do
            if KnownEnemyNames[child.Name] then consider(child) end
        end
    end
    return found
end

-- true when an unselected enemy stands within NEAR_RADIUS studs (flat distance) of the target
local function hasForeignNearby(targetPos, foreign)
    for _, f in ipairs(foreign) do
        local dx, dz = f.pos.X - targetPos.X, f.pos.Z - targetPos.Z
        if math.sqrt(dx * dx + dz * dz) <= NEAR_RADIUS then
            return true, f.name
        end
    end
    return false
end

-- Picks the next target: rotates through the selected enemy types, closest enemy of that type first.
-- Enemies with an unselected enemy next to them are skipped, and so are types without a usable enemy.
local function pickTarget(enemies, foreign)
    local order = State.TypeOrder
    local count = #order
    if count == 0 then return nil end

    for i = 0, count - 1 do
        local idx = ((State.TypeCursor - 1 + i) % count) + 1
        local name = order[idx]
        for _, e in ipairs(enemies) do -- already sorted by distance
            if e.name == name and (IGNORE_NEARBY[e.name] or not hasForeignNearby(e.pos, foreign)) then
                State.LastTypeIdx = idx
                return e
            end
        end
    end
    return nil
end

-- Game modules: the game's own click = EngagePack:FireServer(serverEntityOfPack)
-- Loaded with WaitForChild + retries: right after a teleport (boss place) the modules are not
-- replicated yet, and a single failed require used to leave Auto Boss / Auto Farm unable to attack.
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
    return Mods.Ready
end

loadMods(3)
if not Mods.Ready then
    warn("[Seoul Hub] Game modules not ready yet, retrying in the background...")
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

-- workspace model -> pack (the game's own grouping of mobs standing together)
local function packOfModel(model)
    local entity = entityOfModel(model)
    if not entity then return nil end
    local ok, result = pcall(function() return Mods.Packs.packOf(entity) end)
    return ok and result or nil
end

-- Sends the same remote the game's own click sends (retries while the remote / entity is not ready yet)
local function engagePack(pack)
    if not pack then return false end

    local remote = waitNetworkRemote("EngagePack", 3)
    if not remote then
        return false
    end

    -- the server entity can take a moment to replicate: retry a few times
    local id
    for _ = 1, 4 do
        local ok, result = pcall(function() return Mods.Replicator:get_server_entity(pack) end)
        if ok and result then
            id = result
            break
        end
        task.wait(0.3)
    end
    if not id then return false end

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

-- Attack once: EngagePack on the enemy's pack, then on the entity itself (bosses are often
-- not part of a pack), prompts only if both are impossible
local function attackEnemy(model)
    local entity = entityOfModel(model)
    if not entity then
    else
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
local REENGAGE_INTERVAL = 8    -- no kill yet: send the attack order again every N seconds

-- Retries the attack order until it was sent (remote found, pack / entity replicated) or the time is up
local function engageWithRetry(model, timeout)
    local deadline = tick() + (timeout or ENGAGE_RETRY_TIME)
    repeat
        if not State.Running or not isAlive(model) then return false end
        if attackEnemy(model) then return true end
        task.wait(0.5)
    until tick() >= deadline
    return false
end

----------------------------------------------------------------
-- Kill / drop events
----------------------------------------------------------------
local Claimed = {} -- [dropId] = true (never claim the same id twice)

local function claimDrops(drops)
    local remote = getNetworkRemote("ClaimDrop")
    if not remote or type(drops) ~= "table" then return false end

    local any = false
    for _, drop in pairs(drops) do
        if type(drop) == "table" and type(drop.id) == "string" and not Claimed[drop.id] then
            Claimed[drop.id] = true
            pcall(function() remote:FireServer(drop.id) end)
            any = true
        end
    end
    return any
end

-- KillXP_Gained: a kill happened. Start listening for the drops of this fight.
connectNetworkEvent("KillXP_Gained", function()
    local fight = State.Fight
    if not fight then return end

    fight.killed = true
    fight.killAt = tick()
    fight.dropsSinceKill = false

    -- drops that arrived slightly before the kill event
    if fight.pending then
        local pending = fight.pending
        fight.pending = nil
        if claimDrops(pending) then
            fight.dropsSinceKill = true
            fight.lastDropAt = tick()
        end
    end
end)

-- AwardDrops: args = (dropsTable, position). Each drop has an id -> ClaimDrop:FireServer(id)
-- Boss fights (fight.isBoss) claim right away, a boss can drop before / without a KillXP event.
connectNetworkEvent("AwardDrops", function(drops)
    local fight = State.Fight
    if not fight or type(drops) ~= "table" then return end

    if fight.killed or fight.isBoss then
        if claimDrops(drops) then
            fight.dropsSinceKill = true
            fight.lastDropAt = tick()
        end
    else
        fight.pending = fight.pending or {}
        for _, drop in pairs(drops) do
            table.insert(fight.pending, drop)
        end
    end
end)

-- true when the kill was seen, all drops were claimed and the target is gone
local function fightFinished(fight)
    if not fight.killed then return false end

    local now = tick()
    local settled
    if fight.dropsSinceKill then
        settled = now - fight.lastDropAt >= DROP_SETTLE
    else
        settled = now - fight.killAt >= DROP_WAIT
    end
    if not settled then return false end

    return (not isAlive(fight.model)) or (now - fight.killAt >= KILL_GRACE)
end

local function endFight()
    -- next enemy type in the rotation
    local count = #State.TypeOrder
    if count > 0 then
        State.TypeCursor = (State.LastTypeIdx % count) + 1
    else
        State.TypeCursor = 1
    end
    State.Fight = nil -- mobs defeated -> mobs list is rebuilt on the next step
end

local function farmStep()
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return end

    -- fighting: wait for kill -> drops -> claimed
    local fight = State.Fight
    if fight then
        if fightFinished(fight) or tick() - fight.start > ENGAGE_TIMEOUT then
            endFight()
        else
            -- no kill yet: the first attack order may have been ignored, send it again now and then
            if not fight.killed and isAlive(fight.model)
                and tick() - (fight.lastAttack or fight.start) >= REENGAGE_INTERVAL then
                fight.lastAttack = tick()
                attackEnemy(fight.model)
            end
            return
        end
    end

    -- refresh active mobs, closest first
    local enemies = collectEnemies(root.Position)
    if #enemies == 0 then return end

    -- unselected enemies (e.g. Alien Brute) are used to skip armies that contain them
    local foreign = collectForeign()

    local target = pickTarget(enemies, foreign)
    if not target then return end

    -- teleport to the target, then sleep before attacking
    local teleported = false
    if target.dist > TELEPORT_MIN_DIST then
        teleported = true
        root.CFrame = target.model:GetPivot() + Vector3.new(0, 3, 0)
        task.wait(TELEPORT_SLEEP)

        -- things move while we sleep: re-check the target and its surroundings
        if not isAlive(target.model) then return end
        local okP, pivot = pcall(function() return target.model:GetPivot() end)
        if okP and not IGNORE_NEARBY[target.name] and hasForeignNearby(pivot.Position, collectForeign()) then
            State.Skipped[target.model] = tick()
            return
        end
    end

    -- create the fight first so the kill / drop events are never missed
    State.Fight = {
        model = target.model,
        name = target.name,
        start = tick(),
        killed = false,
        killAt = 0,
        lastDropAt = 0,
        dropsSinceKill = false,
        pending = nil,
    }

    -- sleep after the teleport, then look for the remote and engage
    if teleported then task.wait(ENGAGE_SLEEP) end

    -- attack: retry until the remote is found and the order is sent
    if engageWithRetry(target.model, ENGAGE_RETRY_TIME) then
        local f = State.Fight
        if f and f.model == target.model then
            f.lastAttack = tick()
            f.start = tick() -- the fight timeout starts once we are engaged
        end
    else
        if State.Fight and State.Fight.model == target.model then
            State.Fight = nil
        end
        State.Skipped[target.model] = tick()
        warn("[Seoul Hub] Could not engage " .. target.name .. " (remote / pack not found), skipping it for a while")
    end
end

table.insert(State.Connections, LocalPlayer.CharacterAdded:Connect(function()
    -- keep the fight data while a boss run is in progress
    if not (State.AutoBoss and State.Boss.stage ~= "idle") then
        State.Fight = nil
    end
end))

task.spawn(function()
    while State.Running do
        task.wait(0.25)
        -- Auto Boss has priority, both share State.Fight so they never run together
        if State.AutoFarm and not State.AutoBoss and not State.AutoSolo and #State.TypeOrder > 0 then
            local ok, err = pcall(farmStep)
            if not ok then warn("[Seoul Hub] AutoFarm error: " .. tostring(err)) end
        end
    end
end)

----------------------------------------------------------------
-- Auto Boss: logic
----------------------------------------------------------------
local GATE_COOLDOWN = 12      -- seconds between ChallengeBoss calls (teleport takes a moment)
local IDLE_REENTER = 25       -- boss place, no boss found for this long -> back to the overworld
local BOSS_TIMEOUT = 300      -- give up on a boss fight after this many seconds
local BOSS_REENGAGE = 30      -- re-send the attack order every N seconds while the boss is alive
local CHEST_WAIT = 40         -- seconds to wait for the chest after the victory banner
local CHEST_GRACE = 6         -- no chest model after this long but we have an id -> open it by id anyway
local OPEN_RETRY = 3          -- seconds between OpenChest attempts
local OPEN_MAX_TRIES = 4      -- OpenChest attempts before giving up
local CLICK_INTERVAL = 0.4    -- seconds between clicks on the reward popup
local CLICK_MAX = 10          -- clicks before giving up on MatchResults_Open
local INTRO_FALLBACK = 12     -- boss place: wait this long for EnemySpawnIntroAnimation, then go to the boss anyway
local ADD_REENGAGE = 4        -- seconds between attack orders on a mob that spawned during the boss fight
local ADD_TIMEOUT = 40        -- give up on one spawned mob after this many seconds
local ADD_SEEN_GRACE = 3      -- a new model needs an ECS entity within this many seconds to count as an enemy
local PRIORITY_TIMEOUT = 90   -- priority mobs (marine_phone, marine_lieutenant) are chased longer than normal spawned mobs

-- Boss model in workspace per map (alien -> alien_boss, pirate -> marine_captain "Marine Captain")
local BossModelByMap = {
    alien  = "alien_boss",
    pirate = "marine_captain",
    ninja  = "snake_ninja",
    city   = "curse_king",
}

-- Display names (notifications)
local BossDisplayByModel = {
    alien_boss     = "Alien Boss",
    marine_captain = "Marine Captain",
    snake_ninja    = "Snake Ninja",
    curse_king     = "Curse King",
}
local BossModelNames, BossMapByModel = {}, {}
for mapId, modelName in pairs(BossModelByMap) do
    BossModelNames[modelName] = true
    BossMapByModel[modelName] = mapId
end

local function isBossName(name)
    return BossModelNames[name] == true or name:match("_boss$") ~= nil
end

-- IMPORTANT mobs: attacked before everything else during a boss fight, even before the boss itself.
-- The number is the order (1 = first): marine_phone, then marine_lieutenant, then the other mobs.
local PRIORITY_ENEMIES = {
    marine_phone      = 1,
    marine_lieutenant = 2,
}

-- Snake Ninja (workspace.snake_ninja): the fire / lightning / nature / water coffins spawn as enemies
-- during the fight. Order while fighting Snake Ninja:  1) coffins   2) the boss   3) the other enemies
local SNAKE_NINJA = "snake_ninja"
local SNAKE_NINJA_ENEMIES_BEFORE_BOSS = false -- true = ninja-map enemies are killed before the boss (coffins stay first)

local function isCoffinName(name)
    return name:lower():find("coffin", 1, true) ~= nil -- fire_coffin, lightning_coffin, nature_coffin, water_coffin
end

-- attack order of the mobs spawned during a boss fight (lower = first)
local function priorityRank(name)
    if isCoffinName(name) then return 0 end
    return PRIORITY_ENEMIES[name] or math.huge
end

local UUID_PATTERN = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"

local function isUuid(s)
    return type(s) == "string" and s:match(UUID_PATTERN) ~= nil
end

-- Where to click when no "tap / click / continue" element is found (fraction of the screen).
-- Bottom-center, away from the middle of the screen. Change it if you want another spot.
local CLICK_FALLBACK = Vector2.new(0.5, 0.92)

-- Looks for a visible "Tap anywhere / Click to continue" style label (or a button) and returns it
local function findTapElement()
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil end

    for _, d in ipairs(pg:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible and d.AbsoluteSize.X > 0 then
            local t = tostring(d.Text):lower()
            if t:find("tap") or t:find("click") or t:find("continue") then
                -- every parent must be visible / enabled too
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

-- Clicks the "tap anywhere" element if there is one, otherwise a spot near the bottom of the screen
-- (never the middle of the screen)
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

-- Every UUID the server sends us through a RemoteEvent while a boss run is active
-- (this is how we can learn where the chest id comes from)
local SeenIds = {}       -- { id, src (event name), path (where inside the args), at, count }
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
                if remote.Name == "AwardDrops" then return end

                -- boss runs: remember every UUID (chest id candidates)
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

-- ids of entities that carry a "chest" component (same way the attack id is resolved)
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

-- All possible OpenChest ids, best guess first: { id = ..., src = "where it came from" }
local function chestCandidates(chest)
    local out, seen = {}, {}

    local function add(id, src)
        local key = tostring(id)
        if id ~= nil and not seen[key] then
            seen[key] = true
            table.insert(out, { id = id, src = src })
        end
    end

    -- 1) the chest model (attributes, names, StringValues)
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

    -- 2) ids the server sent us, newest first: events with "chest" in the name first,
    --    then the MatchResults_* events (MatchResults_Snapshot carries the run id)
    local fresh = {}
    for _, s in ipairs(SeenIds) do table.insert(fresh, s) end
    table.sort(fresh, function(a, b) return a.at > b.at end)

    for _, s in ipairs(fresh) do
        if s.src:lower():find("chest") and tick() - s.at < 600 then
            add(s.id, "event " .. s.src .. " " .. s.path)
        end
    end
    for _, s in ipairs(fresh) do
        if s.src:find("^MatchResults") and tick() - s.at < 600 then
            add(s.id, "event " .. s.src .. " " .. s.path)
        end
    end

    -- 3) ECS entity of a chest component
    for _, id in ipairs(chestIdsFromEcs()) do
        add(id, "ecs chest entity")
    end

    return out
end

local function openChest(chest, attempt)
    local remote = getNetworkRemote("OpenChest")
    if not remote then
        warn("[Seoul Hub] OpenChest remote not found")
        return false
    end

    local cands = chestCandidates(chest)
    if #cands == 0 then
        if attempt == 1 then
            warn("[Seoul Hub] No chest id found.")
        end
        -- last resort: a prompt on the chest
        return chest and firePrompts(chest) or false
    end

    local pick = cands[((attempt - 1) % #cands) + 1]
    pcall(function() remote:FireServer(pick.id) end)
    return true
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

local function bossIdOf(model)
    return BossMapByModel[model.Name] or model.Name:match("^(.+)_boss$")
end

-- workspace.<id>_boss : the selected map first, any "_boss" model otherwise
local function findBoss()
    local B = State.Boss

    local introName = State.Intro and State.Intro.boss
    if introName then
        local fromIntro = workspace:FindFirstChild(introName)
        if fromIntro and fromIntro:IsA("Model") and fromIntro ~= B.lastModel and isAlive(fromIntro) then
            return fromIntro
        end
    end

    if State.BossMap ~= "" then
        local preferred = workspace:FindFirstChild(BossModelByMap[State.BossMap] or (State.BossMap .. "_boss"))
        if preferred and preferred:IsA("Model") and preferred ~= B.lastModel and isAlive(preferred) then
            return preferred
        end
    end

    for _, child in ipairs(workspace:GetChildren()) do
        if child:IsA("Model") and isBossName(child.Name) and child ~= B.lastModel and isAlive(child) then
            return child
        end
    end
    return nil
end

-- ChallengeBoss:InvokeServer("alien")  (yields, so it runs in its own thread)
-- If the remote is missing it keeps retrying; bossStep calls this again after the cooldown.
local function enterBossGate(id)
    queueReload()
    task.spawn(function()
        local B = State.Boss
        local remote = waitNetworkRemote("ChallengeBoss", 10)
        if not remote then
            warn("[Seoul Hub] ChallengeBoss remote not found, retrying...")
            B.enterAt = 0 -- no cooldown: bossStep tries again on its next tick
            return
        end

        local packed = table.pack(pcall(function() return remote:InvokeServer(id) end))

        if not packed[1] then
            B.enterAt = tick() - GATE_COOLDOWN + 3 -- call errored: retry in ~3s
        end
    end)
end

-- ChallengeBoss is refused inside the boss place, so go back to the overworld first.
-- The queued script reloads there and (with Auto Boss on) enters the gate again.
local function returnToOverworld()
    queueReload()
    local ok, err = pcall(function()
        TeleportService:Teleport(LOBBY_PLACE, LocalPlayer)
    end)
    if not ok then
        warn("[Seoul Hub] Teleport to the overworld failed: " .. tostring(err))
    end
end

-- PlayEffect(9, "EnemySpawnIntroAnimation", nil, {id=..., __entityModel=true}, Animations.movement.alien_boss.spawnIn)
-- The boss spawn intro: Auto Boss waits for it before teleporting to the boss.
State.Intro = { at = 0, boss = nil, id = nil }

connectNetworkEvent("PlayEffect", function(arg1, effectName, arg3, info, anim)
    if effectName ~= "EnemySpawnIntroAnimation" then return end

    -- the animation sits in Animations.movement.<boss id>_boss, regular mobs use another folder
    local parentName
    if typeof(anim) == "Instance" and anim.Parent then parentName = anim.Parent.Name end

    if parentName and not isBossName(parentName) and not parentName:lower():find("boss") then return end -- normal mob spawn

    State.Intro.at = tick()
    State.Intro.boss = parentName
    State.Intro.id = type(info) == "table" and info.id or nil
end)

-- Mobs that spawn while the boss is being fought: models that were not there when the fight started.
local function newWeakSet() return setmetatable({}, { __mode = "k" }) end

local function snapshotEnemies()
    local set = newWeakSet()
    local root = getEnemiesRoot()
    for _, child in ipairs(root:GetChildren()) do
        if child:IsA("Model") then set[child] = true end
        if child:IsA("Folder") then
            for _, sub in ipairs(child:GetChildren()) do
                if sub:IsA("Model") then set[sub] = true end
            end
        end
    end
    return set
end

local function resetBossStage()
    local B = State.Boss
    B.baseline = newWeakSet()
    B.addSeen = newWeakSet()
    B.addDropped = newWeakSet()
    B.addState = newWeakSet()
    B.fightingAdds = false
    B.stage = "idle"
    B.bossSeenAt = nil
    B.model = nil
    B.chest = nil
    B.victory = false
    B.opened = false
    B.failed = false
    B.engaged = false
    B.notified = false
    B.deadAt = nil
    B.rewardShown = false
    B.clicks = 0
    B.lastClick = 0
    B.idleSince = tick()
    State.Fight = nil
end
resetBossStage()

-- ResourcesGet_Show: reward popup after OpenChest ({items}, {popupId = "chest:<uuid>"})
-- Registered BEFORE MatchResults_Open: once it fires we tap / click until MatchResults_Open arrives.
connectNetworkEvent("ResourcesGet_Show", function(items, info)
    if not State.AutoBoss then return end
    local B = State.Boss
    local popupId = type(info) == "table" and tostring(info.popupId or "") or ""

    if (B.stage == "opening" or B.stage == "chest") and popupId:find("^chest:") then
        B.rewardShown = true
        B.clicks = 0
        B.lastClick = 0
    end
end)

-- MatchResults_OutcomeBanner: ("victory", false) -> boss defeated, go for the chest
connectNetworkEvent("MatchResults_OutcomeBanner", function(outcome)
    if not State.AutoBoss then return end
    local B = State.Boss
    local o = tostring(outcome):lower()

    if o == "victory" then
        if B.stage == "fighting" then
            B.victory = true
        elseif B.stage == "idle" and BOSS_PLACES[game.PlaceId] then
            -- the fight was already over when we looked for the boss: go straight to the chest
            B.stage = "chest"
            B.chestStart = tick()
        end
    elseif o:find("defeat") or o:find("lose") or o:find("fail") then
        if B.stage == "fighting" then
            B.failed = true
            B.stage = "completed"
        end
    end
end)

-- MatchResults_Open: fires after the reward popup was dismissed -> Boss = Completed
connectNetworkEvent("MatchResults_Open", function()
    if not State.AutoBoss then return end
    local B = State.Boss
    if B.stage == "opening" then
        B.opened = true
    end
end)

-- Next mob to kill before the boss (nil when there is none):
--   0) coffins (Snake Ninja), nearest first
--   1) PRIORITY_ENEMIES (marine_phone, then marine_lieutenant) wherever they are, nearest first
--   2) known enemies of the maps (MapEnemies, like Auto Farm, e.g. Marine Lieutenant)
--   3) any other enemy that spawned after the fight started
local function nextAdd(fromPos, now, onlyCoffins)
    local B = State.Boss
    local rootInst = getEnemiesRoot()
    local best, bestDist, bestRank

    local function consider(inst)
        if not inst or not inst:IsA("Model") then return end
        if inst == B.model or B.addDropped[inst] then return end
        if isBossName(inst.Name) then return end
        if onlyCoffins and not isCoffinName(inst.Name) then return end
        if Players:GetPlayerFromCharacter(inst) then return end
        if not isAlive(inst) then return end

        local rank = priorityRank(inst.Name)
        local priority = rank < math.huge
        local known = priority or KnownEnemyNames[inst.Name] == true

        if not known then
            if B.baseline[inst] then return end -- was already there when the fight started

            -- a real enemy has an ECS entity (without the game modules: a Humanoid)
            local isEnemy = entityOfModel(inst) ~= nil
            if not isEnemy and not Mods.Ready and inst:FindFirstChildOfClass("Humanoid") then isEnemy = true end
            if not isEnemy then
                local first = B.addSeen[inst]
                if not first then
                    B.addSeen[inst] = now
                elseif now - first > ADD_SEEN_GRACE then
                    B.addDropped[inst] = true -- effect / prop model, not an enemy
                end
                return
            end
        end

        local state = B.addState[inst]
        if state and now - state.start > (priority and PRIORITY_TIMEOUT or ADD_TIMEOUT) then
            B.addDropped[inst] = true
            return
        end

        local ok, pivot = pcall(function() return inst:GetPivot() end)
        if not ok then return end
        local dist = (pivot.Position - fromPos).Magnitude

        local better
        if not best then
            better = true
        elseif rank ~= bestRank then
            better = rank < bestRank
        else
            better = dist < bestDist
        end
        if better then
            best, bestDist, bestRank = inst, dist, rank
        end
    end

    for _, child in ipairs(rootInst:GetChildren()) do
        consider(child)
        if child:IsA("Folder") then
            for _, sub in ipairs(child:GetChildren()) do consider(sub) end
        end
    end
    for name in pairs(PRIORITY_ENEMIES) do
        consider(workspace:FindFirstChild(name)) -- in case the enemies root is not where they live
    end
    for _, child in ipairs(workspace:GetChildren()) do
        if isCoffinName(child.Name) then consider(child) end -- coffins can spawn straight in workspace
    end
    return best, bestDist
end

-- Go to a spawned mob and send the attack order (re-sent every ADD_REENGAGE seconds)
local function attackAdd(add, root, dist, now)
    local B = State.Boss
    local state = B.addState[add]
    if not state then
        state = { start = now, lastAttack = 0, tries = 0 }
        B.addState[add] = state
    end

    if dist and dist > TELEPORT_MIN_DIST then
        pcall(function() root.CFrame = add:GetPivot() + Vector3.new(0, 3, 0) end)
        task.wait(TELEPORT_SLEEP)
        if not isAlive(add) then return end
    end

    if now - state.lastAttack >= ADD_REENGAGE then
        state.lastAttack = now
        state.tries += 1
        if not attackEnemy(add) and state.tries >= 4 then
            warn("[Seoul Hub] Could not attack " .. add.Name .. ", ignoring it")
            B.addDropped[add] = true
        end
    end
end

local function bossStep()
    local B = State.Boss
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local now = tick()

    ------------------------------------------------ idle
    if B.stage == "idle" then
        if BOSS_PLACES[game.PlaceId] then
            -- boss place: find workspace.<id>_boss
            local boss = findBoss()
            if not boss then
                if now - B.idleSince > IDLE_REENTER and now - B.enterAt > GATE_COOLDOWN then
                    B.enterAt = now
                    returnToOverworld()
                end
                return
            end
            if not root then return end

            -- wait for the PlayEffect "EnemySpawnIntroAnimation" before teleporting to the boss
            -- (falls back after INTRO_FALLBACK seconds, e.g. when the event fired before the script loaded)
            local intro = State.Intro
            B.bossSeenAt = B.bossSeenAt or now
            if not (intro.at > 0 and intro.at >= B.idleSince - 10) then
                if now - B.bossSeenAt < INTRO_FALLBACK then
                    if now - (B.introLog or 0) >= 5 then
                        B.introLog = now
                    end
                    return
                end
            else
            end
            intro.at = 0

            B.model = boss
            B.lastId = bossIdOf(boss) or B.lastId

            -- teleport to the boss, then attack like Auto Farm (attack, wait, claim drops)
            root.CFrame = boss:GetPivot() + Vector3.new(0, 3, 0)
            task.wait(TELEPORT_SLEEP)
            if not isAlive(boss) then return end

            State.Fight = {
                model = boss,
                name = boss.Name,
                start = tick(),
                killed = false,
                killAt = 0,
                lastDropAt = 0,
                dropsSinceKill = false,
                pending = nil,
                isBoss = true,
            }
            B.baseline = snapshotEnemies()
            B.addSeen = newWeakSet()
            B.addDropped = newWeakSet()
            B.addState = newWeakSet()
            B.fightingAdds = false
            B.stage = "fighting"
            B.start = tick()
            B.engaged = false
            B.lastTry = 0
            B.victory = false
            B.rewardShown = false
            B.opened = false
            B.failed = false
            B.deadAt = nil
        else
            -- lobby: enter the boss gate with the selected map id
            local id = (State.BossMap ~= "" and State.BossMap) or B.lastId
            if not id then return end
            if now - B.enterAt < GATE_COOLDOWN then return end
            B.enterAt = now
            enterBossGate(id)
        end
        return
    end

    ------------------------------------------------ fighting
    if B.stage == "fighting" then
        local boss = B.model

        if B.victory then
            B.stage = "chest"
            B.chestStart = now
            return
        end

        if now - B.start > BOSS_TIMEOUT then
            warn("[Seoul Hub] Boss fight timed out")
            B.failed = true
            B.stage = "completed"
            return
        end

        -- mobs that spawn during the fight are killed first
        -- (Snake Ninja: only the coffins come before the boss, the other enemies come after it)
        if boss and isAlive(boss) and root then
            local onlyCoffins = boss.Name == SNAKE_NINJA and not SNAKE_NINJA_ENEMIES_BEFORE_BOSS
            local add, dist = nextAdd(root.Position, now, onlyCoffins)
            if add then
                B.fightingAdds = true
                attackAdd(add, root, dist, now)
                return
            elseif B.fightingAdds then
                B.fightingAdds = false
                pcall(function() root.CFrame = boss:GetPivot() + Vector3.new(0, 3, 0) end)
                task.wait(TELEPORT_SLEEP)
                B.engaged = false -- re-send the attack order on the boss
                B.lastTry = 0
                return
            end
        end

        -- send the attack order (retry until the pack exists), re-send now and then
        if not B.engaged then
            if now - B.lastTry >= 1 then
                B.lastTry = now
                if boss and isAlive(boss) and attackEnemy(boss) then
                    B.engaged = true
                    B.engagedAt = now
                end
            end
        elseif boss and isAlive(boss) and now - B.engagedAt >= BOSS_REENGAGE then
            B.engagedAt = now
            attackEnemy(boss)
        end

        -- boss is gone but no banner yet: give the banner a few seconds, then look for the chest
        if not (boss and isAlive(boss)) then
            if not B.deadAt then
                B.deadAt = now
            end
            if now - B.deadAt > 8 then
                B.stage = "chest"
                B.chestStart = now
                return
            end
        end

        return
    end

    ------------------------------------------------ chest (wait for workspace.Maps.primary.World1Chest)
    if B.stage == "chest" then
        local chest = findChest()
        if not chest then
            -- the chest model may never exist: the run id from the match events is enough
            if now - B.chestStart >= CHEST_GRACE and #chestCandidates(nil) > 0 then
                B.chest = nil
                B.stage = "opening"
                B.openAt = 0
                B.openTries = 0
                B.opened = false
                return
            end
            if now - B.chestStart > CHEST_WAIT then
                warn("[Seoul Hub] Chest not found after the victory")
                B.failed = true
                B.stage = "completed"
            end
            return
        end

        if root then
            pcall(function() root.CFrame = chest:GetPivot() + Vector3.new(0, 3, 0) end)
        end
        B.chest = chest
        B.stage = "opening"
        B.openAt = 0
        B.openTries = 0
        B.opened = false
        return
    end

    ------------------------------------------------ opening (OpenChest -> reward popup -> click -> MatchResults_Open)
    if B.stage == "opening" then
        if B.opened then
            B.stage = "completed"
            return
        end

        -- reward popup is showing: stop re-sending OpenChest, tap / click until MatchResults_Open
        if B.rewardShown then
            if now - B.lastClick >= CLICK_INTERVAL then
                B.lastClick = now
                B.clicks += 1
                clickAnywhere()
            end
            if B.clicks >= CLICK_MAX then
                B.stage = "completed"
            end
            return
        end

        if now - B.openAt < OPEN_RETRY then return end

        if B.openTries >= OPEN_MAX_TRIES then
            warn("[Seoul Hub] Chest did not open, continuing anyway")
            B.failed = true
            B.stage = "completed"
            return
        end

        B.openTries += 1
        B.openAt = now
        openChest(B.chest, B.openTries)
        return
    end

    ------------------------------------------------ completed
    if B.stage == "completed" then
        if not B.notified then
            B.notified = true
            WindUI:Notify({
                Title = "Auto Boss",
                Content = B.failed and "Boss run ended without a clear result."
                    or ("Boss completed!" .. ((B.model and BossDisplayByModel[B.model.Name]) and (" (" .. BossDisplayByModel[B.model.Name] .. ")") or "")),
                Duration = 3,
                Icon = "check",
            })
        end

        if BOSS_PLACES[game.PlaceId] then
            -- boss completed: teleport back to the overworld (retried every GATE_COOLDOWN if it did not go through)
            if now - B.enterAt >= GATE_COOLDOWN then
                B.enterAt = now
                returnToOverworld()
            end
        else
            -- already in the overworld: start over (Auto Boss enters the gate again)
            resetBossStage()
        end
        return
    end
end

task.spawn(function()
    local lastStage
    while State.Running do
        task.wait(0.5)
        if State.AutoBoss then
            local ok, err = pcall(bossStep)
            if not ok then warn("[Seoul Hub] AutoBoss error: " .. tostring(err)) end

            if State.Boss.stage ~= lastStage then
                lastStage = State.Boss.stage
            end
        end
    end
end)

----------------------------------------------------------------
-- Tabs
----------------------------------------------------------------
local MainSection = Window:Section({ Title = "Main", Opened = true })
local AutoTab = MainSection:Tab({ Title = "Auto", Icon = "sparkles", Locked = false })

AutoTab:Section({ Title = "Auto Farm", Box = false, Opened = true })

local EnemyDropdown
local CurrentMap = detectMap()
local SelectedEnemyNames = {}

local function currentEnemyOptions()
    local list = {}
    for _, e in ipairs(MapEnemies[CurrentMap] or {}) do
        table.insert(list, e[1])
    end
    return list
end

local function describeEnemies()
    if CurrentMap == nil then
        return "Map: Unknown" -- unknown map: do not show the selected enemies
    end
    local mapText = MapDisplay[CurrentMap]
    local sel = (#SelectedEnemyNames == 0) and "None" or table.concat(SelectedEnemyNames, ", ")
    return "Map: " .. mapText .. " | Selected: " .. sel
end

local function updateEnemyDesc()
    pcall(function()
        if EnemyDropdown and EnemyDropdown.SetDesc then
            EnemyDropdown:SetDesc(describeEnemies())
        end
    end)
end

-- display names -> farm state (keeps the dropdown order so the rotation is predictable)
local function setEnemySelection(displays)
    local chosen = {}
    for _, d in ipairs(displays) do chosen[d] = true end

    State.TargetNames = {}
    State.TypeOrder = {}
    SelectedEnemyNames = {}

    for _, e in ipairs(AllEnemyList) do
        if chosen[e[1]] and (CurrentMap == nil or e[3] == CurrentMap) then
            State.TargetNames[e[2]] = true
            table.insert(State.TypeOrder, e[2])
            table.insert(SelectedEnemyNames, e[1])
        end
    end

    State.TypeCursor = 1
    State.LastTypeIdx = 1
    updateEnemyDesc()
end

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

-- Map changed (you walked / teleported to another map): swap the enemy list
local function applyMap(id)
    if not id or id == CurrentMap then return end
    CurrentMap = id

    local options = currentEnemyOptions()
    local valid = {}
    for _, o in ipairs(options) do valid[o] = true end

    -- keep only the selected enemies that exist on the new map
    local keep = {}
    for _, d in ipairs(SelectedEnemyNames) do
        if valid[d] then table.insert(keep, d) end
    end

    pcall(function() EnemyDropdown:Refresh(options) end)
    pcall(function()
        if EnemyDropdown.Select then
            EnemyDropdown:Select(keep)
        elseif EnemyDropdown.SetValue then
            EnemyDropdown:SetValue(keep)
        end
    end)
    setEnemySelection(keep)

    WindUI:Notify({
        Title = "Map Detected",
        Content = MapDisplay[id] .. " - enemy list updated.",
        Duration = 3,
        Icon = "map",
    })
end

task.spawn(function()
    while State.Running do
        applyMap(detectMap()) -- ignores nil (loading screens / boss place) and unchanged maps
        task.wait(1.5)
    end
end)

AutoTab:Toggle({
    Title = "Auto Farm",
    Flag = "AutoFarmToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.AutoFarm = state
        State.Fight = nil
        State.TypeCursor = 1
        if state and #State.TypeOrder == 0 then
            WindUI:Notify({
                Title = "Auto Farm",
                Content = "Select at least one enemy first.",
                Duration = 3,
                Icon = "ban",
            })
        end
        if state and not Mods.Ready then
            WindUI:Notify({
                Title = "Auto Farm",
                Content = "Could not load the game modules (Packs / replicator).",
                Duration = 5,
                Icon = "ban",
            })
        end
        if state and State.AutoBoss then
            WindUI:Notify({
                Title = "Auto Farm",
                Content = "Paused while Auto Boss is on.",
                Duration = 3,
                Icon = "info",
            })
        end
    end
})

----------------------------------------------------------------
-- Auto Boss (UI)
----------------------------------------------------------------
AutoTab:Section({ Title = "Auto Boss", Box = false, Opened = true })

local BossDropdown
BossDropdown = AutoTab:Dropdown({
    Title = "Select Boss Map",
    Flag = "BossMapDropdown",
    Desc = "Selected: None",
    Values = BossMapOptions,
    Value = "",
    Callback = function(option)
        local display = normalizeList(option)[1]
        State.BossMap = display and BossIdByDisplay[display] or ""
        pcall(function()
            if BossDropdown and BossDropdown.SetDesc then
                BossDropdown:SetDesc("Selected: " .. (display or "None"))
            end
        end)
    end
})

AutoTab:Toggle({
    Title = "Auto Boss",
    Flag = "AutoBossToggle",
    Icon = "circle-check-big",
    Type = "Checkbox",
    Value = false,
    Callback = function(state)
        State.AutoBoss = state
        resetBossStage()

        if state then
            startSniffer()
            if State.BossMap == "" and not BOSS_PLACES[game.PlaceId] then
                WindUI:Notify({
                    Title = "Auto Boss",
                    Content = "Select a boss map first.",
                    Duration = 3,
                    Icon = "ban",
                })
            end
            if State.AutoFarm then
                WindUI:Notify({
                    Title = "Auto Boss",
                    Content = "Auto Farm is paused while Auto Boss is on.",
                    Duration = 3,
                    Icon = "info",
                })
            end
        end
    end
})

----------------------------------------------------------------
-- RAID CARDS FIX  (one block)
--
-- PASTE THIS inside the Raid `do ... end` section, RIGHT ABOVE the last loop:
--
--     task.spawn(function()
--         while State.Running do
--             task.wait(0.2) -- was 0.5
--             if State.AutoSolo then
--                 local ok, err = pcall(R.step)
--
-- (RaidTab already exists at that point, so the "Dump Cards" button can be added.)
--
-- What it does
--  1) Finds the cards that are REALLY offered (no more random guessing):
--       a) on screen: card names / frames that sit inside a clickable button
--       b) in the server events: an event carrying 2 - 4 card ids = the offer
--  2) Votes with one of those cards (Raid_VoteCard), and presses the card button as a backup
--  3) As soon as the card screen has been visible for CARD_UI_WAIT seconds, it chooses a card
--     (also covers the "8 s without enemies" case when the enemy list is wrong / enemies linger)
--  4) "Dump Cards (F9)" button: prints what the card screen / events look like
----------------------------------------------------------------
do
    local CARD_UI_WAIT = 2 -- seconds the card screen must stay visible before voting

    R.offers = R.offers or {}        -- [eventName] = { cards = {...}, at = tick(), event = name }
    R.loggedOffer = R.loggedOffer or {}
    R.offerUsedAt = R.offerUsedAt or 0

    ------------------------------------------------ cards on screen
    -- every visible card (name text or frame named like the card id) that is inside a clickable button
    function R.uiCards()
        local out, seen = {}, {}
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not pg then return out end

        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("GuiObject") then
                local id
                if d:IsA("TextLabel") or d:IsA("TextButton") then
                    id = CARD_KEY[R.norm(d.Text)]
                end
                id = id or CARD_KEY[R.norm(d.Name)]

                if id and d.Visible and d.AbsoluteSize.X > 0 and R.shown(d, pg) then
                    -- must be clickable: itself or one of its parents is a visible button
                    local btn = d:IsA("GuiButton") and d or d:FindFirstAncestorWhichIsA("GuiButton")
                    if btn and btn.Visible and not seen[btn] then
                        seen[btn] = true
                        table.insert(out, { id = id, button = btn, label = d })
                    end
                end
            end
        end
        return out
    end

    -- keeps the old name working (returns just the ids)
    function R.offeredCards()
        local ids, seen = {}, {}
        for _, c in ipairs(R.uiCards()) do
            if not seen[c.id] then
                seen[c.id] = true
                table.insert(ids, c.id)
            end
        end
        return ids
    end

    function R.pressButton(btn)
        if firesignal then
            for _, sig in ipairs({ btn.MouseButton1Down, btn.MouseButton1Up, btn.MouseButton1Click, btn.Activated }) do
                pcall(firesignal, sig)
            end
        end
        pcall(function()
            local inset = GuiService:GetGuiInset()
            local x = btn.AbsolutePosition.X + btn.AbsoluteSize.X / 2
            local y = btn.AbsolutePosition.Y + btn.AbsoluteSize.Y / 2 + inset.Y
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
            task.wait(0.05)
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
        end)
    end

    ------------------------------------------------ cards from the server events
    -- an event whose arguments contain 2 - 4 different card ids = the card offer
    function R.captureOffer(eventName, args)
        local ids, seen = {}, {}
        local function walk(v, depth)
            if type(v) == "string" then
                local id = CARD_KEY[R.norm(v)]
                if id and not seen[id] then
                    seen[id] = true
                    table.insert(ids, id)
                end
            elseif type(v) == "table" and depth < 4 then
                for k, x in pairs(v) do
                    walk(k, depth + 1)
                    walk(x, depth + 1)
                end
            end
        end
        for i = 1, args.n do walk(args[i], 0) end

        if #ids >= 2 and #ids <= 4 then
            R.offers[eventName] = { cards = ids, at = tick(), event = eventName }
            if not R.loggedOffer[eventName] then
                R.loggedOffer[eventName] = true
                print("[Seoul Hub] card offer candidate: " .. eventName .. " -> " .. table.concat(ids, ", "))
            end
        end
    end

    -- newest unused offer; events named card / vote / offer / choice / pick win over other events
    function R.freshOffer()
        local best, bestPri
        for name, o in pairs(R.offers) do
            if o.at > R.offerUsedAt and tick() - o.at < 60 then
                local n = name:lower()
                local pri = (n:find("card", 1, true) or n:find("vote", 1, true) or n:find("offer", 1, true)
                    or n:find("choice", 1, true) or n:find("pick", 1, true)) and 1 or 0
                if not best or pri > bestPri or (pri == bestPri and o.at > best.at) then
                    best, bestPri = o, pri
                end
            end
        end
        return best
    end

    -- same hook as before + the offer capture
    function R.hook()
        if R.hooked then return end
        R.hooked = true
        task.spawn(function()
            local net = ReplicatedStorage:WaitForChild("Network", 15)
            if not net then return end

            local function hook(remote)
                if not (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then return end
                table.insert(State.Connections, remote.OnClientEvent:Connect(function(...)
                    if not (State.Running and State.AutoSolo) then return end
                    local args = table.pack(...)
                    if remote.Name == "PlayEffect" then R.onPlayEffect(args) end
                    for i = 1, args.n do
                        if remote.Name ~= "AwardDrops" then scanForIds(args[i], remote.Name, 0, "arg" .. i) end
                        R.scanCards(args[i], 0)
                    end
                    if remote.Name ~= "PlayEffect" and remote.Name ~= "AwardDrops" then
                        R.captureOffer(remote.Name, args)
                    end
                end))
            end
            for _, remote in ipairs(net:GetChildren()) do hook(remote) end
            table.insert(State.Connections, net.ChildAdded:Connect(hook))
        end)
    end

    ------------------------------------------------ choose the card
    -- order: cards on screen -> cards from the offer event -> (last resort) random from the whole list
    function R.voteCard()
        local pool, src, byId = nil, nil, {}

        local ui = R.uiCards()
        if #ui > 0 then
            pool = {}
            for _, c in ipairs(ui) do
                if not byId[c.id] then
                    byId[c.id] = c
                    table.insert(pool, c.id)
                end
            end
            src = "on screen"
        else
            local o = R.freshOffer()
            if o then
                pool, src = o.cards, "event " .. o.event
            end
        end
        if not pool then
            pool, src = CARDS, "guess (no card found)"
        end

        R.offerUsedAt = tick()
        local card = pool[math.random(#pool)]
        R.notify("Auto Solo Raid", "Card: " .. card .. " (" .. src .. ")", "info")
        R.fire("Raid_VoteCard", card)

        -- backup: if that card is still on screen a moment later, press its button
        if byId[card] then
            task.delay(1.5, function()
                if not State.Running then return end
                for _, c in ipairs(R.uiCards()) do
                    if c.id == card then
                        R.pressButton(c.button)
                        return
                    end
                end
            end)
        end
    end

    ------------------------------------------------ vote as soon as the card screen shows
    if not R.cardWrapped then
        R.cardWrapped = true
        local origStep = R.step

        R.step = function()
            if State.AutoSolo and R.inRaid() and not R.inTransition
                and (R.stage == "waitSpawn" or R.stage == "fighting") then
                local now = tick()

                if now - (R.uiScanAt or 0) >= 0.5 then
                    R.uiScanAt = now
                    if #R.uiCards() >= 2 then
                        R.cardsSeenAt = R.cardsSeenAt or now
                    else
                        R.cardsSeenAt = nil
                    end
                end

                if R.cardsSeenAt and now - R.cardsSeenAt >= CARD_UI_WAIT then
                    R.cardsSeenAt = nil
                    R.uiScanAt = now + 3 -- the card screen needs a moment to go away
                    R.nextStage()        -- vote a card -> wait -> Raid_ReadyNextStage -> next stage
                    return
                end
            end

            return origStep()
        end
    end

    ------------------------------------------------ debug button
    RaidTab:Button({
        Title = "Dump Cards (F9)",
        Desc = "Prints the card screen and card events. Use it when the cards are on screen.",
        Locked = false,
        Callback = function()
            print("==== [Seoul Hub] Cards ====")

            local ui = R.uiCards()
            print("Cards on screen (inside a button): " .. #ui)
            for _, c in ipairs(ui) do
                print("  " .. c.id .. "\n     label : " .. c.label:GetFullName() .. "\n     button: " .. c.button:GetFullName())
            end

            print("Card events (2 - 4 card ids in one event):")
            local any = false
            for name, o in pairs(R.offers) do
                any = true
                print(("  %s (%.0fs ago): %s"):format(name, tick() - o.at, table.concat(o.cards, ", ")))
            end
            if not any then print("  none yet (turn Auto Solo Raid on before the cards appear)") end

            -- raw: visible texts inside any gui that looks like a card / vote screen
            print("Visible texts in card / vote / raid guis:")
            local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
            local count = 0
            if pg then
                for _, d in ipairs(pg:GetDescendants()) do
                    if count >= 80 then break end
                    if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible and d.Text ~= "" and R.shown(d, pg) then
                        local path = d:GetFullName():lower()
                        if path:find("card") or path:find("vote") or path:find("raid") or path:find("upgrade") or path:find("choose") then
                            count += 1
                            print("  " .. d:GetFullName() .. "  =  " .. d.Text)
                        end
                    end
                end
            end
            R.notify("Dump Cards", #ui .. " card(s) on screen, details in F9.", "info")
        end
    })
end

task.spawn(function()
    while State.Running do
        task.wait(0.2) -- was 0.5
        if State.AutoSolo then
            local ok, err = pcall(R.step)
            if not ok then warn("[Seoul Hub] Raid error: " .. tostring(err)) end
        end
    end
end)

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
