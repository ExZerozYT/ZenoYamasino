-- ========================================================
-- PetHuntHub.lua
-- Language: Luau | Platform: Roblox (Executor) | Target: Pet Hunt Party
-- Unified Hub: Farm + Auto Dungeon + Boss Tracker
-- ========================================================

-- Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TeleportService = game:GetService("TeleportService")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ========================================================
-- Settings & Persistence (x2shifthub)
-- ========================================================
local SETTINGS_FOLDER = "x2shifthub"
local SETTINGS_FILE = SETTINGS_FOLDER .. "/pethunt_hub_config.json"

local config = {
    -- Farm
    AutoAttack = false,
    AutoSprint = false,
    AutoChest = false,
    AutoReplay = false,
    AutoRejoin = false,
    BossDodg = false,
    AutoRespawn = false,
    AutoNextEndless = false,
    -- Dungeon
    AutoDungeon = false,
    SelectedDungeon = "all",
    PreferredDiff = "highest",
    DungeonCrypt = true,
    DungeonGold = true,
    DungeonEndless = true,
    -- Boss
    SelectedBoss = "Birdbath Owl",
    SelectedBosses = { "Birdbath Owl" },
    -- UI
    ActiveTab = "Farm",
    GuiPos = nil,
    GuiSize = nil,
    GuiCollapsed = false,
}

local function normalizeSelectedBosses(loadedData)
    local list = {}
    local seen = {}

    if type(config.SelectedBosses) == "table" then
        for _, name in ipairs(config.SelectedBosses) do
            if type(name) == "string" and name ~= "" and not seen[name] then
                seen[name] = true
                table.insert(list, name)
            end
        end
    end

    if loadedData and loadedData.SelectedBosses == nil and type(config.SelectedBoss) == "string" and config.SelectedBoss ~= "" then
        if not seen[config.SelectedBoss] then
            table.insert(list, config.SelectedBoss)
        end
    end

    config.SelectedBosses = list
    config.SelectedBoss = list[1] or config.SelectedBoss or "Birdbath Owl"
end

local function loadSettings()
    local loadedData = nil
    pcall(function()
        if isfile and isfile(SETTINGS_FILE) then
            local raw = readfile(SETTINGS_FILE)
            if raw and #raw > 0 then
                local data = HttpService:JSONDecode(raw)
                if type(data) == "table" then
                    loadedData = data
                    for k, v in pairs(data) do
                        if config[k] ~= nil or k == "GuiPos" or k == "GuiSize" or k == "SelectedBosses" then
                            config[k] = v
                        end
                    end
                end
            end
        end
    end)
    normalizeSelectedBosses(loadedData)
end

local function saveSettings()
    pcall(function()
        if makefolder and not (isfolder and isfolder(SETTINGS_FOLDER)) then
            makefolder(SETTINGS_FOLDER)
        end
        if writefile then
            writefile(SETTINGS_FILE, HttpService:JSONEncode(config))
        end
    end)
end

loadSettings()

-- ========================================================
-- Dungeon Detection
-- ========================================================
local lastInRunCheck = 0
local cachedInRun = false

local function getDungeonRemoteQuick()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes and remotes:FindFirstChild("Dungeon") then
        return remotes.Dungeon
    end
    local success, net = pcall(function()
        return require(ReplicatedStorage.Shared.Net)
    end)
    if success and net and net.func then
        return net.func("Dungeon")
    end
    return nil
end

local function isInsideDungeon(forceRefresh)
    local attr = player:GetAttribute("Dungeon") or player:GetAttribute("InDungeon")
    if attr then return true end

    local hud = playerGui:FindFirstChild("Hud")
    local rootGui = hud and hud:FindFirstChild("Root")
    if rootGui then
        local hudLayer = rootGui:FindFirstChild("HudLayer")
        if hudLayer then
            local dgStage = hudLayer:FindFirstChild("DungeonStage")
            local twFloor = hudLayer:FindFirstChild("TowerFloor")
            if (dgStage and dgStage.Visible) or (twFloor and twFloor.Visible) then
                return true
            end
        end
    end

    local now = os.clock()
    if forceRefresh or (now - lastInRunCheck) >= 1.5 then
        lastInRunCheck = now
        local remote = getDungeonRemoteQuick()
        if remote then
            local ok, st = pcall(function()
                return remote:InvokeServer("state")
            end)
            if ok and type(st) == "table" and st.inRun ~= nil then
                cachedInRun = (st.inRun == true)
            end
        end
    end

    return cachedInRun
end

-- ========================================================
-- Game UI Cache (Auto Attack & Sprint)
-- ========================================================
local cachedAutoBtn = nil
local cachedSprintBtn = nil

local function getCachedAutoBtn()
    if cachedAutoBtn and cachedAutoBtn.Parent then
        return cachedAutoBtn
    end
    pcall(function()
        local hotbar = playerGui:FindFirstChild("Hud")
            and playerGui.Hud:FindFirstChild("Root")
            and playerGui.Hud.Root:FindFirstChild("HudLayer")
            and playerGui.Hud.Root.HudLayer:FindFirstChild("Hotbar")

        if hotbar then
            for _, btn in ipairs(hotbar:GetDescendants()) do
                if btn:IsA("TextButton") then
                    for _, lbl in ipairs(btn:GetDescendants()) do
                        if lbl:IsA("TextLabel") and (lbl.Text:find("AUTO") or lbl.Text:find("ออโต้")) then
                            cachedAutoBtn = btn
                            return
                        end
                    end
                end
            end
        end
    end)
    return cachedAutoBtn
end

local function isGameAutoOn()
    local btn = getCachedAutoBtn()
    if btn and btn:IsA("GuiObject") then
        return btn.BackgroundColor3.G > 0.6
    end
    return nil
end

local function clickGameAutoButton()
    local btn = getCachedAutoBtn()
    local activated = false

    if btn then
        pcall(function()
            if getconnections then
                for _, conn in ipairs(getconnections(btn.Activated)) do
                    conn:Fire()
                    activated = true
                end
            end
        end)
        if not activated and firesignal then
            pcall(function()
                firesignal(btn.Activated)
                activated = true
            end)
        end
    end

    if not activated then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.R, false, game)
            task.wait(0.04)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.R, false, game)
        end)
    end
end

local function setGameAutoState(targetState)
    local current = isGameAutoOn()
    if current ~= nil then
        if current ~= targetState then
            clickGameAutoButton()
        end
    else
        clickGameAutoButton()
    end
end

local function getCachedSprintBtn()
    if cachedSprintBtn and cachedSprintBtn.Parent then
        return cachedSprintBtn
    end
    pcall(function()
        local hotbar = playerGui:FindFirstChild("Hud")
            and playerGui.Hud:FindFirstChild("Root")
            and playerGui.Hud.Root:FindFirstChild("HudLayer")
            and playerGui.Hud.Root.HudLayer:FindFirstChild("Hotbar")

        if hotbar then
            for _, btn in ipairs(hotbar:GetDescendants()) do
                if btn:IsA("TextButton") then
                    for _, lbl in ipairs(btn:GetDescendants()) do
                        if lbl:IsA("TextLabel") and (lbl.Text == "Run" or lbl.Text == "Shift" or lbl.Text == "วิ่ง") then
                            cachedSprintBtn = btn
                            return
                        end
                    end
                end
            end
        end
    end)
    return cachedSprintBtn
end

local function isGameSprintOn()
    local btn = getCachedSprintBtn()
    if btn and btn:IsA("GuiObject") then
        return btn.BackgroundColor3.G > 0.6
    end
    return nil
end

local function clickGameSprintButton()
    local btn = getCachedSprintBtn()
    local activated = false

    if btn then
        pcall(function()
            if getconnections then
                for _, conn in ipairs(getconnections(btn.Activated)) do
                    conn:Fire()
                    activated = true
                end
            end
        end)
        if not activated and firesignal then
            pcall(function()
                firesignal(btn.Activated)
                activated = true
            end)
        end
    end

    if not activated then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, game)
            task.wait(0.04)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game)
        end)
    end
end

local function setGameSprintState(targetState)
    local current = isGameSprintOn()
    if current ~= nil then
        if current ~= targetState then
            clickGameSprintButton()
        end
    else
        clickGameSprintButton()
    end
end

-- ========================================================
-- Auto Chest Party & Dungeon Chest (E)
-- ========================================================
local isMovingToChest = false
local CHEST_MAX_DISTANCE_WORLD = 80
local CHEST_MAX_DISTANCE_DUNGEON = 300

