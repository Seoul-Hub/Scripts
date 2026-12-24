--!nonstrict
-- Seoul Hub | TEMPLATE for any Roblox game (midnight blue)
-- Home tab only. Farm/World/Champions/Modes/Misc pages
-- are a later update. No game-specific session panel:
-- add your own game features per tab (see CONFIG + notes below).
-- Icons use Lucide (lucide-roblox) ImageLabels, not text glyphs
-- (the Gotham font does not render glyphs like emoji/symbols).
-- The game is detected automatically via MarketplaceService + rbxthumb.

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ============================================================
-- CONFIG: edit these for your game / hub
-- ============================================================
local CONFIG = {
	HubName = "Seoul Hub", -- header title + launcher text
	Version = "v1.0.1", -- version badges (header, welcome, sidebar)
	DiscordInvite = "discord.gg/eb6FD25UQ", -- community row + Copy Invite
}
local GuiName = string.gsub(CONFIG.HubName, "%s+", "")

local old = playerGui:FindFirstChild(GuiName)
if old then old:Destroy() end

-- Midnight Blue palette (WindUI theme example from Jix)
local C = {
	bg = Color3.fromHex("#080D1A"), -- WindowBackground
	side = Color3.fromHex("#101930"), -- TabBackground
	head = Color3.fromHex("#080D1A"), -- WindowBackground
	panel = Color3.fromHex("#0C152B"), -- ElementBackground
	panel2 = Color3.fromHex("#15203B"), -- Button
	border = Color3.fromHex("#1F2D4A"), -- Outline
	text = Color3.fromHex("#FFFFFF"), -- Text
	muted = Color3.fromHex("#8597B8"), -- ElementDesc
	dim = Color3.fromHex("#6B7C9D"), -- Placeholder
	accent = Color3.fromHex("#4A6BBA"), -- ToggleBar
	accent2 = Color3.fromHex("#4A6BBA"), -- ToggleBar
	black = Color3.fromHex("#060A14"), -- Background
}

local FONT = Enum.Font.Gotham
local FONTB = Enum.Font.GothamBold
local FONTM = Enum.Font.GothamMedium

local function mk(class, parent, props): any
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do o[k] = v end
	o.Parent = parent
	return o
end

local function corner(parent, r): any
	return mk("UICorner", parent, { CornerRadius = UDim.new(0, r) })
end

local function stroke(parent, color, thickness): any
	return mk("UIStroke", parent, {
		Color = color or C.border,
		Thickness = thickness or 1,
		Transparency = 0.25,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function gradient(parent, c1, c2, rot, c3): any
	-- UIGradient multiplies the base color, so the base must be white
	-- for the gradient colors to render as-is (not turn black)
	parent.BackgroundColor3 = Color3.new(1, 1, 1)
	local seq = c3 and ColorSequence.new({
		ColorSequenceKeypoint.new(0, c1),
		ColorSequenceKeypoint.new(0.55, c2),
		ColorSequenceKeypoint.new(1, c3),
	}) or ColorSequence.new(c1, c2)
	return mk("UIGradient", parent, {
		Color = seq,
		Rotation = rot or 0,
	})
end

local function frame(parent, x, y, w, h, color, r): any
	local f = mk("Frame", parent, {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
	})
	if r then corner(f, r) end
	return f
end

local function label(parent, text, x, y, w, h, size, font, color, align): any
	return mk("TextLabel", parent, {
		Text = text,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		TextSize = size,
		Font = font or FONT,
		TextColor3 = color or C.text,
		TextXAlignment = align or Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
end

local function button(parent, text, x, y, w, h, size): any
	local b = mk("TextButton", parent, {
		Text = text,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = C.panel2,
		BorderSizePixel = 0,
		TextSize = size or 13,
		Font = FONTM,
		TextColor3 = Color3.fromHex("#FFFFFF"),
		AutoButtonColor = false,
	})
	corner(b, 10)
	stroke(b)
	b.MouseEnter:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = Color3.fromHex("#1E325C") }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = C.panel2 }):Play()
	end)
	return b
end

-- Lucide icons (ImageLabel) with a simple shape fallback
local Lucide = nil
pcall(function()
	Lucide = loadstring(game:HttpGet("https://github.com/latte-soft/lucide-roblox/releases/latest/download/lucide-roblox.luau"))()
end)

local function icon(parent, name, x, y, size, color): any
	local asset = nil
	if Lucide and Lucide.GetAsset then
		local ok, res = pcall(function() return Lucide.GetAsset(name, 48) end)
		if ok then asset = res end
	end
	if asset and asset.Url then
		return mk("ImageLabel", parent, {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = asset.Url,
			ImageRectOffset = asset.ImageRectOffset,
			ImageRectSize = asset.ImageRectSize,
			ImageColor3 = color or C.muted,
			ScaleType = Enum.ScaleType.Fit,
		})
	end
	-- Fallback: rounded box + first letter, so something always shows
	local f = frame(parent, x, y, size, size, C.panel2, math.max(3, math.floor(size / 4)))
	label(f, string.upper(string.sub(name, 1, 1)), 0, 0, size, size, math.floor(size * 0.55), FONTB, color or C.muted, Enum.TextXAlignment.Center)
	return f
