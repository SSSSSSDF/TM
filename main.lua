if getgenv and getgenv().TM_MM2_Unload then
	pcall(getgenv().TM_MM2_Unload)
end

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local CollectionService = game:GetService("CollectionService")
local VirtualUser = game:GetService("VirtualUser")

local DISCORD_INVITE = "https://discord.gg/2n2E8kRNJ"
local DISCORD_CODE = "2n2E8kRNJ"

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Camera = Workspace.CurrentCamera

for _, guiName in ipairs({ "TM_LoaderUI", "TM_DiscordGate" }) do
	local oldGui = playerGui:FindFirstChild(guiName)
	if oldGui then
		oldGui:Destroy()
	end
end

local activeConnections = {}
local trackedESPElements = {}
local tabButtonRefs = {}
local isFlinging = false
local isSyncingUI = false
local ctrls = {}
local mainStarted = false
local fovCircle = nil
local espFolder = nil
local screenGui = nil

local originalLighting = {
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
	GlobalShadows = Lighting.GlobalShadows,
}

local function trackConn(conn)
	table.insert(activeConnections, conn)
	return conn
end

local function isMobileScreen()
	local vp = Camera and Camera.ViewportSize or Vector2.new(1280, 720)
	return UserInputService.TouchEnabled or math.min(vp.X, vp.Y) < 620
end

local function getMainFrameSize(compact)
	local vp = Camera and Camera.ViewportSize or Vector2.new(1280, 720)
	if compact then
		local w = math.clamp(vp.X - 24, 240, 360)
		return UDim2.fromOffset(w, 130)
	end
	local maxW = math.max(290, vp.X - 20)
	local maxH = math.max(240, vp.Y - 24)
	local w = math.min(600, maxW)
	local h = math.min(370, maxH)
	if vp.X < 640 then
		w = math.clamp(vp.X - 18, 290, 520)
		h = math.clamp(vp.Y - 28, 230, 330)
	end
	return UDim2.fromOffset(w, h)
end

local function getGateFrameSize(compact)
	local vp = Camera and Camera.ViewportSize or Vector2.new(1280, 720)
	if compact then
		local w = math.clamp(vp.X - 24, 240, 340)
		return UDim2.fromOffset(w, 86)
	end
	local w = math.min(390, math.max(270, vp.X - 24))
	local h = math.min(215, math.max(195, vp.Y - 32))
	return UDim2.fromOffset(w, h)
end

local function triggerDiscordInviteAuto()
	local copied = false
	if setclipboard then
		pcall(function()
			setclipboard(DISCORD_INVITE)
			copied = true
		end)
	elseif toclipboard then
		pcall(function()
			toclipboard(DISCORD_INVITE)
			copied = true
		end)
	end

	local reqFn = (syn and syn.request)
		or (http and http.request)
		or request
		or (fluxus and fluxus.request)

	local autoOpened = false
	if reqFn then
		pcall(function()
			local res = reqFn({
				Url = "http://127.0.0.1:6463/rpc?v=1",
				Method = "POST",
				Headers = {
					["Content-Type"] = "application/json",
					["Origin"] = "https://discord.com",
				},
				Body = HttpService:JSONEncode({
					cmd = "INVITE_BROWSER",
					args = { code = DISCORD_CODE },
					nonce = HttpService:GenerateGUID(false),
				}),
			})
			if res and (res.StatusCode == 200 or res.Success) then
				autoOpened = true
			end
		end)
	end

	return autoOpened, copied
end

local function makeDraggable(targetGui, handleGui, onClickCallback)
	local dragging = false
	local movedEnough = false
	local dragStart = Vector2.zero
	local startPos = targetGui.Position

	local function isInteractiveDescendant(obj)
		while obj and obj ~= targetGui do
			if obj:IsA("TextButton") or obj:IsA("ImageButton") or obj:IsA("TextBox") then
				return true
			end
			obj = obj.Parent
		end
		return false
	end

	handleGui.InputBegan:Connect(function(input)
		local isPointer = (input.UserInputType == Enum.UserInputType.MouseButton1)
			or (input.UserInputType == Enum.UserInputType.Touch)
		if isPointer then
			if handleGui ~= targetGui and isInteractiveDescendant(input.Target) then
				return
			end
			dragging = true
			movedEnough = false
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startPos = targetGui.Position
		end
	end)

	trackConn(UserInputService.InputChanged:Connect(function(input)
		local isMove = (input.UserInputType == Enum.UserInputType.MouseMovement)
			or (input.UserInputType == Enum.UserInputType.Touch)
		if dragging and isMove then
			local currentPos = Vector2.new(input.Position.X, input.Position.Y)
			local delta = currentPos - dragStart
			if delta.Magnitude > 5 then
				movedEnough = true
			end
			targetGui.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end))

	trackConn(UserInputService.InputEnded:Connect(function(input)
		local isPointerEnd = (input.UserInputType == Enum.UserInputType.MouseButton1)
			or (input.UserInputType == Enum.UserInputType.Touch)
		if dragging and isPointerEnd then
			dragging = false
			if not movedEnough and onClickCallback then
				onClickCallback()
			end
		end
	end))
end

local function styleBrandText(label, fontSize)
	label.Text = "TM"
	label.Font = Enum.Font.GothamBlack
	label.TextSize = fontSize
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeColor3 = Color3.fromRGB(12, 14, 22)
	label.TextStrokeTransparency = 0.25

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(248, 250, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(165, 190, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(95, 130, 255)),
	})
	gradient.Rotation = 90
	gradient.Parent = label
end

local function restoreEnvironmentDefaults()
	pcall(function()
		Lighting.Brightness = originalLighting.Brightness
		Lighting.ClockTime = originalLighting.ClockTime
		Lighting.GlobalShadows = originalLighting.GlobalShadows
	end)
	local char = player.Character
	local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChildWhichIsA("BasePart"))
	if root then
		for _, child in ipairs(root:GetChildren()) do
			if child:IsA("BodyAngularVelocity") then
				pcall(function() child:Destroy() end)
			end
		end
	end
end