local function getBasePartForPrompt(prompt)
    if not prompt or not prompt.Parent then return nil end
    local p = prompt.Parent
    if p:IsA("BasePart") then
        return p
    elseif p:IsA("Attachment") and p.Parent and p.Parent:IsA("BasePart") then
        return p.Parent
    end
    local model = prompt:FindFirstAncestorWhichIsA("Model")
    if model then
        return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function triggerOpenPartyChest()
    if isMovingToChest then return end

    pcall(function()
        local character = player.Character
        local humanoid = character and character:FindFirstChildWhichIsA("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not root or not humanoid or humanoid.Health <= 0 then return end

        local inDungeon = isInsideDungeon()
        local maxScanDistance = inDungeon and CHEST_MAX_DISTANCE_DUNGEON or CHEST_MAX_DISTANCE_WORLD

        local candidatePrompts = {}
        local seenPrompts = {}

        local function checkAndAddPrompt(prompt)
            if not (prompt and prompt:IsA("ProximityPrompt") and prompt.Enabled) then return end
            if seenPrompts[prompt] then return end

            local pName = prompt.Name:lower()
            local actText = (prompt.ActionText or ""):lower()
            local objText = (prompt.ObjectText or ""):lower()
            local parentName = (prompt.Parent and prompt.Parent.Name or ""):lower()
            local ancModel = prompt:FindFirstAncestorWhichIsA("Model")
            local modelName = (ancModel and ancModel.Name or ""):lower()

            local isChest = pName:find("chest") or pName:find("box") or pName:find("open")
                or parentName:find("chest") or parentName:find("box") or parentName:find("prompt")
                or modelName:find("chest") or modelName:find("box")
                or actText:find("open") or actText:find("claim") or actText:find("collect") or actText:find("เปิด") or actText:find("รับ")
                or objText:find("chest") or objText:find("box") or objText:find("กล่อง") or objText:find("หีบ")

            if isChest then
                seenPrompts[prompt] = true
                table.insert(candidatePrompts, prompt)
            end
        end

        for _, obj in ipairs(workspace:GetChildren()) do
            local nameLower = obj.Name:lower()
            if nameLower:find("party chest") or nameLower:find("chest") or nameLower:find("box") then
                for _, p in ipairs(obj:GetDescendants()) do
                    checkAndAddPrompt(p)
                end
            end
        end

        local dungeonContainers = {
            workspace:FindFirstChild("Dungeons"),
            workspace:FindFirstChild("Dungeon"),
            workspace:FindFirstChild("Drops"),
            workspace:FindFirstChild("Chests"),
            workspace:FindFirstChild("Debris"),
            workspace:FindFirstChild("Tower"),
        }

        for _, container in ipairs(dungeonContainers) do
            if container then
                for _, desc in ipairs(container:GetDescendants()) do
                    if desc:IsA("ProximityPrompt") then
                        checkAndAddPrompt(desc)
                    end
                end
            end
        end

        local nearestBase = nil
        local nearestPrompt = nil
        local nearestDist = maxScanDistance

        for _, prompt in ipairs(candidatePrompts) do
            local base = getBasePartForPrompt(prompt)
            if base then
                local dist = (base.Position - root.Position).Magnitude
                if dist <= maxScanDistance and dist < nearestDist then
                    nearestDist = dist
                    nearestPrompt = prompt
                    nearestBase = base
                end
            end
        end

        if not nearestPrompt or not nearestBase then return end

        local maxRange = (nearestPrompt.MaxActivationDistance or 10) + 4

        local function openChest()
            if not (nearestPrompt and nearestPrompt.Parent and nearestPrompt.Enabled) then return false end
            if fireproximityprompt then
                fireproximityprompt(nearestPrompt)
                return true
            else
                local holdTime = nearestPrompt.HoldDuration or 0.1
                nearestPrompt:InputHoldBegin()
                task.wait(math.max(holdTime + 0.05, 0.1))
                nearestPrompt:InputHoldEnd()
                return true
            end
        end

        if nearestDist <= maxRange then
            if not openChest() then
                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
                task.wait(0.05)
                VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
            end
        else
            isMovingToChest = true
            local savedCFrame = root.CFrame

            local toRoot = (root.Position - nearestBase.Position)
            local flatOffset = Vector3.new(toRoot.X, 0, toRoot.Z)
            if flatOffset.Magnitude > 0.1 then
                flatOffset = flatOffset.Unit * 3.5
            else
                flatOffset = Vector3.new(0, 0, 3.5)
            end
            local targetPos = nearestBase.Position + flatOffset + Vector3.new(0, 1.5, 0)
            local targetCFrame = CFrame.new(targetPos, nearestBase.Position)

            local speed = 80
            local tweenTime = math.clamp(nearestDist / speed, 0.1, 4)

            local goTween = TweenService:Create(root, TweenInfo.new(tweenTime, Enum.EasingStyle.Linear), {
                CFrame = targetCFrame
            })
            goTween:Play()
            goTween.Completed:Wait()

            task.wait(0.15)

            if not openChest() then
                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
                task.wait(0.05)
                VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
            end

            task.wait(0.3)

            if root and root.Parent and humanoid.Health > 0 then
                local backDist = (savedCFrame.Position - root.Position).Magnitude
                local backTime = math.clamp(backDist / speed, 0.1, 4)
                local backTween = TweenService:Create(root, TweenInfo.new(backTime, Enum.EasingStyle.Linear), {
                    CFrame = savedCFrame
                })
                backTween:Play()
                backTween.Completed:Wait()
            end

            isMovingToChest = false
        end
    end)

    isMovingToChest = false
end

-- ========================================================
-- Auto Replay
-- ========================================================
local function triggerReplayButton()
    pcall(function()
        local root = playerGui:FindFirstChild("Hud") and playerGui.Hud:FindFirstChild("Root")
        if not root then return end

        local popups = {
            root:FindFirstChild("DungeonPopup"),
            root:FindFirstChild("WorldBossResults"),
        }

        for _, popup in ipairs(popups) do
            if popup and popup.Visible then
                for _, d in ipairs(popup:GetDescendants()) do
                    if d:IsA("GuiButton") and d.Visible then
                        local hasText = false
                        if d:IsA("TextButton") then
                            local t = d.Text:upper()
                            if t:find("REPLAY") or t:find("AGAIN") or t:find("RETRY") or d.Text:find("เล่นซ้ำ") then
                                hasText = true
                            end
                        end
                        if not hasText then
                            for _, child in ipairs(d:GetDescendants()) do
                                if child:IsA("TextLabel") then
                                    local ct = child.Text:upper()
                                    if ct:find("REPLAY") or ct:find("AGAIN") or ct:find("RETRY") or child.Text:find("เล่นซ้ำ") then
                                        hasText = true
                                        break
                                    end
                                end
                            end
                        end
                        if hasText then
                            local clicked = false
                            if getconnections then
                                for _, c in ipairs(getconnections(d.Activated)) do
                                    c:Fire()
                                    clicked = true
                                end
                            end
                            if not clicked and firesignal then
                                firesignal(d.Activated)
                                clicked = true
                            end
                            if clicked then return end
                        end
                    end
                end
            end
        end
    end)
end

-- ========================================================
-- Auto Respawn (Knocked Out Popup)
-- ========================================================
local lastRespawnClick = 0

local function isGuiChainVisible(obj)
    local cur = obj
    while cur and cur ~= playerGui do
        if cur.Name == "x2shift_PetHuntHub" then
            return false
        end
        if cur:IsA("ScreenGui") then
            if not cur.Enabled then return false end
        elseif cur:IsA("GuiObject") then
            if not cur.Visible then return false end
        end
        cur = cur.Parent
    end
    return cur == playerGui
end

local function triggerRespawnButton()
    local now = os.clock()
    if (now - lastRespawnClick) < 1.0 then return end

    pcall(function()
        for _, d in ipairs(playerGui:GetDescendants()) do
            if d:IsA("GuiButton") and d.Visible and d.Active ~= false and isGuiChainVisible(d) then
                local matched = false
                local blockedZero = false

                local function inspectText(rawText)
                    if type(rawText) ~= "string" or rawText == "" then return end
                    local upper = rawText:upper()
                    if upper:find("0%s*LEFT") then
                        blockedZero = true
                    end
                    if upper:find("RESPAWN") or rawText:find("เกิดใหม่") or rawText:find("ฟื้นคืนชีพ") then
                        matched = true
                    end
                end

                if d:IsA("TextButton") then
                    inspectText(d.Text)
                end
                for _, child in ipairs(d:GetDescendants()) do
                    if child:IsA("TextLabel") then
                        inspectText(child.Text)
                    end
                end

                if matched and not blockedZero then
                    local clicked = false
                    if getconnections then
                        for _, c in ipairs(getconnections(d.Activated)) do
                            c:Fire()
                            clicked = true
                        end
                    end
                    if not clicked and firesignal then
                        firesignal(d.Activated)
                        clicked = true
                    end
                    if not clicked and getconnections then
                        for _, c in ipairs(getconnections(d.MouseButton1Click)) do
                            c:Fire()
                            clicked = true
                        end
                    end
                    if not clicked and firesignal then
                        firesignal(d.MouseButton1Click)
                        clicked = true
                    end
                    if clicked then
                        lastRespawnClick = now
                        return
                    end
                end
            end
        end
    end)
end

-- ========================================================
-- Auto Next Endless (Walk into TowerWarp every 10 floors)
-- Wrapped in IIFE so internal helpers don't consume top-level registers
-- ========================================================
local AutoNextEndless = (function()
    local mountByUs = false
    local lastMountAt = 0
    local wasWalking = false

    local function getControllers()
        local ps = player:FindFirstChild("PlayerScripts")
        local client = ps and ps:FindFirstChild("Client")
        local ctrls = client and client:FindFirstChild("Controllers")
        if not ctrls then return nil, nil end
        local okPW, pw = pcall(require, ctrls:FindFirstChild("PathWalker"))
        local okMR, mr = pcall(require, ctrls:FindFirstChild("MountRide"))
        return (okPW and pw or nil), (okMR and mr or nil)
    end

    local function findNearestTowerWarp(rootPos)
        local dungeonsFolder = workspace:FindFirstChild("Dungeons")
        if not dungeonsFolder then return nil end

        local bestPos = nil
        local bestDist = 220

        for _, run in ipairs(dungeonsFolder:GetChildren()) do
            local warp = run:FindFirstChild("TowerWarp") or run:FindFirstChild("TowerWarp", true)
            if warp then
                local targetPart = warp:FindFirstChild("Disc")
                    or warp:FindFirstChild("Column")
                    or warp:FindFirstChildWhichIsA("BasePart", true)
                if targetPart and targetPart:IsA("BasePart") then
                    local dx = targetPart.Position.X - rootPos.X
                    local dz = targetPart.Position.Z - rootPos.Z
                    local dist = math.sqrt(dx * dx + dz * dz)
                    if dist < bestDist then
                        bestDist = dist
                        bestPos = targetPart.Position
                    end
                end
            end
        end

        return bestPos, bestDist
    end

    local function releaseMount()
        if mountByUs then
            mountByUs = false
            local _, mr = getControllers()
            if mr and mr.isRiding and mr.toggle and mr.isRiding() then
                pcall(mr.toggle, false)
            end
        end
    end

    local function reset()
        wasWalking = false
        releaseMount()
    end

    local function step()
        if not config.AutoNextEndless then
            if wasWalking then reset() end
            return
        end

        if player:GetAttribute("DungeonRun") ~= "endless" then
            if wasWalking then reset() end
            return
        end

        if isMovingToChest or player:GetAttribute("DungeonChest") then
            return
        end

        local bd = (typeof(getgenv) == "function" and getgenv().BossDodge) or _G.BossDodge
        if bd and bd.GetStatus then
            local mode = bd.GetStatus()
            if mode and mode ~= "ready" then
                return
            end
        end

        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not humanoid or not root or humanoid.Health <= 0 then
            return
        end

        local warpPos, dist = findNearestTowerWarp(root.Position)
        if not warpPos then
            if wasWalking then reset() end
            return
        end

        local pw, mr = getControllers()
        if pw and pw.stop then
            pcall(pw.stop)
        end

        wasWalking = true

        if dist > 2.4 then
            if dist > 10 and mr and mr.isRiding and mr.toggle and (player:GetAttribute("Mount") or "") ~= "" then
                local now = os.clock()
                if not mr.isRiding() and (now - lastMountAt) >= 0.5 then
                    lastMountAt = now
                    mountByUs = true
                    pcall(mr.toggle, true)
                end
            end
            humanoid:MoveTo(Vector3.new(warpPos.X, root.Position.Y, warpPos.Z))
        else
            humanoid:MoveTo(root.Position)
        end
    end

    return {
        Step = step,
        Reset = reset,
    }
end)()

-- ========================================================
-- Auto Dungeon Logic
-- ========================================================
local function getDungeonsConfig()
    local success, res = pcall(function()
        local shared = ReplicatedStorage:WaitForChild("Shared", 5)
        local cfg = shared and shared:WaitForChild("Config", 5)
        local dungeonsMod = cfg and cfg:WaitForChild("Dungeons", 5)
        if dungeonsMod then
            return require(dungeonsMod)
        end
    end)
    if success and res then return res end
    return nil
end

local function getDungeonRemote()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes and remotes:FindFirstChild("Dungeon") then
        return remotes.Dungeon
    end
    local success, net = pcall(function()
        return require(ReplicatedStorage.Shared.Net)
    end)
    if success and net and net.func then
        return net.func("Dungeon")
    end
    return nil
end

local function invokeDungeon(...)
    local remote = getDungeonRemote()
    if remote then
        local success, res = pcall(function(...)
            return remote:InvokeServer(...)
        end, ...)
        if success then return res end
    end
    return { ok = false }
end

local function getAvailableDungeons()
    local Dungeons = getDungeonsConfig()
    if not Dungeons or not Dungeons.list then return {} end

    local myLevel = player:GetAttribute("Level") or 1
    local available = {}

    local state = invokeDungeon("state")
    local keys = (state and state.keys) or 0
    local freeRuns = (state and state.free) or {}

    for _, d in ipairs(Dungeons.list) do
        local isSoon = d.soon
        if isSoon then
            if d.id == "gold" and Dungeons.vaultOpensAt then
                isSoon = (workspace:GetServerTimeNow() < Dungeons.vaultOpensAt)
            elseif d.endless and Dungeons.towerOpensAt then
                isSoon = (workspace:GetServerTimeNow() < Dungeons.towerOpensAt)
            end
        end

        if not isSoon then
            local defaultFree = d.freeRuns or Dungeons.freeRuns or 3
            local runsLeft = freeRuns[d.id]
            if runsLeft == nil then
                runsLeft = player:GetAttribute("DungeonFree_" .. d.id) or defaultFree
            end

            local canRun = (runsLeft > 0)
            if not canRun and d.keys == true then
                if keys > 0 then
                    canRun = true
                end
            end

            if d.endless or d.unlimited then
                canRun = true
            end

            local chosenDiff = nil
            if d.difficulties and #d.difficulties > 0 then
                if config.PreferredDiff == "hard" then
                    for _, diff in ipairs(d.difficulties) do
                        if diff.id == "hard" and myLevel >= (diff.level or 1) then
                            chosenDiff = diff
                            break
                        end
                    end
                elseif config.PreferredDiff == "normal" then
                    for _, diff in ipairs(d.difficulties) do
                        if diff.id == "normal" and myLevel >= (diff.level or 1) then
                            chosenDiff = diff
                            break
                        end
                    end
                end

                if not chosenDiff then
                    for i = #d.difficulties, 1, -1 do
                        local diff = d.difficulties[i]
                        if myLevel >= (diff.level or 1) then
                            chosenDiff = diff
                            break
                        end
                    end
                end
            else
                chosenDiff = { id = "normal", level = 1 }
            end

            if canRun and chosenDiff then
                table.insert(available, {
                    dungeon = d,
                    diff = chosenDiff,
                    runsLeft = runsLeft,
                    hasKeys = keys > 0,
                })
            end
        end
    end

    return available
end

local function isDungeonEnabled(dungeonId)
    if dungeonId == "crypt" then return config.DungeonCrypt ~= false end
    if dungeonId == "gold" then return config.DungeonGold ~= false end
    if dungeonId == "endless" then return config.DungeonEndless ~= false end
    return true
end

local isEntering = false
local function tryEnterDungeon()
    if isEntering or isInsideDungeon() then return end
    isEntering = true

    pcall(function()
        local list = getAvailableDungeons()
        if #list == 0 then return end

        local targetEntry = nil
        for _, item in ipairs(list) do
            if isDungeonEnabled(item.dungeon.id) then
                if config.SelectedDungeon == "all" or item.dungeon.id == config.SelectedDungeon then
                    targetEntry = item
                    break
                end
            end
        end

        if not targetEntry then return end

        local res = invokeDungeon("enter", targetEntry.dungeon.id, targetEntry.diff.id)
        if res and res.ok then
            if res.waiting then
                invokeDungeon("ready", true)
            end
        end
    end)

    task.wait(2)
    isEntering = false
end

-- ========================================================
-- Boss Data, Status & Flight System
-- ========================================================
local knownBossMap = {
    ["Birdbath Owl"] = { id = "birdbath_owl", field = "Field_backyard", level = 12 },
    ["Teacup Unicorn"] = { id = "teacup_unicorn", field = "Field_cafe", level = 22 },
    ["Lighthouse Narwhal"] = { id = "lighthouse_narwhal", field = "Field_splash", level = 32 },
    ["Rocking Pegasus"] = { id = "rocking_pegasus", field = "Field_toy", level = 42 },
    ["Crystal Qilin"] = { id = "crystal_qilin", field = "Field_gem", level = 52 },
    ["Snowflake Reindeer"] = { id = "snowflake_reindeer", field = "Field_snow", level = 62 },
    ["Eclipse Wolf"] = { id = "eclipse_wolf", field = "Field_moon", level = 70 },
    ["Thunderbird"] = { id = "thunderbird", field = "Field_sky", level = 77 },
    ["Golden Mask Jaguar"] = { id = "golden_mask_jaguar", field = "Field_jungle", level = 84 },
    ["Neon Motorbike Cheetah"] = { id = "neon_motorbike_cheetah", field = "Field_neon", level = 90 },
    ["Grimoire Griffin"] = { id = "grimoire_griffin", field = "Field_wizard", level = 95 },
    ["Erupting Volcano Tortoise"] = { id = "erupting_volcano_tortoise", field = "Field_volcano", level = 99 },
    ["Bramble Crown Bear"] = { id = "bramble_crown_bear", field = "Field_grove", level = 99 },
    ["Tempest Bell Roc"] = { id = "tempest_bell_roc", field = "Field_gale", level = 99 },
    ["Wishing Well Crocodile"] = { id = "wishing_well_crocodile", field = "Field_mist", level = 99 },
    ["Ember Obelisk Cobra"] = { id = "ember_obelisk_cobra", field = "Field_ember", level = 99 },
    ["Heartwood Shrine Yak"] = { id = "heartwood_shrine_yak", field = "Field_heart", level = 99 },
}

local function loadBossConfig()
    pcall(function()
        local mConfig = require(ReplicatedStorage.Shared.Config.Monsters)
        if mConfig and mConfig.defs then
            for id, data in pairs(mConfig.defs) do
                if data.isBoss and data.name and not id:find("^dg_") then
                    if knownBossMap[data.name] then
                        knownBossMap[data.name].id = id
                        knownBossMap[data.name].level = data.level or knownBossMap[data.name].level
                    else
                        knownBossMap[data.name] = {
                            id = id,
                            field = "Field_" .. (data.set or "custom"),
                            level = data.level or 1,
                        }
                    end
                end
            end
        end
    end)
end
loadBossConfig()

local function scanDynamicBosses()
    pcall(function()
        local monstersFolder = workspace:FindFirstChild("Monsters")
        if not monstersFolder then return end

        local counts = {}
        for _, m in ipairs(monstersFolder:GetChildren()) do
            if m:IsA("Model") then
                counts[m.Name] = (counts[m.Name] or 0) + 1
            end
        end

        for _, m in ipairs(monstersFolder:GetChildren()) do
            if m:IsA("Model") and counts[m.Name] == 1 and not knownBossMap[m.Name] then
                local lvl = m:GetAttribute("Level") or 1
                knownBossMap[m.Name] = { field = "Field_Custom", level = lvl }
            end
        end
    end)
end
scanDynamicBosses()

local function getBossLevel(bossName)
    local info = knownBossMap[bossName]
    if info and info.level then return info.level end
    local monsters = workspace:FindFirstChild("Monsters")
    if monsters then
        local m = monsters:FindFirstChild(bossName)
        if m then
            local lvl = m:GetAttribute("Level")
            if lvl then return lvl end
        end
    end
    return nil
end

local function getBossDisplayName(bossName)
    local lvl = getBossLevel(bossName)
    if lvl then
        return string.format("%s  [Lv.%d]", bossName, lvl)
    end
    return bossName
end

local function getBossModel(bossName)
    local monsters = workspace:FindFirstChild("Monsters")
    if not monsters then return nil end
    local m = monsters:FindFirstChild(bossName)
    if m and m:IsA("Model") then return m end
    return nil
end

local function getBossId(bossName)
    local info = knownBossMap[bossName]
    if info and info.id then return info.id end
    return bossName:lower():gsub("%s+", "_")
end

local function getBossRespawnRemaining(bossName)
    local monsters = workspace:FindFirstChild("Monsters")
    if not monsters then return nil end
    local attrName = "BossBack_" .. getBossId(bossName)
    local respawnAt = monsters:GetAttribute(attrName)
    if type(respawnAt) == "number" then
        local now = workspace:GetServerTimeNow()
        local rem = math.ceil(respawnAt - now)
        if rem > 0 then
            return rem
        end
    end
    return nil
end

local function formatCountdown(seconds)
    seconds = math.max(0, math.floor(seconds))
    local hrs = math.floor(seconds / 3600)
    local mins = math.floor((seconds % 3600) / 60)
    local secs = seconds % 60
    if hrs > 0 then
        return string.format("%02d:%02d:%02d", hrs, mins, secs)
    end
    return string.format("%02d:%02d", mins, secs)
end

local function getBossStatusInfo(bossName)
    local bossModel = getBossModel(bossName)
    if bossModel then
        local hum = bossModel:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            return "ALIVE", "เกิดแล้ว", Color3.fromRGB(52, 211, 153)
        end
    end

    local rem = getBossRespawnRemaining(bossName)
    if rem then
        return "COOLDOWN", formatCountdown(rem), Color3.fromRGB(251, 191, 36)
    end

    if bossModel then
        return "DEAD", "ตายแล้ว", Color3.fromRGB(251, 191, 36)
    end

    return "WAITING", "ยังไม่เกิด", Color3.fromRGB(248, 113, 113)
end

-- ========================================================
-- Headless Boss Auto-Dodge Module (BossDodg)
-- ========================================================
local BossDodge = (function()
-- Luau | boss_dodge.luau | Headless Boss Auto-Dodge Module (No UI / No Drawing)
-- Priority: 1. Yellow (Tower/Stack/Banner) > 2. White (Safe/Lane) > 3. Light-Red (Potion Seal) > 4. Red (AoE)
-- Exposes clean API table (returned + stored in getgenv().BossDodge) for easy wiring into any UI:
--   BossDodge.SetEnabled(bool)
--   BossDodge.IsEnabled() -> bool
--   BossDodge.SetAutoMount(bool)
--   BossDodge.SetUseDash(bool)
--   BossDodge.SetAutoSprint(bool)
--   BossDodge.GetStatus() -> mode, text
--   BossDodge.Config
--   BossDodge.Destroy()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

-- Cleanup any previous instance so re-running never duplicates connections
local _env = (typeof(getgenv) == "function" and getgenv()) or _G
if type(_env.__BossDodgeCleanup) == "function" then
	pcall(_env.__BossDodgeCleanup)
end

local conns = {}
local isAlive = true

local function connect(sig, fn)
	local c = sig:Connect(fn)
	table.insert(conns, c)
	return c
end

local LocalPlayer = Players.LocalPlayer
local Controllers = LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Controllers")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local okTC, TargetController = pcall(require, Controllers:WaitForChild("TargetController"))
local okMC, MoveController = pcall(require, Controllers:WaitForChild("MoveController"))
local okMR, MountRide = pcall(require, Controllers:WaitForChild("MountRide"))
local okPW, PathWalker = pcall(require, Controllers:WaitForChild("PathWalker"))
local okZ, Zones = pcall(require, Shared:WaitForChild("Config"):WaitForChild("Zones"))
local okDG, DungeonsCfg = pcall(require, Shared:WaitForChild("Config"):WaitForChild("Dungeons"))

local EffectRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Effect")

-- Build exact lookup of boss skills that inflict Potion Seal (e.g. Lantern Hex, Bad Luck)
local SEAL_SKILL_NAMES = {
	["Lantern Hex"] = true,
	["Bad Luck"] = true,
}
if okDG and type(DungeonsCfg) == "table" and type(DungeonsCfg.fights) == "table" then
	for _, fight in pairs(DungeonsCfg.fights) do
		for _, listKey in ipairs({ "skills", "phaseSkills" }) do
			local list = fight[listKey]
			if type(list) == "table" then
				for _, sk in ipairs(list) do
					if type(sk) == "table" and sk.seal and type(sk.name) == "string" then
						SEAL_SKILL_NAMES[sk.name] = true
					end
				end
			end
		end
	end
end

local function isPotionSealCast(cast, shapeObj)
	if cast and type(cast.name) == "string" and SEAL_SKILL_NAMES[cast.name] then
		return true
	end
	if cast and cast.shape == "mark" and shapeObj and shapeObj._locked then
		return true
	end
	return false
end

--------------------------------------------------------------------------------
-- Configuration
--------------------------------------------------------------------------------
local CONFIG = {
	enabled = config.BossDodg == true,
	useAutoMount = true,
	useDash = true,
	useAutoSprint = true,
	hazardMargin = 2.6,
	safeInset = 1.6,
	lavaMargin = 3.2,
	maxTrackRange = 240,
	dashMinDistRed = 7.0,
	dashMinDistStandIn = 5.5,
	dashMaxTimeLeft = 1.8,
	dashCooldown = 0.94,
	mountRetryInterval = 0.45,
}

--------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------
local activeCasts = {}
local activePuddles = {}
local activeLava = {}

local currentSafeGoal = nil
local lastGoalTime = 0
local lastDashTime = 0
local lastMountAttempt = 0
local mountedByUs = false
local wasDodging = false
local enabledSprintByUs = false
local statusText = "READY"
local statusMode = "ready" -- "ready" | "stand_yellow" | "stand_white" | "dodge_seal" | "dodge_red" | "holding"

--------------------------------------------------------------------------------
-- Mount & Sprint Helpers
--------------------------------------------------------------------------------
local function hasEquippedMount()
	return (LocalPlayer:GetAttribute("Mount") or "") ~= ""
end

local function isCurrentlyRiding()
	return okMR and MountRide and MountRide.isRiding and MountRide.isRiding() == true
end

local function ensureMountOn(now)
	if not CONFIG.useAutoMount or not okMR or not MountRide or not MountRide.toggle then
		return
	end
	if not hasEquippedMount() or isCurrentlyRiding() then
		return
	end
	if (now - lastMountAttempt) < CONFIG.mountRetryInterval then
		return
	end
	lastMountAttempt = now
	mountedByUs = true
	pcall(MountRide.toggle, true)
end

local function restoreMountIfNeeded()
	if mountedByUs then
		mountedByUs = false
		if isCurrentlyRiding() and okMR and MountRide and MountRide.toggle then
			pcall(MountRide.toggle, false)
		end
	end
end

local function ensureSprintOn()
	if not CONFIG.useAutoSprint then
		return
	end
	if okMC and MoveController and MoveController.isRunning and MoveController.toggleRun then
		if not MoveController.isRunning() then
			enabledSprintByUs = true
			pcall(MoveController.toggleRun)
		end
	end
end

local function restoreSprintIfNeeded()
	if enabledSprintByUs then
		enabledSprintByUs = false
		if okMC and MoveController and MoveController.isRunning and MoveController.toggleRun then
			if MoveController.isRunning() then
				pcall(MoveController.toggleRun)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Geometry & Walkability Helpers
--------------------------------------------------------------------------------
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDist(a, b)
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function flatUnit(v)
	local f = Vector3.new(v.X, 0, v.Z)
	local m = f.Magnitude
	if m < 1e-4 then
		return Vector3.new(1, 0, 0)
	end
	return f / m
end

local function getCharacter()
	local char = LocalPlayer.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 then
		return char, hum, root
	end
	return nil, nil, nil
end

local groundRayParams = RaycastParams.new()
groundRayParams.FilterType = Enum.RaycastFilterType.Exclude
groundRayParams.RespectCanCollide = true

local function buildRaycastExclude()
	local excl = {}
	local char = LocalPlayer.Character
	local monsters = Workspace:FindFirstChild("Monsters")
	local bossFx = Workspace:FindFirstChild("BossFx")
	if char then table.insert(excl, char) end
	if monsters then table.insert(excl, monsters) end
	if bossFx then table.insert(excl, bossFx) end
	return excl
end

local function isWalkablePoint(pos, fromPos)
	if okZ and Zones and Zones.isOnLand then
		if not Zones.isOnLand(pos, 1.8) then
			return false
		end
	end
	groundRayParams.FilterDescendantsInstances = buildRaycastExclude()
	local hit = Workspace:Raycast(Vector3.new(pos.X, fromPos.Y + 6, pos.Z), Vector3.new(0, -18, 0), groundRayParams)
	if not hit or math.abs(hit.Position.Y - fromPos.Y) > 7.0 then
		return false
	end
	return true
end

local function isPathBlocked(fromPos, toPos)
	local delta = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
	if delta.Magnitude < 1.5 then
		return false
	end
	groundRayParams.FilterDescendantsInstances = buildRaycastExclude()
	return Workspace:Raycast(fromPos + Vector3.new(0, 1.8, 0), delta, groundRayParams) ~= nil
end

--------------------------------------------------------------------------------
-- Boss Effect Event Tracking
--------------------------------------------------------------------------------
local function getFollowCenter(shape)
	if shape.follow and not shape._locked then
		local p = Players:GetPlayerByUserId(shape.follow)
		local ch = p and p.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if r then
			return Vector3.new(r.Position.X, shape.center.Y, r.Position.Z)
		end
	end
	return shape.center
end

local function wallGateCenter(gate, elapsedSinceWindup)
	local swing = gate.swing or 0
	if swing == 0 then
		return gate.at
	end
	local period = gate.period or 3
	return gate.at + swing * math.sin(6.283185307179586 * math.max(0, elapsedSinceWindup) / period)
end

local function cloneShape(s)
	local copy = {}
	for k, v in pairs(s) do
		if k == "gates" and type(v) == "table" then
			local g = {}
			for i, gate in ipairs(v) do
				local gc = {}
				for gk, gv in pairs(gate) do
					gc[gk] = gv
				end
				g[i] = gc
			end
			copy.gates = g
		else
			copy[k] = v
		end
	end
	return copy
end

local function countOtherPlayersInCircle(center, radius)
	local count = 0
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer then
			local ch = p.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			local r = ch and ch:FindFirstChild("HumanoidRootPart")
			if hum and r and hum.Health > 0 and flatDist(r.Position, center) <= radius then
				count += 1
			end
		end
	end
	return count
end

local function onEffect(kind, data)
	if type(data) ~= "table" then
		return
	end
	local now = os.clock()

	if kind == "BossCast" then
		local _, _, root = getCharacter()
		local refPos = data.boss
			or (data.shapes and data.shapes[1] and data.shapes[1].center)
			or (data.arena and data.arena.center)
		if root and refPos and flatDist(root.Position, refPos) > CONFIG.maxTrackRange then
			return
		end

		local id = data.id or now
		local windup = tonumber(data.windup) or 2.0
		local maxEnd = now + windup + 0.25

		local shapes = {}
		if type(data.shapes) == "table" then
			for i, s in ipairs(data.shapes) do
				local sc = cloneShape(s)
				shapes[i] = sc
				if sc.kind == "wall" then
					local wallEnd = now + windup + (sc.delay or 0) + (sc.travel or 3) + 0.25
					if wallEnd > maxEnd then
						maxEnd = wallEnd
					end
				end
			end
		end

		activeCasts[id] = {
			id = id,
			model = data.model,
			boss = data.boss,
			name = data.name or data.shape or "Boss Attack",
			shape = data.shape,
			arena = data.arena,
			shapes = shapes,
			windup = windup,
			startedAt = now,
			endsAt = maxEnd,
			litBanners = {},
		}
	elseif kind == "BossLock" then
		local cast = activeCasts[data.id]
		if cast and type(data.shapes) == "table" then
			for idx, lockedShape in pairs(data.shapes) do
				local s = cast.shapes[idx]
				if s and lockedShape and lockedShape.center then
					s.center = lockedShape.center
					s._locked = true
				end
			end
			lastGoalTime = 0
		end
	elseif kind == "BossBanner" then
		local cast = activeCasts[data.id]
		if cast and data.index then
			cast.litBanners[data.index] = true
		end
	elseif kind == "BossCancel" then
		if data.id ~= nil then
			activeCasts[data.id] = nil
		end
	elseif kind == "BossHit" then
		if data.id ~= nil then
			local existing = activeCasts[data.id]
			if existing then
				local hasWall = false
				for _, s in ipairs(existing.shapes) do
					if s.kind == "wall" then
						hasWall = true
						break
					end
				end
				if not hasWall then
					activeCasts[data.id] = nil
				end
			end
		end

		if data.shape == "puddles" and type(data.shapes) == "table" then
			local dur = tonumber(data.duration) or 5.0
			for _, s in ipairs(data.shapes) do
				if s.center and s.radius then
					table.insert(activePuddles, {
						model = data.model,
						center = s.center,
						radius = s.radius,
						expiresAt = now + dur,
					})
				end
			end
		end
	elseif kind == "BossPhase" then
		if data.kind == "shrink" and data.center and data.from and data.to and data.over then
			activeLava[data.model or "global"] = {
				model = data.model,
				center = data.center,
				from = data.from,
				to = data.to,
				over = math.max(0.1, data.over),
				startedAt = now,
			}
		end
	elseif kind == "BossClear" then
		local targetModel = data.model
		for id, cast in pairs(activeCasts) do
			if not targetModel or cast.model == targetModel then
				activeCasts[id] = nil
			end
		end
		for i = #activePuddles, 1, -1 do
			if not targetModel or activePuddles[i].model == targetModel then
				table.remove(activePuddles, i)
			end
		end
		if targetModel then
			activeLava[targetModel] = nil
		else
			table.clear(activeLava)
		end
	end
end

connect(EffectRemote.OnClientEvent, onEffect)

--------------------------------------------------------------------------------
-- Priority Evaluation: Yellow > White > Light-Red (Potion Seal) > Red
--------------------------------------------------------------------------------
local MODE_PRIORITY = {
	dodge_red = 1,
	dodge_seal = 2,
	stand_white = 3,
	stand_yellow = 4,
}

local function pruneExpired(now)
	for id, cast in pairs(activeCasts) do
		if now > cast.endsAt or (cast.model and cast.model.Parent == nil) then
			activeCasts[id] = nil
		end
	end
	for i = #activePuddles, 1, -1 do
		local p = activePuddles[i]
		if now > p.expiresAt or (p.model and p.model.Parent == nil) then
			table.remove(activePuddles, i)
		end
	end
	for key, lv in pairs(activeLava) do
		if lv.model and lv.model.Parent == nil then
			activeLava[key] = nil
		end
	end
end

local function pickTargetTower(towers, playerPos)
	local bestTower, bestScore = nil, math.huge
	for _, tw in ipairs(towers) do
		local r = tw.radius or 6
		local others = countOtherPlayersInCircle(tw.center, r + 0.5)
		local dist = flatDist(playerPos, tw.center)
		local score = others * 500 + dist - (dist <= r and 12 or 0)
		if score < bestScore then
			bestScore = score
			bestTower = tw
		end
	end
	return bestTower
end

local function evaluatePoint(pos, now, playerPos)
	local danger = 0
	local minTimeLeft = 999
	local threatName = nil
	local mode = "dodge_red"
	local highestPrio = 0

	local function recordThreat(newMode, label, tLeft)
		local p = MODE_PRIORITY[newMode] or 1
		if p > highestPrio then
			highestPrio = p
			mode = newMode
			threatName = label
		elseif not threatName then
			threatName = label
		end
		minTimeLeft = math.min(minTimeLeft, tLeft)
	end

	-- [TIER 4: RED] Shrinking lava rings
	for _, lv in pairs(activeLava) do
		local t = math.clamp((now - lv.startedAt) / lv.over, 0, 1)
		local curRadius = lv.from + (lv.to - lv.from) * t
		local safeRadius = math.max(2, curRadius - CONFIG.lavaMargin)
		local d = flatDist(pos, lv.center)
		if d > safeRadius then
			danger += 120 + (d - safeRadius) * 4
			recordThreat("dodge_red", "Lava Shrink", 0.5)
		end
	end

	-- [TIER 4: RED] Persistent puddles
	for _, p in ipairs(activePuddles) do
		local r = p.radius + CONFIG.hazardMargin * 0.85
		local d = flatDist(pos, p.center)
		if d < r then
			danger += 65 + (r - d) * 3
			recordThreat("dodge_red", "Puddle", 0.4)
		end
	end

	for _, cast in pairs(activeCasts) do
		local timeLeft = math.max(0.05, (cast.startedAt + cast.windup) - now)
		local urgencyMult = 1 + math.clamp(1.5 / timeLeft, 0, 3)

		local safeCircles, safeLanes, towers, stackCircles, unlitBanners = {}, {}, {}, {}, {}
		for idx, s in ipairs(cast.shapes) do
			if s.kind == "safe" then
				table.insert(safeCircles, s)
			elseif s.kind == "lane" then
				table.insert(safeLanes, s)
			elseif s.kind == "tower" then
				table.insert(towers, s)
			elseif s.kind == "banner" then
				if not cast.litBanners[idx] then
					table.insert(unlitBanners, s)
				end
			elseif cast.shape == "stack" and s.center and s.radius then
				table.insert(stackCircles, s)
			end
		end

		-- [TIER 1: YELLOW] Towers
		if #towers > 0 then
			local tw = pickTargetTower(towers, playerPos)
			if tw then
				local r = tw.radius or 6
				local effectiveR = math.max(1.0, r - math.min(CONFIG.safeInset, r * 0.4))
				local d = flatDist(pos, tw.center)
				if d > effectiveR then
					danger += (120000 + (d - effectiveR) * 800) * urgencyMult
					recordThreat("stand_yellow", cast.name .. " (Tower)", timeLeft)
				end
			end
		end

		-- [TIER 1: YELLOW] Stack circles
		if #stackCircles > 0 then
			local insideAny, bestExcess = false, math.huge
			for _, st in ipairs(stackCircles) do
				local c = getFollowCenter(st)
				local r = st.radius or 7
				local effectiveR = math.max(1.0, r - math.min(CONFIG.safeInset, r * 0.4))
				local d = flatDist(pos, c)
				if d <= effectiveR then
					insideAny = true
					break
				end
				bestExcess = math.min(bestExcess, d - effectiveR)
			end
			if not insideAny then
				danger += (110000 + bestExcess * 800) * urgencyMult
				recordThreat("stand_yellow", cast.name .. " (Stack)", timeLeft)
			end
		end

		-- [TIER 1: YELLOW] Unlit Banners
		if #unlitBanners > 0 then
			local nearestB, nearestD = nil, math.huge
			for _, b in ipairs(unlitBanners) do
				local bd = flatDist(playerPos, b.center)
				if bd < nearestD then
					nearestD = bd
					nearestB = b
				end
			end
			if nearestB then
				local effectiveR = math.max(1.0, (nearestB.radius or 6) - 1.5)
				local d = flatDist(pos, nearestB.center)
				if d > effectiveR then
					danger += (95000 + (d - effectiveR) * 600) * urgencyMult
					recordThreat("stand_yellow", cast.name .. " (Banner)", timeLeft)
				end
			end
		end

		-- [TIER 2: WHITE] Safe circles
		if #safeCircles > 0 then
			local insideAny, bestExcess = false, math.huge
			for _, sc in ipairs(safeCircles) do
				local r = sc.radius or 6
				local effectiveR = math.max(1.0, r - math.min(CONFIG.safeInset, r * 0.4))
				local d = flatDist(pos, sc.center)
				if d <= effectiveR then
					insideAny = true
					break
				end
				bestExcess = math.min(bestExcess, d - effectiveR)
			end
			if not insideAny then
				danger += (15000 + bestExcess * 200) * urgencyMult
				recordThreat("stand_white", cast.name, timeLeft)
			end
		end

		-- [TIER 2: WHITE] Safe lanes
		if #safeLanes > 0 then
			local insideAny, bestExcess = false, math.huge
			for _, ln in ipairs(safeLanes) do
				local dir = flatUnit(ln.dir)
				local perp = Vector3.new(-dir.Z, 0, dir.X)
				local rel = flat(pos - ln.center)
				local along = rel:Dot(dir)
				local side = math.abs(rel:Dot(perp))
				local halfW = math.max(1.0, (ln.width or 6) / 2 - CONFIG.safeInset)
				local len = ln.length or 40
				local alongErr = (along < 1 and (1 - along)) or (along > len - 1 and (along - (len - 1))) or 0
				local sideErr = math.max(0, side - halfW)
				if alongErr == 0 and sideErr == 0 then
					insideAny = true
					break
				end
				bestExcess = math.min(bestExcess, math.sqrt(alongErr * alongErr + sideErr * sideErr))
			end
			if not insideAny then
				danger += (14000 + bestExcess * 200) * urgencyMult
				recordThreat("stand_white", cast.name, timeLeft)
			end
		end

		-- [TIER 3: LIGHT RED (SEAL) & TIER 4: NORMAL RED] Hazard shapes
		for _, s in ipairs(cast.shapes) do
			local kind = s.kind
			if kind == "safe" or kind == "lane" or kind == "banner" or kind == "tower" then
				-- handled above
			elseif kind == "line" then
				local dir = flatUnit(s.dir)
				local perp = Vector3.new(-dir.Z, 0, dir.X)
				local rel = flat(pos - s.center)
				local along = rel:Dot(dir)
				local side = math.abs(rel:Dot(perp))
				local halfW = (s.width or 4) / 2 + CONFIG.hazardMargin
				if along >= -2.0 and along <= (s.length or 40) + 2.0 and side < halfW then
					danger += (95 + (halfW - side) * 4) * urgencyMult
					recordThreat("dodge_red", cast.name, timeLeft)
				end
			elseif kind == "ring" then
				local c = getFollowCenter(s)
				local d = flatDist(pos, c)
				local innerSafe = math.max(0, (s.inner or 0) - CONFIG.safeInset)
				local outerDanger = (s.radius or 10) + CONFIG.hazardMargin
				if d > innerSafe and d < outerDanger then
					local distToEdge = math.min(
						outerDanger - d,
						(s.inner and s.inner > 2.5) and (d - innerSafe) or (outerDanger - d)
					)
					danger += (95 + distToEdge * 4) * urgencyMult
					recordThreat("dodge_red", cast.name, timeLeft)
				end
			elseif kind == "wall" then
				local wallStart = cast.startedAt + cast.windup + (s.delay or 0)
				local travel = math.max(0.1, s.travel or 3)
				local elapsedMove = now - wallStart
				if elapsedMove <= travel then
					local dir = flatUnit(s.dir)
					local perp = flatUnit(s.perp or Vector3.new(-dir.Z, 0, dir.X))
					local rel = flat(pos - s.center)
					local dAlong = rel:Dot(dir)
					local dPerp = rel:Dot(perp)
					local curWallD = s.from + (s.to - s.from) * math.clamp(elapsedMove / travel, 0, 1)
					local wallSpeed = (s.to - s.from) / travel
					local passed = (wallSpeed > 0 and curWallD > dAlong + (s.thick or 3))
						or (wallSpeed < 0 and curWallD < dAlong - (s.thick or 3))

					if not passed and math.abs(dPerp) <= (s.half or 40) + 2 then
						local arrivalT = wallStart
						if math.abs(wallSpeed) > 1e-3 then
							arrivalT = wallStart + math.clamp((dAlong - s.from) / wallSpeed, 0, travel)
						end
						local elapsedSinceWindup = math.max(0, arrivalT - (cast.startedAt + cast.windup))
						local wallTimeLeft = math.max(0.05, arrivalT - now)

						local inGate, bestGateErr = false, math.huge
						for _, g in ipairs(s.gates or {}) do
							local gAt = wallGateCenter(g, elapsedSinceWindup)
							local err = math.abs(dPerp - gAt) - math.max(1.0, (g.width or 8) / 2 - 1.8)
							if err <= 0 then
								inGate = true
								break
							end
							bestGateErr = math.min(bestGateErr, err)
						end

						if not inGate then
							local wallUrg = 1 + math.clamp(2.0 / wallTimeLeft, 0, 4)
							danger += (115 + bestGateErr * 5) * wallUrg
							recordThreat("dodge_red", cast.name .. " (Wall)", wallTimeLeft)
						end
					end
				end
			elseif kind == "arena" then
				if #safeCircles == 0 and #safeLanes == 0 then
					local r = (s.radius or 20) + CONFIG.hazardMargin
					local d = flatDist(pos, s.center)
					if d < r then
						danger += (90 + (r - d) * 3) * urgencyMult
						recordThreat("dodge_red", cast.name, timeLeft)
					end
				end
			else
				local isOwnUnlockedFollow = (s.follow == LocalPlayer.UserId) and (not s._locked)
				if not isOwnUnlockedFollow and cast.shape ~= "stack" then
					local c = getFollowCenter(s)
					local isSeal = isPotionSealCast(cast, s)
					local r = (s.radius or 8) + (isSeal and (CONFIG.hazardMargin + 0.8) or CONFIG.hazardMargin)
					local d = flatDist(pos, c)
					if d < r then
						if isSeal then
							danger += (1500 + (r - d) * 45) * urgencyMult
							recordThreat("dodge_seal", cast.name .. " (Seal)", timeLeft)
						else
							danger += (95 + (r - d) * 4) * urgencyMult
							recordThreat("dodge_red", cast.name, timeLeft)
						end
					end
				end
			end
		end
	end

	return danger, minTimeLeft, threatName, mode
end

--------------------------------------------------------------------------------
-- Safe-Spot Solver
--------------------------------------------------------------------------------
local function getPreferredAnchor(playerPos)
	if okTC and TargetController and TargetController.current and TargetController.current.PrimaryPart then
		return TargetController.current.PrimaryPart.Position
	end
	local monsters = Workspace:FindFirstChild("Monsters")
	if monsters then
		local bestBoss, bestD = nil, 150
		for _, m in ipairs(monsters:GetChildren()) do
			if m:GetAttribute("IsBoss") and m.PrimaryPart and (m:GetAttribute("Health") or 0) > 0 then
				local d = flatDist(playerPos, m.PrimaryPart.Position)
				if d < bestD then
					bestD = d
					bestBoss = m.PrimaryPart.Position
				end
			end
		end
		if bestBoss then
			return bestBoss
		end
	end
	return playerPos
end

local function findBestSafePoint(playerPos, now)
	local candidates = {}
	local function addCandidate(pt, forceAllow)
		table.insert(candidates, {
			pos = Vector3.new(pt.X, playerPos.Y, pt.Z),
			forceAllow = forceAllow == true,
		})
	end

	if currentSafeGoal then
		addCandidate(currentSafeGoal, false)
	end

	for _, cast in pairs(activeCasts) do
		for idx, s in ipairs(cast.shapes) do
			if s.kind == "safe" and s.center then
				addCandidate(s.center, true)
				local sr = math.max(1, (s.radius or 6) - CONFIG.safeInset) * 0.55
				for a = 0, 5 do
					local ang = (a / 6) * math.pi * 2
					addCandidate(s.center + Vector3.new(math.cos(ang) * sr, 0, math.sin(ang) * sr), true)
				end
			elseif s.kind == "tower" and s.center then
				addCandidate(s.center, true)
				local tr = math.max(1, (s.radius or 6) - CONFIG.safeInset) * 0.5
				for a = 0, 5 do
					local ang = (a / 6) * math.pi * 2
					addCandidate(s.center + Vector3.new(math.cos(ang) * tr, 0, math.sin(ang) * tr), true)
				end
			elseif s.kind == "banner" and s.center and not cast.litBanners[idx] then
				addCandidate(s.center, true)
			elseif cast.shape == "stack" and s.center then
				local c = getFollowCenter(s)
				addCandidate(c, true)
				local str = math.max(1, (s.radius or 7) - CONFIG.safeInset) * 0.5
				for a = 0, 5 do
					local ang = (a / 6) * math.pi * 2
					addCandidate(c + Vector3.new(math.cos(ang) * str, 0, math.sin(ang) * str), true)
				end
			elseif s.kind == "lane" and s.center and s.dir then
				local dir = flatUnit(s.dir)
				local rel = flat(playerPos - s.center)
				local along = math.clamp(rel:Dot(dir), 2, math.max(2, (s.length or 40) - 2))
				addCandidate(s.center + dir * along, true)
				addCandidate(s.center + dir * ((s.length or 40) * 0.5), true)
			elseif s.kind == "ring" and s.center then
				local c = getFollowCenter(s)
				if (s.inner or 0) > 2.5 then
					addCandidate(c, false)
					addCandidate(c + flatUnit(playerPos - c) * math.max(0, s.inner - CONFIG.safeInset - 0.5), false)
				end
				addCandidate(c + flatUnit(playerPos - c) * ((s.radius or 10) + CONFIG.hazardMargin + 1.5), false)
			elseif s.kind == "line" and s.center and s.dir then
				local dir = flatUnit(s.dir)
				local perp = Vector3.new(-dir.Z, 0, dir.X)
				local rel = flat(playerPos - s.center)
				local along = rel:Dot(dir)
				local sign = rel:Dot(perp) >= 0 and 1 or -1
				local exitDist = (s.width or 4) / 2 + CONFIG.hazardMargin + 1.5
				addCandidate(s.center + dir * along + perp * (sign * exitDist), false)
				addCandidate(s.center + dir * along - perp * (sign * exitDist), false)
			elseif s.kind == "wall" and s.center and s.dir and s.gates then
				local dir = flatUnit(s.dir)
				local perp = flatUnit(s.perp or Vector3.new(-dir.Z, 0, dir.X))
				local dAlong = flat(playerPos - s.center):Dot(dir)
				local wallStart = cast.startedAt + cast.windup + (s.delay or 0)
				local travel = math.max(0.1, s.travel or 3)
				local wallSpeed = (s.to - s.from) / travel
				local arrivalT = wallStart
				if math.abs(wallSpeed) > 1e-3 then
					arrivalT = wallStart + math.clamp((dAlong - s.from) / wallSpeed, 0, travel)
				end
				local elapsedSinceWindup = math.max(0, arrivalT - (cast.startedAt + cast.windup))
				for _, g in ipairs(s.gates) do
					addCandidate(s.center + dir * dAlong + perp * wallGateCenter(g, elapsedSinceWindup), true)
				end
			elseif s.center and s.radius then
				local c = getFollowCenter(s)
				addCandidate(c + flatUnit(playerPos - c) * (s.radius + CONFIG.hazardMargin + 1.5), false)
			end
		end
	end

	for _, lv in pairs(activeLava) do
		local t = math.clamp((now - lv.startedAt) / lv.over, 0, 1)
		local safeR = math.max(2, (lv.from + (lv.to - lv.from) * t) - CONFIG.lavaMargin - 2)
		addCandidate(lv.center + flatUnit(playerPos - lv.center) * safeR, false)
		addCandidate(lv.center, true)
	end

	for _, r in ipairs({ 5, 10, 15, 22, 30, 42 }) do
		for i = 0, 19 do
			local a = (i / 20) * math.pi * 2
			addCandidate(Vector3.new(playerPos.X + math.cos(a) * r, playerPos.Y, playerPos.Z + math.sin(a) * r), false)
		end
	end

	local anchor = getPreferredAnchor(playerPos)
	local bestPt, bestScore = nil, math.huge
	for _, cand in ipairs(candidates) do
		local pt = cand.pos
		if cand.forceAllow or isWalkablePoint(pt, playerPos) then
			local danger = evaluatePoint(pt, now, playerPos)
			local travelDist = flatDist(playerPos, pt)
			local anchorDist = flatDist(anchor, pt)
			local blockedPenalty = (not cand.forceAllow and isPathBlocked(playerPos, pt)) and 28 or 0
			local stickBonus = (currentSafeGoal and flatDist(pt, currentSafeGoal) < 2.2) and -3.0 or 0
			local score = danger * 1000 + travelDist * 2.2 + anchorDist * 0.2 + blockedPenalty + stickBonus
			if score < bestScore then
				bestScore = score
				bestPt = pt
			end
		end
	end
	return bestPt
end

--------------------------------------------------------------------------------
-- Main Heartbeat Loop
--------------------------------------------------------------------------------
local function hasAnyActiveHazards()
	return next(activeCasts) ~= nil or #activePuddles > 0 or next(activeLava) ~= nil
end

local function hasMandatoryStandIn()
	for _, cast in pairs(activeCasts) do
		if cast.shape == "stack" then
			return true
		end
		for idx, s in ipairs(cast.shapes) do
			if s.kind == "safe" or s.kind == "lane" or s.kind == "tower" then
				return true
			end
			if s.kind == "banner" and not cast.litBanners[idx] then
				return true
			end
		end
	end
	return false
end

local function hasOwnPendingMark()
	for _, cast in pairs(activeCasts) do
		if cast.shape == "mark" then
			for _, s in ipairs(cast.shapes) do
				if s.follow == LocalPlayer.UserId and not s._locked then
					return true
				end
			end
		end
	end
	return false
end

connect(RunService.Heartbeat, function()
	if not isAlive then
		return
	end

	local now = os.clock()
	pruneExpired(now)

	local char, hum, root = getCharacter()
	if not char or not CONFIG.enabled then
		statusText = CONFIG.enabled and "NO CHAR" or "OFF"
		statusMode = "ready"
		currentSafeGoal = nil
		wasDodging = false
		restoreSprintIfNeeded()
		restoreMountIfNeeded()
		return
	end

	local playerPos = root.Position
	local curDanger, timeLeft, threatName, mode = evaluatePoint(playerPos, now, playerPos)

	local pendingMark = hasOwnPendingMark()
	if pendingMark then
		ensureMountOn(now)
		ensureSprintOn()
	end

	if curDanger > 0 then
		ensureMountOn(now)
		ensureSprintOn()

		local isStandIn = (mode == "stand_yellow" or mode == "stand_white")
		local isUrgentSeal = (mode == "dodge_seal")
		local refreshInterval = (isStandIn or isUrgentSeal) and 0.06 or 0.12

		local needRecompute = (currentSafeGoal == nil)
			or (now - lastGoalTime > refreshInterval)
			or (evaluatePoint(currentSafeGoal, now, playerPos) > 0)

		if needRecompute then
			currentSafeGoal = findBestSafePoint(playerPos, now)
			lastGoalTime = now
		end

		if currentSafeGoal then
			if okPW and PathWalker and PathWalker.stop then
				PathWalker.stop()
			end
			hum:MoveTo(currentSafeGoal)
			wasDodging = true

			local distToGoal = flatDist(playerPos, currentSafeGoal)
			local escapeDir = flatUnit(currentSafeGoal - playerPos)

			local ridingNow = isCurrentlyRiding()
			local waitingForMount = CONFIG.useAutoMount and hasEquippedMount() and (now - lastMountAttempt) < 0.35
			local minDashDist = (isStandIn or isUrgentSeal) and CONFIG.dashMinDistStandIn or CONFIG.dashMinDistRed
			local shouldDash = (not ridingNow)
				and (not waitingForMount)
				and (isStandIn or isUrgentSeal or (timeLeft <= CONFIG.dashMaxTimeLeft) or (distToGoal >= 12))

			if CONFIG.useDash
				and shouldDash
				and okMC and MoveController and MoveController.dodge
				and (now - lastDashTime) >= CONFIG.dashCooldown
				and (distToGoal >= minDashDist)
			then
				local moveDir = flat(hum.MoveDirection)
				if moveDir.Magnitude > 0.2 and moveDir.Unit:Dot(escapeDir) > 0.65 then
					lastDashTime = now
					pcall(MoveController.dodge)
				end
			end

			statusText = tostring(threatName or "Mechanic")
			statusMode = mode
		else
			statusText = "NO SAFE SPOT"
			statusMode = "dodge_red"
		end
	else
		local mustHold = hasMandatoryStandIn() or (wasDodging and hasAnyActiveHazards())
		if mustHold then
			local isAutoOn = (okTC and TargetController and TargetController.auto == true)
			if isAutoOn or hasMandatoryStandIn() then
				if okPW and PathWalker and PathWalker.stop then
					PathWalker.stop()
				end
				hum:MoveTo(playerPos)
				statusText = "HOLDING"
				statusMode = "holding"
			else
				wasDodging = false
				currentSafeGoal = nil
				if not pendingMark then
					restoreSprintIfNeeded()
					restoreMountIfNeeded()
				end
				statusText = "SAFE"
				statusMode = "ready"
			end
		else
			if wasDodging then
				wasDodging = false
				currentSafeGoal = nil
			end
			if not pendingMark then
				restoreSprintIfNeeded()
				restoreMountIfNeeded()
			end
			statusText = pendingMark and "MARKED" or "READY"
			statusMode = pendingMark and "dodge_seal" or "ready"
		end
	end
end)

--------------------------------------------------------------------------------
-- Public API (wire straight into your own UI)
--------------------------------------------------------------------------------
local function destroy()
	if not isAlive then
		return
	end
	isAlive = false
	restoreSprintIfNeeded()
	restoreMountIfNeeded()
	for _, c in ipairs(conns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(conns)
	table.clear(activeCasts)
	table.clear(activePuddles)
	table.clear(activeLava)
	currentSafeGoal = nil
	wasDodging = false
end

_env.__BossDodgeCleanup = destroy

local BossDodge = {
	Config = CONFIG,
	SetEnabled = function(state)
		CONFIG.enabled = state == true
		if not CONFIG.enabled then
			currentSafeGoal = nil
			wasDodging = false
			restoreSprintIfNeeded()
			restoreMountIfNeeded()
		end
	end,
	IsEnabled = function()
		return CONFIG.enabled
	end,
	SetAutoMount = function(state)
		CONFIG.useAutoMount = state == true
		if not CONFIG.useAutoMount then
			restoreMountIfNeeded()
		end
	end,
	SetUseDash = function(state)
		CONFIG.useDash = state == true
	end,
	SetAutoSprint = function(state)
		CONFIG.useAutoSprint = state == true
		if not CONFIG.useAutoSprint then
			restoreSprintIfNeeded()
		end
	end,
	GetStatus = function()
		return statusMode, statusText
	end,
	Destroy = destroy,
}

_env.BossDodge = BossDodge
return BossDodge
end)()

-- ========================================================
-- Redesigned Modern Hub UI (Dark Slate + Cyan/Emerald)
-- ========================================================
local THEME = {
    Bg          = Color3.fromRGB(15, 17, 23),
    Surface     = Color3.fromRGB(22, 25, 34),
    SurfaceHi   = Color3.fromRGB(30, 35, 48),
    Border      = Color3.fromRGB(44, 50, 68),
    BorderHi    = Color3.fromRGB(68, 78, 106),
    TextPrimary = Color3.fromRGB(241, 245, 249),
    TextMuted   = Color3.fromRGB(148, 163, 184),
    Accent      = Color3.fromRGB(56, 189, 248),
    AccentDim   = Color3.fromRGB(24, 58, 82),
    Green       = Color3.fromRGB(52, 211, 153),
    Amber       = Color3.fromRGB(251, 191, 36),
    Red         = Color3.fromRGB(248, 113, 113),
    TrackOff    = Color3.fromRGB(45, 51, 66),
}

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "x2shift_PetHuntHub"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

if syn and syn.protect_gui then
    syn.protect_gui(screenGui)
    screenGui.Parent = game:GetService("CoreGui")
elseif gethui then
    screenGui.Parent = gethui()
else
    screenGui.Parent = playerGui
end

for _, oldName in ipairs({
    "x2shift_PetHuntHub",
    "x2shift_MineGui",
    "x2shift_BossTrackerGui",
    "x2shift_ButtonsGui",
    "x2shift_AutoDungeonGui",
    "x2shift_AutoHub",
}) do
    local old = screenGui.Parent:FindFirstChild(oldName)
    if old and old ~= screenGui then
        old:Destroy()
    end
end

local DEFAULT_GUI_W, DEFAULT_GUI_H = 310, 406
local MIN_GUI_W, MIN_GUI_H = 280, 360
local MAX_GUI_W, MAX_GUI_H = 560, 720
local COLLAPSED_H = 44

local function getViewportBounds()
    local cam = workspace.CurrentCamera
    if cam and cam.ViewportSize.X > 0 and cam.ViewportSize.Y > 0 then
        return cam.ViewportSize.X, cam.ViewportSize.Y
    end
    return 1920, 1080
end

local function clampGuiSize(w, h)
    local vpW, vpH = getViewportBounds()
    local maxW = math.max(MIN_GUI_W, math.min(MAX_GUI_W, math.floor(vpW - 32)))
    local maxH = math.max(MIN_GUI_H, math.min(MAX_GUI_H, math.floor(vpH - 48)))
    local cw = math.clamp(math.floor((tonumber(w) or DEFAULT_GUI_W) + 0.5), MIN_GUI_W, maxW)
    local ch = math.clamp(math.floor((tonumber(h) or DEFAULT_GUI_H) + 0.5), MIN_GUI_H, maxH)
    return cw, ch
end

local currentGuiW, currentGuiH = DEFAULT_GUI_W, DEFAULT_GUI_H
if type(config.GuiSize) == "table" then
    currentGuiW, currentGuiH = clampGuiSize(config.GuiSize.W, config.GuiSize.H)
end

local function getExpandedSize()
    return UDim2.new(0, currentGuiW, 0, currentGuiH)
end

local function getCollapsedSize()
    return UDim2.new(0, currentGuiW, 0, COLLAPSED_H)
end

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = config.GuiCollapsed and getCollapsedSize() or getExpandedSize()
mainFrame.BackgroundColor3 = THEME.Bg
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = false
mainFrame.Parent = screenGui

local defaultGuiPos = UDim2.new(0.75, 0, 0.22, 0)
if config.GuiPos and type(config.GuiPos) == "table" then
    defaultGuiPos = UDim2.new(
        config.GuiPos.XScale or 0.75,
        config.GuiPos.XOffset or 0,
        config.GuiPos.YScale or 0.22,
        config.GuiPos.YOffset or 0
    )
end
mainFrame.Position = defaultGuiPos

do
    local mainCorner = Instance.new("UICorner")
    mainCorner.CornerRadius = UDim.new(0, 14)
    mainCorner.Parent = mainFrame
end

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = THEME.Border
mainStroke.Thickness = 1.5
mainStroke.Parent = mainFrame

-- ========================================================
-- Header + Custom Smooth Dragging
-- ========================================================
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 44)
header.BackgroundColor3 = THEME.Surface
header.BorderSizePixel = 0
header.Parent = mainFrame

do
    local headerCorner = Instance.new("UICorner")
    headerCorner.CornerRadius = UDim.new(0, 14)
    headerCorner.Parent = header
end

local headerMask = Instance.new("Frame")
headerMask.Name = "HeaderMask"
headerMask.Size = UDim2.new(1, 0, 0, 14)
headerMask.Position = UDim2.new(0, 0, 1, -14)
headerMask.BackgroundColor3 = THEME.Surface
headerMask.BorderSizePixel = 0
headerMask.Visible = not config.GuiCollapsed
headerMask.Parent = header

local headerDivider = Instance.new("Frame")
headerDivider.Size = UDim2.new(1, 0, 0, 1)
headerDivider.Position = UDim2.new(0, 0, 1, -1)
headerDivider.BackgroundColor3 = THEME.Border
headerDivider.BorderSizePixel = 0
headerDivider.Visible = not config.GuiCollapsed
headerDivider.Parent = header

-- Accent dot
local brandDot = Instance.new("Frame")
brandDot.Size = UDim2.new(0, 8, 0, 8)
brandDot.Position = UDim2.new(0, 14, 0.5, -4)
brandDot.BackgroundColor3 = THEME.Accent
brandDot.BorderSizePixel = 0
brandDot.Parent = header
Instance.new("UICorner", brandDot).CornerRadius = UDim.new(1, 0)

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "TitleLabel"
titleLabel.Size = UDim2.new(1, -130, 1, 0)
titleLabel.Position = UDim2.new(0, 28, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "Zeno Yamasino hub"
titleLabel.Font = Enum.Font.GothamBlack
titleLabel.TextSize = 13
titleLabel.TextColor3 = THEME.TextPrimary
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

-- Active count badge
local activeBadge = Instance.new("TextLabel")
activeBadge.Name = "ActiveBadge"
activeBadge.Size = UDim2.new(0, 58, 0, 20)
activeBadge.Position = UDim2.new(1, -98, 0.5, -10)
activeBadge.BackgroundColor3 = THEME.AccentDim
activeBadge.BorderSizePixel = 0
activeBadge.Text = "0 ON"
activeBadge.Font = Enum.Font.GothamBold
activeBadge.TextSize = 10
activeBadge.TextColor3 = THEME.Accent
activeBadge.Parent = header
Instance.new("UICorner", activeBadge).CornerRadius = UDim.new(1, 0)

-- Collapse Button
local collapseBtn = Instance.new("TextButton")
collapseBtn.Name = "CollapseBtn"
collapseBtn.Size = UDim2.new(0, 26, 0, 26)
collapseBtn.Position = UDim2.new(1, -34, 0.5, -13)
collapseBtn.BackgroundColor3 = THEME.SurfaceHi
collapseBtn.BorderSizePixel = 0
collapseBtn.Text = config.GuiCollapsed and "+" or "−"
collapseBtn.Font = Enum.Font.GothamBold
collapseBtn.TextSize = 15
collapseBtn.TextColor3 = THEME.TextPrimary
collapseBtn.Parent = header
Instance.new("UICorner", collapseBtn).CornerRadius = UDim.new(0, 7)

-- Smooth Drag on Header
do
    local dragging = false
    local dragStart, startPos

    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = mainFrame.Position
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            mainFrame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            )
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            config.GuiPos = {
                XScale = mainFrame.Position.X.Scale,
                XOffset = mainFrame.Position.X.Offset,
                YScale = mainFrame.Position.Y.Scale,
                YOffset = mainFrame.Position.Y.Offset,
            }
            saveSettings()
        end
    end)
