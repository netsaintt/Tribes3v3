--[[
    NetSaint Tribes 3v3   -- clean rewrite
    UI style modeled on the 3F Stalker hub (nebulavoid theme, neon-gradient
    border, 796x510 main, left sidebar tabs). No remote loader, no VM.

    Features:
      Aim
        - Silent Aim          (auto-detects shoot remote, rewrites hit arg)
        - Aim Lock (hold RMB) (camera lerp, FOV + team check)
        - Aim Part (Head / Torso / HRP)
        - FOV Radius
        - Smoothing
      Visuals
        - Enemy ESP           (box + name + healthbar + distance)
        - Tracers
      Movement
        - Walk Speed slider
        - Jump Power slider
        - Infinite Jump
      Misc
        - Anti-AFK
        - Fullbright
        - Unload

    Hotkeys:
      RightShift   toggle menu
      Insert       panic / unload
      Hold RMB     aim lock
]]

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser       = game:GetService("VirtualUser")
local Lighting          = game:GetService("Lighting")

local LP     = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- Pipe every [NetSaint] print to a file so user can read it without F9.
local LOG_FILE = "netsaint_log.txt"
local _origPrint = print
if type(writefile) == "function" then
    pcall(writefile, LOG_FILE, "== NetSaint log ==\n")
end
local function logLine(s)
    if type(writefile) ~= "function" or type(readfile) ~= "function" or type(isfile) ~= "function" then return end
    local prev = ""
    if isfile(LOG_FILE) then
        local ok, c = pcall(readfile, LOG_FILE)
        if ok and type(c) == "string" then prev = c end
    end
    pcall(writefile, LOG_FILE, prev .. os.date("%H:%M:%S ") .. tostring(s) .. "\n")
end
print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
    local line = table.concat(parts, "\t")
    _origPrint(line)
    if line:find("%[NetSaint%]") then logLine(line) end
end

-- ============================================================
-- PALETTE: Linear Pro (dark minimal, soft purple accent)
-- ============================================================
local T = {
    Bg       = Color3.fromRGB(13, 13, 17),
    Bg2      = Color3.fromRGB(10, 10, 14),
    Panel    = Color3.fromRGB(10, 10, 14),
    Card     = Color3.fromRGB(21, 21, 27),
    CardSoft = Color3.fromRGB(18, 18, 24),
    CardHov  = Color3.fromRGB(26, 26, 34),
    Header   = Color3.fromRGB(240, 240, 245),
    Soft     = Color3.fromRGB(190, 190, 200),
    Muted    = Color3.fromRGB(102, 102, 115),
    Purple   = Color3.fromRGB(167, 139, 250),
    Pink     = Color3.fromRGB(167, 139, 250),
    Cyan     = Color3.fromRGB(167, 139, 250),  -- accent
    Green    = Color3.fromRGB(100, 220, 140),
    Red      = Color3.fromRGB(240, 80, 90),
    Stroke   = Color3.fromRGB(34, 34, 42),
    BezelHi  = Color3.fromRGB(26, 26, 34),
    BezelLo  = Color3.fromRGB(0, 0, 0),
}
local _baseT = {}
for k, v in pairs(T) do _baseT[k] = v end

-- ============================================================
-- STATE
-- ============================================================
local S = {
    AimLock     = false,
    AttackAura  = false,
    AuraRange   = 9,       -- studs; matches server melee detect (tuning.range + 1.2)
    AuraRate    = 0.35,    -- seconds between auto-clicks (server-safe)
    Backstab    = true,    -- fly behind target each swing for backstab mult
    BackstabRange = 20,    -- studs; max distance to pick a backstab target
    BackstabAnywhere = false,
    BackstabMeleeDist = 4,   -- studs behind target when melee weapon is equipped
    BackstabBowDist   = 10,  -- studs behind target when bow/ranged is equipped
    BackstabSweep = false,    -- rotate through every enemy in range, 1 hit each
    AutoMed = false, MedKey = "V", MedBelow = 40,   -- auto-use med below HP
    LowHPFlash = false, LowHPThresh = 30,  -- removed per user request
    Chams = false,
    FOVTweak = 70,            -- Camera.FieldOfView
    FreeCam = false, FreeCamSpeed = 60,
    FPSOverlay = true,
    AutoReconnect = true,
    Crosshair = false, CrosshairColor = {64,225,255}, CrosshairSize = 12,
    SafeFlee = false,
    FleeHPBelow = 25,     -- HP% threshold
    FleeAltitude = 150,
    -- NEW: easy adds
    Radar = false, RadarRange = 200,
    PlayerList = false,
    CrosshairStyle = "Cross",
    CrosshairR = 64, CrosshairG = 225, CrosshairB = 255,
    ChamsR = 255, ChamsG = 40, ChamsB = 40,
    GlowR = 255, GlowG = 68, GlowB = 210,
    ThemeKey = "nebulavoid",
    DeathSound = false,
    WarpSlot1 = nil, WarpSlot2 = nil, WarpSlot3 = nil,
    HPBarHead = false,
    WeaponESP = false,
    AutoBurst = false, AutoBurstRate = 0.08,
    AutoSwitchWeap = false,
    BurstReach = false,
    ClickTP = false, ClickTPKey = "T",
    Flashback = false, FlashbackSeconds = 5,
    AntiVoid = true, AntiVoidY = -50,
    Spectate = false,
    Hitmarker = true,



    Stalk       = false,   -- continuously glide behind nearest enemy (persistent evasion)
    StalkRange  = 60,      -- studs; max distance to pick a stalk target
    TeamCheck   = true,
    AimPart     = "Head",
    FOV         = 180,
    Smooth      = 0.35,
    ESP         = false,
    Glow        = false,
    ShowNames   = true,
    ShowDist    = true,
    ShowHP      = true,
    SpeedOn     = false,
    JumpOn      = false,
    WalkSpeed   = 16,
    JumpPower   = 50,
    InfJump     = false,
    FlyOn       = false,
    AutoKill = false,
    AutoKillHealHP = 40,
    AutoKillHealAlt = 150,
    FlySpeed    = 100,
    NoClip      = false,
    AutoLoad    = true,   -- auto-apply saved config on load
    BootMode    = "last", -- "last" | "default" | "preset:<name>"
    AntiAFK     = true,
    Fullbright  = false,
    Unloaded    = false,
    MyTeam      = {},
    ShootRemote = nil,
    ShootArgIdx = nil,
    KeyMenu     = Enum.KeyCode.RightShift,
    KeyUnload   = Enum.KeyCode.Delete,
    KeyFly      = Enum.KeyCode.F,
}
-- Snapshot the pristine default state so the user can boot from it.
local _defaultState = {}
for k, v in pairs(S) do _defaultState[k] = v end

-- ============================================================
-- TEAM TRACKING (ReplicatedStorage.Remotes.MatchState)
-- ============================================================
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
if Remotes then
    local matchState = Remotes:FindFirstChild("MatchState")
    if matchState and matchState:IsA("RemoteEvent") then
        matchState.OnClientEvent:Connect(function(state)
            if type(state) ~= "table" or type(state.teams) ~= "table" then return end
            for _, team in pairs(state.teams) do
                if type(team) == "table" and type(team.members) == "table" then
                    local mine = false
                    for _, m in pairs(team.members) do
                        if type(m) == "table" and m.userId == LP.UserId then mine = true; break end
                    end
                    if mine then
                        local n = {}
                        for _, m in pairs(team.members) do
                            if type(m) == "table" and m.userId then n[m.userId] = true end
                        end
                        S.MyTeam = n
                        break
                    end
                end
            end
        end)
    end
end

local _teamCache = {}  -- uid -> bool, rebuilt per frame-batch
local CollectionService = game:GetService("CollectionService")
-- Yields every valid target character in the world: every real Player's
-- character + every CollectionService-tagged bot/dummy. Mirrors the game's
-- own Util.Targets() so bots that replace leavers get picked up.
local function getAllCharacters()
    local out, seen = {}, {}
    local myChar = LP.Character
    for _, plr in ipairs(Players:GetPlayers()) do
        local c = plr.Character
        if plr ~= LP and c and not seen[c] and c:IsDescendantOf(workspace) then
            seen[c] = true
            table.insert(out, { char = c, player = plr })
        end
    end
    for _, tag in ipairs({ "Combatant", "Bot", "TrainingDummy" }) do
        local ok, list = pcall(function() return CollectionService:GetTagged(tag) end)
        if ok and list then
            for _, m in ipairs(list) do
                if m:IsA("Model") and m ~= myChar and not seen[m] and m:IsDescendantOf(workspace) then
                    seen[m] = true
                    table.insert(out, { char = m, player = nil })
                end
            end
        end
    end
    return out
end

-- Tribes 3v3 writes team membership onto the Character model via two
-- attributes: `MatchId` (string) and `Team` (string). Bots and players
-- carry the same attributes. Mirror the game's own Util.IsTeammate check.
local function charIsTeammate(c)
    local myChar = LP.Character
    if not S.TeamCheck or not myChar or not c or c == myChar then return false end
    local myMatch = myChar:GetAttribute("MatchId")
    local otherMatch = c:GetAttribute("MatchId")
    -- When MatchId attributes aren't set yet (lobby, pre-round, bot spawn
    -- before replication) treat everyone as enemy so ESP/Glow/Chams still
    -- render instead of silently vanishing.
    if type(myMatch) ~= "string" or myMatch == "" then return false end
    if type(otherMatch) ~= "string" or otherMatch == "" then return false end
    if myMatch ~= otherMatch then return false end
    return myChar:GetAttribute("Team") == c:GetAttribute("Team")
end

-- UID-based legacy wrapper. Looks up the Player's character and defers to
-- charIsTeammate.
local function isTeammate(uid)
    if not S.TeamCheck then return false end
    local c = _teamCache[uid]
    if c ~= nil then return c end
    local result = false
    local other
    for _, p in ipairs(Players:GetPlayers()) do
        if p.UserId == uid then other = p; break end
    end
    if other and other.Character then
        result = charIsTeammate(other.Character)
    end
    _teamCache[uid] = result
    return result
end
-- Invalidate cache every 2s so team changes are picked up.
local _dumped = false
task.spawn(function()
    while not S.Unloaded do
        _teamCache = {}
        -- Dump attribute info once per load so we can tell whether
        -- MatchId/Team are set when ESP/Glow aren't rendering.
        if not _dumped then
            local myChar = LP.Character
            if myChar then
                _dumped = true
                print(string.format("[NetSaint] me attrs MatchId=%s Team=%s",
                    tostring(myChar:GetAttribute("MatchId") or "<nil>"),
                    tostring(myChar:GetAttribute("Team") or "<nil>")))
                for _, p in ipairs(Players:GetPlayers()) do
                    local c = p.Character
                    if c then
                        print(string.format("[NetSaint] char-dump %s MatchId=%s Team=%s isTeammate=%s",
                            p.Name,
                            tostring(c:GetAttribute("MatchId") or "<nil>"),
                            tostring(c:GetAttribute("Team") or "<nil>"),
                            tostring(charIsTeammate(c))))
                    end
                end
            end
        end
        task.wait(2)
    end
end)

-- ============================================================
-- SILENT AIM via __namecall hook
-- Detects shoot remote on first manual shot, learns which arg is the
-- target Vector3, then overrides it to the current target's head.
-- ============================================================
local GuiService = game:GetService("GuiService")
-- Overlay ScreenGuis use IgnoreGuiInset = FALSE so their UI coords match
-- viewport coords exactly (both start below the top inset). No shift needed.
local function worldToVp(p)
    local v, on = Camera:WorldToViewportPoint(p)
    return Vector2.new(v.X, v.Y), on and v.Z > 0
end

local function getTargetPart(plr)
    local char = plr and plr.Character
    if not char then return nil end
    local part = char:FindFirstChild(S.AimPart) or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return nil end
    return part
end

local function pickTarget()
    local center = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
    local best, bestD = nil, S.FOV
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and not isTeammate(plr.UserId) then
            local part = getTargetPart(plr)
            if part then
                local sp, onScreen = worldToVp(part.Position)
                if onScreen then
                    local d = (sp - center).Magnitude
                    if d < bestD then best, bestD = part, d end
                end
            end
        end
    end
    return best
end

-- (legacy namecall hook removed; replaced by Tribes-3v3-specific hook below)

-- ============================================================
-- UI SHELL  (ScreenGui + Main 796x510 + neon border)
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "NetSaintTribes"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2147483600
pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent = LP:WaitForChild("PlayerGui") end

local overlayESP = Instance.new("ScreenGui")
overlayESP.Name = "NetSaint_ESP"
overlayESP.ResetOnSpawn = false
overlayESP.IgnoreGuiInset = true
overlayESP.DisplayOrder = 2147483598
overlayESP.Parent = gui.Parent

local overlayFOV = Instance.new("ScreenGui")
overlayFOV.Name = "NetSaint_FOV"
overlayFOV.ResetOnSpawn = false
overlayFOV.IgnoreGuiInset = false
overlayFOV.DisplayOrder = 2147483597
overlayFOV.Parent = gui.Parent

local fovRing = Instance.new("Frame")
fovRing.AnchorPoint = Vector2.new(0.5, 0.5)
fovRing.Position = UDim2.new(0.5, 0, 0.5, 0)
fovRing.Size = UDim2.new(0, S.FOV*2, 0, S.FOV*2)
fovRing.BackgroundTransparency = 1
fovRing.Parent = overlayFOV
Instance.new("UICorner", fovRing).CornerRadius = UDim.new(1, 0)
local fovStroke = Instance.new("UIStroke")
fovStroke.Thickness = 2
fovStroke.Color = T.Cyan
fovStroke.Transparency = 0.3
fovStroke.Parent = fovRing

-- Main container
local main = Instance.new("Frame")
main.Name = "Main"
-- Centered top panel: 880x600, 60px from top, hard 0px corners
main.Size = UDim2.new(0, 880, 0, 600)
main.Position = UDim2.new(0.5, 0, 0, 60)
main.AnchorPoint = Vector2.new(0.5, 0)
main.BackgroundColor3 = T.Bg
main.BorderSizePixel = 0
main.ClipsDescendants = true
main.Active = true  -- sinks mouse input so clicks on the menu don't pass through to the game
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)  -- Linear Pro: soft 10px

-- Neon gradient stroke (Purpleâ†’Pinkâ†’Cyan)
local borderStroke = Instance.new("UIStroke")
borderStroke.Thickness = 2
borderStroke.Transparency = 0.1
borderStroke.Parent = main
local borderGrad = Instance.new("UIGradient")
borderGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0,   T.Purple),
    ColorSequenceKeypoint.new(0.5, T.Pink),
    ColorSequenceKeypoint.new(1,   T.Cyan),
})
borderGrad.Parent = borderStroke
-- animate gradient rotation
task.spawn(function()
    while main.Parent do
        for r = 0, 360, 2 do
            if S.Unloaded then return end
            borderGrad.Rotation = r
            task.wait(0.03)
        end
    end
end)

-- BG gradient
local bgGrad = Instance.new("UIGradient")
bgGrad.Rotation = 115
bgGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0,   T.Bg),
    ColorSequenceKeypoint.new(0.6, T.Bg2),
    ColorSequenceKeypoint.new(1,   T.Panel),
})
bgGrad.Parent = main

-- (drag handler attached to topBar after it's created, so sliders inside the
--  body never trigger window drag)

-- Title bar (top)
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 48)
topBar.BackgroundTransparency = 1
topBar.Parent = main

local brand = Instance.new("TextLabel")
brand.BackgroundTransparency = 1
brand.Font = Enum.Font.GothamBold
brand.TextSize = 28
brand.TextColor3 = T.Header
brand.Text = "NetSaint"
brand.Size = UDim2.new(0, 220, 0, 32)
brand.Position = UDim2.new(0, 24, 0, 14)
brand.TextXAlignment = Enum.TextXAlignment.Left
brand.Parent = topBar
local brandGrad = Instance.new("UIGradient")
brandGrad.Color = ColorSequence.new(T.Cyan)
brandGrad.Parent = brand

local sub = Instance.new("TextLabel")
sub.BackgroundTransparency = 1
sub.Font = Enum.Font.GothamMedium
sub.TextSize = 15
sub.TextColor3 = T.Muted
sub.Text = "Tribes 3v3"
sub.Size = UDim2.new(0, 140, 0, 22)
sub.Position = UDim2.new(0, 190, 0, 21)
sub.TextXAlignment = Enum.TextXAlignment.Left
sub.Parent = topBar

local presetChip = Instance.new("TextLabel")
presetChip.Visible = false
presetChip.Parent = topBar
_G.NetSaint_presetChip = presetChip

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 28, 0, 28)
closeBtn.Position = UDim2.new(1, -40, 0.5, -14)
closeBtn.BackgroundColor3 = T.Card
closeBtn.Text = "X"
closeBtn.TextColor3 = T.Red
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.BorderSizePixel = 0
closeBtn.AutoButtonColor = false
closeBtn.Parent = topBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

-- Drag: only from the title bar, never from inside sliders
topBar.Active = true
do
    local dragging, s0, p0
    topBar.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
            dragging=true; s0=i.Position; p0=main.Position
        end
    end)
    topBar.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then dragging=false end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then
            local d = i.Position - s0
            main.Position = UDim2.new(p0.X.Scale, p0.X.Offset+d.X, p0.Y.Scale, p0.Y.Offset+d.Y)
        end
    end)
end

-- Sidebar (left)
local side = Instance.new("Frame")
-- Tactical sidebar restored: 220px wide left column
side.Size = UDim2.new(0, 220, 1, -104)
side.Position = UDim2.new(0, 0, 0, 56)
side.BackgroundColor3 = T.Panel
side.Visible = true
Instance.new("UIStroke", side).Color = T.Stroke
side.BackgroundColor3 = T.Panel
side.BorderSizePixel = 0
side.Parent = main
Instance.new("UICorner", side).CornerRadius = UDim.new(0, 18)
local sideStroke = Instance.new("UIStroke"); sideStroke.Color = T.Stroke; sideStroke.Transparency = 0.5; sideStroke.Parent = side
local sideLayout = Instance.new("UIListLayout"); sideLayout.Padding = UDim.new(0, 2); sideLayout.Parent = side
local sidePad = Instance.new("UIPadding"); sidePad.PaddingTop = UDim.new(0, 12); sidePad.PaddingLeft = UDim.new(0, 0); sidePad.PaddingRight = UDim.new(0, 0); sidePad.Parent = side

-- Body (right)
local body = Instance.new("Frame")
-- Body right of sidebar
body.Size = UDim2.new(1, -220, 1, -104)
body.Position = UDim2.new(0, 220, 0, 56)
body.BackgroundTransparency = 1
body.Parent = main

-- Hairline divider between title and content
local hair = Instance.new("Frame")
hair.Size = UDim2.new(1, -40, 0, 1)
hair.Position = UDim2.new(0, 20, 0, 48)
hair.BackgroundColor3 = T.Stroke
hair.BackgroundTransparency = 0.6
hair.BorderSizePixel = 0
hair.Parent = main

-- Footer strip: 32px, left = Tab-for-binds, right = FPS / ping live
local footer = Instance.new("Frame")
footer.Size = UDim2.new(1, -40, 0, 32)
footer.Position = UDim2.new(0, 20, 1, -40)
footer.BackgroundTransparency = 1
footer.Parent = main
local footerHair = Instance.new("Frame")
footerHair.Size = UDim2.new(1, 0, 0, 1)
footerHair.Position = UDim2.new(0, 0, 0, 0)
footerHair.BackgroundColor3 = T.Stroke
footerHair.BackgroundTransparency = 0.6
footerHair.BorderSizePixel = 0
footerHair.Parent = footer

-- Footer layout: left label, center VU meter (8 segments), right FPS/ping
local footerLeft = Instance.new("TextLabel")
footerLeft.Size = UDim2.new(0, 160, 1, -1)
footerLeft.Position = UDim2.new(0, 0, 0, 1)
footerLeft.BackgroundTransparency = 1
footerLeft.Font = Enum.Font.Code
footerLeft.TextSize = 11
footerLeft.TextColor3 = T.Muted
footerLeft.Text = ""
footerLeft.Visible = false
footerLeft.TextXAlignment = Enum.TextXAlignment.Left
footerLeft.Font = Enum.Font.GothamMedium
footerLeft.Parent = footer

local vuSegs = {}

local footerRight = Instance.new("TextLabel")
footerRight.Size = UDim2.new(0, 140, 1, -1)
footerRight.Position = UDim2.new(1, -140, 0, 1)
footerRight.BackgroundTransparency = 1
footerRight.Font = Enum.Font.GothamMedium
footerRight.TextSize = 11
footerRight.TextColor3 = T.Muted
footerRight.Text = ""
footerRight.TextXAlignment = Enum.TextXAlignment.Right
footerRight.Parent = footer

task.spawn(function()
    local last = os.clock()
    local acc, n = 0, 0
    while not S.Unloaded do
        local now = os.clock(); local dt = now - last; last = now
        acc += dt; n += 1
        if acc >= 0.5 then
            local fps = math.floor(n / acc + 0.5)
            local okP, pingS = pcall(function() return math.floor(LP:GetNetworkPing() * 1000) end)
            footerRight.Text = string.format("%d fps  |  %d ms", fps, okP and pingS or 0)
            acc, n = 0, 0
        end
        task.wait(0.03)
    end
end)
-- Linear Pro: subtle 1px stroke on main
do
    local mainStroke = Instance.new("UIStroke")
    mainStroke.Color = T.Stroke
    mainStroke.Thickness = 1
    mainStroke.Parent = main
end

local tabs, pages = {}, {}
local function makeTab(name)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -16, 0, 36)
    b.Position = UDim2.new(0, 8, 0, 0)
    b.BackgroundColor3 = T.Card
    b.BackgroundTransparency = 1
    b.Text = "         " .. name
    b.TextColor3 = T.Muted
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 13
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.Parent = side
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)

    -- Active-state purple dot on the left (iOS style)
    local marker = Instance.new("Frame")
    marker.Size = UDim2.new(0, 6, 0, 6)
    marker.Position = UDim2.new(0, 12, 0.5, -3)
    marker.BackgroundColor3 = T.Purple
    marker.BorderSizePixel = 0
    marker.Visible = false
    marker.Parent = b
    Instance.new("UICorner", marker).CornerRadius = UDim.new(1, 0)

    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 4
    page.ScrollBarImageColor3 = T.Cyan
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    page.Active = false
    page.Selectable = false
    page.Parent = body
    local pl = Instance.new("UIListLayout"); pl.Padding = UDim.new(0, 8); pl.SortOrder = Enum.SortOrder.LayoutOrder; pl.Parent = page
    local pp = Instance.new("UIPadding")
    pp.PaddingTop = UDim.new(0, 14); pp.PaddingBottom = UDim.new(0, 14)
    pp.PaddingLeft = UDim.new(0, 16); pp.PaddingRight = UDim.new(0, 12)
    pp.Parent = page

    tabs[name] = { btn = b, marker = marker, page = page }
    pages[name] = page
    return page
end