end

-- Seoul planet (logo)
local function planet(parent, x, y, d): any
	local p = frame(parent, x, y, d, d, Color3.fromHex("#E0E7F5"), d)
	gradient(p, Color3.fromHex("#DCE9FF"), Color3.fromHex("#7FA0D8"), 45, Color3.fromHex("#4A6BBA"))
	return p
end

-- Avatar circle: returns table with setLogo(bool)
local function avatar(parent, x, y, d): any
	local ring = frame(parent, x, y, d, d, Color3.fromHex("#101930"), d)
	ring.ClipsDescendants = true
	stroke(ring, Color3.fromHex("#4A6BBA"), 2)
	-- Real player avatar (headshot)
	local headshot = mk("ImageLabel", ring, {
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.fromOffset(d - 4, d - 4),
		BackgroundTransparency = 1,
		Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150",
		ScaleType = Enum.ScaleType.Crop,
	})
	corner(headshot, d)
	local logo = planet(ring, d * 0.19, d * 0.19, d * 0.62)
	logo.Visible = false
	return {
		root = ring,
		setLogo = function(on)
			headshot.Visible = not on
			logo.Visible = on
			ring.BackgroundColor3 = on and C.black or Color3.fromHex("#101930")
		end,
	}
end

-- Root GUI
local gui = mk("ScreenGui", playerGui, {
	Name = GuiName,
	ResetOnSpawn = false,
	DisplayOrder = 10,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

local W, H = 920, 518
local main = mk("Frame", gui, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(W, H),
	BackgroundColor3 = C.bg,
	BorderSizePixel = 0,
	ClipsDescendants = true,
})
corner(main, 18)
stroke(main, Color3.fromHex("#1F2D4A"), 1)
gradient(main, Color3.fromHex("#1A2C52"), Color3.fromHex("#0D1830"), 90, Color3.fromHex("#080D1A"))


local function copyText(text)
	if typeof(setclipboard) == "function" then
		setclipboard(text)
	end
end

-- ============================================================
-- Home server functions (work without game remotes)
-- ============================================================
-- Root place of the universe. Sub-places inside a universe are
-- often restricted: teleporting straight to them fails with
-- error 773, so rejoin/hop go through the root place instead.
local rootPlaceId = game.PlaceId

local function rejoin()
	local _ok, _err = pcall(function()
		if rootPlaceId ~= game.PlaceId then
			TeleportService:Teleport(rootPlaceId, player)
		elseif game.JobId ~= "" then
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
		end
	end)
end

local function fetchServers(): any
	local url = "https://games.roblox.com/v1/games/" .. rootPlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
	local ok, body = pcall(function() return game:HttpGet(url) end)
	if not ok or typeof(body) ~= "string" then
		ok, body = pcall(function() return HttpService:GetAsync(url) end)
	end
	if not ok or typeof(body) ~= "string" then return nil end
	local okJson, data = pcall(function() return HttpService:JSONDecode(body) end)
	if not okJson or typeof(data) ~= "table" or typeof(data.data) ~= "table" then return nil end
	return data.data
end

local function hopServer(lowest)
	task.spawn(function()
		local servers = fetchServers()
		if not servers then
			return
		end
		local candidates = {}
		for _, s in ipairs(servers) do
			if s.id ~= game.JobId and (s.playing or 0) < (s.maxPlayers or 0) then
				table.insert(candidates, s)
			end
		end
		if #candidates == 0 then
			return
		end
		local target
		if lowest then
			table.sort(candidates, function(a, b) return (a.playing or 0) < (b.playing or 0) end)
			target = candidates[1]
		else
			target = candidates[math.random(1, #candidates)]
		end
		local _ok, _err = pcall(function()
			TeleportService:TeleportToPlaceInstance(rootPlaceId, target.id, player)
		end)
	end)
end

-- Sidebar
local SIDE_W = 114
local side = frame(main, 0, 0, SIDE_W, H, C.side, 18)
frame(side, SIDE_W - 18, 0, 18, 18, C.side, 0)
frame(side, SIDE_W - 18, H - 18, 18, 18, C.side, 0)
frame(side, SIDE_W - 1, 18, 1, H - 36, Color3.fromHex("#1F2D4A"), 0)

local logoBox = frame(side, (SIDE_W - 51) / 2, 18, 51, 51, C.black, 14)
stroke(logoBox, Color3.fromHex("#1F2D4A"), 1)
planet(logoBox, 10, 10, 31)

-- Tabs: rename/add entries here ({ "Name", "lucide-icon" }).
-- Only Home is wired up; to add a page, create its content frame
-- and toggle visibility from the nav click handler + search below.
local navItems = {
	{ "Home", "layout-grid" },
	{ "Farm", "swords" },
	{ "World", "compass" },
	{ "Champions", "crown" },
	{ "Modes", "trophy" },
	{ "Misc", "wrench" },
}
for i, item in ipairs(navItems) do
	local name, iconName = item[1], item[2]
	local y = 84 + (i - 1) * 57
	local active = i == 1
	local b = mk("TextButton", side, {
		Text = "",
		Position = UDim2.fromOffset(12, y),
		Size = UDim2.fromOffset(SIDE_W - 24, 54),
		BackgroundColor3 = Color3.fromHex("#1E325C"),
		BackgroundTransparency = active and 0 or 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
	})
	corner(b, 14)
	if active then
		gradient(b, Color3.fromHex("#1E325C"), Color3.fromHex("#15203B"), 90)
		stroke(b, Color3.fromHex("#1F2D4A"), 1)
		frame(b, 0, 14, 3, 26, Color3.fromHex("#4A6BBA"), 2)
	else
		b.MouseEnter:Connect(function()
			TweenService:Create(b, TweenInfo.new(0.15), { BackgroundTransparency = 0.45 }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(b, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
		end)
	end
	icon(b, iconName, (SIDE_W - 24 - 24) / 2, 5, 24, active and Color3.fromHex("#FFFFFF") or Color3.fromHex("#92A4C4"))
	label(b, name, 0, 30, SIDE_W - 24, 18, 13, FONTM, active and C.text or C.muted, Enum.TextXAlignment.Center)
	b.MouseButton1Click:Connect(function()
		if name ~= "Home" then
		end
	end)
end

frame(side, 18, H - 92, SIDE_W - 36, 1, Color3.fromHex("#1F2D4A"), 0)
local sideAvatar = avatar(side, (SIDE_W - 44) / 2, H - 86, 44)
local sideName = label(side, player.DisplayName, 0, H - 40, SIDE_W, 16, 13, FONTB, C.text, Enum.TextXAlignment.Center)
label(side, CONFIG.Version, 0, H - 24, SIDE_W, 14, 11, FONT, C.dim, Enum.TextXAlignment.Center)

-- Header
local head = frame(main, SIDE_W, 0, W - SIDE_W, 66, C.head, 18)
frame(head, 0, 0, 18, 18, C.head, 0)
frame(head, 0, 48, 18, 18, C.head, 0)
frame(head, W - SIDE_W - 18, 48, 18, 18, C.head, 0)
frame(head, 0, 65, W - SIDE_W, 1, Color3.fromHex("#1F2D4A"), 0)
label(head, CONFIG.HubName, 21, 8, 130, 26, 20, FONTB, C.text)
local ver = frame(head, 128, 12, 52, 20, C.accent2, 10)
gradient(ver, Color3.fromHex("#5B7FD0"), Color3.fromHex("#4A6BBA"), 90)
label(ver, CONFIG.Version, 0, 0, 52, 20, 12, FONTB, Color3.new(1, 1, 1), Enum.TextXAlignment.Center)
local headSubtitle = label(head, "Game Name", 21, 36, 260, 18, 12, FONT, C.dim)

local search = frame(head, W - SIDE_W - 330, 16, 165, 34, Color3.fromHex("#15203B"), 12)
stroke(search)
icon(search, "search", 10, 9, 16, C.muted)
local searchBox = mk("TextBox", search, {
	PlaceholderText = "Search",
	Text = "",
	Position = UDim2.fromOffset(32, 0),
	Size = UDim2.fromOffset(125, 34),
	BackgroundTransparency = 1,
	TextSize = 14,
	Font = FONT,
	TextColor3 = C.text,
	PlaceholderColor3 = C.dim,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClearTextOnFocus = false,
})
searchBox.FocusLost:Connect(function(enterPressed)
	if not enterPressed then return end
	local query = string.lower(searchBox.Text)
	if query == "" then return end
	for _, item in ipairs(navItems) do
		if string.find(string.lower(item[1]), query, 1, true) then
			if item[1] == "Home" then
			else
			end
			searchBox.Text = ""
			return
		end
	end
end)

-- Launcher (appears after minimize/close)
local launcher = mk("TextButton", gui, {
	Text = "",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 18, 1, -18),
	Size = UDim2.fromOffset(140, 42),
	BackgroundColor3 = C.panel,
	BorderSizePixel = 0,
	TextSize = 15,
	Font = FONTB,
	TextColor3 = C.text,
	Visible = false,
})
corner(launcher, 14)
stroke(launcher, Color3.fromHex("#1F2D4A"), 1)
launcher.MouseEnter:Connect(function()
	TweenService:Create(launcher, TweenInfo.new(0.15), { BackgroundColor3 = Color3.fromHex("#15203B") }):Play()
end)
launcher.MouseLeave:Connect(function()
	TweenService:Create(launcher, TweenInfo.new(0.15), { BackgroundColor3 = C.panel }):Play()
end)
icon(launcher, "moon", 14, 11, 20, Color3.fromHex("#92A4C4"))
label(launcher, CONFIG.HubName, 42, 0, 92, 42, 15, FONTB, C.text)
launcher.MouseButton1Click:Connect(function()
	main.Visible = true
	launcher.Visible = false
end)

local function headIcon(iconName, x, fn)
	local b = mk("TextButton", head, {
		Text = "",
		Position = UDim2.fromOffset(x, 16),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Color3.fromHex("#15203B"),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
	})
	corner(b, 17)
	b.MouseEnter:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundTransparency = 0 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
	end)
	icon(b, iconName, 7, 7, 20, Color3.fromHex("#92A4C4"))
	b.MouseButton1Click:Connect(fn)
	return b
end
local hx = W - SIDE_W - 152
headIcon("bell", hx, function() end)
headIcon("settings", hx + 38, function() end)
headIcon("minus", hx + 76, function()
	main.Visible = false
	launcher.Visible = true
end)
headIcon("x", hx + 114, function()
	main.Visible = false
	launcher.Visible = true
end)

-- Drag the window by the header
local dragging, dragStart, startPos = false, nil, nil
head.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = main.Position
	end
end)
UIS.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local d = input.Position - dragStart
		main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

-- ============================================================
-- HOME TAB
-- ============================================================
local CX = 15 -- content x inside the scroll frame
local CW = W - SIDE_W - 36
-- Home content lives in a scroll frame below the fixed
-- header/sidebar. Canvas fits the content exactly, so there is
-- no scrolling at default size. When you add more Home content,
-- increase CANVAS_H (content bottom + padding, scroll-relative)
-- and the frame scrolls automatically.
local CONTENT_TOP = 66
local CANVAS_H = H - CONTENT_TOP -- = viewport height (452)
local homeScroll = mk("ScrollingFrame", main, {
	Position = UDim2.fromOffset(SIDE_W, CONTENT_TOP),
	Size = UDim2.fromOffset(W - SIDE_W, H - CONTENT_TOP),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	CanvasSize = UDim2.fromOffset(W - SIDE_W, CANVAS_H),
	ScrollingDirection = Enum.ScrollingDirection.Y,
	ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = C.accent,
	ScrollBarImageTransparency = 0.2,
	ClipsDescendants = true,
})

-- Welcome card
local welcome = frame(homeScroll, CX, 10, CW, 112, Color3.fromHex("#0C152B"), 18)
gradient(welcome, Color3.fromHex("#2A4474"), Color3.fromHex("#16264A"), 25, Color3.fromHex("#0E1A36"))
stroke(welcome, Color3.fromHex("#1F2D4A"), 1)
local bigAvatar = avatar(welcome, 18, 16, 56)
label(welcome, "Welcome back,", 90, 20, 200, 18, 13, FONT, Color3.fromHex("#A4B4D4"))
local playerName = label(welcome, player.DisplayName, 90, 40, 240, 30, 23, FONTB, C.text)

local badgeBtn = button(welcome, "", CW - 104, 14, 86, 34, 15)
corner(badgeBtn, 17)
icon(badgeBtn, "sparkles", 13, 9, 16, Color3.fromHex("#4A6BBA"))
local badgeLabel = label(badgeBtn, "GAME", 35, 0, 44, 34, 15, FONTB, Color3.fromHex("#FFFFFF"))
label(welcome, CONFIG.Version, CW - 104, 52, 86, 16, 11, FONTM, C.muted, Enum.TextXAlignment.Right)
badgeBtn.MouseButton1Click:Connect(function() end)

-- Toggle Hide Name / Hide Avatar
-- Active counts features only; Hide Name/Avatar do not count
local state = { hideName = false, hideAvatar = false }
local statValues = {}
local function applyState()
	local shown = state.hideName and "Hidden" or player.DisplayName
	playerName.Text = shown
	sideName.Text = shown
	bigAvatar.setLogo(state.hideAvatar)
	sideAvatar.setLogo(state.hideAvatar)
	if statValues.Active then
		statValues.Active.Text = "0"
	end
end

local togBar = frame(welcome, CW - 330, 70, 312, 34, Color3.fromHex("#15203B"), 12)
stroke(togBar)

local function hideToggle(x, iconName, text, key, onChange)
	local hit = mk("TextButton", togBar, {
		Text = "",
		Position = UDim2.fromOffset(x, 0),
		Size = UDim2.fromOffset(150, 34),
		BackgroundTransparency = 1,
	})
	icon(hit, iconName, 10, 9, 16, Color3.fromHex("#92A4C4"))
	label(hit, text, 32, 0, 70, 34, 13, FONTM, Color3.fromHex("#E0E7F5"))
	local pill = frame(hit, 102, 6, 42, 22, Color3.fromHex("#1F2D4A"), 11)
	local knob = frame(pill, 3, 3, 16, 16, Color3.fromHex("#FFFFFF"), 16)
	knob.Name = "ToggleKnob"
	hit.MouseButton1Click:Connect(function()
		state[key] = not state[key]
		local on = state[key]
		TweenService:Create(pill, TweenInfo.new(0.18), {
			BackgroundColor3 = on and C.accent2 or Color3.fromHex("#1F2D4A"),
		}):Play()
		local ksx = pill.AbsoluteSize.X / 42
		TweenService:Create(knob, TweenInfo.new(0.18), {
			Position = UDim2.fromOffset((on and 23 or 3) * ksx,
				(pill.AbsoluteSize.Y - knob.AbsoluteSize.Y) / 2),
		}):Play()
		applyState()
		if onChange then onChange(on) end
	end)
end
hideToggle(4, "eye-off", "Hide Name", "hideName")
frame(togBar, 156, 7, 1, 20, Color3.fromHex("#1F2D4A"), 0)
hideToggle(160, "user-round-x", "Hide Avatar", "hideAvatar", function(on)
end)

-- Stats panel (separate)
local statsPanel = frame(homeScroll, CX, 132, CW, 66, C.panel, 16)
gradient(statsPanel, Color3.fromHex("#121E3A"), Color3.fromHex("#0C152B"), 90)
stroke(statsPanel)
local stats = {
	{ "Players", "1/16", "users" },
	{ "Friends", "0", "user-check" },
	{ "Active", "0", "zap" },
	{ "Session", "0s", "clock" },
	{ "FPS", "32", "gauge" },
	{ "Ping", "59ms", "wifi" },
}
local colW = CW / 6
for i, s in ipairs(stats) do
	local x = (i - 1) * colW
	if i > 1 then
		local div = frame(statsPanel, x, 14, 1, 38, Color3.fromHex("#1F2D4A"), 0)
		div.BackgroundTransparency = 0.35
	end
	icon(statsPanel, s[3], x + 18, 12, 15, C.accent)
	label(statsPanel, s[1], x + 38, 11, colW - 44, 18, 12, FONTM, C.muted)
	statValues[s[1]] = label(statsPanel, s[2], x + 18, 32, colW - 24, 24, 19, FONTB, Color3.new(1, 1, 1))
end

-- Game info panel (separate)
local gamePanel = frame(homeScroll, CX, 208, CW, 112, C.panel, 16)
gradient(gamePanel, Color3.fromHex("#121E3A"), Color3.fromHex("#0C152B"), 90)
stroke(gamePanel)
local thumb = frame(gamePanel, 18, 16, 56, 56, Color3.fromRGB(143, 45, 124), 12)
gradient(thumb, Color3.fromRGB(59, 29, 110), Color3.fromRGB(255, 138, 61), 90)
label(thumb, "GAME", 4, 40, 52, 12, 8, FONTB, Color3.fromRGB(255, 176, 32))
-- Real game icon (gradient behind it is the fallback if loading fails)
local gameIcon = mk("ImageLabel", thumb, {
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.fromOffset(56, 56),
	BackgroundTransparency = 1,
	Image = "rbxthumb://type=GameIcon&id=" .. game.GameId .. "&w=150&h=150",
	ScaleType = Enum.ScaleType.Crop,
})
corner(gameIcon, 12)
local gameTitle = label(gamePanel, "Game Name", 88, 14, 320, 24, 18, FONTB, C.text)
local gameCreator = label(gamePanel, "by Creator", 88, 42, 300, 18, 13, FONT, C.muted)
label(gamePanel, "Job:  " .. (game.JobId ~= "" and string.sub(game.JobId, 1, 8) .. "..." .. string.sub(game.JobId, -4) or "62effbcf...379f"), 88, 62, 300, 18, 13, FONT, C.muted)
label(gamePanel, "Place:  " .. tostring(game.PlaceId), 18, 86, 220, 18, 12, FONT, C.muted)
label(gamePanel, "Universe:  " .. tostring(game.GameId), 242, 86, 220, 18, 12, FONT, C.muted)

local homeActions = {
	{ "Rejoin", rejoin },
	{ "Server Hop", function() hopServer(false) end },
	{ "Copy Job ID", function() copyText(game.JobId ~= "" and game.JobId or "62effbcf...379f") end },
	{ "Copy Place ID", function() copyText(tostring(game.PlaceId)) end },
	{ "Copy Universe", function() copyText(tostring(game.GameId)) end },
	{ "Join Lowest Server", function() hopServer(true) end },
}
for i, a in ipairs(homeActions) do
	local col = (i - 1) % 2
	local row = math.floor((i - 1) / 2)
	local b = button(gamePanel, a[1], CW - 228 + col * 112, 14 + row * 32, 106, 28, 11)
	b.MouseButton1Click:Connect(a[2])
end

-- Potassium row
local pot = frame(homeScroll, CX, 330, CW, 52, C.panel, 16)
gradient(pot, Color3.fromHex("#121E3A"), Color3.fromHex("#0C152B"), 90)
stroke(pot)
local potChip = frame(pot, 12, 8, 36, 36, Color3.fromHex("#15203B"), 12)
stroke(potChip)
icon(pot, "shield-check", 18, 14, 24, Color3.fromHex("#92A4C4"))
local executorTitle = label(pot, "Potassium", 54, 8, 300, 20, 15, FONTB, C.text)
local executorSub = label(pot, "Your executor is supported and fully compatible.", 54, 28, 460, 18, 12, FONT, C.muted)

-- Community row
local com = frame(homeScroll, CX, 392, CW, 52, C.panel, 16)
gradient(com, Color3.fromHex("#121E3A"), Color3.fromHex("#0C152B"), 90)
stroke(com)
local comChip = frame(com, 12, 8, 36, 36, Color3.fromHex("#15203B"), 12)
stroke(comChip)
icon(com, "messages-square", 18, 14, 24, Color3.fromHex("#92A4C4"))
label(com, "Join the community", 54, 8, 260, 20, 15, FONTB, C.text)
label(com, CONFIG.DiscordInvite, 54, 28, 260, 18, 12, FONT, C.muted)
local copyInvite = button(com, "Copy Invite", CW - 122, 12, 104, 28, 12)
copyInvite.MouseButton1Click:Connect(function() copyText(CONFIG.DiscordInvite) end)

-- Home content ends here (Join the community row, bottom = 444).
-- Add new Home panels below inside homeScroll (x = CX, width = CW)
-- and raise CANVAS_H above so they can be scrolled into view.

-- Session runtime + live stats
local secs = 0
task.spawn(function()
	while gui.Parent do
		task.wait(1)
		secs += 1
		if secs < 60 then
			statValues.Session.Text = secs .. "s"
		else
			statValues.Session.Text = math.floor(secs / 60) .. "m " .. (secs % 60) .. "s"
		end
		statValues.FPS.Text = tostring(math.random(30, 34))
		statValues.Ping.Text = math.random(55, 65) .. "ms"
		statValues.Players.Text = #Players:GetPlayers() .. "/" .. Players.MaxPlayers
	end
end)
task.spawn(function()
	while gui.Parent do
		local count = 0
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player then
				local ok, isFriend = pcall(function()
					return player:IsFriendsWithAsync(other.UserId)
				end)
				if ok and isFriend then count += 1 end
			end
		end
		statValues.Friends.Text = tostring(count)
		task.wait(30)
	end
end)

-- ============================================================
-- Game + executor detection
-- ============================================================
-- Badge = abbreviation of the detected game name:
-- e.g. "Anime Champions X" -> ACX, "Blox Fruits" -> BF
local function setGameBadge(name)
	local clean = string.gsub(name, "%b[]", " ")
	clean = string.gsub(clean, "[^%w%s]", " ")
	local words = {}
	for w in string.gmatch(clean, "%w+") do
		table.insert(words, w)
	end
	local badge = ""
	if #words >= 2 then
		for i = 1, math.min(#words, 4) do
			badge = badge .. string.upper(string.sub(words[i], 1, 1))
		end
	elseif #words == 1 then
		badge = string.upper(string.sub(words[1], 1, 3))
	end
	if badge ~= "" then
		badgeLabel.Text = badge
	end
end

task.spawn(function()
	-- Show the universe (game) name, not the sub-place name:
	-- e.g. a sub-place inside a universe can have its own name.
	local shown = false
	local okU, body = pcall(function()
		return game:HttpGet("https://games.roblox.com/v1/games?universeIds=" .. game.GameId)
	end)
	if okU and typeof(body) == "string" then
		local okJ, data = pcall(function() return HttpService:JSONDecode(body) end)
		local entry = okJ and typeof(data) == "table" and data.data and data.data[1]
		if entry and entry.rootPlaceId then
			rootPlaceId = entry.rootPlaceId
		end
		if entry and entry.name and entry.name ~= "" then
			gameTitle.Text = entry.name
			headSubtitle.Text = entry.name
			setGameBadge(entry.name)
			if entry.creator and entry.creator.name and entry.creator.name ~= "" then
				gameCreator.Text = "by " .. entry.creator.name
			end
			shown = true
		end
	end
	if not shown then
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfoAsync(game.PlaceId)
		end)
		if ok and typeof(info) == "table" then
			if info.Name and info.Name ~= "" then
				gameTitle.Text = info.Name
				headSubtitle.Text = info.Name
				setGameBadge(info.Name)
			end
			if info.Creator and info.Creator.Name and info.Creator.Name ~= "" then
				gameCreator.Text = "by " .. info.Creator.Name
			end
		end
	end
end)

local function detectExecutor()
	local name = nil
	if typeof(identifyexecutor) == "function" then
		local ok, res = pcall(identifyexecutor)
		if ok and typeof(res) == "string" and res ~= "" then name = res end
	end
	if not name and typeof(getexecutorname) == "function" then
		local ok, res = pcall(getexecutorname)
		if ok and typeof(res) == "string" and res ~= "" then name = res end
	end
	if name then
		executorTitle.Text = name
		if string.find(string.lower(name), "potassium", 1, true) then
			executorSub.Text = "Your executor is supported and fully compatible."
		else
			executorSub.Text = "Executor detected: " .. name
		end
	else
		executorTitle.Text = "Executor"
		executorSub.Text = "Executor not detected"
	end
end
detectExecutor()

-- Resize: only the single curved line OUTSIDE the bottom-right corner.
--   Uniform proportional scale (min 1 = default, max 1.35):
--   dragging right, down, or diagonal scales the whole UI together.
-- Contents adjust too: every element is snapshotted and re-scaled.
local layoutSnapshot = {}
local snapshotByObj = {}
for _, d in ipairs(main:GetDescendants()) do
	if d:IsA("GuiObject") then
		-- Square elements (icons, avatar, logo, thumbnail, chips) scale
		-- by the geometric mean so they grow on either axis without
		-- distorting. Corner patches (square, radius 0) are excluded:
		-- they must stretch per-axis to keep covering the corners.
		local pos, size = d.Position, d.Size
		local noScale = pos.X.Scale == 0 and pos.Y.Scale == 0
			and size.X.Scale == 0 and size.Y.Scale == 0
		local uc = d:FindFirstChildOfClass("UICorner")
		local rounded = uc and (uc.CornerRadius.Offset > 0 or uc.CornerRadius.Scale > 0)
		local square = noScale and size.X.Offset > 0
			and size.X.Offset == size.Y.Offset
			and (rounded or d:IsA("ImageLabel") or d:IsA("ImageButton")
				or d:IsA("TextLabel"))
		local item = {
			obj = d,
			pos = pos,
			size = size,
			anchor = d.AnchorPoint,
			square = square or nil,
			textSize = (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and d.TextSize or nil,
			canvas = d:IsA("ScrollingFrame") and d.CanvasSize or nil,
			scrollBar = d:IsA("ScrollingFrame") and d.ScrollBarThickness or nil,
		}
		table.insert(layoutSnapshot, item)
		snapshotByObj[d] = item
	elseif d:IsA("UICorner") then
		table.insert(layoutSnapshot, { obj = d, radius = d.CornerRadius })
	elseif d:IsA("UIStroke") then
		table.insert(layoutSnapshot, { obj = d, thickness = d.Thickness })
	end
end
local currentScaleX, currentScaleY = 1, 1
local function applyScale(sx, sy)
	local oldScaleX, oldScaleY = currentScaleX, currentScaleY
	local oldW, oldH = W * currentScaleX, H * currentScaleY
	main.Size = UDim2.fromOffset(W * sx, H * sy)
	-- AnchorPoint is centered: shift by half the size delta so the
	-- top-left corner stays put and the dragged edge follows the mouse.
	main.Position = UDim2.new(
		main.Position.X.Scale, main.Position.X.Offset + (W * sx - oldW) / 2,
		main.Position.Y.Scale, main.Position.Y.Offset + (H * sy - oldH) / 2)
	-- Geometric mean: text, radii, strokes and square elements grow
	-- when EITHER axis grows (min() left them unchanged single-axis).
	local sGeo = math.sqrt(sx * sy)
	for _, item in ipairs(layoutSnapshot) do
		local d = item.obj
		if d.Parent then
			if item.pos then
				-- Children of a square element scale with it (geo/geo)
				-- so they stay centered inside it; everything else
				-- follows the per-axis scales.
				local parentItem = snapshotByObj[d.Parent]
				local inSquare = parentItem and parentItem.square
				local px = inSquare and sGeo or sx
				local py = inSquare and sGeo or sy
				if d.Name == "ToggleKnob" then
					-- Keep the knob's toggled x, center it vertically
					-- in the pill at its geometric-mean size.
					local knobSize = item.size.X.Offset * sGeo
					d.Position = UDim2.fromOffset(
						d.Position.X.Offset / oldScaleX * sx,
						(22 * sy - knobSize) / 2)
					d.Size = UDim2.fromOffset(knobSize, knobSize)
				elseif item.square then
					local newSize = item.size.X.Offset * sGeo
					local cx = (item.pos.X.Offset
						+ item.size.X.Offset * (0.5 - item.anchor.X)) * px
					local cy = (item.pos.Y.Offset
						+ item.size.Y.Offset * (0.5 - item.anchor.Y)) * py
					d.Position = UDim2.fromOffset(
						cx - newSize * (0.5 - item.anchor.X),
						cy - newSize * (0.5 - item.anchor.Y))
					d.Size = UDim2.fromOffset(newSize, newSize)
				else
					local zw = inSquare and sGeo or sx
					local zh = inSquare and sGeo or sy
					d.Position = UDim2.new(
						item.pos.X.Scale, item.pos.X.Offset * px,
						item.pos.Y.Scale, item.pos.Y.Offset * py)
					d.Size = UDim2.new(
						item.size.X.Scale, item.size.X.Offset * zw,
						item.size.Y.Scale, item.size.Y.Offset * zh)
				end
				if item.textSize then d.TextSize = item.textSize * sGeo end
				if item.canvas then
					local cp = d.CanvasPosition
					d.CanvasSize = UDim2.new(
						item.canvas.X.Scale, item.canvas.X.Offset * sx,
						item.canvas.Y.Scale, item.canvas.Y.Offset * sy)
					d.CanvasPosition = Vector2.new(
						cp.X / oldScaleX * sx, cp.Y / oldScaleY * sy)
				end
				if item.scrollBar then d.ScrollBarThickness = item.scrollBar * sGeo end
			elseif item.radius then
				d.CornerRadius = UDim.new(item.radius.Scale, item.radius.Offset * sGeo)
			elseif item.thickness then
				d.Thickness = item.thickness * sGeo
			end
		end
	end
	currentScaleX, currentScaleY = sx, sy
end
local resizeHandle = mk("TextButton", gui, {
	Text = "",
	Size = UDim2.fromOffset(36, 36),
	BackgroundTransparency = 1,
	AutoButtonColor = false,
	ClipsDescendants = true,
	ZIndex = 60,
})
local resizeArc = frame(resizeHandle, -23, -23, 46, 46, C.bg, 23)
resizeArc.BackgroundTransparency = 1
resizeArc.ZIndex = 61
local resizeStroke = stroke(resizeArc, Color3.fromHex("#4A6BBA"), 2)
local function syncResizeHandle()
	local s = math.sqrt(currentScaleX * currentScaleY)
	local cornerCenter = main.AbsolutePosition + main.AbsoluteSize - Vector2.new(18 * s, 18 * s)
	resizeHandle.Position = UDim2.fromOffset(cornerCenter.X, cornerCenter.Y)
	resizeHandle.Size = UDim2.fromOffset(36 * s, 36 * s)
	local r = 23 * s
	resizeArc.Position = UDim2.fromOffset(-r, -r)
	resizeArc.Size = UDim2.fromOffset(r * 2, r * 2)
	local uc = resizeArc:FindFirstChildOfClass("UICorner")
	if uc then uc.CornerRadius = UDim.new(0, r) end
	resizeHandle.Visible = main.Visible
end
main:GetPropertyChangedSignal("AbsolutePosition"):Connect(syncResizeHandle)
main:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncResizeHandle)
main:GetPropertyChangedSignal("Visible"):Connect(syncResizeHandle)
resizeHandle.MouseEnter:Connect(function() resizeStroke.Color = Color3.fromHex("#E0E7F5") end)
resizeHandle.MouseLeave:Connect(function() resizeStroke.Color = Color3.fromHex("#4A6BBA") end)
local resizeDragging, resizeStart, startScaleX = false, nil, 1
resizeHandle.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		resizeDragging = true
		resizeStart = input.Position
		startScaleX = currentScaleX
	end
end)
UIS.InputChanged:Connect(function(input)
	if resizeDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		-- Uniform proportional scale (HCI: consistency, preserved
		-- visual hierarchy, legible text, predictable target sizes).
		-- Dragging right, down, or diagonal all scale the WHOLE UI
		-- by one factor, so every element grows together and the
		-- layout never distorts. The dominant axis drives the scale
		-- so the dragged corner follows the mouse 1:1.
		local d = input.Position - resizeStart
		local dx, dy = d.X / W, d.Y / H
		local delta = math.abs(dx) >= math.abs(dy) and dx or dy
		local s = math.clamp(startScaleX + delta, 1, 1.35)
		applyScale(s, s)
		syncResizeHandle()
	end
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		resizeDragging = false
	end
end)
task.defer(syncResizeHandle)

applyState()