if getgenv then
	getgenv().TM_MM2_Unload = function()
		mainStarted = false
		isFlinging = false
		for _, conn in ipairs(activeConnections) do
			pcall(function() conn:Disconnect() end)
		end
		table.clear(activeConnections)
		table.clear(ctrls)
		table.clear(tabButtonRefs)
		for id, obj in pairs(trackedESPElements) do
			pcall(function() obj:Destroy() end)
			trackedESPElements[id] = nil
		end
		if espFolder then
			for _, c in ipairs(espFolder:GetChildren()) do
				pcall(function() c:Destroy() end)
			end
			pcall(function() espFolder:Destroy() end)
			espFolder = nil
		end
		if fovCircle then
			pcall(function() fovCircle:Remove() end)
			fovCircle = nil
		end
		restoreEnvironmentDefaults()
		if screenGui then
			pcall(function() screenGui:Destroy() end)
			screenGui = nil
		end
		local gateGui = playerGui:FindFirstChild("TM_DiscordGate")
		if gateGui then pcall(function() gateGui:Destroy() end) end
	end
end

local function startMainScript()
	if mainStarted then return end
	mainStarted = true

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TM_LoaderUI"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local toggleMenuKey = Enum.KeyCode.RightShift
	local isMinimized = false

	local Config = {
		RoundTimer = true,
		DeathNotifs = true,
		RoleReveals = true,

		AutoShoot = false,
		AimPrediction = true,
		FOVRadius = 160,
		ShowFOV = false,
		KillAura = false,
		AuraRange = 15,
		HitboxExpander = false,
		HitboxSize = 10,

		RoleESP = true,
		ESPDistance = true,
		ESPChams = true,
		GunESP = true,
		CoinESP = true,
		Fullbright = false,

		CoinFarm = false,
		FarmSpeed = 28,
		SafeCoinFarm = true,
		BagFullStop = true,
		CoinBagCap = 40,
		GrabGunAuto = false,
		AntiAFK = true,

		MurdererAvoid = false,
		SafetyRadius = 40,
		SpeedEnabled = false,
		SpeedValue = 24,
		JumpEnabled = false,
		JumpValue = 50,
		InfiniteJump = false,
		Noclip = false,

		FlingPower = 90,
	}

	local DefaultConfig = {}
	for k, v in pairs(Config) do
		DefaultConfig[k] = v
	end

	local CONFIG_FOLDER = "TM_MM2"
	local CONFIG_FILE = CONFIG_FOLDER .. "/mm2_config.json"

	local function LoadSavedConfig()
		if isfile and isfile(CONFIG_FILE) then
			local ok, data = pcall(function()
				return HttpService:JSONDecode(readfile(CONFIG_FILE))
			end)
			if ok and type(data) == "table" then
				for k, v in pairs(data) do
					if Config[k] ~= nil then
						Config[k] = v
					end
				end
			end
		end
	end

	local saveDebounce = false
	local function AutoSaveConfig()
		if not writefile or saveDebounce then return end
		saveDebounce = true
		task.delay(0.25, function()
			saveDebounce = false
			pcall(function()
				if makefolder and not isfolder(CONFIG_FOLDER) then
					makefolder(CONFIG_FOLDER)
				end
				writefile(CONFIG_FILE, HttpService:JSONEncode(Config))
			end)
		end)
	end

	LoadSavedConfig()

	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.Size = getMainFrameSize(false)
	mainFrame.Position = UDim2.fromScale(0.5, 0.5)
	mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	mainFrame.BackgroundColor3 = Color3.fromRGB(16, 18, 26)
	mainFrame.BorderSizePixel = 0
	mainFrame.ClipsDescendants = true
	mainFrame.Parent = screenGui

	local mainCorner = Instance.new("UICorner")
	mainCorner.CornerRadius = UDim.new(0, 10)
	mainCorner.Parent = mainFrame

	local mainStroke = Instance.new("UIStroke")
	mainStroke.Color = Color3.fromRGB(45, 52, 74)
	mainStroke.Thickness = 1
	mainStroke.Parent = mainFrame

	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 38)
	topBar.BackgroundColor3 = Color3.fromRGB(22, 25, 36)
	topBar.BorderSizePixel = 0
	topBar.Parent = mainFrame

	local topCorner = Instance.new("UICorner")
	topCorner.CornerRadius = UDim.new(0, 10)
	topCorner.Parent = topBar

	local brandLabel = Instance.new("TextLabel")
	brandLabel.Name = "BrandLabel"
	brandLabel.Size = UDim2.fromOffset(56, 34)
	brandLabel.Position = UDim2.fromOffset(12, 2)
	brandLabel.BackgroundTransparency = 1
	brandLabel.TextXAlignment = Enum.TextXAlignment.Left
	brandLabel.TextYAlignment = Enum.TextYAlignment.Center
	brandLabel.Parent = topBar
	styleBrandText(brandLabel, 17)

	local resizeBtn = Instance.new("TextButton")
	resizeBtn.Name = "ResizeButton"
	resizeBtn.Size = UDim2.fromOffset(26, 26)
	resizeBtn.Position = UDim2.new(1, -64, 0.5, -13)
	resizeBtn.BackgroundColor3 = Color3.fromRGB(36, 40, 56)
	resizeBtn.BorderSizePixel = 0
	resizeBtn.Text = "-"
	resizeBtn.TextColor3 = Color3.fromRGB(130, 175, 255)
	resizeBtn.TextSize = 15
	resizeBtn.Font = Enum.Font.GothamBold
	resizeBtn.Parent = topBar
	Instance.new("UICorner", resizeBtn).CornerRadius = UDim.new(0, 6)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.fromOffset(26, 26)
	closeBtn.Position = UDim2.new(1, -34, 0.5, -13)
	closeBtn.BackgroundColor3 = Color3.fromRGB(36, 40, 56)
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "×"
	closeBtn.TextColor3 = Color3.fromRGB(240, 240, 245)
	closeBtn.TextSize = 16
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Parent = topBar
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

	local openBtn = Instance.new("TextButton")
	openBtn.Name = "OpenButton"
	openBtn.Size = UDim2.fromOffset(60, 38)
	openBtn.Position = UDim2.new(0, 22, 0.5, -19)
	openBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	openBtn.BackgroundColor3 = Color3.fromRGB(22, 25, 36)
	openBtn.BackgroundTransparency = 0.08
	openBtn.TextXAlignment = Enum.TextXAlignment.Center
	openBtn.TextYAlignment = Enum.TextYAlignment.Center
	openBtn.Visible = false
	openBtn.Parent = screenGui
	styleBrandText(openBtn, 18)

	local openCorner = Instance.new("UICorner")
	openCorner.CornerRadius = UDim.new(0, 9)
	openCorner.Parent = openBtn

	openBtn.MouseEnter:Connect(function()
		TweenService:Create(openBtn, TweenInfo.new(0.15), {
			BackgroundColor3 = Color3.fromRGB(32, 37, 54),
			Size = UDim2.fromOffset(64, 40),
		}):Play()
	end)

	openBtn.MouseLeave:Connect(function()
		TweenService:Create(openBtn, TweenInfo.new(0.15), {
			BackgroundColor3 = Color3.fromRGB(22, 25, 36),
			Size = UDim2.fromOffset(60, 38),
		}):Play()
	end)

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusLabel"
	statusLabel.Size = UDim2.new(1, -24, 0, 18)
	statusLabel.Position = UDim2.new(0, 12, 1, -21)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = "TM UI Ready"
	statusLabel.TextColor3 = Color3.fromRGB(130, 175, 255)
	statusLabel.TextSize = 11
	statusLabel.Font = Enum.Font.Gotham
	statusLabel.TextXAlignment = Enum.TextXAlignment.Right
	statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
	statusLabel.Parent = mainFrame

	local function setStatus(msg)
		statusLabel.Text = msg
	end

	local function setMenuOpen(isOpen)
		mainFrame.Visible = isOpen
		openBtn.Visible = not isOpen
	end

	local sideBar = Instance.new("Frame")
	sideBar.Name = "SideBar"
	sideBar.Size = UDim2.new(0, 96, 1, -66)
	sideBar.Position = UDim2.fromOffset(10, 44)
	sideBar.BackgroundColor3 = Color3.fromRGB(20, 23, 33)
	sideBar.BorderSizePixel = 0
	sideBar.Parent = mainFrame
	Instance.new("UICorner", sideBar).CornerRadius = UDim.new(0, 8)

	local sideScroll = Instance.new("ScrollingFrame")
	sideScroll.Name = "SideScroll"
	sideScroll.Size = UDim2.new(1, 0, 1, 0)
	sideScroll.BackgroundTransparency = 1
	sideScroll.BorderSizePixel = 0
	sideScroll.ScrollBarThickness = 2
	sideScroll.CanvasSize = UDim2.fromOffset(0, 0)
	sideScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sideScroll.Parent = sideBar

	local sideLayout = Instance.new("UIListLayout")
	sideLayout.Padding = UDim.new(0, 5)
	sideLayout.Parent = sideScroll

	local sidePadding = Instance.new("UIPadding")
	sidePadding.PaddingTop = UDim.new(0, 6)
	sidePadding.PaddingLeft = UDim.new(0, 6)
	sidePadding.PaddingRight = UDim.new(0, 6)
	sidePadding.PaddingBottom = UDim.new(0, 6)
	sidePadding.Parent = sideScroll

	local contentFrame = Instance.new("ScrollingFrame")
	contentFrame.Name = "ContentFrame"
	contentFrame.Size = UDim2.new(1, -120, 1, -66)
	contentFrame.Position = UDim2.fromOffset(112, 44)
	contentFrame.BackgroundColor3 = Color3.fromRGB(20, 23, 33)
	contentFrame.BorderSizePixel = 0
	contentFrame.ScrollBarThickness = 4
	contentFrame.CanvasSize = UDim2.fromOffset(0, 0)
	contentFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	contentFrame.Parent = mainFrame
	Instance.new("UICorner", contentFrame).CornerRadius = UDim.new(0, 8)

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.Padding = UDim.new(0, 8)
	contentLayout.Parent = contentFrame

	local contentPadding = Instance.new("UIPadding")
	contentPadding.PaddingTop = UDim.new(0, 10)
	contentPadding.PaddingLeft = UDim.new(0, 10)
	contentPadding.PaddingRight = UDim.new(0, 10)
	contentPadding.PaddingBottom = UDim.new(0, 10)
	contentPadding.Parent = contentFrame

	local function applyResponsiveLayout()
		local compact = isMinimized
		local vp = Camera and Camera.ViewportSize or Vector2.new(1280, 720)
		local smallScreen = (vp.X < 620)
		local sideW = smallScreen and 82 or 96

		mainFrame.Size = getMainFrameSize(compact)
		sideBar.Visible = not compact
		contentFrame.Visible = not compact
		resizeBtn.Text = compact and "+" or "-"

		if not compact then
			sideBar.Size = UDim2.new(0, sideW, 1, -66)
			sideBar.Position = UDim2.fromOffset(10, 44)
			contentFrame.Size = UDim2.new(1, -(sideW + 24), 1, -66)
			contentFrame.Position = UDim2.fromOffset(sideW + 16, 44)
			statusLabel.Size = UDim2.new(1, -24, 0, 18)
			statusLabel.Position = UDim2.new(0, 12, 1, -20)
		else
			statusLabel.Size = UDim2.new(1, -24, 0, 18)
			statusLabel.Position = UDim2.new(0, 12, 1, -22)
		end
	end

	resizeBtn.MouseButton1Click:Connect(function()
		isMinimized = not isMinimized
		applyResponsiveLayout()
		setStatus(isMinimized and "Menu minimized (+ to expand)" or "Menu expanded (- to minimize)")
	end)

	closeBtn.MouseButton1Click:Connect(function()
		setMenuOpen(false)
	end)

	if Camera then
		trackConn(Camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyResponsiveLayout))
	end
	applyResponsiveLayout()

	makeDraggable(mainFrame, mainFrame, nil)
	makeDraggable(openBtn, openBtn, function()
		setMenuOpen(true)
	end)

	espFolder = CoreGui:FindFirstChild("TM_MM2_ESP") or playerGui:FindFirstChild("TM_MM2_ESP")
	if not espFolder then
		espFolder = Instance.new("Folder")
		espFolder.Name = "TM_MM2_ESP"
		pcall(function() espFolder.Parent = CoreGui end)
		if not espFolder.Parent then espFolder.Parent = playerGui end
	end

	local function getRootPart(char)
		if not char then return nil end
		return char:FindFirstChild("HumanoidRootPart")
			or char:FindFirstChild("Torso")
			or char:FindFirstChild("UpperTorso")
			or char:FindFirstChildWhichIsA("BasePart")
	end

	local function getHumanoid(char)
		if not char then return nil end
		return char:FindFirstChildOfClass("Humanoid")
	end

	local function isPlayerAlive(p)
		if not p or not p.Character then return false end
		local hum = getHumanoid(p.Character)
		return hum ~= nil and hum.Health > 0
	end

	local function getPlayerRole(p)
		if not p then return "Innocent" end
		local bp = p:FindFirstChild("Backpack")
		local char = p.Character
		local knife = (bp and bp:FindFirstChild("Knife")) or (char and char:FindFirstChild("Knife"))
		local gun = (bp and bp:FindFirstChild("Gun")) or (char and char:FindFirstChild("Gun"))
		if knife then return "Murderer" end
		if gun then return "Sheriff" end
		return "Innocent"
	end

	local function getRolePlayers()
		local murderer, sheriff = nil, nil
		local innocents = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player and isPlayerAlive(p) then
				local r = getPlayerRole(p)
				if r == "Murderer" then
					murderer = p
				elseif r == "Sheriff" then
					sheriff = p
				else
					table.insert(innocents, p)
				end
			end
		end
		return murderer, sheriff, innocents
	end

	local function getActiveMap()
		for _, c in ipairs(Workspace:GetChildren()) do
			if c:IsA("Model") and not string.find(string.lower(c.Name), "lobby") and not Players:GetPlayerFromCharacter(c) then
				if c:FindFirstChild("Spawns") or c:FindFirstChild("CoinAreas") or c:FindFirstChild("CoinContainer") or c:FindFirstChild("Base") then
					return c
				end
			end
		end
		return nil
	end

	local function getLobbyModel()
		for _, c in ipairs(Workspace:GetChildren()) do
			if c:IsA("Model") and string.find(string.lower(c.Name), "lobby") then
				return c
			end
		end
		return Workspace:FindFirstChild("SummerLobby") or Workspace:FindFirstChild("Lobby")
	end

	local function getAllActiveCoins()
		local coins, seen = {}, {}
		for _, tag in ipairs({ "CoinVisual", "Coin" }) do
			for _, v in ipairs(CollectionService:GetTagged(tag)) do
				if v and v.Parent and not v:GetAttribute("Collected") and not v:GetAttribute("Delete") then
					local part = v:IsA("BasePart") and v or v:FindFirstChildWhichIsA("BasePart")
					if part and not seen[part] and part.Transparency < 0.95 then
						seen[part] = true
						table.insert(coins, part)
					end
				end
			end
		end
		if #coins == 0 then
			local map = getActiveMap()
			local container = map and (map:FindFirstChild("CoinAreas") or map:FindFirstChild("CoinContainer") or map:FindFirstChild("Coins"))
			if container then
				for _, d in ipairs(container:GetDescendants()) do
					if (d:GetAttribute("CoinID") or string.find(string.lower(d.Name), "coin")) and d:IsA("BasePart") and not seen[d] and d.Transparency < 0.95 then
						seen[d] = true
						table.insert(coins, d)
					end
				end
			end
		end
		return coins
	end

	local function getCurrentCoinCount()
		local mg = playerGui:FindFirstChild("MainGUI")
		local gameUi = mg and mg:FindFirstChild("Game")
		local coinBag = gameUi and gameUi:FindFirstChild("CoinBag")
		if coinBag then
			for _, desc in ipairs(coinBag:GetDescendants()) do
				if desc:IsA("TextLabel") and string.find(desc.Text, "/") then
					local current = tonumber(string.match(desc.Text, "(%d+)%s*/"))
					if current then return current end
				end
			end
		end
		return 0
	end

	local function getGunDrop()
		local gd = Workspace:FindFirstChild("GunDrop")
		if gd then return gd end
		local map = getActiveMap()
		if map then
			gd = map:FindFirstChild("GunDrop")
			if gd then return gd end
		end
		return Workspace:FindFirstChild("GunDrop", true)
	end

	local function getGunDropPart(drop)
		if not drop then return nil end
		if drop:IsA("BasePart") then return drop end
		if drop:IsA("Model") or drop:IsA("Folder") or drop:IsA("Tool") then
			local p = drop:FindFirstChild("GunDrop") or drop:FindFirstChild("Handle") or drop.PrimaryPart or drop:FindFirstChildWhichIsA("BasePart")
			if p and p:IsA("BasePart") then return p end
			for _, desc in ipairs(drop:GetDescendants()) do
				if desc:IsA("BasePart") then return desc end
			end
		end
		return nil
	end

	local function interactWithGunDrop(gunPart, gunObj)
		if not gunPart then return end
		local char = player.Character
		local root = getRootPart(char)
		if not root then return end
		local prompt = (gunObj and gunObj:FindFirstChildOfClass("ProximityPrompt"))
			or gunPart:FindFirstChildOfClass("ProximityPrompt")
			or (gunObj and gunObj:FindFirstChildWhichIsA("ProximityPrompt", true))
		if prompt and fireproximityprompt then
			pcall(fireproximityprompt, prompt)
		end
		if firetouchinterest then
			pcall(firetouchinterest, root, gunPart, 0)
			task.wait()
			pcall(firetouchinterest, root, gunPart, 1)
		end
	end

	local Tabs = {}
	local currentTab = "Home"

	local function clearContent()
		table.clear(ctrls)
		for _, child in ipairs(contentFrame:GetChildren()) do
			if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
				child:Destroy()
			end
		end
	end

	local function selectTab(tabName)
		currentTab = tabName
		for name, btn in pairs(tabButtonRefs) do
			local active = (name == tabName)
			TweenService:Create(btn, TweenInfo.new(0.15), {
				BackgroundColor3 = active and Color3.fromRGB(52, 76, 145) or Color3.fromRGB(28, 32, 46),
				TextColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(175, 184, 210),
			}):Play()
		end
		clearContent()
		if Tabs[tabName] then
			Tabs[tabName]()
		end
	end

	local function createTabButton(tabName, displayText)
		local btn = Instance.new("TextButton")
		btn.Name = tabName .. "Tab"
		btn.Size = UDim2.new(1, 0, 0, 30)
		btn.BackgroundColor3 = Color3.fromRGB(28, 32, 46)
		btn.BorderSizePixel = 0
		btn.Text = displayText
		btn.TextColor3 = Color3.fromRGB(175, 184, 210)
		btn.TextSize = 11
		btn.Font = Enum.Font.GothamSemibold
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		btn.Parent = sideScroll
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

		btn.MouseButton1Click:Connect(function()
			selectTab(tabName)
		end)
		tabButtonRefs[tabName] = btn
	end

	local function addToggleRow(configKey, labelText, onChanged)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 36)
		row.BackgroundColor3 = Color3.fromRGB(27, 31, 45)
		row.BorderSizePixel = 0
		row.Parent = contentFrame
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -66, 1, 0)
		lbl.Position = UDim2.fromOffset(10, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = labelText
		lbl.TextColor3 = Color3.fromRGB(235, 238, 248)
		lbl.TextSize = 11
		lbl.Font = Enum.Font.Gotham
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.Parent = row

		local switchBtn = Instance.new("TextButton")
		switchBtn.Size = UDim2.fromOffset(44, 22)
		switchBtn.Position = UDim2.new(1, -52, 0.5, -11)
		switchBtn.BorderSizePixel = 0
		switchBtn.Text = ""
		switchBtn.Parent = row
		Instance.new("UICorner", switchBtn).CornerRadius = UDim.new(1, 0)

		local knob = Instance.new("Frame")
		knob.Size = UDim2.fromOffset(16, 16)
		knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		knob.BorderSizePixel = 0
		knob.Parent = switchBtn
		Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

		local function applyState(state, animate)
			local bgCol = state and Color3.fromRGB(95, 130, 255) or Color3.fromRGB(48, 54, 76)
			local knobPos = state and UDim2.new(1, -19, 0.5, -8) or UDim2.fromOffset(3, 3)
			if animate then
				TweenService:Create(switchBtn, TweenInfo.new(0.15), { BackgroundColor3 = bgCol }):Play()
				TweenService:Create(knob, TweenInfo.new(0.15), { Position = knobPos }):Play()
			else
				switchBtn.BackgroundColor3 = bgCol
				knob.Position = knobPos
			end
		end

		applyState(Config[configKey], false)

		ctrls[configKey] = function(val)
			applyState(val, false)
		end

		switchBtn.MouseButton1Click:Connect(function()
			local nextVal = not Config[configKey]
			Config[configKey] = nextVal
			applyState(nextVal, true)
			AutoSaveConfig()
			setStatus(labelText .. ": " .. (nextVal and "ON" or "OFF"))
			if not isSyncingUI and onChanged then
				onChanged(nextVal)
			end
		end)
	end

	local function addStepperRow(configKey, labelText, step, minVal, maxVal, onStep)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 36)
		row.BackgroundColor3 = Color3.fromRGB(27, 31, 45)
		row.BorderSizePixel = 0
		row.Parent = contentFrame
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -112, 1, 0)
		lbl.Position = UDim2.fromOffset(10, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = string.format("%s: %d", labelText, Config[configKey])
		lbl.TextColor3 = Color3.fromRGB(235, 238, 248)
		lbl.TextSize = 11
		lbl.Font = Enum.Font.Gotham
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.Parent = row

		local minusBtn = Instance.new("TextButton")
		minusBtn.Size = UDim2.fromOffset(26, 24)
		minusBtn.Position = UDim2.new(1, -88, 0.5, -12)
		minusBtn.BackgroundColor3 = Color3.fromRGB(42, 48, 68)
		minusBtn.BorderSizePixel = 0
		minusBtn.Text = "-"
		minusBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
		minusBtn.TextSize = 14
		minusBtn.Font = Enum.Font.GothamBold
		minusBtn.Parent = row
		Instance.new("UICorner", minusBtn).CornerRadius = UDim.new(0, 5)

		local plusBtn = Instance.new("TextButton")
		plusBtn.Size = UDim2.fromOffset(26, 24)
		plusBtn.Position = UDim2.new(1, -34, 0.5, -12)
		plusBtn.BackgroundColor3 = Color3.fromRGB(52, 76, 145)
		plusBtn.BorderSizePixel = 0
		plusBtn.Text = "+"
		plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		plusBtn.TextSize = 14
		plusBtn.Font = Enum.Font.GothamBold
		plusBtn.Parent = row
		Instance.new("UICorner", plusBtn).CornerRadius = UDim.new(0, 5)

		local valLabel = Instance.new("TextLabel")
		valLabel.Size = UDim2.fromOffset(26, 24)
		valLabel.Position = UDim2.new(1, -61, 0.5, -12)
		valLabel.BackgroundTransparency = 1
		valLabel.Text = tostring(Config[configKey])
		valLabel.TextColor3 = Color3.fromRGB(130, 175, 255)
		valLabel.TextSize = 11
		valLabel.Font = Enum.Font.GothamBold
		valLabel.Parent = row

		local function applyVal(val)
			lbl.Text = string.format("%s: %d", labelText, val)
			valLabel.Text = tostring(val)
		end

		ctrls[configKey] = function(val)
			applyVal(val)
		end

		local function applyDelta(delta)
			local nextVal = math.clamp(Config[configKey] + delta, minVal, maxVal)
			Config[configKey] = nextVal
			applyVal(nextVal)
			AutoSaveConfig()
			setStatus(labelText .. ": " .. tostring(nextVal))
			if not isSyncingUI and onStep then
				onStep(nextVal)
			end
		end

		minusBtn.MouseButton1Click:Connect(function() applyDelta(-step) end)
		plusBtn.MouseButton1Click:Connect(function() applyDelta(step) end)
	end

	local function addActionRow(buttonText, onClick)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, 0, 0, 36)
		btn.BackgroundColor3 = Color3.fromRGB(45, 66, 128)
		btn.BorderSizePixel = 0
		btn.Text = buttonText
		btn.TextColor3 = Color3.fromRGB(245, 248, 255)
		btn.TextSize = 11
		btn.Font = Enum.Font.GothamSemibold
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		btn.Parent = contentFrame
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

		btn.MouseButton1Click:Connect(onClick)
	end

	local function syncCurrentTabUI()
		isSyncingUI = true
		for k, fn in pairs(ctrls) do
			if Config[k] ~= nil then
				pcall(fn, Config[k])
			end
		end
		isSyncingUI = false
	end

	Tabs["Home"] = function()
		addToggleRow("RoundTimer", "Round Status & Alerts", nil)
		addToggleRow("DeathNotifs", "Elimination Notifications", nil)
		addToggleRow("RoleReveals", "Role Reveal Alerts", nil)
		addActionRow("Reset Config to Defaults", function()
			for k, v in pairs(DefaultConfig) do
				Config[k] = v
			end
			AutoSaveConfig()
			syncCurrentTabUI()
			setStatus("Config reset to defaults")
		end)
	end

	Tabs["Combat"] = function()
		addToggleRow("AutoShoot", "Auto Shoot Target", nil)
		addToggleRow("AimPrediction", "Aim Prediction", nil)
		addToggleRow("ShowFOV", "Show Aim FOV", nil)
		addStepperRow("FOVRadius", "FOV Radius", 20, 50, 450, nil)
		addToggleRow("KillAura", "Knife Kill Aura", nil)
		addStepperRow("AuraRange", "Aura Range", 2, 5, 35, nil)
		addToggleRow("HitboxExpander", "Hitbox Expander", nil)
		addStepperRow("HitboxSize", "Hitbox Size", 1, 4, 20, nil)
	end

	Tabs["Visuals"] = function()
		addToggleRow("RoleESP", "Role ESP (Murderer / Sheriff)", nil)
		addToggleRow("ESPDistance", "Show Distance", nil)
		addToggleRow("ESPChams", "Highlight Chams", nil)
		addToggleRow("GunESP", "Dropped Gun ESP", nil)
		addToggleRow("CoinESP", "Coins ESP", nil)
		addToggleRow("Fullbright", "Fullbright Lighting", function(enabled)
			if not enabled then
				Lighting.Brightness = originalLighting.Brightness
				Lighting.ClockTime = originalLighting.ClockTime
				Lighting.GlobalShadows = originalLighting.GlobalShadows
			end
		end)
	end

	Tabs["Farm"] = function()
		addToggleRow("CoinFarm", "Coin Farm Loop", nil)
		addStepperRow("FarmSpeed", "Farm Speed", 2, 12, 60, nil)
		addToggleRow("SafeCoinFarm", "Evade Murderer While Farming", nil)
		addToggleRow("BagFullStop", "Stop When Bag Full", nil)
		addStepperRow("CoinBagCap", "Coin Bag Cap", 5, 10, 100, nil)
		addToggleRow("GrabGunAuto", "Auto Grab Dropped Gun", nil)
		addToggleRow("AntiAFK", "Anti-AFK Protection", nil)
	end

	Tabs["Survival"] = function()
		addToggleRow("MurdererAvoid", "Avoid Murderer", nil)
		addStepperRow("SafetyRadius", "Safety Radius", 5, 15, 80, nil)
		addToggleRow("SpeedEnabled", "Custom WalkSpeed", nil)
		addStepperRow("SpeedValue", "WalkSpeed", 2, 16, 60, nil)
		addToggleRow("JumpEnabled", "Custom JumpPower", nil)
		addStepperRow("JumpValue", "JumpPower", 5, 50, 140, nil)
		addToggleRow("InfiniteJump", "Infinite Jump", nil)
		addToggleRow("Noclip", "NoClip", nil)
	end

	Tabs["Teleports"] = function()
		addActionRow("Teleport to Sheriff", function()
			local _, sheriff = getRolePlayers()
			local sRoot = sheriff and getRootPart(sheriff.Character)
			local myRoot = getRootPart(player.Character)
			if sRoot and myRoot then
				myRoot.CFrame = sRoot.CFrame * CFrame.new(0, 2, 4)
				setStatus("Teleported to Sheriff: " .. sheriff.Name)
			else
				setStatus("No Sheriff found")
			end
		end)

		addActionRow("Teleport to Dropped Gun", function()
			local drop = getGunDrop()
			local part = getGunDropPart(drop)
			local myRoot = getRootPart(player.Character)
			if part and myRoot then
				myRoot.CFrame = part.CFrame + Vector3.new(0, 2, 0)
				interactWithGunDrop(part, drop)
				setStatus("Teleported to Dropped Gun")
			else
				setStatus("No dropped gun found")
			end
		end)

		addActionRow("Teleport to Lobby", function()
			local lobby = getLobbyModel()
			local myRoot = getRootPart(player.Character)
			local spawnPart = lobby and (lobby:FindFirstChildWhichIsA("SpawnLocation", true) or lobby:FindFirstChildWhichIsA("BasePart", true))
			if spawnPart and myRoot then
				myRoot.CFrame = spawnPart.CFrame + Vector3.new(0, 3, 0)
				setStatus("Teleported to Lobby")
			else
				setStatus("Lobby not found")
			end
		end)
	end

	Tabs["Trolling"] = function()
		addStepperRow("FlingPower", "Fling Power", 10, 30, 180, nil)
		addActionRow("Fling Murderer", function()
			local murd = getRolePlayers()
			local mRoot = murd and getRootPart(murd.Character)
			local myRoot = getRootPart(player.Character)
			if mRoot and myRoot and not isFlinging then
				isFlinging = true
				local orig = myRoot.CFrame
				local bav = Instance.new("BodyAngularVelocity")
				bav.AngularVelocity = Vector3.new(0, Config.FlingPower * 12, 0)
				bav.MaxTorque = Vector3.new(1e7, 1e7, 1e7)
				bav.Parent = myRoot
				for _ = 1, 14 do
					if not mainStarted or not mRoot.Parent or not myRoot.Parent then break end
					myRoot.CFrame = mRoot.CFrame
					task.wait(0.05)
				end
				pcall(function() bav:Destroy() end)
				if myRoot and myRoot.Parent and mainStarted then
					myRoot.CFrame = orig
				end
				isFlinging = false
				setStatus("Fling executed")
			else
				setStatus("Murderer not available")
			end
		end)
	end

	Tabs["Misc"] = function()
		addActionRow("Rejoin Server", function()
			setStatus("Rejoining server...")
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
		end)
	end

	createTabButton("Home", "Home")
	createTabButton("Combat", "Combat")
	createTabButton("Visuals", "Visuals")
	createTabButton("Farm", "Farm")
	createTabButton("Survival", "Survival")
	createTabButton("Teleports", "Teleports")
	createTabButton("Trolling", "Trolling")
	createTabButton("Misc", "Misc")

	fovCircle = Drawing and Drawing.new and Drawing.new("Circle")
	if fovCircle then
		fovCircle.Thickness = 1.5
		fovCircle.NumSides = 64
		fovCircle.Filled = false
		fovCircle.Color = Color3.fromRGB(130, 175, 255)
		fovCircle.Visible = false
	end

	local function refreshRoleESP()
		for id, obj in pairs(trackedESPElements) do
			pcall(function() obj:Destroy() end)
			trackedESPElements[id] = nil
		end
		if espFolder then
			for _, c in ipairs(espFolder:GetChildren()) do
				pcall(function() c:Destroy() end)
			end
		end
		if not Config.RoleESP or not espFolder then return end

		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player and isPlayerAlive(plr) and plr.Character then
				local role = getPlayerRole(plr)
				local col = (role == "Murderer" and Color3.fromRGB(255, 70, 90))
					or (role == "Sheriff" and Color3.fromRGB(75, 165, 255))
					or Color3.fromRGB(85, 220, 135)

				if Config.ESPChams then
					local hl = Instance.new("Highlight")
					hl.Name = "RoleESP_HL_" .. plr.Name
					hl.Adornee = plr.Character
					hl.FillColor = col
					hl.OutlineColor = Color3.fromRGB(255, 255, 255)
					hl.FillTransparency = 0.55
					hl.Parent = espFolder
					trackedESPElements[hl.Name] = hl
				end

				local head = plr.Character:FindFirstChild("Head")
				if head then
					local bb = Instance.new("BillboardGui")
					bb.Name = "RoleESP_Tag_" .. plr.Name
					bb.Adornee = head
					bb.Size = UDim2.fromOffset(165, 24)
					bb.StudsOffset = Vector3.new(0, 2.2, 0)
					bb.AlwaysOnTop = true
					bb.Parent = espFolder
					trackedESPElements[bb.Name] = bb

					local lbl = Instance.new("TextLabel")
					lbl.Size = UDim2.fromScale(1, 1)
					lbl.BackgroundTransparency = 1
					lbl.Font = Enum.Font.GothamBold
					lbl.Text = string.format("%s [%s]", plr.Name, role)
					lbl.TextColor3 = col
					lbl.TextStrokeTransparency = 0.25
					lbl.TextSize = 11
					lbl.Parent = bb
				end
			end
		end
	end

	local lastCoinStep = 0
	local function stepCoinFarm()
		if not Config.CoinFarm or (os.clock() - lastCoinStep) < 0.28 then return end
		local myRoot = getRootPart(player.Character)
		local hum = getHumanoid(player.Character)
		if not (myRoot and hum and hum.Health > 0) then return end

		if Config.BagFullStop and getCurrentCoinCount() >= Config.CoinBagCap then
			return
		end

		local murd = getRolePlayers()
		local murdRoot = murd and getRootPart(murd.Character)
		local coins = getAllActiveCoins()
		local bestCoin = nil
		local bestDist = math.huge

		for _, cPart in ipairs(coins) do
			local dist = (cPart.Position - myRoot.Position).Magnitude
			local safe = not (Config.SafeCoinFarm and murdRoot and (cPart.Position - murdRoot.Position).Magnitude < Config.SafetyRadius)
			if safe and dist < bestDist then
				bestDist = dist
				bestCoin = cPart
			end
		end

		if bestCoin then
			lastCoinStep = os.clock()
			hum.WalkSpeed = math.max(hum.WalkSpeed, Config.FarmSpeed)
			hum:MoveTo(bestCoin.Position)
		end
	end

	trackConn(player.Idled:Connect(function()
		if Config.AntiAFK then
			pcall(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.zero)
			end)
		end
	end))

	trackConn(UserInputService.JumpRequest:Connect(function()
		if Config.InfiniteJump then
			local hum = getHumanoid(player.Character)
			if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
		end
	end))

	trackConn(UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == toggleMenuKey then
			setMenuOpen(not mainFrame.Visible)
		end
	end))

	trackConn(RunService.Heartbeat:Connect(function()
		if not mainStarted then return end
		local char = player.Character
		local hum = getHumanoid(char)
		if hum then
			if Config.SpeedEnabled and not Config.CoinFarm then
				hum.WalkSpeed = Config.SpeedValue
			end
			if Config.JumpEnabled then
				hum.UseJumpPower = true
				hum.JumpPower = Config.JumpValue
			end
		end

		if Config.Noclip and char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					part.CanCollide = false
				end
			end
		end

		if Config.Fullbright then
			Lighting.Brightness = 2.5
			Lighting.ClockTime = 14
			Lighting.GlobalShadows = false
		end

		stepCoinFarm()
	end))

	trackConn(RunService.RenderStepped:Connect(function()
		if fovCircle then
			fovCircle.Visible = Config.ShowFOV
			if Config.ShowFOV then
				local mousePos = UserInputService:GetMouseLocation()
				fovCircle.Position = Vector2.new(mousePos.X, mousePos.Y)
				fovCircle.Radius = Config.FOVRadius
			end
		end
	end))

	task.spawn(function()
		while mainStarted and screenGui and screenGui.Parent do
			task.wait(0.75)
			if mainStarted then
				refreshRoleESP()
			end
		end
	end)

	selectTab("Home")
	setStatus(isMobileScreen() and "TM Mobile UI Ready" or "TM UI Ready | RightShift to toggle")