makeTab("Aim")
makeTab("Visuals")
makeTab("Movement")
makeTab("Misc")
makeTab("Binds")
makeTab("Theme")
makeTab("Info")
-- Config content lives inside the Theme tab (preset grid, custom colors, etc.)
pages.Config = pages.Misc
tabs.Config = tabs.Misc

local function selectTab(n)
    for k, t in pairs(tabs) do
        local on = (k == n)
        t.btn.BackgroundColor3 = on and T.Card or T.Panel
        t.btn.BackgroundTransparency = on and 0 or 1
        t.btn.TextColor3 = on and T.Header or T.Muted
        t.marker.Visible = on
        t.page.Visible = on
    end
end
for n, t in pairs(tabs) do t.btn.MouseButton1Click:Connect(function() selectTab(n) end) end

-- ============================================================
-- Row builders
-- ============================================================
local UIRefresh = {}  -- refresh fns
local _nextOrder = {}
local function _ord(parent)
    _nextOrder[parent] = (_nextOrder[parent] or 0) + 1
    return _nextOrder[parent]
end
S.Binds = {}        -- { [stateKey] = keyCodeName }
S.Presets = {}      -- { ["legit"] = {...snapshot...}, ... }
S.PresetBinds = {}  -- { ["legit"] = "F1", ... }
local _pendingBindFor = nil        -- state key being rebound
local _pendingPresetBindFor = nil  -- preset name being rebound
local _bindButtons = {}
local _presetBindButtons = {}      -- preset name -> button

local function header(parent, text)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.GothamBold
    l.TextSize = 12
    l.TextColor3 = T.Purple
    l.Text = text
    l.Size = UDim2.new(1, 0, 0, 22)
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.LayoutOrder = _ord(parent)
    l.Parent = parent
end

local function toggleRow(parent, label, key)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 48)
    row.BackgroundColor3 = T.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = _ord(parent)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local str = Instance.new("UIStroke"); str.Color = T.Stroke; str.Transparency = 0.5; str.Parent = row
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 14); pad.PaddingRight = UDim.new(0, 14)
    pad.PaddingTop = UDim.new(0, 10); pad.PaddingBottom = UDim.new(0, 10)
    pad.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 13
    lbl.TextColor3 = T.Soft
    lbl.Text = label
    lbl.Size = UDim2.new(1, -110, 1, 0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.ClipsDescendants = true
    lbl.Parent = row

    -- iOS switch: 36x20 pill with sliding white knob
    local sw = Instance.new("Frame")
    sw.Size = UDim2.new(0, 36, 0, 20)
    sw.Position = UDim2.new(1, -36, 0.5, -10)
    sw.BackgroundColor3 = T.CardHov
    sw.BorderSizePixel = 0
    sw.Parent = row
    Instance.new("UICorner", sw).CornerRadius = UDim.new(1, 0)
    local swStr = Instance.new("UIStroke"); swStr.Color = T.Stroke; swStr.Thickness = 0; swStr.Parent = sw
    local onLbl = Instance.new("TextLabel")
    onLbl.Size = UDim2.new(0, 0, 0, 0)  -- hidden (no label needed)
    onLbl.Visible = false
    onLbl.Parent = sw
    local offLbl = onLbl
    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = UDim2.new(0, 3, 0.5, -7)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    knob.BorderSizePixel = 0
    knob.Parent = sw
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    -- Hover tween (card background)
    row.MouseEnter:Connect(function()
        if not S[key] then
            game:GetService("TweenService"):Create(row, TweenInfo.new(0.1), { BackgroundColor3 = T.CardHov }):Play()
        end
    end)
    row.MouseLeave:Connect(function()
        if not S[key] then
            game:GetService("TweenService"):Create(row, TweenInfo.new(0.1), { BackgroundColor3 = T.Card }):Play()
        end
    end)

    local tweenSvc = game:GetService("TweenService")
    local function refresh()
        local on = S[key]
        local ti = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        tweenSvc:Create(knob, ti, {
            Position = on and UDim2.new(0, 19, 0.5, -7) or UDim2.new(0, 3, 0.5, -7),
        }):Play()
        tweenSvc:Create(sw, ti, {
            BackgroundColor3 = on and T.Purple or T.CardHov,
        }):Play()
        str.Color = T.Stroke
        str.Transparency = 0.6
        local b = _bindButtons[key]
        if b then
            local v = S.Binds[key]
            b.Text = v and (v:gsub("^Mouse", "M")) or "-"
        end
    end
    refresh()
    table.insert(UIRefresh, refresh)
    -- Main clickable overlay first (so the bind badge sits on top of it).
    local click = Instance.new("TextButton")
    click.Size = UDim2.new(1, 0, 1, 0)
    click.BackgroundTransparency = 1
    click.Text = ""
    click.AutoButtonColor = false
    click.Parent = row
    click.MouseButton1Click:Connect(function() S[key] = not S[key]; refresh() end)
    -- Bind badge button on top-right.
    local bind = Instance.new("TextButton")
    bind.Size = UDim2.new(0, 26, 0, 22)
    bind.Position = UDim2.new(1, -92, 0.5, -11)
    bind.BackgroundColor3 = T.Panel
    bind.Text = S.Binds[key] or "-"
    bind.TextColor3 = T.Pink
    bind.Font = Enum.Font.GothamBold
    bind.TextSize = 10
    bind.BorderSizePixel = 0
    bind.AutoButtonColor = false
    bind.Parent = row
    Instance.new("UICorner", bind).CornerRadius = UDim.new(0, 6)
    _G.NetSaint_bindBadges = _G.NetSaint_bindBadges or {}
    table.insert(_G.NetSaint_bindBadges, bind)
    _bindButtons[key] = bind
    bind.MouseButton1Click:Connect(function()
        if _pendingBindFor == key then
            S.Binds[key] = nil
            bind.Text = "-"
            _pendingBindFor = nil
        else
            _pendingBindFor = key
            bind.Text = "..."
        end
    end)
end

local function sliderRow(parent, label, key, lo, hi, step, onChange)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 62)
    row.BackgroundColor3 = T.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = _ord(parent)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    Instance.new("UIStroke", row).Color = T.Stroke
    local spad = Instance.new("UIPadding")
    spad.PaddingLeft = UDim.new(0, 14); spad.PaddingRight = UDim.new(0, 14)
    spad.PaddingTop = UDim.new(0, 10); spad.PaddingBottom = UDim.new(0, 10)
    spad.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 13
    lbl.TextColor3 = T.Soft
    lbl.Size = UDim2.new(1, 0, 0, 20)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.Parent = row

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, 0, 0, 14)
    bar.Position = UDim2.new(0, 0, 1, -20)
    bar.BackgroundColor3 = T.Panel
    bar.BorderSizePixel = 0
    bar.Parent = row
    Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = T.Cyan
    fill.BorderSizePixel = 0
    fill.Parent = bar
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
    local fillGrad = Instance.new("UIGradient")
    fillGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, T.Purple),
        ColorSequenceKeypoint.new(0.5, T.Pink),
        ColorSequenceKeypoint.new(1, T.Cyan),
    })
    fillGrad.Parent = fill

    local function refresh()
        local v = S[key]
        local t = (v - lo) / (hi - lo)
        fill.Size = UDim2.new(t, 0, 1, 0)
        lbl.Text = string.format("%s  [ %s ]", label, tostring(math.floor(v*100)/100))
    end
    refresh()
    table.insert(UIRefresh, refresh)
    if onChange then onChange(S[key]) end

    local dragging = false
    bar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = true end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local abs = bar.AbsolutePosition.X
            local w = bar.AbsoluteSize.X
            local t = math.clamp((i.Position.X - abs) / w, 0, 1)
            local v = lo + t * (hi - lo)
            if step then v = math.floor(v / step + 0.5) * step end
            S[key] = v
            refresh()
            if onChange then onChange(v) end
        end
    end)
end

local function dropdownRow(parent, label, key, options)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 48)
    row.BackgroundColor3 = T.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = _ord(parent)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    Instance.new("UIStroke", row).Color = T.Stroke
    local dpad = Instance.new("UIPadding")
    dpad.PaddingLeft = UDim.new(0, 14); dpad.PaddingRight = UDim.new(0, 14)
    dpad.PaddingTop = UDim.new(0, 10); dpad.PaddingBottom = UDim.new(0, 10)
    dpad.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 13
    lbl.TextColor3 = T.Soft
    lbl.Text = label
    lbl.Size = UDim2.new(1, -150, 1, 0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 130, 0, 26)
    btn.Position = UDim2.new(1, -130, 0.5, -13)
    btn.BackgroundColor3 = T.Panel
    btn.Text = S[key]
    btn.TextColor3 = T.Cyan
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)  -- pill shape
    local function refresh() btn.Text = tostring(S[key]) end
    refresh()
    table.insert(UIRefresh, refresh)
    btn.MouseButton1Click:Connect(function()
        local idx = 1
        for i, o in ipairs(options) do if o == S[key] then idx = i; break end end
        idx = (idx % #options) + 1
        S[key] = options[idx]
        refresh()
    end)
end

-- ============================================================
-- AIM TAB
-- ============================================================
header(pages.Aim, "COMBAT")
toggleRow(pages.Aim, "Attack Aura", "AttackAura")
toggleRow(pages.Aim, "Backstab", "Backstab")
toggleRow(pages.Aim, "Backstab Sweep (hit all, rotate)", "BackstabSweep")
toggleRow(pages.Aim, "Backstab Anywhere (no range)", "BackstabAnywhere")
sliderRow(pages.Aim, "Backstab Range", "BackstabRange", 6, 80, 1)
sliderRow(pages.Aim, "Backstab dist (melee)", "BackstabMeleeDist", 2, 10, 1)
sliderRow(pages.Aim, "Backstab dist (bow)", "BackstabBowDist", 4, 25, 1)
sliderRow(pages.Aim, "Aura Range", "AuraRange", 6, 30, 1)
sliderRow(pages.Aim, "Aura Rate (s)", "AuraRate", 0.2, 1.0, 0.05)
toggleRow(pages.Aim, "Stalk (stick to their back)", "Stalk")
sliderRow(pages.Aim, "Stalk Range", "StalkRange", 20, 300, 5)

toggleRow(pages.Aim, "Aim Lock (hold RMB)", "AimLock")
toggleRow(pages.Aim, "Team Check", "TeamCheck")
dropdownRow(pages.Aim, "Aim Part", "AimPart", {"Head","Torso","HumanoidRootPart"})
sliderRow(pages.Aim, "FOV Radius", "FOV", 40, 500, 5, function(v)
    fovRing.Size = UDim2.new(0, v*2, 0, v*2)
end)
sliderRow(pages.Aim, "Smoothing", "Smooth", 0, 1, 0.01)

-- ============================================================
-- VISUALS TAB
-- ============================================================
header(pages.Visuals, "ESP")
toggleRow(pages.Visuals, "Enemy ESP", "ESP")
toggleRow(pages.Visuals, "Glow (through walls)", "Glow")
toggleRow(pages.Visuals, "Show Names", "ShowNames")
toggleRow(pages.Visuals, "Show Distance", "ShowDist")
toggleRow(pages.Visuals, "Show Health", "ShowHP")
toggleRow(pages.Visuals, "Fullbright", "Fullbright")

-- ============================================================
-- MOVEMENT TAB
-- ============================================================
local function applyMovement()
    local char = LP.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.WalkSpeed = S.SpeedOn and S.WalkSpeed or 16
        hum.JumpPower = S.JumpOn and S.JumpPower or 50
    end
    -- Tribes 3v3's own Simulation module ignores Humanoid.WalkSpeed and
    -- reads the character's "SSpeed" attribute instead. Set that too, each
    -- frame if needed. BASE_SPEED is 21 in Simulation.luau.
    if S.SpeedOn then
        pcall(function() char:SetAttribute("SSpeed", S.WalkSpeed) end)
    else
        pcall(function() char:SetAttribute("SSpeed", 21) end)
    end
end
-- Simulation resets SSpeed on certain state transitions; re-apply every
-- physics step so our value sticks.
RunService.Stepped:Connect(function()
    if not S.Unloaded and S.SpeedOn then applyMovement() end
end)
RunService.Heartbeat:Connect(function()
    if not S.Unloaded and S.SpeedOn then applyMovement() end
end)
RunService.RenderStepped:Connect(function()
    if not S.Unloaded and S.SpeedOn then applyMovement() end
end)
-- Hook humanoid state so a game-side SSpeed reset gets overwritten immediately.
LP.CharacterAdded:Connect(function(c)
    local hum = c:WaitForChild("Humanoid", 5)
    if hum then
        hum.StateChanged:Connect(function()
            if not S.Unloaded and S.SpeedOn then task.defer(applyMovement) end
        end)
        hum:GetAttributeChangedSignal("SSpeed"):Connect(function()
            if not S.Unloaded and S.SpeedOn then applyMovement() end
        end)
        c:GetAttributeChangedSignal("SSpeed"):Connect(function()
            if not S.Unloaded and S.SpeedOn then applyMovement() end
        end)
    end
end)
task.spawn(function()
    while not S.Unloaded do
        if S.SpeedOn then applyMovement() end
        task.wait(0.1)
    end
end)
header(pages.Movement, "MOVEMENT")
toggleRow(pages.Movement, "Walk Speed on", "SpeedOn")
sliderRow(pages.Movement, "Walk Speed", "WalkSpeed", 16, 200, 1, function() applyMovement() end)
toggleRow(pages.Movement, "Jump Power on", "JumpOn")
sliderRow(pages.Movement, "Jump Power", "JumpPower", 50, 300, 1, function() applyMovement() end)
toggleRow(pages.Movement, "Infinite Jump", "InfJump")
toggleRow(pages.Movement, "Fly", "FlyOn")
toggleRow(pages.Aim, "Auto-Kill (hunt + heal retreat)", "AutoKill")
sliderRow(pages.Aim, "Auto-Kill heal HP %", "AutoKillHealHP", 10, 90, 5)
sliderRow(pages.Aim, "Auto-Kill heal altitude", "AutoKillHealAlt", 50, 500, 10)
sliderRow(pages.Movement, "Fly Speed", "FlySpeed", 10, 300, 5)
toggleRow(pages.Movement, "No Clip", "NoClip")
toggleRow(pages.Movement, "Click TP (click to warp)", "ClickTP")
toggleRow(pages.Movement, "Flashback (rewind)", "Flashback")
sliderRow(pages.Movement, "Flashback seconds", "FlashbackSeconds", 2, 20, 1)
toggleRow(pages.Movement, "Anti-Void (fall rescue)", "AntiVoid")
sliderRow(pages.Movement, "Anti-Void Y", "AntiVoidY", -200, 50, 10)
toggleRow(pages.Movement, "Spectate cycle", "Spectate")
LP.CharacterAdded:Connect(function() task.wait(1); applyMovement() end)

-- ============================================================
-- MISC TAB
-- ============================================================
header(pages.Misc, "MISC")
toggleRow(pages.Misc, "Anti-AFK", "AntiAFK")


header(pages.Misc, "KEYBINDS")
local rebindTarget = nil  -- key of S currently being rebound
local function keybindRow(parent, label, key)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 36)
    row.BackgroundColor3 = T.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = _ord(parent)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    Instance.new("UIStroke", row).Color = T.Stroke
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = T.Soft
    lbl.Text = label
    lbl.Size = UDim2.new(0.5, 0, 1, 0)
    lbl.Position = UDim2.new(0, 14, 0, 0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 110, 0, 24)
    btn.Position = UDim2.new(1, -124, 0.5, -12)
    btn.BackgroundColor3 = T.Panel
    btn.Text = S[key].Name
    btn.TextColor3 = T.Cyan
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    btn.MouseButton1Click:Connect(function()
        rebindTarget = key
        btn.Text = "press a key..."
        btn.TextColor3 = T.Pink
    end)
    -- update label on rebind
    task.spawn(function()
        while not S.Unloaded do
            if rebindTarget ~= key and btn.Text ~= S[key].Name then
                btn.Text = S[key].Name
                btn.TextColor3 = T.Cyan
            end
            task.wait(0.2)
        end
    end)
end
header(pages.Binds, "CORE KEYS")
keybindRow(pages.Binds, "Toggle Menu",    "KeyMenu")
keybindRow(pages.Binds, "Unload / Panic", "KeyUnload")
keybindRow(pages.Binds, "Fly",            "KeyFly")

-- Active feature + preset binds, live refreshing
header(pages.Binds, "ACTIVE FEATURE BINDS")
local activeBindsHost = Instance.new("Frame")
activeBindsHost.Size = UDim2.new(1, 0, 0, 0)
activeBindsHost.AutomaticSize = Enum.AutomaticSize.Y
activeBindsHost.BackgroundTransparency = 1
activeBindsHost.LayoutOrder = _ord(pages.Binds); activeBindsHost.Parent = pages.Binds
local abLayout = Instance.new("UIListLayout")
abLayout.Padding = UDim.new(0, 6)
abLayout.Parent = activeBindsHost

local activeBindsEmpty = Instance.new("TextLabel")
activeBindsEmpty.BackgroundTransparency = 1
activeBindsEmpty.Font = Enum.Font.GothamMedium
activeBindsEmpty.TextSize = 12
activeBindsEmpty.TextColor3 = T.Muted
activeBindsEmpty.Text = "No feature binds set. Click the key badge on any toggle to set one."
activeBindsEmpty.Size = UDim2.new(1, 0, 0, 24)
activeBindsEmpty.TextXAlignment = Enum.TextXAlignment.Left
activeBindsEmpty.Parent = activeBindsHost