end

-- ========================================================
-- Body Container (Clipped when collapsed)
-- ========================================================
local bodyContainer = Instance.new("Frame")
bodyContainer.Name = "BodyContainer"
bodyContainer.Size = UDim2.new(1, 0, 1, -44)
bodyContainer.Position = UDim2.new(0, 0, 0, 44)
bodyContainer.BackgroundTransparency = 1
bodyContainer.Visible = not config.GuiCollapsed
bodyContainer.Parent = mainFrame

-- ========================================================
-- Segmented Tab Bar (Farm | Dungeon | Boss)
-- ========================================================
local tabBar = Instance.new("Frame")
tabBar.Name = "TabBar"
tabBar.Size = UDim2.new(1, -24, 0, 34)
tabBar.Position = UDim2.new(0, 12, 0, 10)
tabBar.BackgroundColor3 = THEME.Surface
tabBar.BorderSizePixel = 0
tabBar.Parent = bodyContainer
Instance.new("UICorner", tabBar).CornerRadius = UDim.new(0, 9)
do
    local tabBarStroke = Instance.new("UIStroke", tabBar)
    tabBarStroke.Color = THEME.Border
    tabBarStroke.Thickness = 1

    local tabLayout = Instance.new("UIListLayout")
    tabLayout.FillDirection = Enum.FillDirection.Horizontal
    tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    tabLayout.Padding = UDim.new(0, 4)
    tabLayout.Parent = tabBar

    local tabPadding = Instance.new("UIPadding", tabBar)
    tabPadding.PaddingLeft = UDim.new(0, 4)
    tabPadding.PaddingRight = UDim.new(0, 4)