end

-- شاشة إلزام الدخول لسيرفر الدسكورد قبل تشغيل السكربت
local gateGui = Instance.new("ScreenGui")
gateGui.Name = "TM_DiscordGate"
gateGui.ResetOnSpawn = false
gateGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gateGui.Parent = playerGui

local gateMinimized = false

local gateFrame = Instance.new("Frame")
gateFrame.Name = "GateFrame"
gateFrame.Size = getGateFrameSize(false)
gateFrame.Position = UDim2.fromScale(0.5, 0.5)
gateFrame.AnchorPoint = Vector2.new(0.5, 0.5)
gateFrame.BackgroundColor3 = Color3.fromRGB(16, 18, 26)
gateFrame.BorderSizePixel = 0
gateFrame.ClipsDescendants = true
gateFrame.Parent = gateGui
Instance.new("UICorner", gateFrame).CornerRadius = UDim.new(0, 10)

local gateStroke = Instance.new("UIStroke")
gateStroke.Color = Color3.fromRGB(45, 52, 74)
gateStroke.Thickness = 1
gateStroke.Parent = gateFrame

local gateTop = Instance.new("Frame")
gateTop.Size = UDim2.new(1, 0, 0, 38)
gateTop.BackgroundColor3 = Color3.fromRGB(22, 25, 36)
gateTop.BorderSizePixel = 0
gateTop.Parent = gateFrame
Instance.new("UICorner", gateTop).CornerRadius = UDim.new(0, 10)