local function makeBindCard(parent, labelText, keyName, onRebind, onClear)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 36)
    row.BackgroundColor3 = T.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = _ord(parent)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local str = Instance.new("UIStroke"); str.Color = T.Stroke; str.Transparency = 0.5; str.Parent = row
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 14); pad.PaddingRight = UDim.new(0, 10)
    pad.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = T.Soft
    lbl.Text = labelText
    lbl.Size = UDim2.new(1, -170, 1, 0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.Parent = row

    local bindBtn = Instance.new("TextButton")
    bindBtn.Size = UDim2.new(0, 100, 0, 22)
    bindBtn.Position = UDim2.new(1, -140, 0.5, -11)
    bindBtn.BackgroundColor3 = T.Panel
    bindBtn.Text = keyName
    bindBtn.TextColor3 = T.Purple
    bindBtn.Font = Enum.Font.GothamBold
    bindBtn.TextSize = 11
    bindBtn.BorderSizePixel = 0
    bindBtn.AutoButtonColor = false
    bindBtn.Parent = row
    Instance.new("UICorner", bindBtn).CornerRadius = UDim.new(0, 6)
    bindBtn.MouseButton1Click:Connect(function()
        bindBtn.Text = "press key..."
        bindBtn.TextColor3 = T.Pink
        onRebind()
    end)

    local clrBtn = Instance.new("TextButton")
    clrBtn.Size = UDim2.new(0, 30, 0, 22)
    clrBtn.Position = UDim2.new(1, -34, 0.5, -11)
    clrBtn.BackgroundColor3 = T.Panel
    clrBtn.Text = "x"
    clrBtn.TextColor3 = T.Red
    clrBtn.Font = Enum.Font.GothamBold
    clrBtn.TextSize = 12
    clrBtn.BorderSizePixel = 0
    clrBtn.AutoButtonColor = false
    clrBtn.Parent = row
    Instance.new("UICorner", clrBtn).CornerRadius = UDim.new(0, 6)
    clrBtn.MouseButton1Click:Connect(onClear)
end

local function rebuildActiveBinds()
    for _, c in ipairs(activeBindsHost:GetChildren()) do
        if c:IsA("Frame") then c:Destroy() end
    end
    local any = false
    for stateKey, bindName in pairs(S.Binds) do
        any = true
        makeBindCard(activeBindsHost, stateKey, bindName,
            function() _pendingBindFor = stateKey end,
            function() S.Binds[stateKey] = nil; rebuildActiveBinds(); for _, fn in ipairs(UIRefresh) do pcall(fn) end end)
    end
    for presetName, bindName in pairs(S.PresetBinds) do
        any = true
        makeBindCard(activeBindsHost, "preset: " .. presetName, bindName,
            function() _pendingPresetBindFor = presetName end,
            function() S.PresetBinds[presetName] = nil; rebuildActiveBinds() end)
    end
    activeBindsEmpty.Visible = not any
end
rebuildActiveBinds()
task.spawn(function()
    while not S.Unloaded do
        task.wait(1)
        rebuildActiveBinds()
    end
end)

local unloadBtn = Instance.new("TextButton")
unloadBtn.Size = UDim2.new(1, 0, 0, 40)
unloadBtn.BackgroundColor3 = T.Red
unloadBtn.Text = "UNLOAD"
unloadBtn.TextColor3 = Color3.new(1,1,1)
unloadBtn.Font = Enum.Font.GothamBold
unloadBtn.TextSize = 13
unloadBtn.BorderSizePixel = 0
unloadBtn.AutoButtonColor = false
unloadBtn.LayoutOrder = _ord(pages.Misc); unloadBtn.Parent = pages.Misc
Instance.new("UICorner", unloadBtn).CornerRadius = UDim.new(0, 12)

-- ============================================================
-- CONFIG TAB  (save/load/autoload to netsaint_config.json)
-- ============================================================
local CONFIG_FILE = "netsaint_config.json"
local SAVE_KEYS = {
    "AimLock","TeamCheck","AimPart","FOV","Smooth",
    "AttackAura","Backstab","BackstabRange","BackstabAnywhere","BackstabMeleeDist","BackstabBowDist","AuraRange","AuraRate","Stalk","StalkRange",
    "ESP","Glow","ShowNames","ShowDist","ShowHP","Fullbright",
    "SpeedOn","WalkSpeed","JumpOn","JumpPower","InfJump","FlyOn","FlySpeed","NoClip",
    "AntiAFK","AutoLoad","BootMode","Binds","Presets","PresetBinds","ThemeKey","CustomTheme","Macros",
    "AutoKill","AutoKillHealHP","AutoKillHealAlt",
}

local HttpService = game:GetService("HttpService")

local function saveConfig()
    if type(writefile) ~= "function" then return false, "no writefile" end
    local snap = {}
    for _, k in ipairs(SAVE_KEYS) do snap[k] = S[k] end
    local ok, enc = pcall(function() return HttpService:JSONEncode(snap) end)
    if not ok then return false, enc end
    local okW = pcall(writefile, CONFIG_FILE, enc)
    return okW, okW and CONFIG_FILE or "write failed"
end

local function loadConfig()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then return false, "no readfile" end
    if not isfile(CONFIG_FILE) then return false, "no file" end
    local okR, content = pcall(readfile, CONFIG_FILE)
    if not okR then return false, content end
    local okD, dec = pcall(function() return HttpService:JSONDecode(content) end)
    if not okD or type(dec) ~= "table" then return false, "parse" end
    -- Iterate the SAVED keys (not SAVE_KEYS) so toggles registered later in
    -- the file (Extras: Chams, BackstabSweep, etc) still restore correctly
    -- even though SAVE_KEYS only had the base set at AutoLoad time.
    for k, v in pairs(dec) do
        if S[k] ~= nil and type(S[k]) == type(v) then S[k] = v end
    end
    return true, "loaded"
end

header(pages.Config, "CONFIG")

local saveBtn = Instance.new("TextButton")
saveBtn.Size = UDim2.new(1, 0, 0, 36)
saveBtn.BackgroundColor3 = T.Card
saveBtn.Text = "Save current state"
saveBtn.TextColor3 = T.Header
saveBtn.Font = Enum.Font.GothamMedium
saveBtn.TextSize = 13
saveBtn.BorderSizePixel = 0
saveBtn.AutoButtonColor = false
saveBtn.LayoutOrder = _ord(pages.Config); saveBtn.Parent = pages.Config
Instance.new("UICorner", saveBtn).CornerRadius = UDim.new(0, 10)
Instance.new("UIStroke", saveBtn).Color = T.Cyan

local loadBtn = Instance.new("TextButton")
loadBtn.Size = UDim2.new(1, 0, 0, 36)
loadBtn.BackgroundColor3 = T.Card
loadBtn.Text = "Load saved state"
loadBtn.TextColor3 = T.Header
loadBtn.Font = Enum.Font.GothamMedium
loadBtn.TextSize = 13
loadBtn.BorderSizePixel = 0
loadBtn.AutoButtonColor = false
loadBtn.LayoutOrder = _ord(pages.Config); loadBtn.Parent = pages.Config
Instance.new("UICorner", loadBtn).CornerRadius = UDim.new(0, 10)
Instance.new("UIStroke", loadBtn).Color = T.Pink

local cfgStatus = Instance.new("TextLabel")
cfgStatus.BackgroundTransparency = 1
cfgStatus.Font = Enum.Font.Code
cfgStatus.TextSize = 11
cfgStatus.TextColor3 = T.Muted
cfgStatus.Text = CONFIG_FILE
cfgStatus.Size = UDim2.new(1, 0, 0, 20)
cfgStatus.TextXAlignment = Enum.TextXAlignment.Left
cfgStatus.LayoutOrder = _ord(pages.Config); cfgStatus.Parent = pages.Config

toggleRow(pages.Config, "Auto-load on script start", "AutoLoad")

-- Boot-mode selector: cycles "last" -> "default" -> each saved preset -> back.
local bootRow = Instance.new("Frame")
bootRow.Size = UDim2.new(1, 0, 0, 40)
bootRow.BackgroundColor3 = T.Card
bootRow.BorderSizePixel = 0
bootRow.LayoutOrder = _ord(pages.Config); bootRow.Parent = pages.Config
Instance.new("UICorner", bootRow).CornerRadius = UDim.new(0, 8)
Instance.new("UIStroke", bootRow).Color = T.Stroke
local bootLbl = Instance.new("TextLabel")
bootLbl.BackgroundTransparency = 1
bootLbl.Position = UDim2.new(0, 14, 0, 0)
bootLbl.Size = UDim2.new(0.55, 0, 1, 0)
bootLbl.Font = Enum.Font.GothamMedium
bootLbl.TextSize = 12
bootLbl.TextColor3 = T.Soft
bootLbl.Text = "Boot mode"
bootLbl.TextXAlignment = Enum.TextXAlignment.Left
bootLbl.Parent = bootRow
local bootBtn = Instance.new("TextButton")
bootBtn.Size = UDim2.new(0, 180, 0, 24)
bootBtn.Position = UDim2.new(1, -194, 0.5, -12)
bootBtn.BackgroundColor3 = T.Panel
bootBtn.TextColor3 = T.Purple
bootBtn.Font = Enum.Font.GothamBold
bootBtn.TextSize = 11
bootBtn.BorderSizePixel = 0
bootBtn.AutoButtonColor = false
bootBtn.Parent = bootRow
Instance.new("UICorner", bootBtn).CornerRadius = UDim.new(0, 8)
local function bootLabel()
    if S.BootMode == "last" then return "last saved state"
    elseif S.BootMode == "default" then return "pristine default"
    elseif type(S.BootMode) == "string" and S.BootMode:sub(1,7) == "preset:" then
        return "preset: " .. S.BootMode:sub(8)
    else return tostring(S.BootMode) end
end
local function refreshBoot() bootBtn.Text = bootLabel() end
refreshBoot()
table.insert(UIRefresh, refreshBoot)
bootBtn.MouseButton1Click:Connect(function()
    local options = { "last", "default" }
    for name in pairs(S.Presets or {}) do table.insert(options, "preset:" .. name) end
    table.sort(options)
    local idx = 1
    for i, o in ipairs(options) do if o == S.BootMode then idx = i; break end end
    idx = (idx % #options) + 1
    S.BootMode = options[idx]
    refreshBoot()
end)

local clearBindsBtn = Instance.new("TextButton")
clearBindsBtn.Size = UDim2.new(1, 0, 0, 30)
clearBindsBtn.BackgroundColor3 = T.CardSoft
clearBindsBtn.Text = "Clear all keybinds"
clearBindsBtn.TextColor3 = T.Muted
clearBindsBtn.Font = Enum.Font.GothamMedium
clearBindsBtn.TextSize = 11
clearBindsBtn.BorderSizePixel = 0
clearBindsBtn.AutoButtonColor = false
clearBindsBtn.LayoutOrder = _ord(pages.Config); clearBindsBtn.Parent = pages.Config
Instance.new("UICorner", clearBindsBtn).CornerRadius = UDim.new(0, 10)
clearBindsBtn.MouseButton1Click:Connect(function()
    S.Binds = {}
    for _, fn in ipairs(UIRefresh) do pcall(fn) end
    clearBindsBtn.Text = "binds cleared"
    task.delay(1, function() clearBindsBtn.Text = "Clear all keybinds" end)
end)

-- ============================================================
-- PRESETS: multiple named config slots + keybind per slot
-- ============================================================
local presetKeys = {}  -- keys of S to snapshot into a preset (toggles/sliders only)
for _, k in ipairs(SAVE_KEYS) do
    if k ~= "AutoLoad" and k ~= "Binds" and k ~= "Presets" and k ~= "PresetBinds" then
        table.insert(presetKeys, k)
    end
end

local function applyPreset(name)
    local snap = S.Presets[name]
    if type(snap) ~= "table" then return false end
    for k, v in pairs(snap) do
        if S[k] ~= nil and type(S[k]) == type(v) then S[k] = v end
    end
    for _, fn in ipairs(UIRefresh) do pcall(fn) end
    if _G.NetSaint_presetChip then
        _G.NetSaint_presetChip.Text = "preset: " .. name
        _G.NetSaint_presetChip.TextColor3 = T.Cyan
    end
    print("[NetSaint] preset applied: " .. name)
    return true
end

local function snapshotToPreset(name)
    local snap = {}
    for _, k in ipairs(presetKeys) do snap[k] = S[k] end
    S.Presets[name] = snap
end

local presetHeader = Instance.new("TextLabel")
presetHeader.BackgroundTransparency = 1
presetHeader.Font = Enum.Font.GothamBold
presetHeader.TextSize = 12
presetHeader.TextColor3 = T.Cyan
presetHeader.Text = "PRESETS"
presetHeader.Size = UDim2.new(1, 0, 0, 22)
presetHeader.TextXAlignment = Enum.TextXAlignment.Left
presetHeader.LayoutOrder = _ord(pages.Config); presetHeader.Parent = pages.Config

local newRow = Instance.new("Frame")
newRow.Size = UDim2.new(1, 0, 0, 36)
newRow.BackgroundTransparency = 1
newRow.LayoutOrder = _ord(pages.Config); newRow.Parent = pages.Config

local nameBox = Instance.new("TextBox")
nameBox.Size = UDim2.new(1, -110, 0, 30)
nameBox.Position = UDim2.new(0, 0, 0, 3)
nameBox.BackgroundColor3 = T.Panel
nameBox.PlaceholderText = "new preset name (e.g. legit)"
nameBox.PlaceholderColor3 = T.Muted
nameBox.Text = ""
nameBox.TextColor3 = T.Header
nameBox.Font = Enum.Font.Code
nameBox.TextSize = 12
nameBox.ClearTextOnFocus = false
nameBox.BorderSizePixel = 0
nameBox.Parent = newRow
Instance.new("UICorner", nameBox).CornerRadius = UDim.new(0, 8)

local addBtn = Instance.new("TextButton")
addBtn.Size = UDim2.new(0, 100, 0, 30)
addBtn.Position = UDim2.new(1, -100, 0, 3)
addBtn.BackgroundColor3 = T.Cyan
addBtn.Text = "Save state as"
addBtn.TextColor3 = T.Bg
addBtn.Font = Enum.Font.GothamBold
addBtn.TextSize = 11
addBtn.BorderSizePixel = 0
addBtn.AutoButtonColor = false
addBtn.Parent = newRow
Instance.new("UICorner", addBtn).CornerRadius = UDim.new(0, 8)

local presetList = Instance.new("Frame")
presetList.Size = UDim2.new(1, 0, 0, 0)
presetList.AutomaticSize = Enum.AutomaticSize.Y
presetList.BackgroundTransparency = 1
presetList.LayoutOrder = _ord(pages.Config); presetList.Parent = pages.Config
local plLayout = Instance.new("UIListLayout"); plLayout.Padding = UDim.new(0, 6); plLayout.Parent = presetList

local function renderPresets()
    for _, c in ipairs(presetList:GetChildren()) do
        if not c:IsA("UIListLayout") then c:Destroy() end
    end
    _presetBindButtons = {}
    local names = {}
    for n in pairs(S.Presets) do table.insert(names, n) end
    table.sort(names)
    for _, name in ipairs(names) do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 36)
        row.BackgroundColor3 = T.Card
        row.BorderSizePixel = 0
        row.Parent = presetList
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
        Instance.new("UIStroke", row).Color = T.Stroke

        local lbl = Instance.new("TextLabel")
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamMedium
        lbl.TextSize = 12
        lbl.TextColor3 = T.Soft
        lbl.Text = name
        lbl.Size = UDim2.new(0.4, -12, 1, 0)
        lbl.Position = UDim2.new(0, 12, 0, 0)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Parent = row

        local loadB = Instance.new("TextButton")
        loadB.Size = UDim2.new(0, 70, 0, 24)
        loadB.Position = UDim2.new(0.4, 0, 0.5, -12)
        loadB.BackgroundColor3 = T.Panel
        loadB.Text = "Load"
        loadB.TextColor3 = T.Cyan
        loadB.Font = Enum.Font.GothamBold
        loadB.TextSize = 11
        loadB.BorderSizePixel = 0
        loadB.AutoButtonColor = false
        loadB.Parent = row
        Instance.new("UICorner", loadB).CornerRadius = UDim.new(0, 8)
        loadB.MouseButton1Click:Connect(function() applyPreset(name) end)

        local bindB = Instance.new("TextButton")
        bindB.Size = UDim2.new(0, 70, 0, 24)
        bindB.Position = UDim2.new(0.4, 76, 0.5, -12)
        bindB.BackgroundColor3 = T.Panel
        bindB.Text = S.PresetBinds[name] or "bind"
        bindB.TextColor3 = T.Pink
        bindB.Font = Enum.Font.GothamBold
        bindB.TextSize = 11
        bindB.BorderSizePixel = 0
        bindB.AutoButtonColor = false
        bindB.Parent = row
        Instance.new("UICorner", bindB).CornerRadius = UDim.new(0, 8)
        _presetBindButtons[name] = bindB
        bindB.MouseButton1Click:Connect(function()
            if _pendingPresetBindFor == name then
                S.PresetBinds[name] = nil
                bindB.Text = "bind"
                _pendingPresetBindFor = nil
            else
                _pendingPresetBindFor = name
                bindB.Text = "..."
            end
        end)

        local delB = Instance.new("TextButton")
        delB.Size = UDim2.new(0, 50, 0, 24)
        delB.Position = UDim2.new(1, -56, 0.5, -12)
        delB.BackgroundColor3 = T.Panel
        delB.Text = "del"
        delB.TextColor3 = T.Red
        delB.Font = Enum.Font.GothamBold
        delB.TextSize = 11
        delB.BorderSizePixel = 0
        delB.AutoButtonColor = false
        delB.Parent = row
        Instance.new("UICorner", delB).CornerRadius = UDim.new(0, 8)
        delB.MouseButton1Click:Connect(function()
            S.Presets[name] = nil
            S.PresetBinds[name] = nil
            renderPresets()
        end)
    end
end

addBtn.MouseButton1Click:Connect(function()
    local n = (nameBox.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if #n == 0 then return end
    snapshotToPreset(n)
    nameBox.Text = ""
    renderPresets()
end)

renderPresets()
-- Make sure presets re-render after a full config load.
table.insert(UIRefresh, renderPresets)

local function refreshAllUI()
    for _, fn in ipairs(UIRefresh) do pcall(fn) end
end

saveBtn.MouseButton1Click:Connect(function()
    local ok, msg = saveConfig()
    cfgStatus.Text = ok and ("saved OK (" .. tostring(msg) .. ")") or ("save failed: " .. tostring(msg))
    print("[NetSaint] config save ok=" .. tostring(ok) .. " msg=" .. tostring(msg))
end)
loadBtn.MouseButton1Click:Connect(function()
    local ok, msg = loadConfig()
    if ok then refreshAllUI() end
    cfgStatus.Text = ok and "loaded + UI synced" or ("load failed: " .. tostring(msg))
    print("[NetSaint] config load ok=" .. tostring(ok) .. " msg=" .. tostring(msg))
end)

-- Auto-load on start: picks last-saved state, the pristine default, or a
-- named preset depending on S.BootMode read from disk.
do
    if type(isfile) == "function" and isfile(CONFIG_FILE) then
        local okR, content = pcall(readfile, CONFIG_FILE)
        if okR then
            local okD, dec = pcall(function() return HttpService:JSONDecode(content) end)
            if okD and type(dec) == "table" and dec.AutoLoad then
                local mode = dec.BootMode or "last"
                -- Always restore the stable identity bits (binds, presets, theme,
                -- and the boot mode itself) regardless of which state we boot into.
                for _, k in ipairs({"Binds","Presets","PresetBinds","ThemeKey","CustomTheme","Macros","AutoLoad","BootMode"}) do
                    if dec[k] ~= nil and type(S[k]) == type(dec[k]) then S[k] = dec[k] end
                end
                if mode == "default" then
                    for k, v in pairs(_defaultState) do S[k] = v end
                    -- but keep the "always" keys we just reloaded
                    for _, k in ipairs({"Binds","Presets","PresetBinds","ThemeKey","CustomTheme","Macros","AutoLoad","BootMode"}) do
                        if dec[k] ~= nil and type(S[k]) == type(dec[k]) then S[k] = dec[k] end
                    end
                    print("[NetSaint] boot mode: default (pristine state)")
                elseif type(mode) == "string" and mode:sub(1, 7) == "preset:" then
                    local name = mode:sub(8)
                    if applyPreset and S.Presets and S.Presets[name] then
                        applyPreset(name)
                        print("[NetSaint] boot mode: preset '" .. name .. "'")
                    else
                        local ok = loadConfig(); print("[NetSaint] boot preset '" .. name .. "' missing, fell back to last. ok=" .. tostring(ok))
                    end
                else
                    local ok = loadConfig()
                    print("[NetSaint] boot mode: last (ok=" .. tostring(ok) .. ")")
                end
                refreshAllUI()
            end
        end
    end
end

selectTab("Aim")

-- ============================================================
-- AIM LOCK  (hold RMB, camera lerp toward target)
-- ============================================================
local rmb = false
UserInputService.InputBegan:Connect(function(i, p)
    if p then return end
    if i.UserInputType == Enum.UserInputType.MouseButton2 then rmb = true end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton2 then rmb = false end
end)

RunService.RenderStepped:Connect(function()
    fovRing.Visible = S.AimLock
    if not S.AimLock or not rmb then return end
    local tgt = pickTarget()
    if not tgt then return end
    local cf = Camera.CFrame
    local goal = CFrame.lookAt(cf.Position, tgt.Position)
    local alpha = 1 - math.clamp(S.Smooth, 0, 0.99)
    Camera.CFrame = cf:Lerp(goal, alpha)
end)

-- ============================================================
-- INFINITE JUMP
-- ============================================================
UserInputService.JumpRequest:Connect(function()
    if not S.InfJump then return end
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end)

-- ============================================================
-- FULLBRIGHT
-- ============================================================
local origLight = {
    Brightness = Lighting.Brightness,
    ClockTime  = Lighting.ClockTime,
    FogEnd     = Lighting.FogEnd,
    GlobalShadows = Lighting.GlobalShadows,
    Ambient    = Lighting.Ambient,
    OutdoorAmbient = Lighting.OutdoorAmbient,
}
local fbWasOn = false
task.spawn(function()
    while not S.Unloaded do
        if S.Fullbright then
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.FogEnd = 1e6
            Lighting.GlobalShadows = false
            Lighting.Ambient = Color3.new(1,1,1)
            Lighting.OutdoorAmbient = Color3.new(1,1,1)
            fbWasOn = true
        elseif fbWasOn then
            for k,v in pairs(origLight) do pcall(function() Lighting[k] = v end) end
            fbWasOn = false
        end
        task.wait(0.5)
    end
end)

-- ============================================================
-- ESP + Tracers
-- ============================================================
local espCache = {}
local function makeESP()
    local box = Instance.new("Frame")
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Parent = overlayESP
    local str = Instance.new("UIStroke"); str.Thickness = 1; str.Color = T.Cyan; str.Parent = box
    local name = Instance.new("TextLabel")
    name.BackgroundTransparency = 1
    name.Font = Enum.Font.GothamBold
    name.TextSize = 11
    name.TextColor3 = T.Header
    name.TextStrokeTransparency = 0
    name.Size = UDim2.new(1, 0, 0, 14)
    name.Position = UDim2.new(0, 0, 0, -16)
    name.Parent = box
    local dist = Instance.new("TextLabel")
    dist.BackgroundTransparency = 1
    dist.Font = Enum.Font.GothamMedium
    dist.TextSize = 10
    dist.TextColor3 = T.Cyan
    dist.TextStrokeTransparency = 0
    dist.Size = UDim2.new(1, 0, 0, 12)
    dist.Position = UDim2.new(0, 0, 1, 2)
    dist.Parent = box
    local hp = Instance.new("Frame"); hp.BackgroundColor3 = Color3.fromRGB(30,30,30); hp.BorderSizePixel = 0; hp.Size = UDim2.new(0,3,1,0); hp.Position = UDim2.new(0,-6,0,0); hp.Parent = box
    local hpF = Instance.new("Frame"); hpF.BackgroundColor3 = T.Green; hpF.BorderSizePixel = 0; hpF.AnchorPoint = Vector2.new(0,1); hpF.Position = UDim2.new(0,0,1,0); hpF.Size = UDim2.new(1,0,1,0); hpF.Parent = hp
    return { box=box, stroke=str, name=name, dist=dist, hpF=hpF }
end
Players.PlayerRemoving:Connect(function(p)
    local c = p.Character
    if c and espCache[c] then
        for _,v in pairs(espCache[c]) do if typeof(v)=="Instance" then v:Destroy() end end
        espCache[c] = nil
    end
end)
-- Periodic sweep removes ESP cache entries whose character is gone (dead or respawned).
task.spawn(function()
    while not S.Unloaded do
        for k, e in pairs(espCache) do
            if not (typeof(k) == "Instance" and k.Parent) then
                for _, v in pairs(e) do if typeof(v) == "Instance" then v:Destroy() end end
                espCache[k] = nil
            end
        end
        task.wait(5)
    end
end)

RunService.RenderStepped:Connect(function()
    -- Enemy ESP + Glow cover both real players AND tagged bots.
    local allChars = getAllCharacters()
    -- First pass: strip visuals from teammates / LP.
    for _, entry in ipairs(allChars) do
        local c = entry.char
        if c == LP.Character or charIsTeammate(c) then
            if espCache[c] then espCache[c].box.Visible = false end
            local thl = c:FindFirstChild("NetSaintGlow")
            if thl then thl:Destroy() end
        end
    end
    -- Second pass: enemies.
    for _, entry in ipairs(allChars) do
        local char = entry.char
        if char ~= LP.Character and not charIsTeammate(char) then
            local plr = entry.player  -- may be nil for bots
            local hrp = char:FindFirstChild("HumanoidRootPart")
            local head = char:FindFirstChild("Head")
            local hum = char:FindFirstChildOfClass("Humanoid")
            local cacheKey = char  -- key by character model; works for bots too
            if (not S.ESP and not S.Glow) or not hrp or not head or not hum or hum.Health <= 0 then
                if espCache[cacheKey] then espCache[cacheKey].box.Visible = false end
                -- Only strip glow when the user turns Glow off. On a brief
                -- hum.Health==0 blip (knockdown / tool swap) leave the
                -- Highlight so it doesn't flicker off and on.
                if not S.Glow then
                    local hl = char and char:FindFirstChild("NetSaintGlow")
                    if hl then hl:Destroy() end
                end
            else
                local e = espCache[cacheKey]
                if not e then e = makeESP(); espCache[cacheKey] = e end
                local headTop = head.Position + Vector3.new(0, 0.6, 0)
                local foot = hrp.Position - Vector3.new(0, 2.5, 0)
                local hs, hon = worldToVp(headTop)
                local fs, fon = worldToVp(foot)
                if S.ESP and hon and fon then
                    local h = math.max(10, fs.Y - hs.Y)
                    local w = h * 0.5
                    e.box.Visible = true
                    e.box.Position = UDim2.new(0, hs.X - w/2, 0, hs.Y)
                    e.box.Size = UDim2.new(0, w, 0, h)
                    e.name.Visible = S.ShowNames
                    local baseName = plr and plr.DisplayName or char.Name
                    if S.WeaponESP then
                        local eq = char:GetAttribute("Equipped") or char:GetAttribute("Tool")
                        if not eq then
                            for _, d in ipairs(char:GetChildren()) do
                                if d:IsA("Tool") then eq = d.Name; break end
                            end
                        end
                        e.name.Text = baseName .. "  [" .. tostring(eq or "?") .. "]"
                    else
                        e.name.Text = baseName
                    end
                    e.dist.Visible = S.ShowDist
                    e.hpF.Parent.Visible = S.ShowHP
                    local frac = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
                    e.hpF.Size = UDim2.new(1, 0, frac, 0)
                    e.hpF.BackgroundColor3 = frac > 0.5 and T.Green or (frac > 0.25 and Color3.fromRGB(255,200,80) or T.Red)
                    local charPos = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                    if charPos then
                        e.dist.Text = string.format("%d studs", (charPos.Position - hrp.Position).Magnitude)
                    end
                else
                    e.box.Visible = false
                end
                if S.Glow then
                    local hl = char:FindFirstChild("NetSaintGlow")
                    if not hl then
                        hl = Instance.new("Highlight")
                        hl.Name = "NetSaintGlow"
                        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        hl.FillTransparency = 0.5
                        hl.OutlineColor = T.Cyan
                        hl.OutlineTransparency = 0
                        hl.Parent = char
                    end
                    hl.FillColor = Color3.fromRGB(S.GlowR, S.GlowG, S.GlowB)
                else
                    local hl = char:FindFirstChild("NetSaintGlow")
                    if hl then hl:Destroy() end
                end
            end
        end
    end
end)

-- ============================================================
-- ANTI-AFK
-- ============================================================
LP.Idled:Connect(function()
    if not S.AntiAFK then return end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end)

-- ============================================================
-- HOTKEYS + UNLOAD
-- ============================================================
local function unload()
    S.Unloaded = true
    S.AttackAura = false; S.AimLock = false; S.ESP = false; S.Glow = false; S.InfJump = false; S.Fullbright = false; S.FlyOn = false
    S.AutoKill = false; S.Stalk = false; S.Backstab = false; S.NoClip = false; S.SpeedOn = false; S.JumpOn = false
    S.SafeFlee = false; S.AutoMed = false
    _G.NetSaint_auraDriving = false
    _G.NetSaint_backstabActive = false
    -- Kill the fly BodyVelocity / BodyGyro + zero velocity. Without this the
    -- BV stays parented to HRP after unload and keeps pushing the character.
    pcall(_killFly)
    -- Restore InputStats so the game's Simulation stops seeing zeroed input
    -- stats (which was making the char auto-walk even with the menu unloaded).
    if _G.NetSaint_InputStatsMod and _G.NetSaint_InputStatsOrig then
        local Stats = _G.NetSaint_InputStatsMod
        local orig = _G.NetSaint_InputStatsOrig
        for k, v in pairs(orig) do pcall(function() Stats[k] = v end) end
    end
    local char0 = LP.Character
    local hum0 = char0 and char0:FindFirstChildOfClass("Humanoid")
    local hrp0 = char0 and char0:FindFirstChild("HumanoidRootPart")
    if hrp0 then
        -- Belt + suspenders: remove any BodyMover still parented to HRP, and
        -- re-attach any orphaned TribesHull so noclip + physics state reset.
        for _, d in ipairs(hrp0:GetChildren()) do
            if d:IsA("BodyVelocity") or d:IsA("BodyGyro") or d:IsA("LinearVelocity") or d:IsA("AlignPosition") then
                pcall(function() d:Destroy() end)
            end
        end
        pcall(function() hrp0.AssemblyLinearVelocity = Vector3.zero end)
        pcall(function() hrp0.AssemblyAngularVelocity = Vector3.zero end)
    end
    if hum0 then
        pcall(function() hum0.PlatformStand = false end)
        pcall(function() hum0:Move(Vector3.zero, false) end)
        if hrp0 then pcall(function() hum0:MoveTo(hrp0.Position) end) end
        pcall(function() hum0.WalkToPart = nil end)
        pcall(function() hum0:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    end
    -- Re-attach any TribesHull we unparented for noclip, so the game's
    -- Simulation / collision stops freaking out and auto-walking the char.
    if hrp0 and _G.NetSaint_getOrphanedHull then
        local oh = _G.NetSaint_getOrphanedHull()
        if oh and oh.Parent == nil then
            pcall(function() oh.Parent = hrp0 end)
            _G.NetSaint_setOrphanedHull(nil)
        end
    end
    -- Restore all character part collision + state so the humanoid behaves normally.
    if char0 then
        for _, d in ipairs(char0:GetDescendants()) do
            if d:IsA("BasePart") then
                pcall(function() d.CanCollide = true end)
                pcall(function() d.CanTouch = true end)
            end
        end
        if hum0 then
            pcall(function() hum0:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true) end)
            pcall(function() hum0:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true) end)
            pcall(function() hum0:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true) end)
            pcall(function() hum0:SetStateEnabled(Enum.HumanoidStateType.Climbing, true) end)
            pcall(function() hum0:SetStateEnabled(Enum.HumanoidStateType.Seated, true) end)
        end
    end
    for p, e in pairs(espCache) do for _,v in pairs(e) do if typeof(v)=="Instance" then v:Destroy() end end; espCache[p] = nil end
    pcall(function() gui:Destroy() end)
    pcall(function() overlayESP:Destroy() end)
    pcall(function() overlayFOV:Destroy() end)
    -- Also kill every extra ScreenGui we spawned outside the main window.
    local parent = (gethui and gethui()) or game:GetService("CoreGui")
    for _, name in ipairs({ "NetSaint_PlayerList", "NetSaint_Radar", "NetSaint_Crosshair",
        "NetSaint_Hitmarker", "NetSaint_Cheatsheet", "NetSaint_FPS", "NetSaint_BowArc",
        "NetSaint_Flash" }) do
        local g = parent and parent:FindFirstChild(name)
        if g then pcall(function() g:Destroy() end) end
    end
    for k,v in pairs(origLight) do pcall(function() Lighting[k] = v end) end
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hum then
        hum.WalkSpeed = 16; hum.JumpPower = 50
        pcall(function() hum.PlatformStand = false end)
        pcall(function() hum:Move(Vector3.zero, false) end)
        pcall(function() hum.WalkToPart = nil end)
    end
    if char then pcall(function() char:SetAttribute("SSpeed", 21) end) end
    -- Post-unload settle task: for 2s force MoveDirection to zero + wipe any
    -- lingering waypoint so Tribes' Simulation stops seeing stale state.
    task.spawn(function()
        local t0 = os.clock()
        while os.clock() - t0 < 2 do
            local c = LP.Character
            local h = c and c:FindFirstChildOfClass("Humanoid")
            local hp = c and c:FindFirstChild("HumanoidRootPart")
            if h and hp then
                pcall(function() h:Move(Vector3.zero, false) end)
                pcall(function() h.WalkToPoint = hp.Position end)
                pcall(function() h.WalkToPart = nil end)
                pcall(function() h.PlatformStand = false end)
                pcall(function() hp.AssemblyLinearVelocity = Vector3.new(0, hp.AssemblyLinearVelocity.Y, 0) end)
            end
            task.wait(0.05)
        end
    end)
    print("[NetSaint] unloaded")