end

local tabButtons = {}
local tabPages = {}

local pagesHolder = Instance.new("Frame")
pagesHolder.Name = "PagesHolder"
pagesHolder.Size = UDim2.new(1, -24, 1, -66)
pagesHolder.Position = UDim2.new(0, 12, 0, 54)
pagesHolder.BackgroundTransparency = 1
pagesHolder.Parent = bodyContainer

local function createTab(id, labelText, order, isScrollable)
    local btn = Instance.new("TextButton")
    btn.Name = "Tab_" .. id
    btn.Size = UDim2.new(1/3, -3, 0, 26)
    btn.BackgroundColor3 = THEME.Surface
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Text = labelText
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.TextColor3 = THEME.TextMuted
    btn.LayoutOrder = order
    btn.Parent = tabBar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

    local page
    if isScrollable then
        page = Instance.new("ScrollingFrame")
        page.BorderSizePixel = 0
        page.ScrollBarThickness = 4
        page.ScrollBarImageColor3 = THEME.BorderHi
        page.ScrollingDirection = Enum.ScrollingDirection.Y
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
        local pad = Instance.new("UIPadding", page)
        pad.PaddingTop = UDim.new(0, 1)
        pad.PaddingBottom = UDim.new(0, 4)
        pad.PaddingLeft = UDim.new(0, 1)
        pad.PaddingRight = UDim.new(0, 6)
    else
        page = Instance.new("Frame")
    end
    page.Name = "Page_" .. id
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.Visible = false
    page.Parent = pagesHolder

    tabButtons[id] = btn
    tabPages[id] = page
    return page