local gateBrand = Instance.new("TextLabel")
gateBrand.Size = UDim2.fromOffset(44, 34)
gateBrand.Position = UDim2.fromOffset(10, 2)
gateBrand.BackgroundTransparency = 1
gateBrand.TextXAlignment = Enum.TextXAlignment.Left
gateBrand.Parent = gateTop
styleBrandText(gateBrand, 17)

local gateTitle = Instance.new("TextLabel")
gateTitle.Size = UDim2.new(1, -124, 1, 0)
gateTitle.Position = UDim2.fromOffset(44, 0)
gateTitle.BackgroundTransparency = 1
gateTitle.Text = "DISCORD REQUIRED"
gateTitle.TextColor3 = Color3.fromRGB(235, 238, 248)
gateTitle.TextSize = 11
gateTitle.Font = Enum.Font.GothamBold
gateTitle.TextXAlignment = Enum.TextXAlignment.Left
gateTitle.TextTruncate = Enum.TextTruncate.AtEnd
gateTitle.Parent = gateTop

local gateResize = Instance.new("TextButton")
gateResize.Size = UDim2.fromOffset(26, 26)
gateResize.Position = UDim2.new(1, -64, 0.5, -13)
gateResize.BackgroundColor3 = Color3.fromRGB(36, 40, 56)
gateResize.BorderSizePixel = 0
gateResize.Text = "-"
gateResize.TextColor3 = Color3.fromRGB(130, 175, 255)
gateResize.TextSize = 15
gateResize.Font = Enum.Font.GothamBold
gateResize.Parent = gateTop
Instance.new("UICorner", gateResize).CornerRadius = UDim.new(0, 6)