end

closeBtn.MouseButton1Click:Connect(function() main.Visible = not main.Visible end)
unloadBtn.MouseButton1Click:Connect(unload)

UserInputService.InputBegan:Connect(function(i, p)
    -- Chat open: ignore all bind/key triggers so typing /commands or chat
    -- doesn't fire toggles, fly, preset apply, etc.
    if UserInputService:GetFocusedTextBox() then return end
    if rebindTarget and i.KeyCode ~= Enum.KeyCode.Unknown then
        S[rebindTarget] = i.KeyCode
        rebindTarget = nil
        return
    end
    -- Preset-bind capture. Only accept mouse buttons when click is NOT
    -- consumed by the menu (so clicking other menu buttons doesn't bind
    -- MouseButton1 instead of flipping a toggle).
    if _pendingPresetBindFor and i.KeyCode ~= Enum.KeyCode.Escape then
        if i.KeyCode == Enum.KeyCode.Backspace then
            S.PresetBinds[_pendingPresetBindFor] = nil
            local b = _presetBindButtons[_pendingPresetBindFor]
            if b then b.Text = "bind" end
            _pendingPresetBindFor = nil
            return
        end
        local name
        if i.KeyCode ~= Enum.KeyCode.Unknown then
            name = i.KeyCode.Name
        elseif not p and (i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.MouseButton2
            or i.UserInputType == Enum.UserInputType.MouseButton3) then
            name = i.UserInputType.Name
        end
        if name then
            S.PresetBinds[_pendingPresetBindFor] = name
            local b = _presetBindButtons[_pendingPresetBindFor]
            if b then b.Text = name:gsub("^Mouse", "M") end
            _pendingPresetBindFor = nil
            return
        end
    end
    -- Preset-bind fire: user pressed a key bound to a preset -> apply it.
    do
        local isMouseInput = (i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.MouseButton2
            or i.UserInputType == Enum.UserInputType.MouseButton3)
        if not (isMouseInput and p) then
            for presetName, bindName in pairs(S.PresetBinds) do
                if i.KeyCode.Name == bindName or i.UserInputType.Name == bindName then
                    applyPreset(presetName)
                    return
                end
            end
        end
    end
    if _pendingBindFor and i.KeyCode ~= Enum.KeyCode.Escape then
        -- Backspace clears the bind instead of setting it.
        if i.KeyCode == Enum.KeyCode.Backspace then
            S.Binds[_pendingBindFor] = nil
            local b = _bindButtons[_pendingBindFor]
            if b then b.Text = "-" end
            _pendingBindFor = nil
            return
        end
        local name
        if i.KeyCode ~= Enum.KeyCode.Unknown then
            name = i.KeyCode.Name
        elseif not p and (i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.MouseButton2
            or i.UserInputType == Enum.UserInputType.MouseButton3) then
            name = i.UserInputType.Name
        end
        if name then
            S.Binds[_pendingBindFor] = name
            local b = _bindButtons[_pendingBindFor]
            if b then b.Text = name:gsub("^Mouse", "M") end
            _pendingBindFor = nil
            return
        end
    end
    -- Any user-configured bind flips its toggle. For mouse buttons we skip
    -- when the click was consumed by UI, so clicks on the menu don't
    -- unintentionally toggle whatever mouse button was bound.
    local isMouseInput = (i.UserInputType == Enum.UserInputType.MouseButton1
        or i.UserInputType == Enum.UserInputType.MouseButton2
        or i.UserInputType == Enum.UserInputType.MouseButton3)
    if not (isMouseInput and p) then
        for stateKey, bindName in pairs(S.Binds) do
            if i.KeyCode.Name == bindName or i.UserInputType.Name == bindName then
                S[stateKey] = not S[stateKey]
                for _, fn in ipairs(UIRefresh) do pcall(fn) end
                return
            end
        end
    end
    if i.KeyCode == S.KeyMenu then
        main.Visible = not main.Visible
        return
    end
    if i.KeyCode == S.KeyUnload then
        unload()
        return
    end
    if p then return end
    if i.KeyCode == S.KeyFly then
        S.FlyOn = not S.FlyOn
    end
end)

applyMovement()

-- ============================================================
-- NOCLIP: CanCollide=false on all character parts each frame.
-- Restores on toggle off.
-- ============================================================
do
    local wasOn = false
    local extendUntil = 0
    local orphanedHull = nil
    _G.NetSaint_getOrphanedHull = function() return orphanedHull end
    _G.NetSaint_setOrphanedHull = function(v) orphanedHull = v end
    local suppressUntil = 0  -- round-start grace: don't touch hull/noclip
    LP.CharacterAdded:Connect(function()
        suppressUntil = os.clock() + 3
        orphanedHull = nil
        _G.NetSaint_backstabActive = false
        _G.NetSaint_auraDriving = false
    end)
    -- Also watch for server round-start TPs that don't fire CharacterAdded.
    -- Big position jumps or an STp attribute bump both signal "fresh round",
    -- suppress all noclip effects for 2.5 s so the floor sticks.
    task.spawn(function()
        local lastP
        while not S.Unloaded do
            local char = LP.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp then
                local p = hrp.Position
                if lastP and (p - lastP).Magnitude > 40 then
                    suppressUntil = os.clock() + 2.5
                    orphanedHull = nil
                    _G.NetSaint_backstabActive = false
                    _G.NetSaint_auraDriving = false
                end
                lastP = p
            end
            task.wait(0.2)
        end
    end)
    local function enforce()
        if S.Unloaded then return end
        local char = LP.Character
        if not char then return end
        -- Round-start / respawn grace: re-parent any orphan hull NOW and
        -- bail so Simulation can wire the character back up cleanly.
        if os.clock() < suppressUntil then
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if orphanedHull and hrp and orphanedHull.Parent == nil then
                pcall(function() orphanedHull.Parent = hrp end)
            end
            orphanedHull = nil
            return
        end
        -- Backstab/AutoKill persistence only while fly is ALSO on. Once fly is
        -- off, let the character land normally even if an aura flag flaps.
        local backstabWants = _G.NetSaint_backstabActive
            or (S.FlyOn and ((S.AttackAura and S.Backstab) or S.AutoKill))
        local active = S.NoClip or S.FlyOn or backstabWants
        local needHullOff = S.NoClip or S.FlyOn or backstabWants
        -- Force-restore after fly ends to prevent floor fall-through. But if
        -- backstab/noclip still want the hull off, keep it off.
        if _G.NetSaint_forceHullRestore then
            if not needHullOff then
                local hrp = char:FindFirstChild("HumanoidRootPart")
                if orphanedHull and hrp then
                    pcall(function() orphanedHull.Parent = hrp end)
                    orphanedHull = nil
                end
            end
            _G.NetSaint_forceHullRestore = false
        end
        -- Extend only applies to noclip/backstab which actually need a smoothed
        -- release window. Fly transitions should snap back immediately so the
        -- char doesn't fall through the floor the frame after fly ends.
        if S.NoClip or backstabWants then extendUntil = os.clock() + 0.5 end
        if active or os.clock() < extendUntil then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum then
                if active then
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false) end)
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false) end)
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false) end)
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false) end)
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false) end)
                    pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
                else
                    -- Extend window without an active feature: hand the humanoid
                    -- back so gravity + landing animations work again.
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true) end)
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true) end)
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true) end)
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true) end)
                    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true) end)
                    pcall(function() hum.PlatformStand = false end)
                end
            end
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA("BasePart") then
                    if active then
                        d.CanCollide = false
                        d.CanTouch = false
                        pcall(function() d.CollisionGroup = "Default" end)
                    else
                        -- Extend without an active feature: restore collision
                        -- so the char can stand on the floor while we hold the
                        -- state-override window.
                        if d.Name ~= "HumanoidRootPart" then
                            d.CanCollide = true
                        end
                        d.CanTouch = true
                    end
                end
            end
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if needHullOff then
                local tribesHull = hrp and hrp:FindFirstChild("TribesHull")
                if tribesHull then
                    orphanedHull = tribesHull
                    tribesHull.Parent = nil
                end
            elseif orphanedHull and hrp then
                -- Transition: wall-clip no longer needed. Put the hull back
                -- so gravity catches you on the floor instead of plunging.
                pcall(function() orphanedHull.Parent = hrp end)
                orphanedHull = nil
            end
            wasOn = true
        elseif wasOn then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum then
                pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true) end)
                pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true) end)
                pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true) end)
                pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true) end)
                pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true) end)
                pcall(function() hum.PlatformStand = false end)
                pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
            end
            pcall(function()
                for _, d in ipairs(char:GetDescendants()) do
                    if d:IsA("BasePart") then
                        d.CanTouch = true
                        if d.Name ~= "HumanoidRootPart" then
                            d.CanCollide = true
                        end
                    end
                end
            end)
            -- Restore orphaned hull on full release too, as a safety net.
            local hrp2 = char:FindFirstChild("HumanoidRootPart")
            if orphanedHull and hrp2 then
                pcall(function() orphanedHull.Parent = hrp2 end)
                orphanedHull = nil
            end
            -- Auto-unstuck: after noclip releases, check if HRP is inside
            -- any world geometry. If so, teleport up until clear (max 10 tries).
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hrp then
                local params = OverlapParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = { char }
                for _ = 1, 10 do
                    local ok, hits = pcall(function()
                        return workspace:GetPartBoundsInBox(hrp.CFrame, hrp.Size + Vector3.new(0.4,0.4,0.4), params)
                    end)
                    if not ok or not hits or #hits == 0 then break end
                    hrp.CFrame = hrp.CFrame + Vector3.new(0, 2, 0)
                end
            end
            wasOn = false
        end
    end
    RunService.Stepped:Connect(enforce)
    RunService.Heartbeat:Connect(enforce)
    RunService.RenderStepped:Connect(enforce)

    -- Continuous auto-unstuck. Keep a ring buffer of recent safe positions
    -- (where HRP was not inside geometry). On detected server TP OR on
    -- discovering we're stuck, first try teleporting to the last safe
    -- position, then fall back to lifting straight up.
    local safeQueue = {}     -- newest first, cap 20
    local SAFE_CAP = 20
    local lastPos = nil
    local lastCheck = 0
    local function isStuck(hrp, char)
        local params = OverlapParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { char }
        local ok, hits = pcall(function()
            return workspace:GetPartBoundsInBox(hrp.CFrame, hrp.Size + Vector3.new(0.4,0.4,0.4), params)
        end)
        return ok and hits and #hits > 0
    end
    -- Auto-unstuck disabled; toggle NoClip or Fly to escape walls manually.
end

-- ============================================================
-- FLY (shares the HRP BodyVelocity/BodyGyro with Attack Aura).
-- Aura's loop runs AFTER fly's each frame and overrides when it wants to
-- drive (via _auraDriving flag). This prevents the two systems from
-- fighting over bv.Velocity and freezing the player.
-- ============================================================
_G.NetSaint_auraDriving = false
local flyBv, flyBg
local function _killFly()
    -- Idempotent: only do the heavy cleanup when BV/BG actually existed. Called
    -- every frame while fly is off, so repeatedly re-issuing MoveTo and
    -- zeroing velocity would make the char chase a stale waypoint = "random walk".
    local hadMover = (flyBv ~= nil) or (flyBg ~= nil)
    if flyBv then pcall(function() flyBv:Destroy() end); flyBv=nil end
    if flyBg then pcall(function() flyBg:Destroy() end); flyBg=nil end
    if not hadMover then return end
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hum then hum.PlatformStand = false end
    if hrp then
        pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
        pcall(function() hrp.AssemblyAngularVelocity = Vector3.zero end)
    end
    if hum then
        pcall(function() hum:Move(Vector3.zero, false) end)
        pcall(function() hum.WalkToPart = nil end)
        if hrp then pcall(function() hum.WalkToPoint = hrp.Position end) end
    end
    _G.NetSaint_flyBaselineY = nil
    _G.NetSaint_forceHullRestore = true
end

local function _ensureFly(hrp)
    if not flyBv or not flyBv.Parent then
        flyBv = Instance.new("BodyVelocity")
        flyBv.MaxForce = Vector3.new(1e9,1e9,1e9)
        flyBv.Velocity = Vector3.zero
        flyBv.P = 1e5
        flyBv.Parent = hrp
    end
    if not flyBg or not flyBg.Parent then
        flyBg = Instance.new("BodyGyro")
        flyBg.MaxTorque = Vector3.new(1e9,1e9,1e9)
        flyBg.D = 50
        flyBg.P = 1e4
        flyBg.Parent = hrp
    end
end
RunService.Heartbeat:Connect(function()
    if S.Unloaded then _killFly(); return end
    -- While chat/any TextBox is focused, don't read WASD/Space etc.
    if UserInputService:GetFocusedTextBox() then return end
    if not S.FlyOn and not _G.NetSaint_auraDriving then
        _killFly()
        return
    end
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return end
    hum.PlatformStand = true
    _ensureFly(hrp)
    -- If aura is driving this frame, skip WASD to prevent tug-of-war.
    if _G.NetSaint_auraDriving then return end
    if S.FlyOn then
        local cf = Camera.CFrame
        local look = cf.LookVector
        local right = cf.RightVector
        local move = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += look end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= look end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= right end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += right end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then move -= Vector3.yAxis end
        if move.Magnitude > 0 then move = move.Unit * S.FlySpeed end
        flyBv.Velocity = move
        flyBg.CFrame = cf
    end
end)