end

local farmPage = createTab("Farm", "Farm", 1, true)
local dungeonPage = createTab("Dungeon", "Dungeon", 2, true)
local bossPage = createTab("Boss", "Boss", 3, false)

local function setActiveTab(tabId, save)
    if not tabPages[tabId] then tabId = "Farm" end
    config.ActiveTab = tabId
    for id, page in pairs(tabPages) do
        local isSelected = (id == tabId)
        page.Visible = isSelected
        local btn = tabButtons[id]
        TweenService:Create(btn, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            BackgroundColor3 = isSelected and THEME.AccentDim or THEME.Surface,
            TextColor3 = isSelected and THEME.Accent or THEME.TextMuted,
        }):Play()
    end
    if save then
        saveSettings()
    end
end

for id, btn in pairs(tabButtons) do
    btn.MouseButton1Click:Connect(function()
        setActiveTab(id, true)
    end)
end

-- Footer hint
local footerHint = Instance.new("TextLabel")
footerHint.Size = UDim2.new(1, -56, 0, 14)
footerHint.Position = UDim2.new(0, 28, 1, -16)
footerHint.BackgroundTransparency = 1
footerHint.Text = "RightCtrl: ซ่อน/แสดงหน้าต่าง  •  x2shifthub"
footerHint.Font = Enum.Font.Gotham
footerHint.TextSize = 10
footerHint.TextColor3 = THEME.TextMuted
footerHint.TextXAlignment = Enum.TextXAlignment.Center
footerHint.TextTruncate = Enum.TextTruncate.AtEnd
footerHint.Parent = bodyContainer

-- Live Resize Dimension Pill
local dragSizePill = Instance.new("TextLabel")
dragSizePill.Name = "DragSizePill"
dragSizePill.Size = UDim2.new(0, 86, 0, 20)
dragSizePill.Position = UDim2.new(0.5, -43, 1, -40)
dragSizePill.BackgroundColor3 = THEME.AccentDim
dragSizePill.BorderSizePixel = 0
dragSizePill.Text = string.format("%d × %d", currentGuiW, currentGuiH)
dragSizePill.Font = Enum.Font.GothamBold
dragSizePill.TextSize = 10
dragSizePill.TextColor3 = THEME.Accent
dragSizePill.Visible = false
dragSizePill.ZIndex = 35
dragSizePill.Parent = mainFrame
Instance.new("UICorner", dragSizePill).CornerRadius = UDim.new(1, 0)
do
    local pillStroke = Instance.new("UIStroke", dragSizePill)
    pillStroke.Color = THEME.Accent
    pillStroke.Thickness = 1
end

-- ========================================================
-- Active Badge Updater
-- ========================================================
local function updateActiveBadge()
    local count = 0
    if config.AutoAttack then count += 1 end
    if config.AutoSprint then count += 1 end
    if config.AutoChest then count += 1 end
    if config.AutoReplay then count += 1 end
    if config.AutoRejoin then count += 1 end
    if config.BossDodg then count += 1 end
    if config.AutoRespawn then count += 1 end
    if config.AutoNextEndless then count += 1 end
    if config.AutoDungeon then count += 1 end

    activeBadge.Text = count .. " ON"
    if count > 0 then
        activeBadge.BackgroundColor3 = Color3.fromRGB(16, 56, 44)
        activeBadge.TextColor3 = THEME.Green
    else
        activeBadge.BackgroundColor3 = THEME.SurfaceHi
        activeBadge.TextColor3 = THEME.TextMuted
    end
end

-- ========================================================
-- Reusable Modern Switch Component
-- ========================================================
local function createSwitch(parent, name, titleText, descText, layoutOrder, onToggleCallback)
    local row = Instance.new("TextButton")
    row.Name = name
    row.Size = UDim2.new(1, 0, 0, 52)
    row.BackgroundColor3 = THEME.Surface
    row.BorderSizePixel = 0
    row.AutoButtonColor = false
    row.Text = ""
    row.LayoutOrder = layoutOrder
    row.Parent = parent

    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)
    local rowStroke = Instance.new("UIStroke", row)
    rowStroke.Color = THEME.Border
    rowStroke.Thickness = 1

    local label = Instance.new("TextLabel")
    label.Name = "Label"
    label.Size = UDim2.new(1, -68, 0, 20)
    label.Position = UDim2.new(0, 12, 0, 7)
    label.BackgroundTransparency = 1
    label.Text = titleText
    label.Font = Enum.Font.GothamBold
    label.TextSize = 12
    label.TextColor3 = THEME.TextPrimary
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local subLabel = Instance.new("TextLabel")
    subLabel.Name = "SubLabel"
    subLabel.Size = UDim2.new(1, -68, 0, 16)
    subLabel.Position = UDim2.new(0, 12, 0, 28)
    subLabel.BackgroundTransparency = 1
    subLabel.Text = descText
    subLabel.Font = Enum.Font.Gotham
    subLabel.TextSize = 10
    subLabel.TextColor3 = THEME.TextMuted
    subLabel.TextXAlignment = Enum.TextXAlignment.Left
    subLabel.Parent = row

    local track = Instance.new("Frame")
    track.Name = "Track"
    track.Size = UDim2.new(0, 42, 0, 22)
    track.Position = UDim2.new(1, -54, 0.5, -11)
    track.BackgroundColor3 = THEME.TrackOff
    track.BorderSizePixel = 0
    track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local thumb = Instance.new("Frame")
    thumb.Name = "Thumb"
    thumb.Size = UDim2.new(0, 16, 0, 16)
    thumb.Position = UDim2.new(0, 3, 0.5, -8)
    thumb.BackgroundColor3 = Color3.fromRGB(203, 213, 225)
    thumb.BorderSizePixel = 0
    thumb.Parent = track
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

    local isEnabled = false

    local function setVisual(state, animate)
        isEnabled = state
        local tTrack = state and THEME.Green or THEME.TrackOff
        local tThumb = state and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(203, 213, 225)
        local tPos = state and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8)
        local tStroke = state and Color3.fromRGB(36, 98, 76) or THEME.Border

        if animate then
            local ti = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
            TweenService:Create(track, ti, { BackgroundColor3 = tTrack }):Play()
            TweenService:Create(thumb, ti, { Position = tPos, BackgroundColor3 = tThumb }):Play()
            TweenService:Create(rowStroke, ti, { Color = tStroke }):Play()
        else
            track.BackgroundColor3 = tTrack
            thumb.BackgroundColor3 = tThumb
            thumb.Position = tPos
            rowStroke.Color = tStroke
        end
    end

    row.MouseButton1Click:Connect(function()
        local newState = not isEnabled
        setVisual(newState, true)
        if onToggleCallback then
            onToggleCallback(newState)
        end
        updateActiveBadge()
    end)

    return {
        SetState = function(state, animate)
            if isEnabled ~= state then
                setVisual(state, animate)
                updateActiveBadge()
            end
        end,
        GetState = function()
            return isEnabled
        end,
    }
end

-- ========================================================
-- TAB 1: FARM PAGE
-- ========================================================
do
    local farmList = Instance.new("UIListLayout", farmPage)
    farmList.Padding = UDim.new(0, 8)
    farmList.SortOrder = Enum.SortOrder.LayoutOrder
end

local attackSwitch = createSwitch(farmPage, "AutoAttackSwitch", "Auto Attack", "ซิงค์ปุ่มโจมตีอัตโนมัติ  •  คีย์ลัด [R]", 1, function(state)
    config.AutoAttack = state
    saveSettings()
    setGameAutoState(state)
end)

local sprintSwitch = createSwitch(farmPage, "AutoSprintSwitch", "Auto Sprint", "เปิดวิ่งอัตโนมัติ  •  คีย์ลัด [Shift]", 2, function(state)
    config.AutoSprint = state
    saveSettings()
    setGameSprintState(state)
end)

local chestSwitch = createSwitch(farmPage, "AutoChestSwitch", "Auto Chest Party", "เดินเก็บกล่องปาร์ตี้ & กล่องบอสดัน [E]", 3, function(state)
    config.AutoChest = state
    saveSettings()
end)

local replaySwitch = createSwitch(farmPage, "AutoReplaySwitch", "Auto Replay", "กดเล่นซ้ำทันทีเมื่อจบดันหรือเวิลด์บอส", 4, function(state)
    config.AutoReplay = state
    saveSettings()
    if state then
        triggerReplayButton()
    end
end)

local rejoinSwitch = createSwitch(farmPage, "AutoRejoinSwitch", "Auto Rejoin", "เข้าเซิร์ฟเวอร์ใหม่อัตโนมัติเมื่อเน็ตหลุด/ถูกเตะ", 5, function(state)
    config.AutoRejoin = state
    saveSettings()
end)

local bossDodgSwitch = createSwitch(farmPage, "BossDodgSwitch", "BossDodg", "หลบสกิลบอสอัตโนมัติ (Tower / Safe / Seal / AoE)", 6, function(state)
    config.BossDodg = state
    saveSettings()
    BossDodge.SetEnabled(state)
end)

local respawnSwitch = createSwitch(farmPage, "AutoRespawnSwitch", "Auto Respawn", "กดปุ่ม RESPAWN อัตโนมัติเมื่อล้ม (Knocked Out)", 7, function(state)
    config.AutoRespawn = state
    saveSettings()
    if state then
        triggerRespawnButton()
    end
end)

local autoNextEndlessSwitch = createSwitch(farmPage, "AutoNextEndlessSwitch", "autonext endless", "เดินเข้าวาป Endless Tower อัตโนมัติทุกๆ 10 ชั้น", 8, function(state)
    config.AutoNextEndless = state
    saveSettings()
    if not state then
        AutoNextEndless.Reset()
    end
end)

-- ========================================================
-- TAB 2: DUNGEON PAGE
-- ========================================================
do
    local dungeonList = Instance.new("UIListLayout", dungeonPage)
    dungeonList.Padding = UDim.new(0, 8)
    dungeonList.SortOrder = Enum.SortOrder.LayoutOrder
end

-- Live Dungeon Status Pill
local dgStatusCard = Instance.new("Frame")
dgStatusCard.Name = "DgStatusCard"
dgStatusCard.Size = UDim2.new(1, 0, 0, 34)
dgStatusCard.BackgroundColor3 = THEME.Surface
dgStatusCard.BorderSizePixel = 0
dgStatusCard.LayoutOrder = 1
dgStatusCard.Parent = dungeonPage
Instance.new("UICorner", dgStatusCard).CornerRadius = UDim.new(0, 10)
do
    local dgStroke = Instance.new("UIStroke", dgStatusCard)
    dgStroke.Color = THEME.Border
    dgStroke.Thickness = 1
end

local dgDot = Instance.new("Frame", dgStatusCard)
dgDot.Size = UDim2.new(0, 8, 0, 8)
dgDot.Position = UDim2.new(0, 12, 0.5, -4)
dgDot.BackgroundColor3 = THEME.Accent
dgDot.BorderSizePixel = 0
Instance.new("UICorner", dgDot).CornerRadius = UDim.new(1, 0)

local dgStatusLabel = Instance.new("TextLabel", dgStatusCard)
dgStatusLabel.Size = UDim2.new(1, -34, 1, 0)
dgStatusLabel.Position = UDim2.new(0, 28, 0, 0)
dgStatusLabel.BackgroundTransparency = 1
dgStatusLabel.Text = "สถานะปัจจุบัน: อยู่ด้านนอก (Lobby)"
dgStatusLabel.Font = Enum.Font.GothamBold
dgStatusLabel.TextSize = 11
dgStatusLabel.TextColor3 = THEME.TextPrimary
dgStatusLabel.TextXAlignment = Enum.TextXAlignment.Left

local autoDungeonSwitch = createSwitch(dungeonPage, "AutoDungeonSwitch", "Auto Enter Dungeon", "เข้าดันเจี้ยนที่เลือกอัตโนมัติ + กด Join", 2, function(state)
    config.AutoDungeon = state
    saveSettings()
end)