local gateClose = Instance.new("TextButton")
gateClose.Size = UDim2.fromOffset(26, 26)
gateClose.Position = UDim2.new(1, -34, 0.5, -13)
gateClose.BackgroundColor3 = Color3.fromRGB(36, 40, 56)
gateClose.BorderSizePixel = 0
gateClose.Text = "×"
gateClose.TextColor3 = Color3.fromRGB(240, 240, 245)
gateClose.TextSize = 16
gateClose.Font = Enum.Font.GothamBold
gateClose.Parent = gateTop
Instance.new("UICorner", gateClose).CornerRadius = UDim.new(0, 6)

local descLabel = Instance.new("TextLabel")
descLabel.Size = UDim2.new(1, -28, 0, 44)
descLabel.Position = UDim2.fromOffset(14, 44)
descLabel.BackgroundTransparency = 1
descLabel.Text = "لازم تدخل سيرفر الدسكورد الأول عشان يفتح السكربت.\nاضغط Invite لفتح الدعوة ونسخ الرابط، ثم اضغط تحقق."
descLabel.TextColor3 = Color3.fromRGB(190, 198, 222)
descLabel.TextSize = 11
descLabel.Font = Enum.Font.Gotham
descLabel.TextWrapped = true
descLabel.Parent = gateFrame