-- ============================================================
-- INPUTSTATS WATCHDOG BYPASS (kept so other mods don't trip detection)
-- ============================================================
do
    local okCore, Core = pcall(function()
        return LP:WaitForChild("PlayerScripts", 10):WaitForChild("Core", 10)
    end)
    if okCore and Core then
        local okMod, Stats = pcall(function() return require(Core:WaitForChild("InputStats", 10)) end)
        if okMod and type(Stats) == "table" then
            local noop = function() end
            local zero = function() return 0 end
            -- Snapshot originals so unload can restore them, otherwise the
            -- game's Simulation sees permanently-zeroed input stats and the
            -- char drifts around on its own after the menu is gone.
            local orig = {
                Take = Stats.Take, Note = Stats.Note,
                Caller = Stats.Caller, Watch = Stats.Watch, Hooked = Stats.Hooked,
            }
            _G.NetSaint_InputStatsOrig = orig
            _G.NetSaint_InputStatsMod = Stats
            pcall(function() Stats.Take = zero end)
            pcall(function() Stats.Note = noop end)
            pcall(function() Stats.Caller = noop end)
            pcall(function() Stats.Watch = noop end)
            pcall(function() Stats.Hooked = noop end)
            print("[NetSaint] InputStats watchdog neutralised")
        end
    end
end

-- ============================================================
-- ATTACK AURA: aim at nearest enemy in range, click LMB at AuraRate.
-- Uses the game's own input pipeline (mousebutton1click), so the server
-- sees a normal client-driven swing/fire. InputStats bypass above keeps
-- the watchdog bits at 0 while we do this.
-- ============================================================
do
    -- Collect every enemy (players + bots) within range, ordered by distance.
    local function enemiesInRange(rangeStuds, ignoreLOS, unlimited, ignoreYCheck)
        local char = LP.Character
        local myHrp = char and char:FindFirstChild("HumanoidRootPart")
        if not myHrp then return {} end
        local maxDist = (unlimited and math.huge) or (rangeStuds + 1.2)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { char }
        local list = {}
        for _, entry in ipairs(getAllCharacters()) do
            local c = entry.char
            if not charIsTeammate(c) then
                local hrp = c:FindFirstChild("HumanoidRootPart")
                local hum = c:FindFirstChildOfClass("Humanoid")
                if hrp and hum and hum.Health > 0 then
                    local delta = hrp.Position - myHrp.Position
                    local d = delta.Magnitude
                    if d < maxDist and (ignoreYCheck or math.abs(delta.Y) < 8) then
                        local hasLOS = true
                        if not ignoreLOS then
                            local hit = workspace:Raycast(myHrp.Position, delta, params)
                            hasLOS = (not hit) or hit.Instance:IsDescendantOf(c)
                        end
                        if hasLOS then
                            table.insert(list, { head = c:FindFirstChild("Head") or hrp, char = c, hrp = hrp, dist = d })
                        end
                    end
                end
            end
        end
        table.sort(list, function(a, b) return a.dist < b.dist end)
        return list
    end

    -- Smarter target picker. Score = distance - threat_bonus - lowhp_bonus.
    -- Pick the LOWEST score (not just raw nearest). Still enforces range
    -- unless unlimited=true.
    local function nearestInRange(rangeStuds, ignoreLOS, unlimited, ignoreYCheck)
        local char = LP.Character
        local myHrp = char and char:FindFirstChild("HumanoidRootPart")
        if not myHrp then return nil, nil, nil end
        local maxDist = (unlimited and math.huge) or (rangeStuds + 1.2)
        local raycastParams = RaycastParams.new()
        raycastParams.FilterType = Enum.RaycastFilterType.Exclude
        raycastParams.FilterDescendantsInstances = { char }
        local best, bestScore, bestChar, bestHrp = nil, math.huge, nil, nil
        for _, entry in ipairs(getAllCharacters()) do
            local c = entry.char
            if not charIsTeammate(c) then
                local hrp = c:FindFirstChild("HumanoidRootPart")
                local hum = c:FindFirstChildOfClass("Humanoid")
                if hrp and hum and hum.Health > 0 then
                    local delta = hrp.Position - myHrp.Position
                    local d = delta.Magnitude
                    if d < maxDist and (ignoreYCheck or math.abs(delta.Y) < 8) then
                        local hasLOS = true
                        if not ignoreLOS then
                            local hit = workspace:Raycast(myHrp.Position, delta, raycastParams)
                            hasLOS = (not hit) or hit.Instance:IsDescendantOf(c)
                        end
                        if hasLOS then
                            -- Threat: is enemy aiming at me? dot(enemy.Look, toMe) close to 1.
                            local toMe = (myHrp.Position - hrp.Position).Unit
                            local look = hrp.CFrame.LookVector
                            local aim = look:Dot(toMe)
                            local threatBonus = aim > 0.7 and 25 or 0  -- actively aimed at me
                            local hpFrac = hum.Health / math.max(1, hum.MaxHealth)
                            local hpBonus = (1 - hpFrac) * 15  -- low HP targets prioritized
                            local score = d - threatBonus - hpBonus
                            if score < bestScore then
                                best, bestScore, bestChar, bestHrp =
                                    c:FindFirstChild("Head") or hrp, score, c, hrp
                            end
                        end
                    end
                end
            end
        end
        return best, bestChar, bestHrp
    end

    -- Try the server remote first so the aura fires even when the game window
    -- doesn't have OS focus. Fall back to executor mouse synthesis + VIM for
    -- cases where Attack(...) isn't the right remote arg.
    local weaponRemote = Remotes and Remotes:FindFirstChild("WeaponAction")
    local vim = game:GetService("VirtualInputManager")
    local function fireClick()
        if weaponRemote and weaponRemote:IsA("RemoteEvent") then
            local char = LP.Character
            local toolName = char and (char:GetAttribute("Equipped") or char:GetAttribute("Tool"))
            pcall(function() weaponRemote:FireServer("Attack", { tool = toolName or "sword" }) end)
        end
        if vim then
            local mp = LP:GetMouse()
            local x, y = mp.X, mp.Y
            pcall(function() vim:SendMouseButtonEvent(x, y, 0, true, game, 0) end)
            pcall(function() vim:SendMouseButtonEvent(x, y, 0, false, game, 0) end)
        end
        if type(mouse1click) == "function" then pcall(mouse1click); return end
        if type(mousebutton1click) == "function" then pcall(mousebutton1click); return end
        if type(mouse1press) == "function" then
            pcall(mouse1press); task.wait(0.02); pcall(mouse1release); return
        end
    end

    -- Detect whether our equipped weapon is a bow/ranged (prefers distance)
    -- or a melee (wants close range). Reads character attributes + Tools.
    local function amRanged()
        local char = LP.Character
        if not char then return false end
        local eq = tostring(char:GetAttribute("Equipped") or char:GetAttribute("Tool") or "")
        local lo = eq:lower()
        if lo:find("bow") or lo:find("crossbow") or lo:find("gun") or lo:find("pistol")
            or lo:find("throw") or lo:find("grenade") then return true end
        for _, d in ipairs(char:GetChildren()) do
            if d:IsA("Tool") then
                local n = d.Name:lower()
                if n:find("bow") or n:find("crossbow") or n:find("gun") or n:find("pistol")
                    or n:find("throw") or n:find("grenade") then return true end
                break
            end
        end
        return false
    end

    local function backstabPoint(enemyHrp)
        -- Predict where enemy will be looking in 0.2s via angular velocity,
        -- then sit melee or bow distance behind THAT predicted direction.
        local look = enemyHrp.CFrame.LookVector
        local av = enemyHrp.AssemblyAngularVelocity
        if av and av.Magnitude > 0.1 then
            local predAngle = av.Y * 0.2
            local sin, cos = math.sin(predAngle), math.cos(predAngle)
            look = Vector3.new(cos * look.X + sin * look.Z, look.Y, -sin * look.X + cos * look.Z)
        end
        local dist = amRanged() and S.BackstabBowDist or S.BackstabMeleeDist
        return enemyHrp.Position - look * dist
    end

    -- Reuse the shared fly BV/Gyro (defined above). We just signal we're driving.
    local function killAuraFly()
        _G.NetSaint_auraDriving = false
        -- Zero any leftover velocity BEFORE destroying the BodyVelocity, so the
        -- character doesn't keep drifting after a kill. Also zero when fly stays
        -- on so WASD starts fresh from zero.
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
            pcall(function() hrp.AssemblyAngularVelocity = Vector3.zero end)
        end
        if flyBv and flyBv.Parent then flyBv.Velocity = Vector3.zero end
        if flyBg and flyBg.Parent then flyBg.CFrame = Camera.CFrame end
        if not S.FlyOn then _killFly() end
    end
    LP.CharacterAdded:Connect(killAuraFly)
    local function ensureAuraFly(hrp)
        _G.NetSaint_auraDriving = true
        _ensureFly(hrp)
    end

    -- Camera lock on target: runs on RenderStepped so mouse movement can't
    -- drag the camera off between heartbeats.
    RunService.RenderStepped:Connect(function()
        if S.Unloaded then return end
        if not S.AttackAura and not S.Stalk then return end
        local pickRange, ignoreLOS, unlimited, ignoreY
        if S.Stalk then
            pickRange, ignoreLOS, unlimited, ignoreY = S.StalkRange, true, false, true
        elseif S.Backstab then
            pickRange, ignoreLOS, unlimited, ignoreY = S.BackstabRange, true, S.BackstabAnywhere, true
        else
            pickRange, ignoreLOS, unlimited, ignoreY = S.AuraRange, false, false, false
        end
        local tgt = nearestInRange(pickRange, ignoreLOS, unlimited, ignoreY)
        if not tgt then return end
        local cf = Camera.CFrame
        Camera.CFrame = CFrame.lookAt(cf.Position, tgt.Position)
    end)

    local lastClick = 0
    RunService.Heartbeat:Connect(function()
        if S.Unloaded then _G.NetSaint_backstabActive = false; killAuraFly(); return end
        -- STALK: persistent follow-behind regardless of AttackAura state.
        if not S.AttackAura and S.Stalk then
            local char = LP.Character
            local myHrp = char and char:FindFirstChild("HumanoidRootPart")
            if not myHrp then killAuraFly(); return end
            local tgt, tgtChar, tgtHrp = nearestInRange(S.StalkRange, true, false, true)
            if not tgt or not tgtHrp then killAuraFly(); return end
            local cf = Camera.CFrame
            Camera.CFrame = CFrame.lookAt(cf.Position, tgt.Position)
            ensureAuraFly(myHrp)
            local dest = backstabPoint(tgtHrp)
            local delta = dest - myHrp.Position
            local dist = delta.Magnitude
            local speed = math.max(S.FlySpeed, 80)
            flyBv.Velocity = dist > 0.1 and (delta.Unit * math.min(speed, dist * 25)) or Vector3.zero
            flyBg.CFrame = CFrame.lookAt(myHrp.Position, tgtHrp.Position)
            return
        end
        if not S.AttackAura then
            _G.NetSaint_backstabActive = false
            killAuraFly()
            return
        end
        local char = LP.Character
        local myHrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum  = char and char:FindFirstChildOfClass("Humanoid")
        if not myHrp or not hum then return end

        -- Always ignore teammates (isTeammate is enforced inside nearestInRange).
        -- Backstab mode ignores range so we can fly to any live enemy.
        -- Picking order: Stalk > Backstab > plain Aura.
        local pickRange, ignoreLOS, unlimited, ignoreY
        if S.Stalk then
            pickRange, ignoreLOS, unlimited, ignoreY = S.StalkRange, true, false, true
        elseif S.Backstab then
            pickRange, ignoreLOS, unlimited, ignoreY = S.BackstabRange, true, S.BackstabAnywhere, true
        else
            pickRange, ignoreLOS, unlimited, ignoreY = S.AuraRange, false, false, false
        end
        local tgt, tgtChar, tgtHrp = nearestInRange(pickRange, ignoreLOS, unlimited, ignoreY)
        if not tgt or not tgtHrp then
            _G.NetSaint_backstabActive = false
            killAuraFly()
            return
        end
        -- Face target (cone + body)
        local cf = Camera.CFrame
        Camera.CFrame = CFrame.lookAt(cf.Position, tgt.Position)

        if S.Backstab then
            -- Space-to-break: while flying, holding Space (or any WASD +
            -- Shift) hands velocity back to the fly loop so the player can
            -- peel off even mid-sweep. Also zero the current velocity so
            -- carried momentum doesn't pull you back toward the target.
            if S.FlyOn and not UserInputService:GetFocusedTextBox()
                and (UserInputService:IsKeyDown(Enum.KeyCode.Space)
                or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)) then
                _G.NetSaint_backstabActive = false
                _G.NetSaint_auraDriving = false
                if flyBv and flyBv.Parent then flyBv.Velocity = Vector3.zero end
                return
            end
            -- In Sweep mode, cycle to the next enemy ONLY after we land a
            -- hit so each target in the group takes exactly one smack per
            -- rotation (and we race to the next instantly).
            local sweepTgt, sweepHrp = tgt, tgtHrp
            local sweepList, sweepEntry
            if S.BackstabSweep then
                -- Sweep ONLY within BackstabRange. If BackstabAnywhere is
                -- on, the long chase targets the nearest far enemy, but we
                -- don't thrash between distant foes -- only rotate once a
                -- cluster is in close range.
                sweepList = enemiesInRange(S.BackstabRange, true, false, true)
                if #sweepList > 0 then
                    -- Lock on the tracked char until we hit it. Only on a
                    -- confirmed hit do we advance to the next one; dead
                    -- targets are skipped by re-indexing against the live list.
                    local locked = _G.NetSaint_sweepChar
                    local lockedIdx
                    if locked then
                        for i, en in ipairs(sweepList) do
                            if en.char == locked then lockedIdx = i; break end
                        end
                    end
                    if not lockedIdx then lockedIdx = 1 end
                    sweepEntry = sweepList[lockedIdx]
                    _G.NetSaint_sweepChar = sweepEntry.char
                    sweepTgt = sweepEntry.head
                    sweepHrp = sweepEntry.hrp
                end
            end
            ensureAuraFly(myHrp)
            _G.NetSaint_backstabActive = true
            local dest = backstabPoint(sweepHrp)
            local delta = dest - myHrp.Position
            local dist = delta.Magnitude
            local speed = math.max(S.FlySpeed, 120)  -- sweep wants to move fast
            flyBv.Velocity = dist > 0.2 and (delta.Unit * math.min(speed, dist * 30)) or Vector3.zero
            flyBg.CFrame = CFrame.lookAt(myHrp.Position, sweepHrp.Position)
            if dist < 2.5 and os.clock() - lastClick >= S.AuraRate then
                lastClick = os.clock()
                fireClick()
                -- Sweep: advance to the NEXT live enemy once this one is smacked.
                if S.BackstabSweep and sweepList and #sweepList > 1 and sweepEntry then
                    local nextIdx
                    for i, en in ipairs(sweepList) do
                        if en.char == sweepEntry.char then nextIdx = (i % #sweepList) + 1; break end
                    end
                    if nextIdx then _G.NetSaint_sweepChar = sweepList[nextIdx].char end
                end
            end
        else
            _G.NetSaint_backstabActive = false
            killAuraFly()
            if os.clock() - lastClick >= S.AuraRate then
                lastClick = os.clock()
                fireClick()
            end
        end
    end)
    -- AUTO-KILL: hunt nearest enemy at ANY range, retreat skyward to heal when
    -- HP drops below threshold, resume once recovered.
    local healing = false
    local lastAk = 0
    task.spawn(function()
        while not S.Unloaded do
            if S.AutoKill then
                local char = LP.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if hrp and hum and hum.Health > 0 then
                    local pct = hum.Health / math.max(1, hum.MaxHealth) * 100
                    if pct < S.AutoKillHealHP then healing = true end
                    if pct > 85 then healing = false end
                    _G.NetSaint_auraDriving = true
                    _ensureFly(hrp)
                    if healing then
                        -- Climb to heal altitude, hover there regenerating.
                        local y = hrp.Position.Y
                        if y < S.AutoKillHealAlt then
                            flyBv.Velocity = Vector3.new(0, math.max(S.FlySpeed, 100), 0)
                        else
                            flyBv.Velocity = Vector3.zero
                        end
                        -- Trigger Auto-Med if the feature exists.
                        if S.MedBelow and type(S.MedBelow) == "number" then S.AutoMed = true end
                    else
                        local tgt, _, tgtHrp = nearestInRange(99999, true, true, true)
                        if tgt and tgtHrp then
                            _G.NetSaint_backstabActive = true
                            local dest = backstabPoint(tgtHrp)
                            local delta = dest - hrp.Position
                            local dist = delta.Magnitude
                            local speed = math.max(S.FlySpeed, 120)
                            flyBv.Velocity = dist > 0.1 and (delta.Unit * math.min(speed, dist * 30)) or Vector3.zero
                            flyBg.CFrame = CFrame.lookAt(hrp.Position, tgtHrp.Position)
                            Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, tgt.Position)
                            if dist < 4 and os.clock() - lastAk >= S.AuraRate then
                                lastAk = os.clock()
                                fireClick()
                            end
                        else
                            if flyBv and flyBv.Parent then flyBv.Velocity = Vector3.zero end
                        end
                    end
                end
            else
                if healing then healing = false end
                -- Critical: hand control back to the fly loop so turning
                -- Auto-Kill off doesn't leave auraDriving stuck true and
                -- block _killFly from retiring the BodyVelocity.
                if _G.NetSaint_auraDriving and not S.AttackAura and not S.Stalk then
                    _G.NetSaint_auraDriving = false
                    if flyBv and flyBv.Parent then flyBv.Velocity = Vector3.zero end
                    if not S.FlyOn then
                        local char = LP.Character
                        local hrp = char and char:FindFirstChild("HumanoidRootPart")
                        if hrp then
                            pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
                            pcall(function() hrp.AssemblyAngularVelocity = Vector3.zero end)
                        end
                    end
                end
            end
            task.wait(0.03)
        end
    end)
    print("[NetSaint] attack aura ready")
end

-- Dump every RemoteEvent/Function under ReplicatedStorage to a file so user
-- can read it without the F9 console (mouse stays locked in game).
task.spawn(function()
    if type(writefile) ~= "function" then return end
    local lines = { "== Remotes dump ==" }
    local function walk(inst, depth)
        if depth > 6 then return end
        for _, c in ipairs(inst:GetChildren()) do
            local ok, class = pcall(function() return c.ClassName end)
            if ok and (class == "RemoteEvent" or class == "RemoteFunction"
                or class == "UnreliableRemoteEvent" or class == "BindableEvent" or class == "BindableFunction") then
                local okp, path = pcall(function() return c:GetFullName() end)
                table.insert(lines, string.format("%s  %s", class, okp and path or c.Name))
            end
            pcall(function() walk(c, depth + 1) end)
        end
    end
    pcall(function() walk(game:GetService("ReplicatedStorage"), 0) end)
    pcall(writefile, "netsaint_remotes.txt", table.concat(lines, "\n"))
    print("[NetSaint] remotes dumped to netsaint_remotes.txt")
end)

-- ============================================================
-- EXTRAS: UI rows + loops added below
-- ============================================================

-- Visuals extras
toggleRow(pages.Visuals, "Chams (color body)", "Chams")
toggleRow(pages.Visuals, "Crosshair", "Crosshair")
toggleRow(pages.Visuals, "FPS overlay", "FPSOverlay")
sliderRow(pages.Visuals, "Camera FOV", "FOVTweak", 40, 120, 1, function(v) Camera.FieldOfView = v end)

-- Aim extras
toggleRow(pages.Aim, "Auto-Med", "AutoMed")
sliderRow(pages.Aim, "Auto-Med HP %", "MedBelow", 10, 90, 5)
toggleRow(pages.Aim, "Safe Flee (low HP)", "SafeFlee")
sliderRow(pages.Aim, "Flee HP %", "FleeHPBelow", 5, 80, 1)
sliderRow(pages.Aim, "Flee Altitude", "FleeAltitude", 50, 500, 10)

-- Movement extras
toggleRow(pages.Movement, "Freecam", "FreeCam")
sliderRow(pages.Movement, "Freecam Speed", "FreeCamSpeed", 10, 300, 5)

-- Misc extras
toggleRow(pages.Misc, "Auto-reconnect on kick", "AutoReconnect")

-- Save all new keys
for _, k in ipairs({"BackstabSweep","AutoMed","MedBelow","LowHPFlash","LowHPThresh","Chams",
    "FOVTweak","FreeCam","FreeCamSpeed","FPSOverlay","AutoReconnect","Crosshair",
    "SafeFlee","FleeHPBelow","FleeAltitude"}) do
    table.insert(SAVE_KEYS, k)
    table.insert(presetKeys, k)
end

-- ============================================================
-- CHAMS (BodyColors-style recolor, through walls via Highlight fill)
-- ============================================================
task.spawn(function()
    while not S.Unloaded do
        for _, entry in ipairs(getAllCharacters()) do
            local c = entry.char
            if c ~= LP.Character and not charIsTeammate(c) then
                local existing = c:FindFirstChild("NetSaintChams")
                if S.Chams and not existing then
                    local hl = Instance.new("Highlight")
                    hl.Name = "NetSaintChams"
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.FillColor = Color3.fromRGB(S.ChamsR, S.ChamsG, S.ChamsB)
                    hl.FillTransparency = 0
                    hl.OutlineTransparency = 1
                    hl.Parent = c
                elseif S.Chams and existing then
                    existing.FillColor = Color3.fromRGB(S.ChamsR, S.ChamsG, S.ChamsB)
                elseif not S.Chams and existing then existing:Destroy() end
            end
        end
        task.wait(0.1)
    end
end)

-- ============================================================
-- CROSSHAIR (static dot/cross at screen center)
-- ============================================================
do
    local chGui = Instance.new("ScreenGui")
    chGui.Name = "NetSaint_Crosshair"
    chGui.ResetOnSpawn = false
    chGui.IgnoreGuiInset = false
    chGui.DisplayOrder = 2147483596
    chGui.Parent = gui.Parent
    local v = Instance.new("Frame")
    v.AnchorPoint = Vector2.new(0.5,0.5)
    v.Position = UDim2.new(0.5,0,0.5,0)
    v.Size = UDim2.new(0,2,0,12)
    v.BackgroundColor3 = T.Cyan
    v.BorderSizePixel = 0
    v.Parent = chGui
    local h = v:Clone()
    h.Size = UDim2.new(0,12,0,2)
    h.Parent = chGui
    task.spawn(function()
        while not S.Unloaded do
            v.Visible = S.Crosshair
            h.Visible = S.Crosshair
            task.wait(0.2)
        end
    end)
end

-- ============================================================
-- FPS OVERLAY (small top-left text)
-- ============================================================
do
    local fpsGui = Instance.new("ScreenGui")
    fpsGui.Name = "NetSaint_FPS"
    fpsGui.ResetOnSpawn = false
    fpsGui.IgnoreGuiInset = true
    fpsGui.Parent = gui.Parent
    local lbl = Instance.new("TextLabel")
    lbl.Position = UDim2.new(0, 10, 0, 92)
    lbl.Size = UDim2.new(0, 120, 0, 20)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.Code
    lbl.TextSize = 14
    lbl.TextColor3 = T.Cyan
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextStrokeTransparency = 0
    lbl.Parent = fpsGui
    local acc, n, last = 0, 0, os.clock()
    RunService.RenderStepped:Connect(function()
        lbl.Visible = S.FPSOverlay and not S.Unloaded
        local now = os.clock()
        local dt = now - last
        last = now
        acc += dt; n += 1
        if acc >= 0.5 then
            local fps = math.floor(n / acc + 0.5)
            lbl.Text = string.format("FPS %d", fps)
            acc, n = 0, 0
        end
    end)
    -- Separate ping label
    local plbl = Instance.new("TextLabel")
    plbl.Position = UDim2.new(0, 10, 0, 110)
    plbl.Size = UDim2.new(0, 120, 0, 20)
    plbl.BackgroundTransparency = 1
    plbl.Font = Enum.Font.Code
    plbl.TextSize = 14
    plbl.TextColor3 = T.Cyan
    plbl.TextXAlignment = Enum.TextXAlignment.Left
    plbl.TextStrokeTransparency = 0
    plbl.Parent = fpsGui
    task.spawn(function()
        while not S.Unloaded do
            plbl.Visible = S.FPSOverlay
            local ok, ping = pcall(function() return LP:GetNetworkPing() end)
            plbl.Text = string.format("Ping %dms", ok and math.floor(ping * 1000) or 0)
            task.wait(0.5)
        end
    end)
end

-- ============================================================
-- AUTO-MED (simulate pressing MedKey when HP% drops below threshold)
-- ============================================================
do
    local lastMed = 0
    RunService.Heartbeat:Connect(function()
        if S.Unloaded or not S.AutoMed then return end
        local char = LP.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then return end
        local pct = (hum.Health / math.max(1, hum.MaxHealth)) * 100
        if pct < S.MedBelow and os.clock() - lastMed > 1.2 then
            lastMed = os.clock()
            local keyEnum = Enum.KeyCode[S.MedKey] or Enum.KeyCode.V
            pcall(function()
                if keypress then keypress(keyEnum.Value); task.wait(0.05); keyrelease(keyEnum.Value) end
            end)
        end
    end)
end