-- 3 Dungeon Selection Switches
local function createMiniSwitch(parent, name, titleText, layoutOrder, onToggleCallback)
    local row = Instance.new("TextButton")
    row.Name = name
    row.Size = UDim2.new(1, 0, 0, 28)
    row.BackgroundColor3 = THEME.Bg
    row.BorderSizePixel = 0
    row.AutoButtonColor = false
    row.Text = ""
    row.LayoutOrder = layoutOrder
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(1, -56, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = titleText
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 11
    lbl.TextColor3 = THEME.TextPrimary
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local track = Instance.new("Frame", row)
    track.Size = UDim2.new(0, 34, 0, 18)
    track.Position = UDim2.new(1, -44, 0.5, -9)
    track.BackgroundColor3 = THEME.TrackOff
    track.BorderSizePixel = 0
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local thumb = Instance.new("Frame", track)
    thumb.Size = UDim2.new(0, 12, 0, 12)
    thumb.Position = UDim2.new(0, 3, 0.5, -6)
    thumb.BackgroundColor3 = Color3.fromRGB(203, 213, 225)
    thumb.BorderSizePixel = 0
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

    local isEnabled = false
    local function setVisual(state, animate)
        isEnabled = state
        local tTrack = state and THEME.Green or THEME.TrackOff
        local tThumb = state and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(203, 213, 225)
        local tPos = state and UDim2.new(1, -15, 0.5, -6) or UDim2.new(0, 3, 0.5, -6)
        if animate then
            local ti = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
            TweenService:Create(track, ti, { BackgroundColor3 = tTrack }):Play()
            TweenService:Create(thumb, ti, { Position = tPos, BackgroundColor3 = tThumb }):Play()
        else
            track.BackgroundColor3 = tTrack
            thumb.BackgroundColor3 = tThumb
            thumb.Position = tPos
        end
    end

    row.MouseButton1Click:Connect(function()
        local newState = not isEnabled
        setVisual(newState, true)
        if onToggleCallback then onToggleCallback(newState) end
    end)

    return {
        SetState = function(state, animate)
            setVisual(state, animate)
        end,
    }
end

local dgFilterCard = Instance.new("Frame")
dgFilterCard.Name = "DgFilterCard"
dgFilterCard.Size = UDim2.new(1, 0, 0, 106)
dgFilterCard.BackgroundColor3 = THEME.Surface
dgFilterCard.BorderSizePixel = 0
dgFilterCard.LayoutOrder = 3
dgFilterCard.Parent = dungeonPage
Instance.new("UICorner", dgFilterCard).CornerRadius = UDim.new(0, 10)
do
    local dgFilterStroke = Instance.new("UIStroke", dgFilterCard)
    dgFilterStroke.Color = THEME.Border
    dgFilterStroke.Thickness = 1

    local dgFilterPad = Instance.new("UIPadding", dgFilterCard)
    dgFilterPad.PaddingTop = UDim.new(0, 7)
    dgFilterPad.PaddingBottom = UDim.new(0, 7)
    dgFilterPad.PaddingLeft = UDim.new(0, 8)
    dgFilterPad.PaddingRight = UDim.new(0, 8)

    local dgFilterLayout = Instance.new("UIListLayout", dgFilterCard)
    dgFilterLayout.Padding = UDim.new(0, 4)
    dgFilterLayout.SortOrder = Enum.SortOrder.LayoutOrder
end

local cryptSwitch = createMiniSwitch(dgFilterCard, "DungeonCryptSwitch", "Grim Antler's Crypt", 1, function(state)
    config.DungeonCrypt = state
    saveSettings()
end)

local goldSwitch = createMiniSwitch(dgFilterCard, "DungeonGoldSwitch", "Golden Vault", 2, function(state)
    config.DungeonGold = state
    saveSettings()
end)

local endlessSwitch = createMiniSwitch(dgFilterCard, "DungeonEndlessSwitch", "Endless Tower", 3, function(state)
    config.DungeonEndless = state
    saveSettings()
end)

-- Segmented Difficulty Selector Card
local diffCard = Instance.new("Frame")
diffCard.Name = "DiffCard"
diffCard.Size = UDim2.new(1, 0, 0, 62)
diffCard.BackgroundColor3 = THEME.Surface
diffCard.BorderSizePixel = 0
diffCard.LayoutOrder = 4
diffCard.Parent = dungeonPage
Instance.new("UICorner", diffCard).CornerRadius = UDim.new(0, 10)
do
    local diffCardStroke = Instance.new("UIStroke", diffCard)
    diffCardStroke.Color = THEME.Border
    diffCardStroke.Thickness = 1
end

local diffHeader = Instance.new("TextLabel", diffCard)
diffHeader.Size = UDim2.new(1, -24, 0, 18)
diffHeader.Position = UDim2.new(0, 12, 0, 8)
diffHeader.BackgroundTransparency = 1
diffHeader.Text = "ระดับความยากที่ต้องการ"
diffHeader.Font = Enum.Font.GothamBold
diffHeader.TextSize = 11
diffHeader.TextColor3 = THEME.TextMuted
diffHeader.TextXAlignment = Enum.TextXAlignment.Left

local diffSegmentHolder = Instance.new("Frame", diffCard)
diffSegmentHolder.Size = UDim2.new(1, -24, 0, 28)
diffSegmentHolder.Position = UDim2.new(0, 12, 0, 30)
diffSegmentHolder.BackgroundColor3 = THEME.Bg
diffSegmentHolder.BorderSizePixel = 0
Instance.new("UICorner", diffSegmentHolder).CornerRadius = UDim.new(0, 8)

do
    local diffSegLayout = Instance.new("UIListLayout", diffSegmentHolder)
    diffSegLayout.FillDirection = Enum.FillDirection.Horizontal
    diffSegLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    diffSegLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    diffSegLayout.Padding = UDim.new(0, 4)
end

local diffButtons = {}
local diffOptions = {
    { id = "highest", label = "สูงสุดที่ไหว" },
    { id = "normal",  label = "Normal" },
    { id = "hard",    label = "Hard" },
}

local function updateDiffVisual()
    for _, opt in ipairs(diffOptions) do
        local b = diffButtons[opt.id]
        local active = (config.PreferredDiff == opt.id)
        b.BackgroundColor3 = active and THEME.AccentDim or Color3.fromRGB(20, 23, 31)
        b.TextColor3 = active and THEME.Amber or THEME.TextMuted
    end
end

for idx, opt in ipairs(diffOptions) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1/3, -4, 0, 22)
    b.BackgroundColor3 = Color3.fromRGB(20, 23, 31)
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Text = opt.label
    b.Font = Enum.Font.GothamBold
    b.TextSize = 10
    b.TextColor3 = THEME.TextMuted
    b.LayoutOrder = idx
    b.Parent = diffSegmentHolder
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)

    diffButtons[opt.id] = b
    b.MouseButton1Click:Connect(function()
        config.PreferredDiff = opt.id
        updateDiffVisual()
        saveSettings()
    end)
end
updateDiffVisual()

-- ========================================================
-- TAB 3: BOSS PAGE (MULTI-BOSS WATCHLIST) + ALL TIMERS SIDE PANEL
-- ========================================================
local function isBossSelected(bossName)
    for _, name in ipairs(config.SelectedBosses) do
        if name == bossName then
            return true
        end
    end
    return false
end

local function syncPrimaryBossField()
    config.SelectedBoss = config.SelectedBosses[1] or "Birdbath Owl"
end

local function toggleBossSelection(bossName)
    for idx, name in ipairs(config.SelectedBosses) do
        if name == bossName then
            table.remove(config.SelectedBosses, idx)
            syncPrimaryBossField()
            saveSettings()
            return false
        end
    end
    table.insert(config.SelectedBosses, bossName)
    syncPrimaryBossField()
    saveSettings()
    return true
end

local function removeBossSelection(bossName)
    for idx, name in ipairs(config.SelectedBosses) do
        if name == bossName then
            table.remove(config.SelectedBosses, idx)
            syncPrimaryBossField()
            saveSettings()
            return true
        end
    end
    return false
end

-- Boss Dropdown Button (Multi-select)
local dropdownBtn = Instance.new("TextButton")
dropdownBtn.Name = "DropdownButton"
dropdownBtn.Size = UDim2.new(1, 0, 0, 34)
dropdownBtn.Position = UDim2.new(0, 0, 0, 0)
dropdownBtn.BackgroundColor3 = THEME.Surface
dropdownBtn.BorderSizePixel = 0
dropdownBtn.Text = ""
dropdownBtn.AutoButtonColor = false
dropdownBtn.ZIndex = 5
dropdownBtn.Parent = bossPage
Instance.new("UICorner", dropdownBtn).CornerRadius = UDim.new(0, 10)
do
    local ddStroke = Instance.new("UIStroke", dropdownBtn)
    ddStroke.Color = THEME.BorderHi
    ddStroke.Thickness = 1
end

local selectedLabel = Instance.new("TextLabel", dropdownBtn)
selectedLabel.Size = UDim2.new(1, -38, 1, 0)
selectedLabel.Position = UDim2.new(0, 12, 0, 0)
selectedLabel.BackgroundTransparency = 1
selectedLabel.Text = "เลือกบอสติดตาม..."
selectedLabel.Font = Enum.Font.GothamBold
selectedLabel.TextSize = 11
selectedLabel.TextColor3 = THEME.TextPrimary
selectedLabel.TextXAlignment = Enum.TextXAlignment.Left
selectedLabel.TextTruncate = Enum.TextTruncate.AtEnd
selectedLabel.ZIndex = 6

local arrowIcon = Instance.new("TextLabel", dropdownBtn)
arrowIcon.Size = UDim2.new(0, 22, 1, 0)
arrowIcon.Position = UDim2.new(1, -28, 0, 0)
arrowIcon.BackgroundTransparency = 1
arrowIcon.Text = "▼"
arrowIcon.Font = Enum.Font.GothamBold
arrowIcon.TextSize = 10
arrowIcon.TextColor3 = THEME.Accent
arrowIcon.ZIndex = 6

-- Multi-Boss Watchlist Container (Scrollable, Stretches with Window Height)
local statusCard = Instance.new("Frame", bossPage)
statusCard.Name = "StatusListContainer"
statusCard.Size = UDim2.new(1, 0, 1, -126)
statusCard.Position = UDim2.new(0, 0, 0, 40)
statusCard.BackgroundColor3 = THEME.Surface
statusCard.BorderSizePixel = 0
Instance.new("UICorner", statusCard).CornerRadius = UDim.new(0, 10)
do
    local scStroke = Instance.new("UIStroke", statusCard)
    scStroke.Color = THEME.Border
    scStroke.Thickness = 1
end

local watchHeader = Instance.new("Frame", statusCard)
watchHeader.Name = "WatchHeader"
watchHeader.Size = UDim2.new(1, 0, 0, 25)
watchHeader.BackgroundTransparency = 1

local watchCountLabel = Instance.new("TextLabel", watchHeader)
watchCountLabel.Size = UDim2.new(1, -104, 1, 0)
watchCountLabel.Position = UDim2.new(0, 10, 0, 0)
watchCountLabel.BackgroundTransparency = 1
watchCountLabel.Text = "กำลังติดตาม: 0 ตัว"
watchCountLabel.Font = Enum.Font.GothamBold
watchCountLabel.TextSize = 10
watchCountLabel.TextColor3 = THEME.TextMuted
watchCountLabel.TextXAlignment = Enum.TextXAlignment.Left

local selectAllBossBtn = Instance.new("TextButton", watchHeader)
selectAllBossBtn.Name = "SelectAllBossBtn"
selectAllBossBtn.Size = UDim2.new(0, 48, 0, 18)
selectAllBossBtn.Position = UDim2.new(1, -94, 0.5, -9)
selectAllBossBtn.BackgroundColor3 = THEME.AccentDim
selectAllBossBtn.BorderSizePixel = 0
selectAllBossBtn.Text = "ทั้งหมด"
selectAllBossBtn.Font = Enum.Font.GothamBold
selectAllBossBtn.TextSize = 10
selectAllBossBtn.TextColor3 = THEME.Accent
Instance.new("UICorner", selectAllBossBtn).CornerRadius = UDim.new(0, 5)

local clearBossBtn = Instance.new("TextButton", watchHeader)
clearBossBtn.Name = "ClearBossBtn"
clearBossBtn.Size = UDim2.new(0, 36, 0, 18)
clearBossBtn.Position = UDim2.new(1, -42, 0.5, -9)
clearBossBtn.BackgroundColor3 = THEME.SurfaceHi
clearBossBtn.BorderSizePixel = 0
clearBossBtn.Text = "ล้าง"
clearBossBtn.Font = Enum.Font.GothamBold
clearBossBtn.TextSize = 10
clearBossBtn.TextColor3 = THEME.Red
Instance.new("UICorner", clearBossBtn).CornerRadius = UDim.new(0, 5)

local watchDivider = Instance.new("Frame", statusCard)
watchDivider.Size = UDim2.new(1, -12, 0, 1)
watchDivider.Position = UDim2.new(0, 6, 0, 25)
watchDivider.BackgroundColor3 = THEME.Border
watchDivider.BorderSizePixel = 0

local watchedScroll = Instance.new("ScrollingFrame", statusCard)
watchedScroll.Name = "WatchedBossScroll"
watchedScroll.Size = UDim2.new(1, -8, 1, -30)
watchedScroll.Position = UDim2.new(0, 4, 0, 28)
watchedScroll.BackgroundTransparency = 1
watchedScroll.BorderSizePixel = 0
watchedScroll.ScrollBarThickness = 4
watchedScroll.ScrollBarImageColor3 = THEME.BorderHi
watchedScroll.CanvasSize = UDim2.new(0, 0, 0, 0)

do
    local watchedLayout = Instance.new("UIListLayout", watchedScroll)
    watchedLayout.Padding = UDim.new(0, 5)
    watchedLayout.SortOrder = Enum.SortOrder.LayoutOrder
    watchedLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        watchedScroll.CanvasSize = UDim2.new(0, 0, 0, watchedLayout.AbsoluteContentSize.Y + 4)
    end)
end

local emptyWatchLabel = Instance.new("TextLabel", statusCard)
emptyWatchLabel.Name = "EmptyWatchLabel"
emptyWatchLabel.Size = UDim2.new(1, -20, 1, -30)
emptyWatchLabel.Position = UDim2.new(0, 10, 0, 28)
emptyWatchLabel.BackgroundTransparency = 1
emptyWatchLabel.Text = "ยังไม่ได้เลือกบอส\nกดเลือกจากด้านบนหรือแผงซ้ายได้หลายตัว"
emptyWatchLabel.Font = Enum.Font.Gotham
emptyWatchLabel.TextSize = 11
emptyWatchLabel.TextColor3 = THEME.TextMuted
emptyWatchLabel.TextWrapped = true
emptyWatchLabel.Visible = false

-- Action Button Row 1: All Boss Timers (Anchored to Bottom)
local timerToggleBtn = Instance.new("TextButton", bossPage)
timerToggleBtn.Size = UDim2.new(1, 0, 0, 34)
timerToggleBtn.Position = UDim2.new(0, 0, 1, -80)
timerToggleBtn.BackgroundColor3 = THEME.SurfaceHi
timerToggleBtn.BorderSizePixel = 0
timerToggleBtn.Text = "ดูเวลาเกิดบอสทุกตัว"
timerToggleBtn.Font = Enum.Font.GothamBold
timerToggleBtn.TextSize = 11
timerToggleBtn.TextColor3 = THEME.TextPrimary
Instance.new("UICorner", timerToggleBtn).CornerRadius = UDim.new(0, 9)
do
    local ttStroke = Instance.new("UIStroke", timerToggleBtn)
    ttStroke.Color = THEME.BorderHi
    ttStroke.Thickness = 1
end

-- Action Row 2: Server Hop Button (Anchored to Bottom)
local hopBtn = Instance.new("TextButton", bossPage)
hopBtn.Name = "ServerHopButton"
hopBtn.Size = UDim2.new(1, 0, 0, 34)
hopBtn.Position = UDim2.new(0, 0, 1, -40)
hopBtn.BackgroundColor3 = Color3.fromRGB(36, 54, 96)
hopBtn.BorderSizePixel = 0
hopBtn.Text = "Server Hop (ย้ายเซิร์ฟเวอร์)"
hopBtn.Font = Enum.Font.GothamBold
hopBtn.TextSize = 11
hopBtn.TextColor3 = Color3.fromRGB(226, 238, 255)
Instance.new("UICorner", hopBtn).CornerRadius = UDim.new(0, 9)
do
    local hopStroke = Instance.new("UIStroke", hopBtn)
    hopStroke.Color = Color3.fromRGB(64, 96, 168)
    hopStroke.Thickness = 1
end

local isHopping = false
local function serverHop()
    if isHopping then return end
    isHopping = true
    hopBtn.Text = "กำลังค้นหาเซิร์ฟเวอร์..."
    hopBtn.BackgroundColor3 = THEME.SurfaceHi

    task.spawn(function()
        local placeId = game.PlaceId
        local currentJobId = game.JobId
        local servers = {}

        local ok, res = pcall(function()
            local url = string.format(
                "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100",
                placeId
            )
            return HttpService:JSONDecode(game:HttpGet(url))
        end)

        if ok and type(res) == "table" and type(res.data) == "table" then
            for _, srv in ipairs(res.data) do
                if type(srv) == "table"
                    and srv.id
                    and srv.id ~= currentJobId
                    and tonumber(srv.playing)
                    and tonumber(srv.maxPlayers)
                    and srv.playing < srv.maxPlayers
                then
                    table.insert(servers, srv.id)
                end
            end
        end

        if #servers > 0 then
            local targetId = servers[math.random(1, #servers)]
            hopBtn.Text = "กำลังย้ายเซิร์ฟเวอร์..."
            local tpOk = pcall(function()
                TeleportService:TeleportToPlaceInstance(placeId, targetId, player)
            end)
            if not tpOk then
                pcall(function()
                    TeleportService:Teleport(placeId, player)
                end)
            end
        else
            hopBtn.Text = "ย้ายเซิร์ฟเวอร์ (Auto)..."
            pcall(function()
                TeleportService:Teleport(placeId, player)
            end)
        end

        task.wait(5)
        isHopping = false
        hopBtn.Text = "Server Hop (ย้ายเซิร์ฟเวอร์)"
        hopBtn.BackgroundColor3 = Color3.fromRGB(36, 54, 96)
    end)
end

hopBtn.MouseButton1Click:Connect(serverHop)

-- Dropdown List Overlay
local dropdownListFrame = Instance.new("Frame", bossPage)
dropdownListFrame.Name = "DropdownList"
dropdownListFrame.Size = UDim2.new(1, 0, 1, -44)
dropdownListFrame.Position = UDim2.new(0, 0, 0, 38)
dropdownListFrame.BackgroundColor3 = THEME.Bg
dropdownListFrame.BorderSizePixel = 0
dropdownListFrame.Visible = false
dropdownListFrame.ZIndex = 20
Instance.new("UICorner", dropdownListFrame).CornerRadius = UDim.new(0, 10)
local ddlSizeLimit = Instance.new("UISizeConstraint", dropdownListFrame)
ddlSizeLimit.MaxSize = Vector2.new(9999, 280)
do
    local ddlStroke = Instance.new("UIStroke", dropdownListFrame)
    ddlStroke.Color = THEME.BorderHi
    ddlStroke.Thickness = 1.5
end

local scrollList = Instance.new("ScrollingFrame", dropdownListFrame)
scrollList.Size = UDim2.new(1, -8, 1, -10)
scrollList.Position = UDim2.new(0, 4, 0, 5)
scrollList.BackgroundTransparency = 1
scrollList.ScrollBarThickness = 4
scrollList.ScrollBarImageColor3 = THEME.BorderHi
scrollList.CanvasSize = UDim2.new(0, 0, 0, 0)
scrollList.ZIndex = 21

do
    local listLayout = Instance.new("UIListLayout", scrollList)
    listLayout.Padding = UDim.new(0, 4)
    listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        scrollList.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 6)
    end)