local linkBox = Instance.new("TextBox")
linkBox.Size = UDim2.new(1, -28, 0, 28)
linkBox.Position = UDim2.fromOffset(14, 94)
linkBox.BackgroundColor3 = Color3.fromRGB(24, 28, 40)
linkBox.BorderSizePixel = 0
linkBox.Text = DISCORD_INVITE
linkBox.TextColor3 = Color3.fromRGB(130, 175, 255)
linkBox.TextSize = 11
linkBox.Font = Enum.Font.GothamMedium
linkBox.ClearTextOnFocus = false
linkBox.TextEditable = false
linkBox.Parent = gateFrame
Instance.new("UICorner", linkBox).CornerRadius = UDim.new(0, 6)

local inviteBtn = Instance.new("TextButton")
inviteBtn.Size = UDim2.new(0.48, -18, 0, 34)
inviteBtn.Position = UDim2.fromOffset(14, 132)
inviteBtn.BackgroundColor3 = Color3.fromRGB(42, 48, 68)
inviteBtn.BorderSizePixel = 0
inviteBtn.Text = "Invite"
inviteBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
inviteBtn.TextSize = 12
inviteBtn.Font = Enum.Font.GothamBold
inviteBtn.Parent = gateFrame
Instance.new("UICorner", inviteBtn).CornerRadius = UDim.new(0, 6)