-- ============================================================
-- FREECAM (detach camera, fly it with WASD/Space/Shift)
-- ============================================================
do
    local savedType = nil
    RunService.RenderStepped:Connect(function()
        if S.Unloaded then return end
        if S.FreeCam then
            if savedType == nil then
                savedType = Camera.CameraType
                Camera.CameraSubject = nil
                Camera.CameraType = Enum.CameraType.Scriptable
            end
            if UserInputService:GetFocusedTextBox() then return end
            -- Use existing camera CFrame; keep rotation via mouse (scriptable
            -- camera still receives mouse look if we don't lock it).
            local cf = Camera.CFrame
            local look = cf.LookVector
            local right = cf.RightVector
            local move = Vector3.zero
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += look end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= look end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= right end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += right end
            if UserInputService:IsKeyDown(Enum.KeyCode.E) then move += Vector3.yAxis end
            if UserInputService:IsKeyDown(Enum.KeyCode.Q) then move -= Vector3.yAxis end
            if move.Magnitude > 0 then
                Camera.CFrame = cf + move.Unit * S.FreeCamSpeed * (1/60)
            end
        elseif savedType ~= nil then
            Camera.CameraType = savedType
            local char = LP.Character
            if char then Camera.CameraSubject = char:FindFirstChildOfClass("Humanoid") end
            savedType = nil
        end
    end)
end

-- ============================================================
-- AUTO-RECONNECT (rejoin same place on kick/disconnect)
-- ============================================================
do
    local TeleportService = game:GetService("TeleportService")
    game:GetService("GuiService").ErrorMessageChanged:Connect(function(msg)
        if S.AutoReconnect and msg and #msg > 0 then
            task.wait(2)
            pcall(function() TeleportService:Teleport(game.PlaceId, LP) end)
        end
    end)
end

-- ============================================================
-- SERVER TP BLOCKER (anti-rubberband)
-- Tribes' Simulation module teleports the character back to spawn whenever
-- Workspace.HumanoidRootPart gains an "STpCF" CFrame attribute >30 studs
-- from the current position. We overwrite it to the current CFrame the
-- instant it changes so Pivot() skips (distance < 30).
-- ============================================================
do
    local function attachBlocker(char)
        local hrp = char:WaitForChild("HumanoidRootPart", 10)
        if not hrp then return end
        hrp:GetAttributeChangedSignal("STpCF"):Connect(function()
            pcall(function() hrp:SetAttribute("STpCF", hrp.CFrame) end)
        end)
    end
    if LP.Character then attachBlocker(LP.Character) end
    LP.CharacterAdded:Connect(attachBlocker)
end


-- ============================================================
-- SAFE FLEE: when HP drops below FleeHPBelow %, force-fly the character
-- straight up to FleeAltitude studs and hold there while HP is low.
-- Uses the shared fly BV/Gyro so it coexists with the fly loop.
-- ============================================================
do
    local fleeing = false
    local anchorPos  -- Vector3 to hold at
    RunService.Heartbeat:Connect(function()
        if S.Unloaded or not S.SafeFlee then
            if fleeing then
                fleeing = false
                _G.NetSaint_auraDriving = false
                _G.NetSaint_backstabActive = false
            end
            return
        end
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum or hum.Health <= 0 then
            fleeing = false; _G.NetSaint_auraDriving = false
            return
        end
        local pct = (hum.Health / math.max(1, hum.MaxHealth)) * 100
        if pct < S.FleeHPBelow then
            if not fleeing then
                fleeing = true
                anchorPos = hrp.Position + Vector3.new(0, S.FleeAltitude, 0)
            end
            _G.NetSaint_auraDriving = true
            _ensureFly(hrp)
            hum.PlatformStand = true
            local delta = anchorPos - hrp.Position
            local dist = delta.Magnitude
            local speed = math.max(S.FlySpeed, 120)
            flyBv.Velocity = dist > 0.5 and (delta.Unit * math.min(speed, dist * 10)) or Vector3.zero
            flyBg.CFrame = CFrame.new(hrp.Position, hrp.Position + Vector3.new(0,0,-1))
        elseif fleeing and pct > S.FleeHPBelow + 15 then
            -- Clear hysteresis: only release when well above the threshold
            fleeing = false
            _G.NetSaint_auraDriving = false
        end
    end)
end

-- ============================================================
-- CONFIG AUTO-SAVE: persist current state on any change so nothing is
-- lost between script reloads. Writes once every 3 seconds if dirty.
-- ============================================================
task.spawn(function()
    local lastSnap = nil
    while not S.Unloaded do
        local snap = {}
        for _, k in ipairs(SAVE_KEYS) do snap[k] = S[k] end
        local okE, enc = pcall(function() return HttpService:JSONEncode(snap) end)
        if okE and enc ~= lastSnap then
            pcall(writefile, CONFIG_FILE, enc)
            lastSnap = enc
        end
        task.wait(0.8)
    end
end)

-- ============================================================
-- HSV COLOR PICKER (popup overlay)
-- Pattern adapted from Leny-UI ColorPicker (butter_UI).
-- ============================================================
local function openColorPicker(startColor, onCommit)
    local picker = gui:FindFirstChild("NetSaintCP")
    if picker then picker:Destroy() end
    picker = Instance.new("Frame")
    picker.Name = "NetSaintCP"
    picker.Size = UDim2.new(0, 240, 0, 220)
    picker.Position = UDim2.new(0.5, -120, 0.5, -110)
    picker.BackgroundColor3 = T.Panel
    picker.BackgroundTransparency = 1
    picker.BorderSizePixel = 0
    picker.ZIndex = 1000
    picker.Active = true
    picker.Parent = gui
    Instance.new("UICorner", picker).CornerRadius = UDim.new(0, 12)
    -- 120ms fade-in per spec
    game:GetService("TweenService"):Create(picker, TweenInfo.new(0.12), { BackgroundTransparency = 0 }):Play()
    local pStroke = Instance.new("UIStroke"); pStroke.Color = T.Cyan; pStroke.Thickness = 2; pStroke.Parent = picker

    local H, S2, V = startColor:ToHSV()

    -- SV pad (160x140)
    local svPad = Instance.new("Frame")
    svPad.Size = UDim2.new(0, 160, 0, 140)
    svPad.Position = UDim2.new(0, 10, 0, 10)
    svPad.BackgroundColor3 = Color3.fromHSV(H, 1, 1)
    svPad.BorderSizePixel = 0
    svPad.ZIndex = 1001
    svPad.Parent = picker
    Instance.new("UICorner", svPad).CornerRadius = UDim.new(0, 6)
    -- Saturation (white -> transparent) left to right
    local whiteGrad = Instance.new("UIGradient")
    whiteGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.new(1,1,1)),
        ColorSequenceKeypoint.new(1, Color3.new(1,1,1)),
    })
    whiteGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(1, 1),
    })
    local whiteOverlay = Instance.new("Frame")
    whiteOverlay.Size = UDim2.new(1,0,1,0)
    whiteOverlay.BackgroundColor3 = Color3.new(1,1,1)
    whiteOverlay.BorderSizePixel = 0
    whiteOverlay.ZIndex = 1002
    whiteOverlay.Parent = svPad
    Instance.new("UICorner", whiteOverlay).CornerRadius = UDim.new(0, 6)
    whiteGrad.Parent = whiteOverlay
    -- Value (transparent -> black) top to bottom
    local blackOverlay = Instance.new("Frame")
    blackOverlay.Size = UDim2.new(1,0,1,0)
    blackOverlay.BackgroundColor3 = Color3.new(0,0,0)
    blackOverlay.BorderSizePixel = 0
    blackOverlay.ZIndex = 1003
    blackOverlay.Parent = svPad
    Instance.new("UICorner", blackOverlay).CornerRadius = UDim.new(0, 6)
    local blackGrad = Instance.new("UIGradient")
    blackGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.new(0,0,0)),
        ColorSequenceKeypoint.new(1, Color3.new(0,0,0)),
    })
    blackGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(1, 0),
    })
    blackGrad.Rotation = 90
    blackGrad.Parent = blackOverlay

    local svDot = Instance.new("Frame")
    svDot.Size = UDim2.new(0, 10, 0, 10)
    svDot.AnchorPoint = Vector2.new(0.5, 0.5)
    svDot.BackgroundColor3 = Color3.new(1,1,1)
    svDot.BorderSizePixel = 2
    svDot.BorderColor3 = Color3.new(0,0,0)
    svDot.ZIndex = 1004
    svDot.Parent = svPad
    Instance.new("UICorner", svDot).CornerRadius = UDim.new(1, 0)

    -- Hue bar (160x14)
    local hueBar = Instance.new("Frame")
    hueBar.Size = UDim2.new(0, 160, 0, 14)
    hueBar.Position = UDim2.new(0, 10, 0, 158)
    hueBar.BackgroundColor3 = Color3.new(1,1,1)
    hueBar.BorderSizePixel = 0
    hueBar.ZIndex = 1001
    hueBar.Parent = picker
    Instance.new("UICorner", hueBar).CornerRadius = UDim.new(1, 0)
    local hueGrad = Instance.new("UIGradient")
    hueGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0.0, Color3.fromHSV(0,   1, 1)),
        ColorSequenceKeypoint.new(0.17, Color3.fromHSV(1/6, 1, 1)),
        ColorSequenceKeypoint.new(0.33, Color3.fromHSV(2/6, 1, 1)),
        ColorSequenceKeypoint.new(0.50, Color3.fromHSV(3/6, 1, 1)),
        ColorSequenceKeypoint.new(0.67, Color3.fromHSV(4/6, 1, 1)),
        ColorSequenceKeypoint.new(0.83, Color3.fromHSV(5/6, 1, 1)),
        ColorSequenceKeypoint.new(1.0, Color3.fromHSV(1,   1, 1)),
    })
    hueGrad.Parent = hueBar
    local hueDot = Instance.new("Frame")
    hueDot.Size = UDim2.new(0, 4, 1, 4)
    hueDot.AnchorPoint = Vector2.new(0.5, 0.5)
    hueDot.BackgroundColor3 = Color3.new(1,1,1)
    hueDot.BorderSizePixel = 1
    hueDot.BorderColor3 = Color3.new(0,0,0)
    hueDot.ZIndex = 1002
    hueDot.Parent = hueBar

    -- Preview swatch + OK / Cancel
    local preview = Instance.new("Frame")
    preview.Size = UDim2.new(0, 46, 0, 28)
    preview.Position = UDim2.new(0, 180, 0, 10)
    preview.BackgroundColor3 = startColor
    preview.BorderSizePixel = 0
    preview.ZIndex = 1001
    preview.Parent = picker
    Instance.new("UICorner", preview).CornerRadius = UDim.new(0, 6)

    local hexBox = Instance.new("TextBox")
    hexBox.Size = UDim2.new(0, 46, 0, 22)
    hexBox.Position = UDim2.new(0, 180, 0, 44)
    hexBox.BackgroundColor3 = T.Bg
    hexBox.Text = startColor:ToHex()
    hexBox.TextColor3 = T.Header
    hexBox.Font = Enum.Font.Code
    hexBox.TextSize = 10
    hexBox.BorderSizePixel = 0
    hexBox.ZIndex = 1001
    hexBox.Parent = picker
    Instance.new("UICorner", hexBox).CornerRadius = UDim.new(0, 6)

    local okBtn = Instance.new("TextButton")
    okBtn.Size = UDim2.new(0, 46, 0, 22)
    okBtn.Position = UDim2.new(0, 180, 0, 72)
    okBtn.BackgroundColor3 = T.Cyan
    okBtn.Text = "OK"
    okBtn.TextColor3 = T.Bg
    okBtn.Font = Enum.Font.GothamBold
    okBtn.TextSize = 11
    okBtn.BorderSizePixel = 0
    okBtn.AutoButtonColor = false
    okBtn.ZIndex = 1001
    okBtn.Parent = picker
    Instance.new("UICorner", okBtn).CornerRadius = UDim.new(0, 6)

    local cancelBtn = Instance.new("TextButton")
    cancelBtn.Size = UDim2.new(0, 46, 0, 22)
    cancelBtn.Position = UDim2.new(0, 180, 0, 98)
    cancelBtn.BackgroundColor3 = T.Bg
    cancelBtn.Text = "X"
    cancelBtn.TextColor3 = T.Red
    cancelBtn.Font = Enum.Font.GothamBold
    cancelBtn.TextSize = 11
    cancelBtn.BorderSizePixel = 0
    cancelBtn.AutoButtonColor = false
    cancelBtn.ZIndex = 1001
    cancelBtn.Parent = picker
    Instance.new("UICorner", cancelBtn).CornerRadius = UDim.new(0, 6)

    local function syncVisuals()
        svPad.BackgroundColor3 = Color3.fromHSV(H, 1, 1)
        local col = Color3.fromHSV(H, S2, V)
        preview.BackgroundColor3 = col
        hexBox.Text = col:ToHex()
        svDot.Position = UDim2.new(S2, 0, 1 - V, 0)
        hueDot.Position = UDim2.new(H, 0, 0.5, 0)
    end
    syncVisuals()

    local draggingSV, draggingHue = false, false
    svPad.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then draggingSV = true end
    end)
    hueBar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then draggingHue = true end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then
            draggingSV = false; draggingHue = false
        end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
        if draggingSV then
            local abs = svPad.AbsolutePosition
            local sz = svPad.AbsoluteSize
            S2 = math.clamp((i.Position.X - abs.X) / sz.X, 0, 1)
            V = 1 - math.clamp((i.Position.Y - abs.Y) / sz.Y, 0, 1)
            syncVisuals()
        elseif draggingHue then
            local abs = hueBar.AbsolutePosition
            local sz = hueBar.AbsoluteSize
            H = math.clamp((i.Position.X - abs.X) / sz.X, 0, 1)
            syncVisuals()
        end
    end)
    hexBox.FocusLost:Connect(function()
        local ok, col = pcall(Color3.fromHex, "#" .. hexBox.Text:gsub("#", ""))
        if ok then
            H, S2, V = col:ToHSV()
            syncVisuals()
        end
    end)
    okBtn.MouseButton1Click:Connect(function()
        local col = Color3.fromHSV(H, S2, V)
        onCommit(col)
        picker:Destroy()
    end)
    cancelBtn.MouseButton1Click:Connect(function()
        picker:Destroy()
    end)
end

-- colorPickerRow: a single row that opens the HSV popup and writes to S[rKey], S[gKey], S[bKey]
local function colorPickerRow(parent, label, rKey, gKey, bKey)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 36)
    row.BackgroundColor3 = T.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = _ord(parent)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    Instance.new("UIStroke", row).Color = T.Stroke
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = T.Soft
    lbl.Text = label
    lbl.Size = UDim2.new(1, -80, 1, 0)
    lbl.Position = UDim2.new(0, 14, 0, 0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row
    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 56, 0, 22)
    sw.Position = UDim2.new(1, -68, 0.5, -11)
    sw.BackgroundColor3 = Color3.fromRGB(S[rKey], S[gKey], S[bKey])
    sw.Text = ""
    sw.BorderSizePixel = 0
    sw.AutoButtonColor = false
    sw.Parent = row
    Instance.new("UICorner", sw).CornerRadius = UDim.new(0, 6)
    local function refresh() sw.BackgroundColor3 = Color3.fromRGB(S[rKey], S[gKey], S[bKey]) end
    table.insert(UIRefresh, refresh)
    sw.MouseButton1Click:Connect(function()
        openColorPicker(Color3.fromRGB(S[rKey], S[gKey], S[bKey]), function(col)
            S[rKey] = math.floor(col.R * 255 + 0.5)
            S[gKey] = math.floor(col.G * 255 + 0.5)
            S[bKey] = math.floor(col.B * 255 + 0.5)
            refresh()
        end)
    end)
end

-- ============================================================
-- THEME PRESETS (stalker-style)
-- ============================================================
local THEME_PRESETS = {
    nebulavoid = { Bg = Color3.fromRGB(4,5,15), Bg2 = Color3.fromRGB(8,10,27), Panel = Color3.fromRGB(7,9,24), Card = Color3.fromRGB(14,17,40), CardSoft = Color3.fromRGB(20,23,52), CardHov = Color3.fromRGB(30,35,76), Header = Color3.fromRGB(247,249,255), Soft = Color3.fromRGB(178,188,222), Muted = Color3.fromRGB(104,114,160), Purple = Color3.fromRGB(147,92,255), Pink = Color3.fromRGB(255,68,210), Cyan = Color3.fromRGB(64,225,255), Green = Color3.fromRGB(84,255,182), Red = Color3.fromRGB(255,86,128), Stroke = Color3.fromRGB(62,70,116) },
    blackout   = { Bg = Color3.fromRGB(3,3,5),  Bg2 = Color3.fromRGB(9,9,12),  Panel = Color3.fromRGB(5,5,7),  Card = Color3.fromRGB(10,10,13),CardSoft = Color3.fromRGB(16,16,20),CardHov = Color3.fromRGB(26,26,32),Header = Color3.fromRGB(252,253,255), Soft = Color3.fromRGB(198,206,222), Muted = Color3.fromRGB(138,148,168), Purple = Color3.fromRGB(196,206,228), Pink = Color3.fromRGB(240,244,252), Cyan = Color3.fromRGB(224,234,252), Green = Color3.fromRGB(140,216,186), Red = Color3.fromRGB(236,110,110), Stroke = Color3.fromRGB(66,70,84) },
    rosa       = { Bg = Color3.fromRGB(255,235,244), Bg2 = Color3.fromRGB(253,222,236), Panel = Color3.fromRGB(252,228,240), Card = Color3.fromRGB(255,243,249), CardSoft = Color3.fromRGB(253,232,243), CardHov = Color3.fromRGB(250,220,236), Header = Color3.fromRGB(182,118,152), Soft = Color3.fromRGB(205,146,180), Muted = Color3.fromRGB(220,170,200), Purple = Color3.fromRGB(216,180,232), Pink = Color3.fromRGB(248,188,214), Cyan = Color3.fromRGB(190,220,240), Green = Color3.fromRGB(190,232,204), Red = Color3.fromRGB(246,180,190), Stroke = Color3.fromRGB(240,205,222) },
    infernal   = { Bg = Color3.fromRGB(8,4,2), Bg2 = Color3.fromRGB(23,9,4), Panel = Color3.fromRGB(13,6,3), Card = Color3.fromRGB(30,13,6), CardSoft = Color3.fromRGB(45,17,7), CardHov = Color3.fromRGB(74,26,9), Header = Color3.fromRGB(255,242,222), Soft = Color3.fromRGB(244,182,122), Muted = Color3.fromRGB(164,100,60), Purple = Color3.fromRGB(255,112,48), Pink = Color3.fromRGB(255,82,34), Cyan = Color3.fromRGB(255,198,82), Green = Color3.fromRGB(255,220,110), Red = Color3.fromRGB(255,62,32), Stroke = Color3.fromRGB(112,56,28) },
    netsaint   = { Bg = Color3.fromRGB(12,20,22), Bg2 = Color3.fromRGB(16,28,30), Panel = Color3.fromRGB(10,18,20), Card = Color3.fromRGB(18,32,36), CardSoft = Color3.fromRGB(24,42,48), CardHov = Color3.fromRGB(32,56,62), Header = Color3.fromRGB(220,255,250), Soft = Color3.fromRGB(150,210,220), Muted = Color3.fromRGB(90,140,150), Purple = Color3.fromRGB(0,188,168), Pink = Color3.fromRGB(0,228,210), Cyan = Color3.fromRGB(0,188,168), Green = Color3.fromRGB(100,230,170), Red = Color3.fromRGB(240,80,110), Stroke = Color3.fromRGB(50,100,110) },
}

-- Live reskin: build an old->new Color3 map, then walk every descendant and
-- swap BackgroundColor3 / TextColor3 / ImageColor3 and UIStroke/UIGradient
-- colors whose current value matches an old palette entry.
local function applyTheme(key)
    local preset = THEME_PRESETS[key]
    if not preset then return end
    -- Build old-palette snapshot from whatever was applied last; defaults to base.
    -- This way switching theme N -> M remaps whatever widgets currently hold.
    _G.NetSaint_lastPalette = _G.NetSaint_lastPalette or _baseT
    local oldByRole = {}
    for role, _ in pairs(preset) do oldByRole[role] = _G.NetSaint_lastPalette[role] or _baseT[role] or T[role] end
    -- Build "old color -> new color" using string key "r,g,b" so Color3 equality works
    local function ck(c) return string.format("%d,%d,%d", math.floor(c.R*255+0.5), math.floor(c.G*255+0.5), math.floor(c.B*255+0.5)) end
    local map = {}
    for role, oldC in pairs(oldByRole) do
        if oldC then map[ck(oldC)] = preset[role] end
    end
    -- Apply new palette to T so new widgets created after also use it
    for k, v in pairs(preset) do T[k] = v end
    -- Walk GUI
    local roots = { main }
    for _, extra in ipairs({"NetSaint_PlayerList","NetSaint_Radar","NetSaint_Crosshair","NetSaint_Hitmarker","NetSaint_Cheatsheet","NetSaint_FPS"}) do
        local g = gui.Parent and gui.Parent:FindFirstChild(extra)
        if g then table.insert(roots, g) end
    end
    local function tryRemap(obj)
        local n = obj
        while n do
            local ok, v = pcall(function() return n:GetAttribute("NoThemeRemap") end)
            if ok and v then return end
            n = n.Parent
            if not n or n == game then break end
        end
        pcall(function()
            if obj.BackgroundColor3 then
                local n = map[ck(obj.BackgroundColor3)]
                if n then obj.BackgroundColor3 = n end
            end
        end)
        pcall(function()
            if obj.TextColor3 then
                local n = map[ck(obj.TextColor3)]
                if n then obj.TextColor3 = n end
            end
        end)
        pcall(function()
            if obj.ImageColor3 then
                local n = map[ck(obj.ImageColor3)]
                if n then obj.ImageColor3 = n end
            end
        end)
        if obj:IsA("UIStroke") then
            local n = map[ck(obj.Color)]
            if n then obj.Color = n end
        end
        if obj:IsA("UIGradient") then
            local keys = obj.Color.Keypoints
            local newKeys = {}
            local changed = false
            for _, kp in ipairs(keys) do
                local n = map[ck(kp.Value)]
                if n then changed = true; table.insert(newKeys, ColorSequenceKeypoint.new(kp.Time, n))
                else table.insert(newKeys, kp) end
            end
            if changed then
                pcall(function() obj.Color = ColorSequence.new(newKeys) end)
            end
        end
    end
    for _, root in ipairs(roots) do
        tryRemap(root)
        for _, d in ipairs(root:GetDescendants()) do tryRemap(d) end
    end
    -- Direct reassignment for known chrome whose colors widgets missed via match
    pcall(function()
        main.BackgroundColor3 = T.Bg
        if topBar then topBar.BackgroundTransparency = 1 end
    end)
    -- Any Frame tagged "ThemeRole=..." gets its current palette color
    for _, root in ipairs(roots) do
        for _, d in ipairs(root:GetDescendants()) do
            local ok, role = pcall(function() return d:GetAttribute("ThemeRoleBg") end)
            if ok and role and T[role] then
                pcall(function() d.BackgroundColor3 = T[role] end)
            end
            local ok2, role2 = pcall(function() return d:GetAttribute("ThemeRoleText") end)
            if ok2 and role2 and T[role2] then
                pcall(function() d.TextColor3 = T[role2] end)
            end
        end
    end
    S.ThemeKey = key
    -- Record what we just applied so the next switch knows the current baseline
    local snap = {}
    for k, v in pairs(preset) do snap[k] = v end
    _G.NetSaint_lastPalette = snap
    -- Bind badge contrast: on pastel/light themes (bright T.Bg) force a dark
    -- Header-on-Bg scheme so the pill is readable; dark themes keep Panel+Pink.
    local bri = (T.Bg.R + T.Bg.G + T.Bg.B) / 3
    local pastel = bri > 0.6
    if _G.NetSaint_bindBadges then
        for _, b in ipairs(_G.NetSaint_bindBadges) do
            if b.Parent then
                if pastel then
                    b.BackgroundColor3 = T.Header
                    b.TextColor3 = T.Bg
                else
                    b.BackgroundColor3 = T.Panel
                    b.TextColor3 = T.Pink
                end
            end
        end
    end
    pcall(saveConfig)
end
_G.NetSaint_applyTheme = applyTheme

-- Switch alias so theme-only content lands in the Theme tab
pages.Config = pages.Theme
tabs.Config = tabs.Theme

header(pages.Config, "THEME PRESETS")
local themeGrid = Instance.new("Frame")
themeGrid.Size = UDim2.new(1, 0, 0, 90)
themeGrid.BackgroundTransparency = 1
themeGrid.LayoutOrder = _ord(pages.Config)
themeGrid.Parent = pages.Config
local tgLayout = Instance.new("UIListLayout")
tgLayout.FillDirection = Enum.FillDirection.Horizontal
tgLayout.Padding = UDim.new(0, 6)
tgLayout.Parent = themeGrid