end

-- ========================================================
-- All Boss Timers Side Panel
-- ========================================================
local timerPanel = Instance.new("Frame", mainFrame)
timerPanel.Name = "AllBossTimerPanel"
timerPanel.Size = UDim2.new(0, 276, 1, 0)
timerPanel.Position = UDim2.new(0, -284, 0, 0)
timerPanel.BackgroundColor3 = THEME.Bg
timerPanel.BorderSizePixel = 0
timerPanel.Visible = false
timerPanel.ZIndex = 10
Instance.new("UICorner", timerPanel).CornerRadius = UDim.new(0, 14)
do
    local tpPanelStroke = Instance.new("UIStroke", timerPanel)
    tpPanelStroke.Color = THEME.Border
    tpPanelStroke.Thickness = 1.5
end

local tpHeader = Instance.new("Frame", timerPanel)
tpHeader.Size = UDim2.new(1, 0, 0, 44)
tpHeader.BackgroundColor3 = THEME.Surface
tpHeader.BorderSizePixel = 0
tpHeader.ZIndex = 11
Instance.new("UICorner", tpHeader).CornerRadius = UDim.new(0, 14)

local tpHeaderMask = Instance.new("Frame", tpHeader)
tpHeaderMask.Size = UDim2.new(1, 0, 0, 14)
tpHeaderMask.Position = UDim2.new(0, 0, 1, -14)
tpHeaderMask.BackgroundColor3 = THEME.Surface
tpHeaderMask.BorderSizePixel = 0
tpHeaderMask.ZIndex = 11

local tpTitle = Instance.new("TextLabel", tpHeader)
tpTitle.Size = UDim2.new(1, -24, 1, 0)
tpTitle.Position = UDim2.new(0, 14, 0, 0)
tpTitle.BackgroundTransparency = 1
tpTitle.Text = "BOSS TIMERS (คลิกเพิ่ม/ลบ)"
tpTitle.Font = Enum.Font.GothamBlack
tpTitle.TextSize = 12
tpTitle.TextColor3 = THEME.TextPrimary
tpTitle.TextXAlignment = Enum.TextXAlignment.Left
tpTitle.ZIndex = 12

local tpScroll = Instance.new("ScrollingFrame", timerPanel)
tpScroll.Size = UDim2.new(1, -12, 1, -54)
tpScroll.Position = UDim2.new(0, 6, 0, 48)
tpScroll.BackgroundTransparency = 1
tpScroll.ScrollBarThickness = 4
tpScroll.ScrollBarImageColor3 = THEME.BorderHi
tpScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
tpScroll.ZIndex = 11

do
    local tpLayout = Instance.new("UIListLayout", tpScroll)
    tpLayout.Padding = UDim.new(0, 4)
    tpLayout.SortOrder = Enum.SortOrder.LayoutOrder
    tpLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        tpScroll.CanvasSize = UDim2.new(0, 0, 0, tpLayout.AbsoluteContentSize.Y + 6)
    end)
end

local timerRowRefs = {}
local dropdownItemRefs = {}
local watchedCardRefs = {}

local function updateDropdownHeaderText()
    local count = #config.SelectedBosses
    watchCountLabel.Text = string.format("กำลังติดตาม: %d ตัว", count)
    if count == 0 then
        selectedLabel.Text = "คลิกเพื่อเลือกบอสติดตาม (0 ตัว)"
    elseif count == 1 then
        selectedLabel.Text = getBossDisplayName(config.SelectedBosses[1])
    else
        selectedLabel.Text = string.format("ติดตามบอสอยู่ %d ตัว (คลิกเพิ่ม/ลบ)", count)
    end
end

local function updateDropdownItemsVisual()
    for bossName, refs in pairs(dropdownItemRefs) do
        local selected = isBossSelected(bossName)
        refs.btn.BackgroundColor3 = selected and THEME.AccentDim or THEME.Surface
        refs.checkBox.BackgroundColor3 = selected and THEME.Green or THEME.TrackOff
        refs.checkMark.Text = selected and "✓" or ""
        refs.nameLabel.TextColor3 = selected and THEME.Accent or THEME.TextPrimary
        if dropdownListFrame.Visible then
            local _, statusShort, statusCol = getBossStatusInfo(bossName)
            refs.timeBadge.Text = statusShort
            refs.timeBadge.TextColor3 = statusCol
        end
    end
end

local function updateTimerPanelUI()
    if not timerPanel.Visible then return end
    for bossName, refs in pairs(timerRowRefs) do
        local _, label, color = getBossStatusInfo(bossName)
        local selected = isBossSelected(bossName)
        refs.dot.BackgroundColor3 = color
        refs.timeLabel.Text = label
        refs.timeLabel.TextColor3 = color
        refs.row.BackgroundColor3 = selected and THEME.AccentDim or THEME.Surface
        refs.nameLabel.TextColor3 = selected and THEME.Accent or THEME.TextPrimary
        refs.rowStroke.Transparency = selected and 0 or 1
    end
end

local rebuildWatchedBossCards

local function updateSingleWatchedCard(bossName, refs)
    local bossModel = getBossModel(bossName)
    local info = knownBossMap[bossName]
    local field = (info and info.field) or "ไม่ระบุ"
    local rem = getBossRespawnRemaining(bossName)

    if bossModel then
        local hum = bossModel:FindFirstChildOfClass("Humanoid")
        local alive = hum and hum.Health > 0

        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local distText = ""
        if root then
            local bossPos = (bossModel.PrimaryPart and bossModel.PrimaryPart.Position) or bossModel:GetAttribute("Home")
            if typeof(bossPos) ~= "Vector3" then
                bossPos = bossModel:GetPivot().Position
            end
            local dist = math.floor((bossPos - root.Position).Magnitude)
            distText = string.format(" (%d ม.)", dist)
        end

        if alive then
            refs.dot.BackgroundColor3 = THEME.Green
            refs.statusLbl.Text = "เกิดแล้ว!" .. distText
            refs.statusLbl.TextColor3 = THEME.Green
            refs.cardStroke.Color = Color3.fromRGB(36, 98, 76)
        elseif rem then
            refs.dot.BackgroundColor3 = THEME.Amber
            refs.statusLbl.Text = string.format("รอเกิด (%s)", formatCountdown(rem))
            refs.statusLbl.TextColor3 = THEME.Amber
            refs.cardStroke.Color = THEME.Border
        else
            refs.dot.BackgroundColor3 = THEME.Amber
            refs.statusLbl.Text = "ตายแล้ว" .. distText
            refs.statusLbl.TextColor3 = THEME.Amber
            refs.cardStroke.Color = THEME.Border
        end
    else
        if rem then
            refs.dot.BackgroundColor3 = THEME.Amber
            refs.statusLbl.Text = string.format("รอเกิด (%s)", formatCountdown(rem))
            refs.statusLbl.TextColor3 = THEME.Amber
            refs.cardStroke.Color = THEME.Border
        else
            refs.dot.BackgroundColor3 = THEME.Red
            refs.statusLbl.Text = "ยังไม่เกิด"
            refs.statusLbl.TextColor3 = THEME.Red
            refs.cardStroke.Color = THEME.Border
        end
    end

    refs.fieldLbl.Text = field
end

local function updateBossStatusUI()
    updateDropdownHeaderText()

    for _, bossName in ipairs(config.SelectedBosses) do
        local refs = watchedCardRefs[bossName]
        if refs then
            updateSingleWatchedCard(bossName, refs)
        end
    end

    if dropdownListFrame.Visible then
        updateDropdownItemsVisual()
    end

    updateTimerPanelUI()
end

rebuildWatchedBossCards = function()
    for _, ch in ipairs(watchedScroll:GetChildren()) do
        if ch:IsA("Frame") then
            ch:Destroy()
        end
    end
    watchedCardRefs = {}

    local count = #config.SelectedBosses
    emptyWatchLabel.Visible = (count == 0)

    for order, bossName in ipairs(config.SelectedBosses) do
        local card = Instance.new("Frame")
        card.Name = "WatchCard_" .. bossName
        card.Size = UDim2.new(1, -6, 0, 44)
        card.BackgroundColor3 = THEME.Bg
        card.BorderSizePixel = 0
        card.LayoutOrder = order
        card.Parent = watchedScroll
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
        local cardStroke = Instance.new("UIStroke", card)
        cardStroke.Color = THEME.Border
        cardStroke.Thickness = 1

        local dot = Instance.new("Frame", card)
        dot.Size = UDim2.new(0, 7, 0, 7)
        dot.Position = UDim2.new(0, 9, 0, 10)
        dot.BackgroundColor3 = THEME.Red
        dot.BorderSizePixel = 0
        Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

        local nameLbl = Instance.new("TextLabel", card)
        nameLbl.Size = UDim2.new(1, -48, 0, 16)
        nameLbl.Position = UDim2.new(0, 22, 0, 5)
        nameLbl.BackgroundTransparency = 1
        nameLbl.Text = getBossDisplayName(bossName)
        nameLbl.Font = Enum.Font.GothamBold
        nameLbl.TextSize = 11
        nameLbl.TextColor3 = THEME.TextPrimary
        nameLbl.TextXAlignment = Enum.TextXAlignment.Left
        nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

        local removeBtn = Instance.new("TextButton", card)
        removeBtn.Name = "RemoveBtn"
        removeBtn.Size = UDim2.new(0, 20, 0, 18)
        removeBtn.Position = UDim2.new(1, -24, 0, 4)
        removeBtn.BackgroundColor3 = THEME.SurfaceHi
        removeBtn.BorderSizePixel = 0
        removeBtn.Text = "×"
        removeBtn.Font = Enum.Font.GothamBold
        removeBtn.TextSize = 13
        removeBtn.TextColor3 = THEME.Red
        Instance.new("UICorner", removeBtn).CornerRadius = UDim.new(0, 5)

        local statusLbl = Instance.new("TextLabel", card)
        statusLbl.Size = UDim2.new(0.56, -12, 0, 15)
        statusLbl.Position = UDim2.new(0, 10, 0, 24)
        statusLbl.BackgroundTransparency = 1
        statusLbl.Text = "กำลังตรวจ..."
        statusLbl.Font = Enum.Font.GothamBold
        statusLbl.TextSize = 10
        statusLbl.TextColor3 = THEME.TextMuted
        statusLbl.TextXAlignment = Enum.TextXAlignment.Left
        statusLbl.TextTruncate = Enum.TextTruncate.AtEnd

        local fieldLbl = Instance.new("TextLabel", card)
        fieldLbl.Size = UDim2.new(0.44, -10, 0, 15)
        fieldLbl.Position = UDim2.new(0.56, 2, 0, 24)
        fieldLbl.BackgroundTransparency = 1
        fieldLbl.Text = "-"
        fieldLbl.Font = Enum.Font.Gotham
        fieldLbl.TextSize = 10
        fieldLbl.TextColor3 = THEME.TextMuted
        fieldLbl.TextXAlignment = Enum.TextXAlignment.Right
        fieldLbl.TextTruncate = Enum.TextTruncate.AtEnd

        watchedCardRefs[bossName] = {
            card = card,
            cardStroke = cardStroke,
            dot = dot,
            statusLbl = statusLbl,
            fieldLbl = fieldLbl,
        }

        removeBtn.MouseButton1Click:Connect(function()
            removeBossSelection(bossName)
            rebuildWatchedBossCards()
            updateDropdownItemsVisual()
            updateBossStatusUI()
        end)
    end

    updateBossStatusUI()
end

local function getSortedBossList()
    local list = {}
    for bName, bData in pairs(knownBossMap) do
        local lvl = (type(bData) == "table" and bData.level) or 1
        table.insert(list, { name = bName, level = lvl })
    end
    table.sort(list, function(a, b)
        if a.level == b.level then
            return a.name < b.name
        end
        return a.level < b.level
    end)
    return list
end

selectAllBossBtn.MouseButton1Click:Connect(function()
    scanDynamicBosses()
    local newList = {}
    for _, item in ipairs(getSortedBossList()) do
        table.insert(newList, item.name)
    end
    config.SelectedBosses = newList
    syncPrimaryBossField()
    saveSettings()
    rebuildWatchedBossCards()
    updateDropdownItemsVisual()
    updateBossStatusUI()
end)

clearBossBtn.MouseButton1Click:Connect(function()
    config.SelectedBosses = {}
    syncPrimaryBossField()
    saveSettings()
    rebuildWatchedBossCards()
    updateDropdownItemsVisual()
    updateBossStatusUI()
end)

local populateDropdownItems
populateDropdownItems = function()
    for _, ch in ipairs(scrollList:GetChildren()) do
        if ch:IsA("TextButton") then
            ch:Destroy()
        end
    end
    dropdownItemRefs = {}

    for order, item in ipairs(getSortedBossList()) do
        local name = item.name
        local lvl = item.level
        local isSelected = isBossSelected(name)

        local itemBtn = Instance.new("TextButton")
        itemBtn.Name = "Item_" .. name
        itemBtn.Size = UDim2.new(1, -6, 0, 28)
        itemBtn.BackgroundColor3 = isSelected and THEME.AccentDim or THEME.Surface
        itemBtn.BorderSizePixel = 0
        itemBtn.Text = ""
        itemBtn.AutoButtonColor = false
        itemBtn.LayoutOrder = order
        itemBtn.ZIndex = 22
        itemBtn.Parent = scrollList
        Instance.new("UICorner", itemBtn).CornerRadius = UDim.new(0, 7)

        local checkBox = Instance.new("Frame", itemBtn)
        checkBox.Size = UDim2.new(0, 14, 0, 14)
        checkBox.Position = UDim2.new(0, 7, 0.5, -7)
        checkBox.BackgroundColor3 = isSelected and THEME.Green or THEME.TrackOff
        checkBox.BorderSizePixel = 0
        checkBox.ZIndex = 23
        Instance.new("UICorner", checkBox).CornerRadius = UDim.new(0, 4)

        local checkMark = Instance.new("TextLabel", checkBox)
        checkMark.Size = UDim2.new(1, 0, 1, 0)
        checkMark.BackgroundTransparency = 1
        checkMark.Text = isSelected and "✓" or ""
        checkMark.Font = Enum.Font.GothamBlack
        checkMark.TextSize = 10
        checkMark.TextColor3 = Color3.fromRGB(15, 17, 23)
        checkMark.ZIndex = 24

        local nameLabel = Instance.new("TextLabel", itemBtn)
        nameLabel.Size = UDim2.new(1, -124, 1, 0)
        nameLabel.Position = UDim2.new(0, 26, 0, 0)
        nameLabel.BackgroundTransparency = 1
        nameLabel.Font = Enum.Font.GothamMedium
        nameLabel.TextSize = 11
        nameLabel.TextColor3 = isSelected and THEME.Accent or THEME.TextPrimary
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.Text = name
        nameLabel.ZIndex = 23

        local _, statusShort, statusCol = getBossStatusInfo(name)
        local timeBadge = Instance.new("TextLabel", itemBtn)
        timeBadge.Size = UDim2.new(0, 50, 1, 0)
        timeBadge.Position = UDim2.new(1, -94, 0, 0)
        timeBadge.BackgroundTransparency = 1
        timeBadge.Font = Enum.Font.GothamBold
        timeBadge.TextSize = 10
        timeBadge.TextColor3 = statusCol
        timeBadge.TextXAlignment = Enum.TextXAlignment.Right
        timeBadge.Text = statusShort
        timeBadge.ZIndex = 23

        local levelBadge = Instance.new("TextLabel", itemBtn)
        levelBadge.Size = UDim2.new(0, 40, 1, 0)
        levelBadge.Position = UDim2.new(1, -44, 0, 0)
        levelBadge.BackgroundTransparency = 1
        levelBadge.Font = Enum.Font.GothamBold
        levelBadge.TextSize = 10
        levelBadge.TextColor3 = THEME.Amber
        levelBadge.TextXAlignment = Enum.TextXAlignment.Right
        levelBadge.Text = string.format("Lv.%d", lvl)
        levelBadge.ZIndex = 23

        dropdownItemRefs[name] = {
            btn = itemBtn,
            checkBox = checkBox,
            checkMark = checkMark,
            nameLabel = nameLabel,
            timeBadge = timeBadge,
        }

        itemBtn.MouseButton1Click:Connect(function()
            toggleBossSelection(name)
            rebuildWatchedBossCards()
            updateDropdownItemsVisual()
            updateBossStatusUI()
        end)
    end
end

local function populateTimerPanel()
    for _, ch in ipairs(tpScroll:GetChildren()) do
        if ch:IsA("TextButton") then
            ch:Destroy()
        end
    end
    timerRowRefs = {}

    for order, item in ipairs(getSortedBossList()) do
        local name = item.name
        local lvl = item.level
        local isSelected = isBossSelected(name)

        local row = Instance.new("TextButton")
        row.Name = "TimerRow_" .. name
        row.Size = UDim2.new(1, -6, 0, 28)
        row.BackgroundColor3 = isSelected and THEME.AccentDim or THEME.Surface
        row.BorderSizePixel = 0
        row.Text = ""
        row.AutoButtonColor = true
        row.LayoutOrder = order
        row.ZIndex = 12
        row.Parent = tpScroll
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

        local rowStroke = Instance.new("UIStroke", row)
        rowStroke.Color = THEME.Accent
        rowStroke.Thickness = 1
        rowStroke.Transparency = isSelected and 0 or 1

        local dot = Instance.new("Frame", row)
        dot.Size = UDim2.new(0, 7, 0, 7)
        dot.Position = UDim2.new(0, 8, 0.5, -3)
        dot.BackgroundColor3 = THEME.Red
        dot.BorderSizePixel = 0
        dot.ZIndex = 13
        Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

        local bNameLabel = Instance.new("TextLabel", row)
        bNameLabel.Size = UDim2.new(1, -118, 1, 0)
        bNameLabel.Position = UDim2.new(0, 20, 0, 0)
        bNameLabel.BackgroundTransparency = 1
        bNameLabel.Font = Enum.Font.GothamMedium
        bNameLabel.TextSize = 11
        bNameLabel.TextColor3 = isSelected and THEME.Accent or THEME.TextPrimary
        bNameLabel.TextXAlignment = Enum.TextXAlignment.Left
        bNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        bNameLabel.Text = name
        bNameLabel.ZIndex = 13

        local lvlLabel = Instance.new("TextLabel", row)
        lvlLabel.Size = UDim2.new(0, 34, 1, 0)
        lvlLabel.Position = UDim2.new(1, -96, 0, 0)
        lvlLabel.BackgroundTransparency = 1
        lvlLabel.Font = Enum.Font.Gotham
        lvlLabel.TextSize = 10
        lvlLabel.TextColor3 = THEME.TextMuted
        lvlLabel.TextXAlignment = Enum.TextXAlignment.Right
        lvlLabel.Text = string.format("Lv.%d", lvl)
        lvlLabel.ZIndex = 13

        local timeLabel = Instance.new("TextLabel", row)
        timeLabel.Size = UDim2.new(0, 56, 1, 0)
        timeLabel.Position = UDim2.new(1, -60, 0, 0)
        timeLabel.BackgroundTransparency = 1
        timeLabel.Font = Enum.Font.GothamBold
        timeLabel.TextSize = 11
        timeLabel.TextColor3 = THEME.Red
        timeLabel.TextXAlignment = Enum.TextXAlignment.Right
        timeLabel.Text = "-"
        timeLabel.ZIndex = 13

        timerRowRefs[name] = {
            row = row,
            rowStroke = rowStroke,
            dot = dot,
            nameLabel = bNameLabel,
            timeLabel = timeLabel,
        }

        row.MouseButton1Click:Connect(function()
            toggleBossSelection(name)
            rebuildWatchedBossCards()
            updateDropdownItemsVisual()
            updateBossStatusUI()
        end)
    end

    updateTimerPanelUI()