local verifyBtn = Instance.new("TextButton")
verifyBtn.Size = UDim2.new(0.48, -18, 0, 34)
verifyBtn.Position = UDim2.new(0.52, 4, 0, 132)
verifyBtn.BackgroundColor3 = Color3.fromRGB(52, 76, 145)
verifyBtn.BorderSizePixel = 0
verifyBtn.Text = "Joined - Unlock"
verifyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
verifyBtn.TextSize = 12
verifyBtn.Font = Enum.Font.GothamBold
verifyBtn.Parent = gateFrame
Instance.new("UICorner", verifyBtn).CornerRadius = UDim.new(0, 6)

local gateStatus = Instance.new("TextLabel")
gateStatus.Size = UDim2.new(1, -28, 0, 18)
gateStatus.Position = UDim2.fromOffset(14, 174)
gateStatus.BackgroundTransparency = 1
gateStatus.Text = "Waiting for Discord verification..."
gateStatus.TextColor3 = Color3.fromRGB(145, 155, 185)
gateStatus.TextSize = 10
gateStatus.Font = Enum.Font.Gotham
gateStatus.TextTruncate = Enum.TextTruncate.AtEnd
gateStatus.Parent = gateFrame

local function applyGateLayout()
	gateFrame.Size = getGateFrameSize(gateMinimized)
	gateResize.Text = gateMinimized and "+" or "-"
	descLabel.Visible = not gateMinimized
	linkBox.Visible = not gateMinimized
	inviteBtn.Visible = not gateMinimized
	verifyBtn.Visible = not gateMinimized
	if gateMinimized then
		gateStatus.Size = UDim2.new(1, -24, 0, 20)
		gateStatus.Position = UDim2.fromOffset(12, 50)
	else
		gateStatus.Size = UDim2.new(1, -28, 0, 18)
		gateStatus.Position = UDim2.fromOffset(14, 174)
	end