local function makeThemeSwatch(key, displayName)
    local p = THEME_PRESETS[key]
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 88, 0, 80)
    b.BackgroundColor3 = p.Bg
    b.Text = ""
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b:SetAttribute("NoThemeRemap", true)
    b.Parent = themeGrid
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
    local st = Instance.new("UIStroke"); st.Color = p.Cyan; st.Thickness = 1; st.Parent = b
    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(1, -16, 0, 4)
    accent.Position = UDim2.new(0, 8, 0, 8)
    accent.BackgroundColor3 = p.Pink
    accent.BorderSizePixel = 0
    accent.Parent = b
    local n = Instance.new("TextLabel")
    n.BackgroundTransparency = 1
    n.Font = Enum.Font.GothamBold
    n.TextSize = 11
    n.TextColor3 = p.Header
    n.Text = displayName
    n.Size = UDim2.new(1, -16, 0, 20)
    n.Position = UDim2.new(0, 8, 0, 20)
    n.TextXAlignment = Enum.TextXAlignment.Left
    n.Parent = b
    local swatches = Instance.new("Frame")
    swatches.Size = UDim2.new(1, -16, 0, 10)
    swatches.Position = UDim2.new(0, 8, 1, -22)
    swatches.BackgroundTransparency = 1
    swatches.Parent = b
    local sl = Instance.new("UIListLayout"); sl.FillDirection = Enum.FillDirection.Horizontal; sl.Padding = UDim.new(0, 2); sl.Parent = swatches
    for _, c in ipairs({p.Cyan, p.Pink, p.Purple, p.Green, p.Red}) do
        local s = Instance.new("Frame")
        s.Size = UDim2.new(0, 10, 0, 10)
        s.BackgroundColor3 = c
        s.BorderSizePixel = 0
        s.Parent = swatches
    end
    b.Active = true
    b.ZIndex = 5
    accent.ZIndex = 6
    n.ZIndex = 6
    swatches.ZIndex = 6
    accent.Active = false
    swatches.Active = false
    for _, c in ipairs(swatches:GetChildren()) do if c:IsA("Frame") then c.Active = false end end
    local function onClick()
        local ok, err = pcall(function()
            S.ThemeKey = key
            applyTheme(key)
        end)
        if _G.NetSaint_themeStatus then
            _G.NetSaint_themeStatus.Text = ok and ("applied: " .. displayName) or ("error: " .. tostring(err))
        end
        if not ok then warn("[NetSaint] theme apply failed: " .. tostring(err)) end
    end
    b.MouseButton1Click:Connect(onClick)
    b.Activated:Connect(onClick)
    b.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            onClick()
        end
    end)
end
makeThemeSwatch("nebulavoid", "Nebula")
makeThemeSwatch("blackout",   "Blackout")
makeThemeSwatch("rosa",       "Rosa")
makeThemeSwatch("infernal",   "Infernal")
makeThemeSwatch("netsaint",   "NetSaint")

-- Status line under the preset grid
local themeStatus = Instance.new("TextLabel")
themeStatus.Size = UDim2.new(1, 0, 0, 18)
themeStatus.BackgroundTransparency = 1
themeStatus.Font = Enum.Font.Code
themeStatus.TextSize = 10
themeStatus.TextColor3 = T.Muted
themeStatus.Text = "preset click applies palette. 'Reload Menu' button refreshes every widget."
themeStatus.TextXAlignment = Enum.TextXAlignment.Left
themeStatus.LayoutOrder = _ord(pages.Config)
themeStatus.Parent = pages.Config
_G.NetSaint_themeStatus = themeStatus

-- Reload Menu button - re-executes the script so new theme fully re-skins
local reloadBtn = Instance.new("TextButton")
reloadBtn.Size = UDim2.new(1, 0, 0, 32)
reloadBtn.BackgroundColor3 = T.Cyan
reloadBtn.Text = "Reload Menu (apply theme fully)"
reloadBtn.TextColor3 = T.Bg
reloadBtn.Font = Enum.Font.GothamBold
reloadBtn.TextSize = 12
reloadBtn.BorderSizePixel = 0
reloadBtn.AutoButtonColor = false
reloadBtn.LayoutOrder = _ord(pages.Config)
reloadBtn.Parent = pages.Config
Instance.new("UICorner", reloadBtn).CornerRadius = UDim.new(0, 10)
reloadBtn.MouseButton1Click:Connect(function()
    -- Save current config including theme, then kill current GUI + loops and
    -- re-execute the script source so every widget is rebuilt with the new T.
    reloadBtn.Text = "reloading..."
    pcall(function()
        local snap = {}
        for _, k in ipairs(SAVE_KEYS) do snap[k] = S[k] end
        writefile(CONFIG_FILE, HttpService:JSONEncode(snap))
    end)
    -- Tear down this run
    S.Unloaded = true
    pcall(function() gui:Destroy() end)
    for _, name in ipairs({"NetSaint_PlayerList","NetSaint_Radar","NetSaint_Crosshair",
        "NetSaint_Hitmarker","NetSaint_Cheatsheet","NetSaint_FPS","NetSaint_BowArc","NetSaint_Flash"}) do
        local g = (gethui and gethui() or game:GetService("CoreGui")):FindFirstChild(name)
        if g then pcall(function() g:Destroy() end) end
    end
    task.wait(0.15)
    -- Re-execute from workspace file
    local src
    pcall(function() if type(readfile) == "function" then src = readfile("tribes3v3_auto.luau") end end)
    if type(src) ~= "string" or #src < 100 then
        warn("[NetSaint] reload: cannot readfile tribes3v3_auto.luau - re-inject manually")
        return
    end
    local chunk, err
    if type(loadstring) == "function" then
        chunk, err = loadstring(src)
    elseif type(loadfile) == "function" then
        local ok, c = pcall(loadfile, "tribes3v3_auto.luau")
        if ok then chunk = c else err = c end
    end
    if not chunk then
        warn("[NetSaint] reload: compile failed - " .. tostring(err))
        return
    end
    task.spawn(chunk)
end)

-- ============================================================
-- CUSTOM THEME EDITOR: HSV picker for every palette role
-- ============================================================
header(pages.Config, "CUSTOM COLORS")
local customNote = Instance.new("TextLabel")
customNote.Size = UDim2.new(1, 0, 0, 18)
customNote.BackgroundTransparency = 1
customNote.Font = Enum.Font.Code
customNote.TextSize = 10
customNote.TextColor3 = T.Muted
customNote.Text = "edit the live palette; Reload Menu to apply fully"
customNote.TextXAlignment = Enum.TextXAlignment.Left
customNote.LayoutOrder = _ord(pages.Config)
customNote.Parent = pages.Config

-- Persist custom palette in S
S.CustomTheme = S.CustomTheme or {}
local roleKeys = {
    "Bg","Bg2","Panel","Card","CardSoft","CardHov","Header","Soft","Muted",
    "Purple","Pink","Cyan","Green","Red","Stroke"
}
local function makeRoleRow(role)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundColor3 = T.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = _ord(pages.Config)
    row.Parent = pages.Config
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -70, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 11
    lbl.TextColor3 = T.Soft
    lbl.Text = role
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row
    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 46, 0, 20)
    sw.Position = UDim2.new(1, -58, 0.5, -10)
    sw.BackgroundColor3 = T[role] or Color3.new(1,1,1)
    sw.Text = ""
    sw.BorderSizePixel = 0
    sw.AutoButtonColor = false
    sw.Parent = row
    Instance.new("UICorner", sw).CornerRadius = UDim.new(0, 6)
    sw.MouseButton1Click:Connect(function()
        openColorPicker(T[role] or Color3.new(1,1,1), function(col)
            T[role] = col
            sw.BackgroundColor3 = col
            S.CustomTheme[role] = { col.R, col.G, col.B }
        end)
    end)
end
for _, role in ipairs(roleKeys) do makeRoleRow(role) end

-- On load, apply any saved custom palette overrides
if type(S.CustomTheme) == "table" then
    for role, rgb in pairs(S.CustomTheme) do
        if type(rgb) == "table" and #rgb >= 3 then
            T[role] = Color3.new(rgb[1], rgb[2], rgb[3])
        end
    end
end

-- ============================================================
-- EXTRAS v2: radar, player list, crosshair picker, death sound, kill cam,
-- warp slots, head HP bar, bow arc, weapon ESP, quick peek, auto-burst,
-- auto-parry, projectile lead, weapon switch, slide spam, auto-dodge.
-- ============================================================

-- Register new save keys
for _, k in ipairs({"Radar","RadarRange","PlayerList","CrosshairStyle","CrosshairR","CrosshairG","CrosshairB",
    "DeathSound","WarpSlot1","WarpSlot2","WarpSlot3","WeaponESP",
    "ClickTP","ClickTPKey","Flashback","FlashbackSeconds","AntiVoid","AntiVoidY","Spectate","Hitmarker",
    "ChamsR","ChamsG","ChamsB","GlowR","GlowG","GlowB","ThemeKey","CustomTheme",
    "AutoBurst","AutoBurstRate","AutoSwitchWeap","BurstReach"}) do
    table.insert(SAVE_KEYS, k); table.insert(presetKeys, k)
end

-- Visuals tab additions
toggleRow(pages.Visuals, "Radar (draggable)", "Radar")
sliderRow(pages.Visuals, "Radar Range", "RadarRange", 50, 500, 10)
toggleRow(pages.Visuals, "Player List sidebar", "PlayerList")
toggleRow(pages.Visuals, "Weapon ESP", "WeaponESP")
dropdownRow(pages.Visuals, "Crosshair style", "CrosshairStyle", {"Dot","Cross","T","Circle","Plus"})
-- Three color pickers replace the R/G/B slider trios.
colorPickerRow(pages.Visuals, "Crosshair color", "CrosshairR", "CrosshairG", "CrosshairB")
colorPickerRow(pages.Visuals, "Chams color", "ChamsR", "ChamsG", "ChamsB")
colorPickerRow(pages.Visuals, "Glow color", "GlowR", "GlowG", "GlowB")

-- Misc additions
toggleRow(pages.Misc, "Death notification sound", "DeathSound")
-- Macro section (named slots, saved to config)
header(pages.Misc, "MACROS (named slots)")
S.Macros = S.Macros or {}  -- { [name] = { frames = {...} } }

local macroCtrl = Instance.new("Frame")
macroCtrl.Size = UDim2.new(1, 0, 0, 36)
macroCtrl.BackgroundTransparency = 1
macroCtrl.LayoutOrder = _ord(pages.Misc); macroCtrl.Parent = pages.Misc

local macroName = Instance.new("TextBox")
macroName.Size = UDim2.new(1, -230, 1, 0)
macroName.BackgroundColor3 = T.Panel
macroName.PlaceholderText = "macro name"
macroName.PlaceholderColor3 = T.Muted
macroName.Text = ""
macroName.TextColor3 = T.Header
macroName.Font = Enum.Font.GothamMedium
macroName.TextSize = 12
macroName.ClearTextOnFocus = false
macroName.BorderSizePixel = 0
macroName.Parent = macroCtrl
Instance.new("UICorner", macroName).CornerRadius = UDim.new(0, 8)
local mp = Instance.new("UIPadding"); mp.PaddingLeft = UDim.new(0, 10); mp.Parent = macroName

local function ctrlBtn(label, color, xoff, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 70, 1, 0)
    b.Position = UDim2.new(1, xoff, 0, 0)
    b.BackgroundColor3 = T.Panel
    b.Text = label
    b.TextColor3 = color
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 12
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Parent = macroCtrl
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
    b.MouseButton1Click:Connect(cb)
end
ctrlBtn("Record", T.Header, -220, function() _G.NetSaint_macroCmd = "record"; _G.NetSaint_macroPendingName = macroName.Text end)
ctrlBtn("Stop",   T.Header, -148, function() _G.NetSaint_macroCmd = "stop" end)
ctrlBtn("Save",   T.Purple, -76,  function() _G.NetSaint_macroCmd = "save"; _G.NetSaint_macroPendingName = macroName.Text end)

local macroStatus = Instance.new("TextLabel")
macroStatus.Size = UDim2.new(1, 0, 0, 18)
macroStatus.BackgroundTransparency = 1
macroStatus.Font = Enum.Font.Code
macroStatus.TextSize = 11
macroStatus.TextColor3 = T.Muted
macroStatus.Text = "idle"
macroStatus.TextXAlignment = Enum.TextXAlignment.Left
macroStatus.LayoutOrder = _ord(pages.Misc); macroStatus.Parent = pages.Misc
_G.NetSaint_macroStatus = macroStatus

local macroList = Instance.new("Frame")
macroList.Size = UDim2.new(1, 0, 0, 0)
macroList.AutomaticSize = Enum.AutomaticSize.Y
macroList.BackgroundTransparency = 1
macroList.LayoutOrder = _ord(pages.Misc); macroList.Parent = pages.Misc
local mlLayout = Instance.new("UIListLayout"); mlLayout.Padding = UDim.new(0, 4); mlLayout.Parent = macroList

local function renderMacroList()
    for _, c in ipairs(macroList:GetChildren()) do
        if not c:IsA("UIListLayout") then c:Destroy() end
    end
    local names = {}
    for n in pairs(S.Macros) do table.insert(names, n) end
    table.sort(names)
    for _, name in ipairs(names) do
        local entry = S.Macros[name]
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 32)
        row.BackgroundColor3 = T.Card
        row.BorderSizePixel = 0
        row.Parent = macroList
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -170, 1, 0)
        lbl.Position = UDim2.new(0, 10, 0, 0)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamMedium
        lbl.TextSize = 12
        lbl.TextColor3 = T.Soft
        lbl.Text = string.format("%s  (%d frames)", name, entry.frames and #entry.frames or 0)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.Parent = row
        local play = Instance.new("TextButton")
        play.Size = UDim2.new(0, 60, 0, 22); play.Position = UDim2.new(1, -140, 0.5, -11)
        play.BackgroundColor3 = T.Panel; play.Text = "Play"; play.TextColor3 = T.Purple
        play.Font = Enum.Font.GothamMedium; play.TextSize = 11; play.BorderSizePixel = 0; play.AutoButtonColor = false
        play.Parent = row
        Instance.new("UICorner", play).CornerRadius = UDim.new(0, 6)
        play.MouseButton1Click:Connect(function()
            _G.NetSaint_macroCmd = "play"
            _G.NetSaint_macroPendingName = name
        end)
        local del = Instance.new("TextButton")
        del.Size = UDim2.new(0, 66, 0, 22); del.Position = UDim2.new(1, -74, 0.5, -11)
        del.BackgroundColor3 = T.Panel; del.Text = "Delete"; del.TextColor3 = T.Red
        del.Font = Enum.Font.GothamMedium; del.TextSize = 11; del.BorderSizePixel = 0; del.AutoButtonColor = false
        del.Parent = row
        Instance.new("UICorner", del).CornerRadius = UDim.new(0, 6)
        del.MouseButton1Click:Connect(function()
            S.Macros[name] = nil
            renderMacroList()
        end)
    end
    if #names == 0 then
        local empty = Instance.new("TextLabel")
        empty.Size = UDim2.new(1, 0, 0, 20)
        empty.BackgroundTransparency = 1
        empty.Font = Enum.Font.GothamMedium
        empty.TextSize = 11
        empty.TextColor3 = T.Muted
        empty.Text = "no macros saved. Record then type a name and Save."
        empty.TextXAlignment = Enum.TextXAlignment.Left
        empty.Parent = macroList
    end
end
renderMacroList()
_G.NetSaint_macroRenderList = renderMacroList

-- (Quick Peek + Slide spam removed)

-- Aim additions (kept: Auto-Switch Weapon, Auto-Burst, Melee burst reach)
toggleRow(pages.Aim, "Auto-Switch Weapon", "AutoSwitchWeap")
toggleRow(pages.Aim, "Auto-Burst (fire spam)", "AutoBurst")
sliderRow(pages.Aim, "Auto-Burst rate (s)", "AutoBurstRate", 0.03, 0.4, 0.01)
toggleRow(pages.Aim, "Melee burst reach", "BurstReach")
toggleRow(pages.Aim, "Hitmarker (crosshair flash)", "Hitmarker")

-- Warp slot buttons in Misc
local function makeWarpBtn(slotIdx)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = T.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = _ord(pages.Misc)
    row.Parent = pages.Misc
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    Instance.new("UIStroke", row).Color = T.Stroke

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.5, -10, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = T.Soft
    lbl.Text = "Warp slot " .. slotIdx
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local saveB = Instance.new("TextButton")
    saveB.Size = UDim2.new(0, 60, 0, 22)
    saveB.Position = UDim2.new(1, -134, 0.5, -11)
    saveB.BackgroundColor3 = T.Panel
    saveB.Text = "Save"
    saveB.TextColor3 = T.Cyan
    saveB.Font = Enum.Font.GothamBold
    saveB.TextSize = 11
    saveB.BorderSizePixel = 0
    saveB.AutoButtonColor = false
    saveB.Parent = row
    Instance.new("UICorner", saveB).CornerRadius = UDim.new(0, 8)
    saveB.MouseButton1Click:Connect(function()
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            S["WarpSlot" .. slotIdx] = { hrp.Position.X, hrp.Position.Y, hrp.Position.Z }
            lbl.Text = string.format("Warp slot %d [%d,%d,%d]", slotIdx, hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
        end
    end)

    local goB = Instance.new("TextButton")
    goB.Size = UDim2.new(0, 60, 0, 22)
    goB.Position = UDim2.new(1, -68, 0.5, -11)
    goB.BackgroundColor3 = T.Panel
    goB.Text = "Warp"
    goB.TextColor3 = T.Pink
    goB.Font = Enum.Font.GothamBold
    goB.TextSize = 11
    goB.BorderSizePixel = 0
    goB.AutoButtonColor = false
    goB.Parent = row
    Instance.new("UICorner", goB).CornerRadius = UDim.new(0, 8)
    goB.MouseButton1Click:Connect(function()
        local slot = S["WarpSlot" .. slotIdx]
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if slot and hrp then
            hrp.CFrame = CFrame.new(slot[1], slot[2], slot[3])
        end
    end)
end
makeWarpBtn(1); makeWarpBtn(2); makeWarpBtn(3)

-- ============================================================
-- RADAR: draggable round overlay with enemy dots
-- ============================================================
do
    local radarGui = Instance.new("ScreenGui")
    radarGui.Name = "NetSaint_Radar"
    radarGui.ResetOnSpawn = false
    radarGui.IgnoreGuiInset = true
    radarGui.Parent = gui.Parent

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 180, 0, 180)
    bg.Position = UDim2.new(1, -200, 0, 20)
    bg.BackgroundColor3 = Color3.fromRGB(10,10,15)
    bg.BackgroundTransparency = 0.15
    bg.BorderSizePixel = 0
    bg.Active = true
    bg:SetAttribute("NoThemeRemap", true)
    bg.Parent = radarGui
    Instance.new("UICorner", bg).CornerRadius = UDim.new(1, 0)
    local str = Instance.new("UIStroke"); str.Color = T.Cyan; str.Thickness = 1; str.Parent = bg

    do
        local drag, s0, p0
        bg.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then
                drag = true; s0 = i.Position; p0 = bg.Position
            end
        end)
        bg.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then drag = false end
        end)
        UserInputService.InputChanged:Connect(function(i)
            if drag and i.UserInputType == Enum.UserInputType.MouseMovement then
                local d = i.Position - s0
                bg.Position = UDim2.new(p0.X.Scale, p0.X.Offset + d.X, p0.Y.Scale, p0.Y.Offset + d.Y)
            end
        end)
    end

    local center = Instance.new("Frame")
    center.Size = UDim2.new(0, 4, 0, 4)
    center.Position = UDim2.new(0.5, -2, 0.5, -2)
    center.BackgroundColor3 = T.Header
    center.BorderSizePixel = 0
    center.Parent = bg
    Instance.new("UICorner", center).CornerRadius = UDim.new(1, 0)

    local dots = {}
    RunService.RenderStepped:Connect(function()
        bg.Visible = S.Radar and not S.Unloaded
        if not S.Radar then return end
        local char = LP.Character
        local myHrp = char and char:FindFirstChild("HumanoidRootPart")
        if not myHrp then return end
        local cf = Camera.CFrame
        local used = {}
        for _, entry in ipairs(getAllCharacters()) do
            local c = entry.char
            if not charIsTeammate(c) then
                local hrp = c:FindFirstChild("HumanoidRootPart")
                local hum = c:FindFirstChildOfClass("Humanoid")
                if hrp and hum and hum.Health > 0 then
                    local rel = cf:PointToObjectSpace(hrp.Position)
                    local d = Vector2.new(rel.X, rel.Z).Magnitude
                    if d <= S.RadarRange then
                        local scale = 80 / S.RadarRange  -- map to 80px radius
                        local x = 90 + rel.X * scale
                        local y = 90 - (-rel.Z) * scale  -- forward is -Z
                        local dot = dots[c]
                        if not dot then
                            dot = Instance.new("Frame")
                            dot.Size = UDim2.new(0, 6, 0, 6)
                            dot.BackgroundColor3 = T.Red
                            dot.BorderSizePixel = 0
                            dot.Parent = bg
                            Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
                            dots[c] = dot
                        end
                        dot.Position = UDim2.new(0, x - 3, 0, y - 3)
                        dot.Visible = true
                        used[c] = true
                    end
                end
            end
        end
        for k, dot in pairs(dots) do
            if not used[k] then dot.Visible = false end
        end
    end)
end