end

dropdownBtn.MouseButton1Click:Connect(function()
    dropdownListFrame.Visible = not dropdownListFrame.Visible
    arrowIcon.Text = dropdownListFrame.Visible and "▲" or "▼"
    if dropdownListFrame.Visible then
        scanDynamicBosses()
        populateDropdownItems()
    end
end)

timerToggleBtn.MouseButton1Click:Connect(function()
    timerPanel.Visible = not timerPanel.Visible
    if timerPanel.Visible then
        timerToggleBtn.BackgroundColor3 = Color3.fromRGB(16, 56, 44)
        timerToggleBtn.TextColor3 = THEME.Green
        scanDynamicBosses()
        populateTimerPanel()
    else
        timerToggleBtn.BackgroundColor3 = THEME.SurfaceHi
        timerToggleBtn.TextColor3 = THEME.TextPrimary
    end
end)

-- ========================================================
-- Bottom-Left & Bottom-Right Corner Resize Handles
-- ========================================================
local resizeTween = nil
local resizeMode = nil -- "BL" | "BR"

local function createCornerResizeHandle(side)
    local isLeft = (side == "BL")
    local handle = Instance.new("TextButton")
    handle.Name = isLeft and "ResizeHandleBL" or "ResizeHandleBR"
    handle.Size = UDim2.new(0, 24, 0, 24)
    handle.Position = isLeft and UDim2.new(0, 0, 1, -24) or UDim2.new(1, -24, 1, -24)
    handle.BackgroundTransparency = 1
    handle.BorderSizePixel = 0
    handle.AutoButtonColor = false
    handle.Text = ""
    handle.ZIndex = 30
    handle.Visible = not config.GuiCollapsed
    handle.Parent = mainFrame

    local barH = Instance.new("Frame", handle)
    barH.Size = UDim2.new(0, 9, 0, 2)
    barH.Position = isLeft and UDim2.new(0, 5, 1, -7) or UDim2.new(1, -14, 1, -7)
    barH.BackgroundColor3 = THEME.TextMuted
    barH.BorderSizePixel = 0
    barH.ZIndex = 31
    Instance.new("UICorner", barH).CornerRadius = UDim.new(1, 0)

    local barV = Instance.new("Frame", handle)
    barV.Size = UDim2.new(0, 2, 0, 9)
    barV.Position = isLeft and UDim2.new(0, 5, 1, -14) or UDim2.new(1, -7, 1, -14)
    barV.BackgroundColor3 = THEME.TextMuted
    barV.BorderSizePixel = 0
    barV.ZIndex = 31
    Instance.new("UICorner", barV).CornerRadius = UDim.new(1, 0)

    local function setGripColor(col)
        barH.BackgroundColor3 = col
        barV.BackgroundColor3 = col
    end

    handle.MouseEnter:Connect(function()
        if not resizeMode then
            setGripColor(THEME.Accent)
        end
    end)

    handle.MouseLeave:Connect(function()
        if resizeMode ~= side then
            setGripColor(THEME.TextMuted)
        end
    end)

    return handle, setGripColor
end

local resizeHandleBL, setGripColorBL = createCornerResizeHandle("BL")
local resizeHandleBR, setGripColorBR = createCornerResizeHandle("BR")

;(function()
    local startMouse = nil
    local startPos = nil
    local startW, startH = DEFAULT_GUI_W, DEFAULT_GUI_H
    local draggedEnough = false
    local lastTapTime = 0
    local lastTapSide = nil

    local function beginResize(side, input)
        if config.GuiCollapsed then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end

        if resizeTween then
            resizeTween:Cancel()
            resizeTween = nil
        end

        resizeMode = side
        draggedEnough = false
        startMouse = input.Position
        startPos = mainFrame.Position
        startW = mainFrame.AbsoluteSize.X
        startH = mainFrame.AbsoluteSize.Y

        mainStroke.Color = THEME.Accent
        if side == "BL" then
            setGripColorBL(THEME.Accent)
        else
            setGripColorBR(THEME.Accent)
        end
        dragSizePill.Text = string.format("%d × %d", currentGuiW, currentGuiH)
        dragSizePill.Visible = true
    end

    resizeHandleBL.InputBegan:Connect(function(input)
        beginResize("BL", input)
    end)

    resizeHandleBR.InputBegan:Connect(function(input)
        beginResize("BR", input)
    end)

    UserInputService.InputChanged:Connect(function(input)
        if not resizeMode then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end

        local dx = input.Position.X - startMouse.X
        local dy = input.Position.Y - startMouse.Y
        if math.abs(dx) > 3 or math.abs(dy) > 3 then
            draggedEnough = true
        end

        if resizeMode == "BR" then
            local newW, newH = clampGuiSize(startW + dx, startH + dy)
            currentGuiW, currentGuiH = newW, newH
            mainFrame.Size = UDim2.new(0, newW, 0, newH)
        elseif resizeMode == "BL" then
            local newW, newH = clampGuiSize(startW - dx, startH + dy)
            local actualDeltaW = newW - startW
            currentGuiW, currentGuiH = newW, newH
            mainFrame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset - actualDeltaW,
                startPos.Y.Scale,
                startPos.Y.Offset
            )
            mainFrame.Size = UDim2.new(0, newW, 0, newH)
        end

        dragSizePill.Text = string.format("%d × %d", currentGuiW, currentGuiH)
    end)

    UserInputService.InputEnded:Connect(function(input)
        if not resizeMode then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end

        local finishedSide = resizeMode
        resizeMode = nil
        mainStroke.Color = THEME.Border
        setGripColorBL(THEME.TextMuted)
        setGripColorBR(THEME.TextMuted)
        dragSizePill.Visible = false

        if not draggedEnough then
            local now = os.clock()
            if lastTapSide == finishedSide and (now - lastTapTime) <= 0.35 then
                lastTapTime = 0
                lastTapSide = nil
                currentGuiW, currentGuiH = clampGuiSize(DEFAULT_GUI_W, DEFAULT_GUI_H)
                resizeTween = TweenService:Create(
                    mainFrame,
                    TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                    { Size = getExpandedSize() }
                )
                resizeTween:Play()
                config.GuiSize = { W = currentGuiW, H = currentGuiH }
                saveSettings()
                return
            else
                lastTapTime = now
                lastTapSide = finishedSide
                return
            end
        end

        config.GuiSize = { W = currentGuiW, H = currentGuiH }
        config.GuiPos = {
            XScale = mainFrame.Position.X.Scale,
            XOffset = mainFrame.Position.X.Offset,
            YScale = mainFrame.Position.Y.Scale,
            YOffset = mainFrame.Position.Y.Offset,
        }
        saveSettings()
    end)
end)()

-- ========================================================
-- Collapse / Expand Logic
-- ========================================================
local collapseTween = nil
local function setCollapsed(collapsed, animate)
    config.GuiCollapsed = collapsed
    collapseBtn.Text = collapsed and "+" or "−"
    headerMask.Visible = not collapsed
    headerDivider.Visible = not collapsed
    resizeHandleBL.Visible = not collapsed
    resizeHandleBR.Visible = not collapsed

    if collapsed then
        timerPanel.Visible = false
        timerToggleBtn.BackgroundColor3 = THEME.SurfaceHi
        timerToggleBtn.TextColor3 = THEME.TextPrimary
        dropdownListFrame.Visible = false
        arrowIcon.Text = "▼"
        dragSizePill.Visible = false
    end

    if collapseTween then
        collapseTween:Cancel()
        collapseTween = nil
    end

    local targetSize = collapsed and getCollapsedSize() or getExpandedSize()
    if animate then
        if not collapsed then
            bodyContainer.Visible = true
        end
        collapseTween = TweenService:Create(
            mainFrame,
            TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            { Size = targetSize }
        )
        collapseTween.Completed:Connect(function()
            if config.GuiCollapsed then
                bodyContainer.Visible = false
            end
        end)
        collapseTween:Play()
    else
        mainFrame.Size = targetSize
        bodyContainer.Visible = not collapsed
    end
end

collapseBtn.MouseButton1Click:Connect(function()
    setCollapsed(not config.GuiCollapsed, true)
    saveSettings()
end)

-- ========================================================
-- Hydrate Initial UI State
-- ========================================================
attackSwitch.SetState(config.AutoAttack, false)
sprintSwitch.SetState(config.AutoSprint, false)
chestSwitch.SetState(config.AutoChest, false)
replaySwitch.SetState(config.AutoReplay, false)
rejoinSwitch.SetState(config.AutoRejoin, false)
bossDodgSwitch.SetState(config.BossDodg, false)
BossDodge.SetEnabled(config.BossDodg)
respawnSwitch.SetState(config.AutoRespawn, false)
autoNextEndlessSwitch.SetState(config.AutoNextEndless, false)
autoDungeonSwitch.SetState(config.AutoDungeon, false)
cryptSwitch.SetState(config.DungeonCrypt ~= false, false)
goldSwitch.SetState(config.DungeonGold ~= false, false)
endlessSwitch.SetState(config.DungeonEndless ~= false, false)
updateActiveBadge()

setActiveTab(config.ActiveTab or "Farm", false)
populateDropdownItems()
populateTimerPanel()
rebuildWatchedBossCards()
updateBossStatusUI()

task.spawn(function()
    task.wait(0.5)
    if config.AutoAttack then
        setGameAutoState(true)
    end
    if config.AutoSprint then
        setGameSprintState(true)
    end
end)

-- ========================================================
-- Event-Driven Watchers & Hotkeys
-- ========================================================
local autoConn = nil
local sprintConn = nil

local function bindGameWatchers()
    local autoBtn = getCachedAutoBtn()
    if autoBtn and not autoConn then
        autoConn = autoBtn:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
            local on = autoBtn.BackgroundColor3.G > 0.6
            if config.AutoAttack ~= on then
                config.AutoAttack = on
                attackSwitch.SetState(on, true)
                saveSettings()
            end
        end)
    end

    local sprintBtn = getCachedSprintBtn()
    if sprintBtn and not sprintConn then
        sprintConn = sprintBtn:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
            local on = sprintBtn.BackgroundColor3.G > 0.6
            if config.AutoSprint ~= on then
                config.AutoSprint = on
                sprintSwitch.SetState(on, true)
                saveSettings()
            end
        end)
    end
end
bindGameWatchers()

UserInputService.InputBegan:Connect(function(input, processed)
    -- Close boss dropdown when clicking outside
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        if dropdownListFrame.Visible then
            local mousePos = UserInputService:GetMouseLocation()
            local listAbs = dropdownListFrame.AbsolutePosition
            local listSize = dropdownListFrame.AbsoluteSize
            local btnAbs = dropdownBtn.AbsolutePosition
            local btnSize = dropdownBtn.AbsoluteSize

            local inList = mousePos.X >= listAbs.X and mousePos.X <= (listAbs.X + listSize.X)
                       and mousePos.Y >= (listAbs.Y + 36) and mousePos.Y <= (listAbs.Y + listSize.Y + 36)
            local inBtn = mousePos.X >= btnAbs.X and mousePos.X <= (btnAbs.X + btnSize.X)
                      and mousePos.Y >= (btnAbs.Y + 36) and mousePos.Y <= (btnAbs.Y + btnSize.Y + 36)

            if not inList and not inBtn then
                dropdownListFrame.Visible = false
                arrowIcon.Text = "▼"
            end
        end
    end

    if not processed then
        if input.KeyCode == Enum.KeyCode.RightControl then
            screenGui.Enabled = not screenGui.Enabled
        elseif input.KeyCode == Enum.KeyCode.R then
            task.wait(0.15)
            local gameStatus = isGameAutoOn()
            if gameStatus ~= nil and config.AutoAttack ~= gameStatus then
                config.AutoAttack = gameStatus
                attackSwitch.SetState(gameStatus, true)
                saveSettings()
            end
        elseif input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
            task.wait(0.15)
            local sprintStatus = isGameSprintOn()
            if sprintStatus ~= nil and config.AutoSprint ~= sprintStatus then
                config.AutoSprint = sprintStatus
                sprintSwitch.SetState(sprintStatus, true)
                saveSettings()
            end
        end
    end
end)

-- ========================================================
-- Background Loops
-- ========================================================
-- 1. Sync Auto Attack / Sprint + Dungeon Status Indicator
task.spawn(function()
    while true do
        task.wait(0.5)
        bindGameWatchers()

        local gameAutoStatus = isGameAutoOn()
        if gameAutoStatus ~= nil and config.AutoAttack ~= gameAutoStatus then
            config.AutoAttack = gameAutoStatus
            attackSwitch.SetState(gameAutoStatus, true)
            saveSettings()
        end

        local gameSprintStatus = isGameSprintOn()
        if gameSprintStatus ~= nil and config.AutoSprint ~= gameSprintStatus then
            config.AutoSprint = gameSprintStatus
            sprintSwitch.SetState(gameSprintStatus, true)
            saveSettings()
        end

        local inDg = isInsideDungeon()
        if inDg then
            dgDot.BackgroundColor3 = THEME.Green
            dgStatusLabel.Text = "สถานะปัจจุบัน: อยู่ในดันเจี้ยน (In Dungeon)"
        else
            dgDot.BackgroundColor3 = THEME.Accent
            dgStatusLabel.Text = "สถานะปัจจุบัน: อยู่ด้านนอก (Lobby)"
        end
    end
end)

-- 2. Auto Chest Party (E)
task.spawn(function()
    while true do
        if config.AutoChest then
            triggerOpenPartyChest()
        end
        task.wait(0.8)
    end
end)

-- 3. Auto Replay
task.spawn(function()
    while true do
        if config.AutoReplay then
            triggerReplayButton()
        end
        task.wait(1)
    end
end)

-- 3b. Auto Respawn (Knocked Out)
task.spawn(function()
    while true do
        if config.AutoRespawn then
            triggerRespawnButton()
        end
        task.wait(0.6)
    end
end)

-- 3c. Auto Next Endless (Heartbeat so MoveTo beats Auto-Hunt cleanly, auto-cleans on hub reload)
;(function()
    local RunService = game:GetService("RunService")
    local endlessConn
    endlessConn = RunService.Heartbeat:Connect(function()
        if not screenGui or not screenGui.Parent then
            if endlessConn then
                endlessConn:Disconnect()
            end
            AutoNextEndless.Reset()
            return
        end
        pcall(AutoNextEndless.Step)
    end)
end)()

-- 4. Auto Enter Dungeon
task.spawn(function()
    while true do
        task.wait(2)
        if config.AutoDungeon and not isInsideDungeon() then
            tryEnterDungeon()
        end
    end
end)

-- 5. Auto Accept Ready / Join Popup
task.spawn(function()
    while true do
        task.wait(0.5)
        if config.AutoDungeon then
            pcall(function()
                local root = playerGui:FindFirstChild("Hud") and playerGui.Hud:FindFirstChild("Root")
                local popup = root and root:FindFirstChild("DungeonPopup")
                if popup and popup.Visible then
                    for _, btn in ipairs(popup:GetDescendants()) do
                        if btn:IsA("TextButton") and (btn.Text:find("เข้าร่วม") or btn.Text:upper():find("JOIN")) then
                            if getconnections then
                                for _, c in ipairs(getconnections(btn.Activated)) do
                                    c:Fire()
                                end
                            elseif firesignal then
                                firesignal(btn.Activated)
                            end
                        end
                    end
                end
            end)
        end
    end
end)

-- 6. Boss Status UI Updater
task.spawn(function()
    while true do
        task.wait(0.3)
        updateBossStatusUI()
    end
end)

-- 7. Auto Rejoin on Disconnect / Network Drop
local isRejoining = false
local function triggerAutoRejoin()
    if not config.AutoRejoin or isRejoining then return end
    isRejoining = true

    task.spawn(function()
        while config.AutoRejoin do
            local ok = pcall(function()
                if #Players:GetPlayers() <= 1 then
                    TeleportService:Teleport(game.PlaceId, player)
                else
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
                end
            end)
            if not ok then
                pcall(function()
                    TeleportService:Teleport(game.PlaceId, player)
                end)
            end
            task.wait(3)
        end
        isRejoining = false
    end)
end

pcall(function()
    GuiService.ErrorMessageChanged:Connect(function(msg)
        if config.AutoRejoin and msg and msg ~= "" then
            triggerAutoRejoin()
        end
    end)
end)

pcall(function()
    local promptOverlay = game:GetService("CoreGui"):WaitForChild("RobloxPromptGui", 5)
        and game:GetService("CoreGui").RobloxPromptGui:FindFirstChild("promptOverlay")
    if promptOverlay then
        promptOverlay.ChildAdded:Connect(function(child)
            if config.AutoRejoin and child.Name == "ErrorPrompt" then
                triggerAutoRejoin()
            end
        end)
    end
end)

print("[x2shift] PetHuntHub (Farm + Dungeon + Boss) Loaded!")