end

gateResize.MouseButton1Click:Connect(function()
	gateMinimized = not gateMinimized
	applyGateLayout()
end)

if Camera then
	trackConn(Camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyGateLayout))
end
applyGateLayout()

makeDraggable(gateFrame, gateFrame, nil)

inviteBtn.MouseButton1Click:Connect(function()
	local autoOpened, copied = triggerDiscordInviteAuto()
	if autoOpened then
		inviteBtn.Text = "Opening..."
		gateStatus.Text = "Discord invite triggered. Link also copied."
		gateStatus.TextColor3 = Color3.fromRGB(85, 220, 135)
	elseif copied then
		inviteBtn.Text = "Copied!"
		gateStatus.Text = "Invite link copied. Open Discord & join to unlock."
		gateStatus.TextColor3 = Color3.fromRGB(85, 220, 135)
	else
		inviteBtn.Text = "Invite Ready"
		gateStatus.Text = "Copy the link from the box above to join."
		gateStatus.TextColor3 = Color3.fromRGB(255, 190, 90)
	end
end)

verifyBtn.MouseButton1Click:Connect(function()
	gateStatus.Text = "Verified. Loading TM UI..."
	gateStatus.TextColor3 = Color3.fromRGB(130, 175, 255)
	gateGui:Destroy()
	startMainScript()
end)

gateClose.MouseButton1Click:Connect(function()
	if getgenv and getgenv().TM_MM2_Unload then
		getgenv().TM_MM2_Unload()
	else
		gateGui:Destroy()
	end
end)