-- ============================================================
-- PLAYER LIST (right middle, fixed)
-- ============================================================
do
    local plGui = Instance.new("ScreenGui")
    plGui.Name = "NetSaint_PlayerList"
    plGui.ResetOnSpawn = false
    plGui.IgnoreGuiInset = true
    plGui.Parent = gui.Parent
    local panel = Instance.new("Frame")
    panel.Size = UDim2.new(0, 180, 0, 240)
    panel.Position = UDim2.new(1, -200, 0.5, -120)
    panel.BackgroundColor3 = Color3.fromRGB(10,10,15)
    panel.BackgroundTransparency = 0.15
    panel.BorderSizePixel = 0
    panel:SetAttribute("NoThemeRemap", true)
    panel.Parent = plGui
    Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)
    Instance.new("UIStroke", panel).Color = T.Stroke
    local layout = Instance.new("UIListLayout"); layout.Padding = UDim.new(0, 2); layout.SortOrder = Enum.SortOrder.LayoutOrder; layout.Parent = panel
    local pad = Instance.new("UIPadding"); pad.PaddingTop = UDim.new(0, 6); pad.PaddingLeft = UDim.new(0, 6); pad.PaddingRight = UDim.new(0, 6); pad.Parent = panel

    local rows = {}
    task.spawn(function()
        while not S.Unloaded do
            panel.Visible = S.PlayerList
            if S.PlayerList then
                local used = {}
                -- Show every player: LP first (green), then allies (blue), then enemies (red).
                local sorted = {}
                -- LP as a synthetic entry
                local myChar = LP.Character
                local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
                if myHum and myHum.Health > 0 then
                    table.insert(sorted, { entry = { char = myChar, player = LP }, ally = true, self = true, hum = myHum })
                end
                for _, entry in ipairs(getAllCharacters()) do
                    local c = entry.char
                    local hum = c:FindFirstChildOfClass("Humanoid")
                    if hum and hum.Health > 0 and c ~= LP.Character then
                        table.insert(sorted, { entry = entry, ally = charIsTeammate(c), self = false, hum = hum })
                    end
                end
                -- Keep self at top; otherwise allies > enemies, then HP desc.
                table.sort(sorted, function(a, b)
                    if a.self ~= b.self then return a.self end
                    if a.ally ~= b.ally then return a.ally end
                    return a.hum.Health > b.hum.Health
                end)
                for idx, s in ipairs(sorted) do
                    local entry = s.entry
                    local c = entry.char
                    local hum = s.hum
                    local isAlly = s.ally
                    local isSelf = s.self
                    local entry2 = rows[c]
                    if not entry2 then
                        local f = Instance.new("Frame")
                        f.Size = UDim2.new(1, 0, 0, 18)
                        f.BackgroundTransparency = 1
                        f.Parent = panel
                        local nm = Instance.new("TextLabel")
                        nm.Size = UDim2.new(0.55, 0, 1, 0)
                        nm.BackgroundTransparency = 1
                        nm.Font = Enum.Font.Code
                        nm.TextSize = 11
                        nm.TextXAlignment = Enum.TextXAlignment.Left
                        nm.Parent = f
                        local bar = Instance.new("Frame")
                        bar.Size = UDim2.new(0.42, 0, 0, 5)
                        bar.Position = UDim2.new(0.55, 0, 0.5, -2)
                        bar.BackgroundColor3 = Color3.fromRGB(30,30,30)
                        bar.BorderSizePixel = 0
                        bar.Parent = f
                        local fill = Instance.new("Frame")
                        fill.Size = UDim2.new(1, 0, 1, 0)
                        fill.BorderSizePixel = 0
                        fill.Parent = bar
                        entry2 = { frame = f, nameLabel = nm, fill = fill }
                        rows[c] = entry2
                    end
                    entry2.frame.LayoutOrder = idx
                    entry2.nameLabel.Text = entry.player and entry.player.DisplayName or c.Name
                    if isSelf then
                        entry2.nameLabel.TextColor3 = Color3.fromRGB(100, 230, 120)  -- green = me
                    elseif isAlly then
                        entry2.nameLabel.TextColor3 = Color3.fromRGB(80, 160, 255)   -- blue = ally
                    else
                        entry2.nameLabel.TextColor3 = Color3.fromRGB(255, 90, 90)    -- red = enemy
                    end
                    local frac = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
                    entry2.fill.Size = UDim2.new(frac, 0, 1, 0)
                    entry2.fill.BackgroundColor3 = frac > 0.5 and T.Green or (frac > 0.25 and Color3.fromRGB(255,200,80) or T.Red)
                    used[c] = true
                end
                for k, r in pairs(rows) do
                    if not used[k] then r.frame:Destroy(); rows[k] = nil end
                end
            end
            task.wait(0.3)
        end
    end)
end

-- ============================================================
-- CROSSHAIR STYLES + COLOR (replaces earlier simple crosshair)
-- ============================================================
do
    local chGui = gui.Parent:FindFirstChild("NetSaint_Crosshair")
    if chGui then chGui:Destroy() end
    chGui = Instance.new("ScreenGui")
    chGui.Name = "NetSaint_Crosshair"
    chGui.ResetOnSpawn = false
    chGui.IgnoreGuiInset = false
    chGui.DisplayOrder = 2147483596
    chGui.Parent = gui.Parent
    local holder = Instance.new("Frame")
    holder.AnchorPoint = Vector2.new(0.5, 0.5)
    holder.Position = UDim2.new(0.5, 0, 0.5, 0)
    holder.Size = UDim2.new(0, 40, 0, 40)
    holder.BackgroundTransparency = 1
    holder.Parent = chGui
    local parts = {}
    local function rebuild()
        for _, p in pairs(parts) do p:Destroy() end
        parts = {}
        local color = Color3.fromRGB(S.CrosshairR, S.CrosshairG, S.CrosshairB)
        local function new(w, h, x, y)
            local f = Instance.new("Frame")
            f.AnchorPoint = Vector2.new(0.5, 0.5)
            f.Position = UDim2.new(0.5, x, 0.5, y)
            f.Size = UDim2.new(0, w, 0, h)
            f.BackgroundColor3 = color
            f.BorderSizePixel = 0
            f.Parent = holder
            table.insert(parts, f)
            return f
        end
        if S.CrosshairStyle == "Dot" then
            local f = new(4, 4, 0, 0); Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
        elseif S.CrosshairStyle == "Cross" then
            new(2, 14, 0, 0); new(14, 2, 0, 0)
        elseif S.CrosshairStyle == "T" then
            new(2, 10, 0, 5); new(14, 2, 0, 0)
        elseif S.CrosshairStyle == "Circle" then
            local f = new(14, 14, 0, 0)
            f.BackgroundTransparency = 1
            local s = Instance.new("UIStroke"); s.Color = color; s.Thickness = 2; s.Parent = f
            Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
        elseif S.CrosshairStyle == "Plus" then
            new(2, 16, 0, 0); new(16, 2, 0, 0)
            new(2, 4, 0, -10); new(2, 4, 0, 10)
            new(4, 2, -10, 0); new(4, 2, 10, 0)
        end
    end
    local lastKey = ""
    RunService.RenderStepped:Connect(function()
        holder.Visible = S.Crosshair
        local key = tostring(S.CrosshairStyle) .. ":" .. S.CrosshairR .. "," .. S.CrosshairG .. "," .. S.CrosshairB
        if key ~= lastKey then lastKey = key; rebuild() end
    end)
end

-- ============================================================
-- DEATH SOUND + KILL CAM
-- ============================================================
do
    local sound = Instance.new("Sound")
    sound.SoundId = "rbxassetid://8075424757"  -- short ping
    sound.Volume = 1.3
    sound.Parent = gui.Parent

    local function wireHumanoid(c, plr)
        local hum = c:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        hum.Died:Connect(function()
            if S.DeathSound and not charIsTeammate(c) and c ~= LP.Character then
                pcall(function() sound:Play() end)
            end
        end)
    end
    local function onChar(plr)
        return function(c) task.wait(0.5); wireHumanoid(c, plr) end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        plr.CharacterAdded:Connect(onChar(plr))
        if plr.Character then wireHumanoid(plr.Character, plr) end
    end
    Players.PlayerAdded:Connect(function(plr) plr.CharacterAdded:Connect(onChar(plr)) end)

end

-- ============================================================
-- SCROLL-WHEEL FOV ZOOM (integrated with Quick Peek)
-- ============================================================
UserInputService.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseWheel then
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
            S.FOVTweak = math.clamp((S.FOVTweak or 70) - input.Position.Z * 3, 30, 120)
            Camera.FieldOfView = S.FOVTweak
        end
    end
end)


-- (HP-above-head removed per request)

-- Weapon ESP is rendered inline on the box name label (see ESP loop).

-- (Bow arc preview removed)

-- ============================================================
-- AUTO-BURST: spam fireClick while MouseButton1 held
-- ============================================================
do
    local held = false
    UserInputService.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then held = true end end)
    UserInputService.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then held = false end end)
    task.spawn(function()
        while not S.Unloaded do
            if S.AutoBurst and held and not UserInputService:GetFocusedTextBox() then
                if type(mouse1click) == "function" then pcall(mouse1click) end
                task.wait(S.AutoBurstRate)
            else
                task.wait(0.05)
            end
        end
    end)
end



-- ============================================================
-- AUTO-SWITCH WEAPON: equip bow when enemy > 15 studs, melee when < 9.
-- Fires WeaponAction Equip. May be rate-limited by server.
-- ============================================================
do
    local weapon = Remotes and Remotes:FindFirstChild("WeaponAction")
    local lastSwitch = 0
    local currentPreferred = nil
    task.spawn(function()
        while not S.Unloaded do
            if S.AutoSwitchWeap and weapon then
                local char = LP.Character
                local myHrp = char and char:FindFirstChild("HumanoidRootPart")
                if myHrp then
                    local nearest
                    for _, entry in ipairs(getAllCharacters()) do
                        local c = entry.char
                        if not charIsTeammate(c) then
                            local hrp = c:FindFirstChild("HumanoidRootPart")
                            if hrp then
                                local d = (hrp.Position - myHrp.Position).Magnitude
                                if not nearest or d < nearest then nearest = d end
                            end
                        end
                    end
                    if nearest then
                        local want = nearest < 10 and "Sword" or "Bow"
                        if want ~= currentPreferred and os.clock() - lastSwitch > 1.5 then
                            currentPreferred = want
                            lastSwitch = os.clock()
                            pcall(function() weapon:FireServer("Equip", { tool = want }) end)
                        end
                    end
                end
            end
            task.wait(0.5)
        end
    end)
end


-- ============================================================
-- MELEE BURST REACH: on Backstab swing, fire multiple clicks fast
-- (within server rate; may be rejected)
-- ============================================================
_G.NetSaint_burstSwing = function()
    if not S.BurstReach then return end
    for _ = 1, 3 do
        if type(mouse1click) == "function" then pcall(mouse1click) end
        task.wait(0.06)
    end
end


-- ============================================================
-- MACRO (record / play / clear via buttons)
-- Records last 5s of camera + HRP + key state at ~30 Hz. Play reproduces
-- the sequence by force-moving camera + character; game sees it as normal
-- movement. Server will still rate-limit speed changes.
-- ============================================================
do
    local function serFrame(f) return { px=f.pos.X, py=f.pos.Y, pz=f.pos.Z, c={f.camCF:GetComponents()}, dt=f.dt } end
    local function dsrFrame(s) return { pos=Vector3.new(s.px,s.py,s.pz), camCF=CFrame.new(table.unpack(s.c)), dt=s.dt } end
    local buffer = {}
    local recording = false
    local playing = false
    local function setStatus(txt) if _G.NetSaint_macroStatus then _G.NetSaint_macroStatus.Text = txt end end
    task.spawn(function()
        while not S.Unloaded do
            local cmd = _G.NetSaint_macroCmd
            if cmd then
                _G.NetSaint_macroCmd = nil
                local pname = _G.NetSaint_macroPendingName
                if cmd == "record" then
                    buffer = {}; recording = true; playing = false
                    setStatus("recording buffer...")
                elseif cmd == "stop" then
                    recording = false; playing = false
                    setStatus(string.format("stopped (%d frames in buffer)", #buffer))
                elseif cmd == "save" then
                    if not pname or pname == "" then
                        setStatus("name required to save")
                    elseif #buffer == 0 then
                        setStatus("buffer empty, record first")
                    else
                        local saved = {}
                        for _, f in ipairs(buffer) do table.insert(saved, serFrame(f)) end
                        S.Macros[pname] = { frames = saved }
                        setStatus(string.format("saved '%s' (%d frames)", pname, #saved))
                        if _G.NetSaint_macroRenderList then _G.NetSaint_macroRenderList() end
                    end
                elseif cmd == "play" then
                    local entry = pname and S.Macros[pname]
                    if not entry or not entry.frames or #entry.frames == 0 then
                        setStatus("no macro to play")
                    else
                        playing = true
                        setStatus(string.format("playing '%s'...", pname))
                        task.spawn(function()
                            for _, sf in ipairs(entry.frames) do
                                if not playing or S.Unloaded then break end
                                local f = dsrFrame(sf)
                                local char = LP.Character
                                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                                if hrp then
                                    hrp.CFrame = CFrame.new(f.pos.X, f.pos.Y, f.pos.Z) * (f.camCF - f.camCF.Position)
                                end
                                Camera.CFrame = f.camCF
                                task.wait(f.dt or 0.03)
                            end
                            playing = false
                            setStatus(string.format("played '%s'", pname))
                        end)
                    end
                end
            end
            if recording then
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                table.insert(buffer, {
                    pos = hrp and hrp.Position or Vector3.zero,
                    camCF = Camera.CFrame,
                    dt = 0.03,
                })
                while #buffer > 900 do table.remove(buffer, 1) end  -- ~30s @ 30hz hard cap
                if #buffer % 30 == 0 then
                    setStatus(string.format("recording (%d frames)", #buffer))
                end
            end
            task.wait(0.033)
        end
    end)
end

-- ============================================================
-- CLICK TP: on ClickTPKey press, raycast from mouse and warp HRP there.
-- ============================================================
do
    local mouse = LP:GetMouse()
    UserInputService.InputBegan:Connect(function(i, p)
        if p or S.Unloaded or not S.ClickTP then return end
        local k = Enum.KeyCode[S.ClickTPKey] or Enum.KeyCode.T
        if i.KeyCode ~= k then return end
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp or not mouse.Target then return end
        local pt = mouse.Hit and mouse.Hit.Position
        if pt then
            hrp.CFrame = CFrame.new(pt + Vector3.new(0, 3, 0))
        end
    end)
end

-- ============================================================
-- FLASHBACK: ring buffer of HRP CFrames. Press ClickTPKey+Shift to play back.
-- ============================================================
do
    local ring = {}
    local CAP = 60 * 20  -- 20s at 60fps absolute cap
    task.spawn(function()
        while not S.Unloaded do
            if S.Flashback then
                local char = LP.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                if hrp then
                    table.insert(ring, { cf = hrp.CFrame, t = os.clock() })
                    while #ring > CAP do table.remove(ring, 1) end
                end
            else
                ring = {}
            end
            task.wait(1/60)
        end
    end)
    UserInputService.InputBegan:Connect(function(i, p)
        if p or S.Unloaded or not S.Flashback then return end
        if i.KeyCode ~= Enum.KeyCode.R then return end  -- fixed R for rewind
        if not UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then return end
        local now = os.clock()
        local win = S.FlashbackSeconds
        local playback = {}
        for _, f in ipairs(ring) do
            if now - f.t <= win then table.insert(playback, f.cf) end
        end
        if #playback == 0 then return end
        task.spawn(function()
            local char = LP.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if not hrp then return end
            for idx = #playback, 1, -1 do
                hrp.CFrame = playback[idx]
                task.wait(0.03)
            end
        end)
    end)
end

-- ============================================================
-- ANTI-VOID: when HRP.Y drops below AntiVoidY, teleport to last safe spot.
-- ============================================================
do
    local safe
    task.spawn(function()
        while not S.Unloaded do
            local char = LP.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp then
                if hrp.Position.Y < S.AntiVoidY and S.AntiVoid then
                    if safe then
                        hrp.CFrame = CFrame.new(safe + Vector3.new(0, 5, 0))
                    end
                else
                    -- Only record safe pos when well above the threshold.
                    if hrp.Position.Y > S.AntiVoidY + 10 then
                        safe = hrp.Position
                    end
                end
            end
            task.wait(0.1)
        end
    end)
end

-- ============================================================
-- SPECTATE: cycle through non-teammate players with Right-click.
-- ============================================================
do
    local idx = 0
    local savedSubject
    UserInputService.InputBegan:Connect(function(i, p)
        if p or S.Unloaded or not S.Spectate then return end
        if i.UserInputType ~= Enum.UserInputType.MouseButton2 then return end
        local list = {}
        for _, entry in ipairs(getAllCharacters()) do
            local hum = entry.char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 and entry.char ~= LP.Character then
                table.insert(list, hum)
            end
        end
        if #list == 0 then
            Camera.CameraSubject = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
            return
        end
        if not savedSubject then savedSubject = Camera.CameraSubject end
        idx = (idx % #list) + 1
        Camera.CameraType = Enum.CameraType.Custom
        Camera.CameraSubject = list[idx]
    end)
    -- Disable: pressing Spectate off restores subject
    task.spawn(function()
        local last = false
        while not S.Unloaded do
            if last and not S.Spectate and savedSubject then
                Camera.CameraSubject = savedSubject
                savedSubject = nil
                idx = 0
            end
            last = S.Spectate
            task.wait(0.3)
        end
    end)
end

-- ============================================================
-- HITMARKER: flash crosshair red + play sound when CombatFX indicates
-- we dealt a hit. Also prints the event payload once so we can confirm
-- the schema ("attacker" / "victim" field names).
-- ============================================================
do
    local combatFX = Remotes and Remotes:FindFirstChild("CombatFX")
    if combatFX and combatFX:IsA("RemoteEvent") then
        local hitSound = Instance.new("Sound")
        hitSound.SoundId = "rbxassetid://5801257793"  -- short click
        hitSound.Volume = 1.0
        hitSound.Parent = gui.Parent

        local flashGui = Instance.new("ScreenGui")
        flashGui.Name = "NetSaint_Hitmarker"
        flashGui.ResetOnSpawn = false
        flashGui.IgnoreGuiInset = false
        flashGui.Parent = gui.Parent
        local mark = Instance.new("Frame")
        mark.AnchorPoint = Vector2.new(0.5, 0.5)
        mark.Position = UDim2.new(0.5, 0, 0.5, 0)
        mark.Size = UDim2.new(0, 22, 0, 22)
        mark.BackgroundTransparency = 1
        mark.Parent = flashGui
        local function makeLine(rot)
            local f = Instance.new("Frame")
            f.AnchorPoint = Vector2.new(0.5, 0.5)
            f.Position = UDim2.new(0.5, 0, 0.5, 0)
            f.Size = UDim2.new(0, 14, 0, 2)
            f.Rotation = rot
            f.BackgroundColor3 = Color3.new(1, 1, 1)
            f.BorderSizePixel = 0
            f.Visible = false
            f.Parent = mark
            return f
        end
        local lines = { makeLine(45), makeLine(-45) }

        local dumped = false
        combatFX.OnClientEvent:Connect(function(data)
            if not S.Hitmarker or S.Unloaded then return end
            if not dumped then
                dumped = true
                local ok, enc = pcall(function() return HttpService:JSONEncode(data) end)
                if ok then print("[NetSaint] CombatFX schema: " .. tostring(enc):sub(1, 400)) end
            end
            -- Best-effort "I did this hit" filter
            local attacker = (type(data) == "table") and (data.attacker or data.src or data.by)
            if attacker and attacker == LP.UserId then
                for _, l in ipairs(lines) do l.Visible = true end
                pcall(function() hitSound:Play() end)
                task.delay(0.2, function()
                    for _, l in ipairs(lines) do l.Visible = false end
                end)
            end
        end)
    end
end

-- (Hold-Tab cheatsheet overlay removed; Binds tab inside the menu has the list.)

-- ============================================================
-- INFO tab: brand + hotkeys + config + feature summary
-- ============================================================
do
    local function card(h)
        local c = Instance.new("Frame")
        c.Size = UDim2.new(1, 0, 0, 0)
        c.AutomaticSize = Enum.AutomaticSize.Y
        c.BackgroundColor3 = T.Card
        c.BorderSizePixel = 0
        c.LayoutOrder = _ord(pages.Info)
        c.Parent = pages.Info
        Instance.new("UICorner", c).CornerRadius = UDim.new(0, 12)
        Instance.new("UIStroke", c).Color = T.Stroke
        local p = Instance.new("UIPadding")
        p.PaddingLeft = UDim.new(0, 18); p.PaddingRight = UDim.new(0, 18)
        p.PaddingTop = UDim.new(0, 16); p.PaddingBottom = UDim.new(0, 16)
        p.Parent = c
        local l = Instance.new("UIListLayout"); l.Padding = UDim.new(0, 6); l.Parent = c
        return c
    end
    local function line(parent, text, color, size, font)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, 0)
        l.AutomaticSize = Enum.AutomaticSize.Y
        l.BackgroundTransparency = 1
        l.Font = font or Enum.Font.GothamMedium
        l.TextSize = size
        l.TextColor3 = color or T.Soft
        l.Text = text
        l.TextWrapped = true
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Parent = parent
    end
    local brand = card(80)
    line(brand, "NetSaint", T.Header, 24, Enum.Font.GothamBold)
    line(brand, "Tribes 3v3", T.Muted, 12)

    local hot = card(160)
    line(hot, "HOTKEYS", T.Cyan, 11, Enum.Font.GothamBold)
    line(hot, "RightShift   -  toggle menu", T.Soft, 12, Enum.Font.Code)
    line(hot, "Delete       -  unload script", T.Soft, 12, Enum.Font.Code)
    line(hot, "F            -  fly toggle", T.Soft, 12, Enum.Font.Code)
    line(hot, "T            -  Click TP (warp to cursor)", T.Soft, 12, Enum.Font.Code)
    line(hot, "Shift + R    -  Flashback rewind", T.Soft, 12, Enum.Font.Code)
    line(hot, "RightMouse   -  Spectate next (when enabled)", T.Soft, 12, Enum.Font.Code)
    line(hot, "Hold Tab     -  show full keybind cheatsheet", T.Soft, 12, Enum.Font.Code)

    local cfg = card(110)
    line(cfg, "CONFIG", T.Cyan, 11, Enum.Font.GothamBold)
    line(cfg, "Path: netsaint_config.json (executor workspace)", T.Soft, 12, Enum.Font.Code)
    line(cfg, "Save mode: auto-save every 0.8s", T.Soft, 12, Enum.Font.Code)
    line(cfg, "Boot mode: auto-load on script start", T.Soft, 12, Enum.Font.Code)
    line(cfg, "Log: netsaint_log.txt", T.Soft, 12, Enum.Font.Code)

    local features = card(240)
    line(features, "FEATURE OVERVIEW", T.Cyan, 11, Enum.Font.GothamBold)
    line(features, "COMBAT | Attack Aura, Backstab (melee + bow distances), Sweep, Stalk, Aim Lock, Hitmarker", T.Soft, 11, Enum.Font.Code)
    line(features, "VISUALS | ESP (name + weapon + dist + HP), Glow, Chams, Crosshair, Radar, Player List, Fullbright", T.Soft, 11, Enum.Font.Code)
    line(features, "MOVEMENT | Fly, NoClip, Speed, Jump, InfJump, Freecam, Click TP, Flashback, Anti-Void, Spectate, Warp slots", T.Soft, 11, Enum.Font.Code)
    line(features, "SURVIVAL | Safe Flee (low HP), Auto-Med, Anti-AFK, Auto-Reconnect", T.Soft, 11, Enum.Font.Code)
    line(features, "QoL | Keybind for every toggle, Presets (legit / rage / etc), Macro record/play, HSV color pickers", T.Soft, 11, Enum.Font.Code)
    line(features, "THEMES | Nebula, Blackout, Rosa, Infernal, NetSaint, + fully custom per-role editor", T.Soft, 11, Enum.Font.Code)

    local notes = card(90)
    line(notes, "NOTES", T.Cyan, 11, Enum.Font.GothamBold)
    line(notes, "InputStats watchdog bypass is applied on every load.", T.Soft, 11, Enum.Font.Code)
    line(notes, "Server authority still owns ammo/HP/damage - no infinite ammo or god mode.", T.Soft, 11, Enum.Font.Code)
    line(notes, "Theme re-skin requires Reload Menu to recolor every widget.", T.Soft, 11, Enum.Font.Code)
end

-- Apply saved theme once everything is wired up
if _G.NetSaint_applyTheme and S.ThemeKey then
    pcall(_G.NetSaint_applyTheme, S.ThemeKey)
end

print("[NetSaint] loaded. RightShift=menu, Delete=unload. Hold RMB for aim lock.")


