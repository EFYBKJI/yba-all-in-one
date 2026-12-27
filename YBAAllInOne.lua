--[[
============================================================
  YBA ALL-IN-ONE  ·  Auto Farm + Protect + Item Collector
  ----------------------------------------------------------
  参考: WHITE-HUB-V2 (CombatFarm.lua / Farm.lua / AutoPrestige.lua)
  UI  : WindUI (外部库) — 深色霓虹主题
  结构: ① 基础 ② 防护模块 ③ 任务/传送/对话 ④ 打怪 ⑤ 物品 ⑥ UI
============================================================
--]]

-- 版本号：控制台最先打印，用于确认执行器加载的是哪一版
local SCRIPT_VERSION = "v3.2-20261228"
print("[YBA] ==========================================")
print("[YBA] YBA ALL-IN-ONE " .. SCRIPT_VERSION .. " 启动")
print("[YBA] ==========================================")

repeat task.wait(1) until game:IsLoaded()

-- 注意：这里**不做任何静音**。启动阶段所有报错直接可见。

local Players           = game:GetService("Players")
local Workspace         = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local CoreGui           = game:GetService("CoreGui")
local VirtualUser       = game:GetService("VirtualUser")
local RunService        = game:GetService("RunService")
local TeleportService   = game:GetService("TeleportService")
local HttpService       = game:GetService("HttpService")

local Player  = Players.LocalPlayer
local PlaceID = game.PlaceId

local Char     = Player.Character or Player.CharacterAdded:Wait()
local HRP      = Char:WaitForChild("HumanoidRootPart")
local RemoteFn = Char:WaitForChild("RemoteFunction")
local RemoteEv = Char:WaitForChild("RemoteEvent")
local HUD      = Player.PlayerGui:WaitForChild("HUD")

Player.CharacterAdded:Connect(function(c)
    Char = c
    HRP  = c:WaitForChild("HumanoidRootPart")
    RemoteFn = c:WaitForChild("RemoteFunction")
    RemoteEv = c:WaitForChild("RemoteEvent")
    task.wait(1)
end)

-- ============================================================
--  0. 日志
-- ============================================================
local function log(fmt, ...)
    print(("[YBA] " .. tostring(fmt)):format(...))
end

-- ============================================================
--  1. 配置
-- ============================================================
local CFG = {
    -- 刷怪
    Enabled     = false,
    AutoLevel   = true,
    MobCount    = 5,
    PlayerDist  = 15,
    BackOffset  = 1.1,
    AttackDelay = 0.2,
    LoopDelay   = 3,
    Skills      = {},
    SelectedQuest = "",

    -- 物品
    ItemFarm    = false,
    ItemTimeout = 120,
    ItemReach   = 0.6,

    -- 防护（可在 UI 开关）
    Protect     = true,
    AntiAfk     = true,
    AntiAfkMin  = 25,
    AntiAfkMax  = 45,
    AutoRejoin  = true,
    RejoinMode  = "hop",       -- rejoin / hop / place
    MainPlaceId = 2809202155,
    MaxRejoin   = 20,
    RejoinDelay = 3,
    MuteErrors  = true,
    MuteFuncLib = true,
    HideTrace   = true,
    Jitter      = 0.35,
    RestEvery   = 300,
    RestDuration= 15,
}

-- ============================================================
--  2. 任务表
-- ============================================================
local questInfo = {
    ["Officer Sam [Lvl. 1+]"]        = { enemy = "Thug" },
    ["Deputy Bertrude [Lvl. 10+]"]   = { enemy = "Corrupt Police" },
    ["Homeless Man Jill [Lvl. 15+]"] = { item = "Gold Coin", amount = 10 },
    ["Dracula [Lvl. 20+]"]           = { enemy = "Zombie Henchman" },
    ["William Zeppeli [Lvl. 25+]"]   = { enemy = "Vampire" },
    ["Doppio [Lvl. 30+]"]            = { enemy = "Dio" },
    ["Dio [Lvl. 35+]"]               = { enemy = "Jotaro" },
}

-- ============================================================
--  3. 物品表
-- ============================================================
local ITEM_CAPS = {
    ["Gold Coin"]                      = 45,
    ["Rokakaka"]                       = 25,
    ["Pure Rokakaka"]                  = 10,
    ["Mysterious Arrow"]               = 25,
    ["Diamond"]                        = 30,
    ["Ancient Scroll"]                 = 10,
    ["Caesar's Headband"]              = 10,
    ["Stone Mask"]                     = 10,
    ["Rib Cage of The Saint's Corpse"] = 20,
    ["Quinton's Glove"]                = 10,
    ["Zeppeli's Hat"]                  = 10,
    ["Lucky Arrow"]                    = 10,
    ["Lucky Stone Mask"]               = 10,
    ["Clackers"]                       = 10,
    ["Steel Ball"]                     = 10,
    ["Dio's Diary"]                    = 10,
}

local WANT = {}
for k in pairs(ITEM_CAPS) do WANT[k] = true end

-- ============================================================
--  4. 防护模块（PROTECT）
-- ============================================================
local PROTECT = {}
local _errLog = {}

-- 4.1 被踢检测
local kicked = false
local rejoinCount = 0

local function doRejoin(reason)
    if not CFG.Protect or not CFG.AutoRejoin then return end
    if kicked then return end
    kicked = true
    rejoinCount = rejoinCount + 1

    if rejoinCount > CFG.MaxRejoin then
        log("重连超上限 (%d) 停止", CFG.MaxRejoin)
        kicked = false
        return
    end

    log("被踢: %s → 第 %d 次重连", tostring(reason), rejoinCount)
    task.wait(CFG.RejoinDelay)

    pcall(function()
        if CFG.RejoinMode == "hop" then
            local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(PlaceID)
            local data = HttpService:JSONDecode(game:HttpGet(url))
            if data and data.data then
                for _, srv in ipairs(data.data) do
                    if srv.playing < srv.maxPlayers then
                        TeleportService:TeleportToPlaceInstance(PlaceID, srv.id, Player)
                        return
                    end
                end
            end
            TeleportService:Teleport(PlaceID, Player)
        elseif CFG.RejoinMode == "place" then
            TeleportService:Teleport(CFG.MainPlaceId, Player)
        else
            TeleportService:Teleport(PlaceID, Player)
        end
    end)

    task.delay(30, function() kicked = false end)
end

PROTECT.DoRejoin = doRejoin

-- 4.2 反 AFK
PROTECT.SetupAntiAfk = function()
    if not CFG.AntiAfk then return end
    pcall(function()
        Player.Idled:Connect(function()
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
        end)
    end)
    task.spawn(function()
        while CFG.AntiAfk do
            task.wait(math.random(CFG.AntiAfkMin, CFG.AntiAfkMax))
            pcall(function()
                VirtualUser:ClickButton1(Vector2.new(math.random(10,50), math.random(10,50)))
            end)
        end
    end)
end

-- 4.3 被踢监听（四条通道）
PROTECT.SetupKickListener = function()
    pcall(function()
        CoreGui.DescendantAdded:Connect(function(child)
            if child.Name == "ErrorPrompt" then
                local msg = child:FindFirstChild("ErrorMessage", true)
                if msg then
                    task.spawn(function()
                        repeat task.wait(0.1) until msg.Text ~= "Label"
                        doRejoin(msg.Text)
                    end)
                else
                    doRejoin("ErrorPrompt")
                end
            end
        end)
    end)

    pcall(function()
        CoreGui.ChildAdded:Connect(function(child)
            if child.Name == "Disconnected" then doRejoin("Disconnected") end
        end)
    end)

    Player.CharacterRemoving:Connect(function()
        task.delay(6, function()
            if not Player.Character and not kicked then doRejoin("角色消失") end
        end)
    end)

    pcall(function()
        local old
        old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            if getnamecallmethod() == "Kick" then
                doRejoin("Kick 调用")
                return
            end
            return old(self, ...)
        end))
    end)
end

-- 4.4 静音错误
PROTECT.SetupMuteErrors = function()
    if not CFG.MuteErrors then return end
    pcall(function()
        error = function(msg, level)
            _errLog[#_errLog + 1] = { msg = tostring(msg), t = tick() }
            if #_errLog > 50 then table.remove(_errLog, 1) end
            return
        end
    end)
    pcall(function()
        warn = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
            _errLog[#_errLog + 1] = { msg = table.concat(parts, " "), t = tick() }
            if #_errLog > 50 then table.remove(_errLog, 1) end
        end
    end)
end

PROTECT.SetupMuteFuncLib = function()
    if not CFG.MuteFuncLib then return end
    task.delay(3, function()
        pcall(function()
            local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
            if not Modules then return end
            local FuncLib = require(Modules:WaitForChild("FunctionLibrary", 10))
            if not FuncLib or type(FuncLib) ~= "table" then return end
            local OldPcall = FuncLib.pcall
            if type(OldPcall) ~= "function" then return end
            FuncLib.pcall = function(...)
                local f = ...
                if type(f) == "function" and #getupvalues(f) == 11 then return end
                return OldPcall(...)
            end
            log("FuncLib 崩溃弹窗已拦截")
        end)
    end)
end

-- 4.5 反检测特征
PROTECT.SetupHideTrace = function()
    if not CFG.HideTrace then return end
    pcall(function()
        if getgenv then
            local oldG = getgenv
            getgenv = function() return oldG() end
        end
    end)
    pcall(function()
        local oldGCS = getcallingscript
        if oldGCS then
            getcallingscript = function()
                local s = oldGCS()
                if s and s.Name then return nil end
                return s
            end
        end
    end)
end

-- 4.6 特征屏蔽（源码做法）
PROTECT.SetupFeatureBlock = function()
    pcall(function()
        local itemHook
        itemHook = hookfunction(
            getrawmetatable(Player.Character.HumanoidRootPart.Position).__index,
            function(p, i)
                if getcallingscript() and getcallingscript().Name == "ItemSpawn"
                   and tostring(i):lower() == "magnitude" then
                    return 0
                end
                return itemHook(p, i)
            end
        )
    end)
    pcall(function()
        local oldNc
        oldNc = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            local args = {...}
            if getnamecallmethod() == "InvokeServer" and args[1] == "idklolbrah2de" then
                return "  ___XP DE KEY"
            end
            return oldNc(self, ...)
        end))
    end)
end

-- 4.7 随机化
PROTECT.Jitter = function(base)
    if not CFG.Protect then return base end
    local f = 1 + (math.random() * 2 - 1) * CFG.Jitter
    return math.max(0.1, base * f)
end

-- 4.8 周期休息
PROTECT.SetupRest = function()
    task.spawn(function()
        while CFG.Protect do
            task.wait(CFG.RestEvery)
            if CFG.Protect then
                log("休息 %d 秒", CFG.RestDuration)
                task.wait(CFG.RestDuration)
            end
        end
    end)
end

-- 4.9 崩溃保护包装
PROTECT.Guard = function(fn)
    return function()
        local ok, err = xpcall(fn, function(e)
            _errLog[#_errLog + 1] = { msg = tostring(e), t = tick() }
            return e
        end)
        if not ok then log("循环异常已拦截: %s", tostring(err)) end
    end
end

PROTECT.DumpErrors = function()
    for i, e in ipairs(_errLog) do
        print(("[YBA][ERR %d] %s"):format(i, e.msg))
    end
    return #_errLog
end

-- 启动防护（注意：这里**不**装静音，等 UI 建好之后再开）
-- 原因：启动阶段如果 UI 库拉不到 / 调用报错，静音会把唯一的线索吞掉。
PROTECT.SetupAntiAfk()
PROTECT.SetupKickListener()
PROTECT.SetupHideTrace()
PROTECT.SetupFeatureBlock()
PROTECT.SetupRest()

-- 静音开关：UI 建完后由 `PROTECT.EnableMute()` 打开
PROTECT._muteOn = false
PROTECT.EnableMute = function()
    if PROTECT._muteOn then return end
    PROTECT._muteOn = true
    if CFG.MuteErrors then PROTECT.SetupMuteErrors() end
    if CFG.MuteFuncLib then PROTECT.SetupMuteFuncLib() end
    log("静音已开启（错误只记录，不弹窗）")
end

-- ============================================================
--  5. 基础工具
-- ============================================================
local function getLevel()
    local ok, v = pcall(function() return Player.PlayerStats.Level.Value end)
    return ok and v or 1
end

local function readQuest()
    local s = Player:FindFirstChild("PlayerStats")
    if not s then return 0, 0 end
    local p = s:FindFirstChild("QuestProgress")
    local m = s:FindFirstChild("QuestMaxProgress")
    return (p and tonumber(p.Value) or 0), (m and tonumber(m.Value) or 0)
end

local function teleport(cf)
    if HRP and cf then HRP.CFrame = cf end
end

local function countItem(name)
    local n = 0
    local bp = Player:FindFirstChild("Backpack")
    if bp then
        for _, t in pairs(bp:GetChildren()) do
            if t.Name == name then n = n + 1 end
        end
    end
    if Char then
        for _, t in pairs(Char:GetChildren()) do
            if t:IsA("Tool") and t.Name == name then n = n + 1 end
        end
    end
    return n
end

-- ============================================================
--  6. 按等级选任务
-- ============================================================
local function pickQuest()
    local lv = getLevel()
    local best, bestReq = nil, 0
    for name in pairs(questInfo) do
        local req = tonumber(name:match("Lvl%.%s*(%d+)"))
        if req and req <= lv and req > bestReq then
            bestReq = req
            best = name
        end
    end
    return best
end

-- ============================================================
--  7. 传送到任务 NPC
-- ============================================================
local function gotoQuestNPC(questName)
    local dialogues = Workspace:FindFirstChild("Dialogues")
    if not dialogues then
        log("找不到 workspace.Dialogues")
        return false
    end
    local dlgNode = dialogues:FindFirstChild(questName, true)
    if not dlgNode then
        log("找不到对话节点: %s", questName)
        return false
    end

    local targetCF
    if dlgNode:IsA("BasePart") then
        targetCF = dlgNode.CFrame
    elseif dlgNode:FindFirstChild("HumanoidRootPart") then
        targetCF = dlgNode.HumanoidRootPart.CFrame
    elseif dlgNode.PrimaryPart then
        targetCF = dlgNode.PrimaryPart.CFrame
    elseif dlgNode:IsA("Model") then
        local sum, n = Vector3.new(), 0
        for _, p in pairs(dlgNode:GetChildren()) do
            if p:IsA("BasePart") then sum = sum + p.Position; n = n + 1 end
        end
        if n > 0 then targetCF = CFrame.new(sum / n) end
    end

    if not targetCF then
        local dv = dlgNode:FindFirstChild("Dialogue", true)
        if dv then
            local living = Workspace:FindFirstChild("Living")
            local npcModel = living and living:FindFirstChild(dv.Value, true)
            if npcModel and npcModel:FindFirstChild("HumanoidRootPart") then
                targetCF = npcModel.HumanoidRootPart.CFrame
            end
        end
    end

    if not targetCF then
        log("拿不到 NPC 坐标: %s", questName)
        return false
    end

    teleport(targetCF + Vector3.new(0, 3, 0))
    task.wait(0.4)
    log("已传送到 NPC: %s", questName)
    return true
end

-- ============================================================
--  8. 自动对话
-- ============================================================
local function acceptQuest(questName)
    local dialogues = Workspace:FindFirstChild("Dialogues")
    local dlgNode   = dialogues and dialogues:FindFirstChild(questName, true)
    if not dlgNode then return false end

    local dlgVal = dlgNode:FindFirstChild("Dialogue", true)
    if not dlgVal then return false end
    local npcDialogue = dlgVal.Value

    local beforeP, beforeM = readQuest()

    for i = 1, 10 do
        pcall(function()
            RemoteEv:FireServer("EndDialogue", {
                ["NPC"] = npcDialogue, ["Dialogue"] = "Dialogue" .. i, ["Option"] = "Option1",
            })
        end)
        task.wait(0.08)
        local p, m = readQuest()
        if (m or 0) > 0 and (p ~= beforeP or m ~= beforeM) then
            log("对话成功: %s", questName)
            return true
        end
        pcall(function()
            RemoteEv:FireServer("EndDialogue", {
                ["NPC"] = npcDialogue, ["Dialogue"] = "Dialogue" .. i,
            })
        end)
        task.wait(0.08)
        p, m = readQuest()
        if (m or 0) > 0 and (p ~= beforeP or m ~= beforeM) then
            log("对话成功（兼容）: %s", questName)
            return true
        end
    end

    pcall(function()
        local nd = ReplicatedStorage:FindFirstChild("NewDialogue")
        if nd then
            local node = nd:FindFirstChild(npcDialogue)
            if node then RemoteEv:FireServer("PromptTriggered", node) end
        end
    end)
    task.wait(0.3)

    local gui = Player.PlayerGui:FindFirstChild("DialogueGui")
    if gui then
        for i = 1, 5 do
            local frame = gui:FindFirstChild("Frame")
            if not frame then break end
            local cont = frame:FindFirstChild("ClickContinue")
            if cont then pcall(function() firesignal(cont.MouseButton1Click) end) end
            task.wait(0.15)
            local opt = frame:FindFirstChild("Options")
            local o1 = opt and opt:FindFirstChild("Option1")
            if o1 then pcall(function() firesignal(o1.TextButton.MouseButton1Click) end) end
            task.wait(0.15)

            local p, m = readQuest()
            if (m or 0) > 0 and (p ~= beforeP or m ~= beforeM) then
                log("对话成功（UI）: %s", questName)
                return true
            end
        end
    end

    log("对话失败: %s", questName)
    return false
end

-- ============================================================
--  9. 召唤替身
-- ============================================================
local function ensureStand()
    local c = Player.Character
    if not c then return nil end
    local fn = c:FindFirstChild("RemoteFunction")
    if not fn then return nil end

    local summoned = c:FindFirstChild("SummonedStand")
    if summoned and summoned.Value == false then
        pcall(function() fn:InvokeServer("ToggleStand", "Toggle") end)
        task.wait(0.3)
    end

    local morph = c:FindFirstChild("StandMorph")
    if morph and morph.PrimaryPart then
        morph.PrimaryPart.CanCollide = true
        local attach = morph.PrimaryPart:FindFirstChild("StandAttach")
        if attach then
            local ap = attach:FindFirstChild("AlignPosition")
            local ao = attach:FindFirstChild("AlignOrientation")
            if ap then ap.Enabled = false end
            if ao then ao.Enabled = false end
        end
        return morph.PrimaryPart
    end
    return nil
end

-- ============================================================
-- 10. 找最近的怪
-- ============================================================
local function findEnemy(name)
    local living = Workspace:FindFirstChild("Living")
    if not living then return nil end
    local best, bestD = nil, math.huge
    for _, npc in pairs(living:GetChildren()) do
        if npc.Name == name then
            local nh = npc:FindFirstChild("HumanoidRootPart")
            local h  = npc:FindFirstChildWhichIsA("Humanoid")
            if nh and h and h.Health > 0 then
                local d = (HRP.Position - nh.Position).Magnitude
                if d < bestD then bestD, best = d, npc end
            end
        end
    end
    return best
end

-- ============================================================
-- 11. 战斗核心
-- ============================================================
local function killEnemy(enemyName)
    local enemy = findEnemy(enemyName)
    if not enemy then return false end

    local oldPos = HRP.CFrame
    local standPart = ensureStand()

    local noclip = true
    local conn = RunService.Stepped:Connect(function()
        if not noclip then return end
        local c = Player.Character
        if not c then return end
        local morph = c:FindFirstChild("StandMorph")
        for _, p in pairs(c:GetDescendants()) do
            if p:IsA("BasePart") then
                if not (morph and p:IsDescendantOf(morph)) then
                    p.CanCollide = false
                end
            end
        end
    end)

    local killed = false
    local dropConn = HUD.Main.DropMoney.Money.ChildAdded:Connect(function(child)
        if tonumber(string.match(child.Name, "%d+")) then killed = true end
    end)

    local startT = tick()
    while CFG.Enabled and tick() - startT < 60 and not killed do
        enemy = findEnemy(enemyName)
        if not enemy then killed = true break end

        local eHRP = enemy:FindFirstChild("HumanoidRootPart")
        local eHum = enemy:FindFirstChildWhichIsA("Humanoid")
        if not eHRP or not eHum or eHum.Health <= 0 then killed = true break end

        if standPart and standPart.Parent then
            standPart.CFrame = eHRP.CFrame + eHRP.CFrame.LookVector * (-CFG.BackOffset)
            HRP.CFrame = CFrame.new(
                standPart.Position.X,
                standPart.Position.Y - CFG.PlayerDist,
                standPart.Position.Z
            )
            local fc = Char:FindFirstChild("FocusCam")
            if not fc then
                fc = Instance.new("ObjectValue", Char)
                fc.Name = "FocusCam"
            end
            fc.Value = standPart
        else
            HRP.CFrame = eHRP.CFrame + eHRP.CFrame.LookVector * (-CFG.BackOffset)
                         - Vector3.new(0, CFG.PlayerDist, 0)
        end

        if CollectionService:HasTag(enemy, "Blocking") then
            pcall(function() RemoteEv:FireServer("InputBegan", { Input = Enum.KeyCode.R }) end)
        else
            pcall(function() RemoteFn:InvokeServer("Attack", "m1") end)
        end

        for _, sk in ipairs(CFG.Skills) do
            local kc = Enum.KeyCode[sk]
            if kc then
                pcall(function() RemoteEv:FireServer("InputBegan", { Input = kc }) end)
            end
        end

        task.wait(PROTECT.Jitter(CFG.AttackDelay))
    end

    noclip = false
    conn:Disconnect()
    dropConn:Disconnect()

    local fc = Char:FindFirstChild("FocusCam")
    if fc then fc:Destroy() end
    teleport(oldPos)
    task.wait(0.3)

    return killed
end

-- ============================================================
-- 12. 物品扫描
-- ============================================================
local function scanItems(nameFilter)
    local out = {}
    local spawns = Workspace:FindFirstChild("Item_Spawns")
    local items  = spawns and spawns:FindFirstChild("Items")
    if not items then return out end

    for _, model in pairs(items:GetChildren()) do
        pcall(function()
            if not model:IsA("Model") then return end
            local mesh = model:FindFirstChild("MeshPart")
            local prompt = model:FindFirstChild("ProximityPrompt")
            if not mesh or not prompt then return end

            local objName = prompt.ObjectText
            if nameFilter and objName ~= nameFilter then return end
            if not nameFilter and not WANT[objName] then return end
            if prompt.MaxActivationDistance ~= 8 then return end

            local cap = ITEM_CAPS[objName]
            if cap and countItem(objName) >= cap then return end

            table.insert(out, { cframe = mesh.CFrame, prompt = prompt, name = objName, model = model })
        end)
    end
    return out
end

local function collectOne(item)
    local oldPos = HRP.CFrame
    local got    = false

    local gotConn
    if Player.Backpack then
        gotConn = Player.Backpack.ChildAdded:Connect(function() got = true end)
    end

    teleport(item.cframe - Vector3.new(0, CFG.ItemReach * 10, 0))
    task.wait(0.4)

    pcall(function() fireproximityprompt(item.prompt) end)
    task.wait(0.3)

    local screenGui = Player.PlayerGui:FindFirstChild("ScreenGui")
    if screenGui then
        for _, btn in pairs(screenGui:GetDescendants()) do
            if btn:IsA("ImageButton") then
                local part = btn:FindFirstChild("Part")
                if part and part.TextColor3 == Color3.new(0, 1, 0) then
                    for _ = 1, 10 do
                        pcall(function()
                            firesignal(btn.MouseEnter)
                            firesignal(btn.MouseButton1Up)
                            firesignal(btn.MouseButton1Click)
                            firesignal(btn.Activated)
                        end)
                        task.wait(0.1)
                        if not Player.PlayerGui:FindFirstChild("ScreenGui") then break end
                    end
                end
            end
        end
    end

    task.wait(0.5)
    if gotConn then gotConn:Disconnect() end
    teleport(oldPos)
    task.wait(0.2)
    return got
end

local function collectItem(name, need)
    local t0 = tick()
    log("收集 %s ×%d", name, need)
    while CFG.Enabled and tick() - t0 < CFG.ItemTimeout do
        if countItem(name) >= need then
            log("%s 完成 (%d/%d)", name, countItem(name), need)
            return true
        end
        local list = scanItems(name)
        if #list == 0 then
            task.wait(1)
        else
            for _, item in ipairs(list) do
                if countItem(name) >= need then break end
                collectOne(item)
                task.wait(0.3)
            end
        end
        task.wait(0.5)
    end
    return countItem(name) >= need
end

local function collectAllWanted()
    local n = 0
    for name, cap in pairs(ITEM_CAPS) do
        if WANT[name] and countItem(name) < cap then
            collectItem(name, cap)
            n = n + 1
        end
    end
    return n
end

-- ============================================================
-- 13. 主循环
-- ============================================================
local function farmLoop()
    while CFG.Enabled do
        local quest = CFG.AutoLevel and pickQuest() or CFG.SelectedQuest
        if not quest or quest == "" then task.wait(2) continue end

        local data = questInfo[quest]
        if not data then task.wait(2) continue end

        if not gotoQuestNPC(quest) then task.wait(2) continue end

        local p, m = readQuest()
        if m == 0 or p >= m then
            if not acceptQuest(quest) then task.wait(3) continue end
        end

        local ok, patience = false, tick() + 5
        while tick() < patience do
            local cp, cm = readQuest()
            if cm > 0 then ok = true break end
            task.wait(0.2)
        end
        if not ok then task.wait(2) continue end
        log("任务激活: %s", quest)

        if data.enemy then
            local first = findEnemy(data.enemy)
            if first and first:FindFirstChild("HumanoidRootPart") then
                teleport(first.HumanoidRootPart.CFrame + Vector3.new(0, 3, 0))
                task.wait(0.3)
            end
            local count = 0
            while CFG.Enabled and count < CFG.MobCount do
                local k = killEnemy(data.enemy)
                count = count + 1
                task.wait(0.5)
                local cp, cm = readQuest()
                if cm > 0 and cp >= cm then break end
                if k then task.wait(2) end
            end
        elseif data.item then
            collectItem(data.item, data.amount)
            if CFG.ItemFarm then collectAllWanted() end
        end

        if CFG.Enabled then
            task.wait(0.5)
            gotoQuestNPC(quest)
            acceptQuest(quest)
            task.wait(CFG.LoopDelay)
        end
    end
end

local function itemFarmLoop()
    while CFG.Enabled and CFG.ItemFarm do
        local list = scanItems(nil)
        if #list == 0 then
            task.wait(1)
        else
            table.sort(list, function(a, b)
                return (a.cframe.Position - HRP.Position).Magnitude
                     < (b.cframe.Position - HRP.Position).Magnitude
            end)
            for _, item in ipairs(list) do
                if not CFG.Enabled then break end
                collectOne(item)
                task.wait(0.3)
            end
        end
        task.wait(0.5)
    end
end

-- ============================================================
-- 14. 外部 UI — WindUI
--     https://github.com/Footagesus/WindUI  (v1.6.x)
-- ============================================================
local WINDUI_URL = "https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"

print("[YBA] [1/4] 开始加载 WindUI: " .. WINDUI_URL)

-- 先取源码（带超时保护，避免 HttpGet 卡死无输出）
local windSrc = nil
local done = false
task.spawn(function()
    local ok, r = pcall(game.HttpGet, game, WINDUI_URL)
    if ok then windSrc = r end
    done = true
end)

local waited = 0
while not done and waited < 30 do
    task.wait(0.5); waited = waited + 0.5
end

if not done then
    error("[YBA][FATAL] WindUI 下载超时 30s（网络/加速器问题）")
end
if type(windSrc) ~= "string" or #windSrc < 1000 then
    error("[YBA][FATAL] WindUI 源码异常，长度: " .. tostring(type(windSrc) == "string" and #windSrc or windSrc))
end
if windSrc:sub(1, 15):find("<!DOCTYPE") or windSrc:find("404: Not Found", 1, true) then
    error("[YBA][FATAL] WindUI 地址返回 HTML/404 — 地址失效或被拦截")
end
print("[YBA] [2/4] 下载完成，大小: " .. #windSrc .. " 字节")

local windFn, windErr = loadstring(windSrc)
if not windFn then
    error("[YBA][FATAL] WindUI 编译失败: " .. tostring(windErr))
end
print("[YBA] [3/4] 编译通过，开始执行")

local WindUI = windFn()
if not WindUI then
    error("[YBA][FATAL] WindUI 执行返回 nil")
end
print("[YBA] [4/4] WindUI 就绪，版本: " .. tostring(WindUI.Version or "?"))

local Window = WindUI:CreateWindow({
    Title = "YBA ALL-IN-ONE",
    Author = "Auto Farm · Protect · Collector",
    Folder = "YBAAllInOne",
    Icon = "swords",
    NewElements = true,
    HideSearchBar = true,
    Size = UDim2.fromOffset(620, 460),
    Topbar = {
        Height = 44,
        ButtonsType = "Mac",
    },
    OpenButton = {
        Title = "YBA 面板",
        CornerRadius = UDim.new(1, 0),
        StrokeThickness = 2,
        Enabled = true,
        Draggable = true,
        OnlyMobile = false,
        Scale = 0.5,
        Color = ColorSequence.new(
            Color3.fromHex("#7C3AED"),
            Color3.fromHex("#F43F5E")
        ),
    },
})

Window:Tag({
    Title = "v3.1",
    Icon = "shield",
    Color = Color3.fromHex("#1c1c1c"),
    Border = true,
})

-- ============ 标签页 ============
local FarmTab    = Window:Tab({ Title = "刷怪", Icon = "solar:sword-bold",        IconShape = "Square", Border = true })
local ItemTab    = Window:Tab({ Title = "物品", Icon = "solar:box-bold",         IconShape = "Square", Border = true })
local ProtectTab = Window:Tab({ Title = "防护", Icon = "solar:shield-bold",      IconShape = "Square", Border = true })
local ConfigTab  = Window:Tab({ Title = "设置", Icon = "solar:settings-bold",    IconShape = "Square", Border = true })

-- ============ 刷怪页 ============
do
    local S = FarmTab:Section({ Title = "刷怪控制", Desc = "自动传送 → 接任务 → 打怪 → 循环" })

    S:Toggle({
        Title = "启动刷怪",
        Desc = "总开关",
        Value = false,
        Callback = function(v)
            CFG.Enabled = v
            if v then task.spawn(PROTECT.Guard(farmLoop)) end
        end,
    })

    S:Toggle({
        Title = "自动按等级选任务",
        Desc = "取 ≤ 当前等级的最高任务",
        Value = true,
        Callback = function(v) CFG.AutoLevel = v end,
    })

    S:Dropdown({
        Title = "手动选任务",
        Values = (function()
            local t = {}
            for k in pairs(questInfo) do table.insert(t, k) end
            return t
        end)(),
        Value = nil,
        AllowNone = true,
        Callback = function(v)
            if v then CFG.SelectedQuest = v; CFG.AutoLevel = false end
        end,
    })

    S:Button({
        Title = "传送到任务 NPC",
        Icon = "target",
        Justify = "Center",
        Callback = function()
            local q = CFG.AutoLevel and pickQuest() or CFG.SelectedQuest
            if q then gotoQuestNPC(q) end
        end,
    })

    S:Button({
        Title = "立即对话",
        Icon = "message-circle",
        Justify = "Center",
        Callback = function()
            local q = CFG.AutoLevel and pickQuest() or CFG.SelectedQuest
            if q then acceptQuest(q) end
        end,
    })

    local S2 = FarmTab:Section({ Title = "战斗参数", Desc = "遁地 / 贴背 / 攻击节奏" })

    S2:Slider({
        Title = "下沉高度",
        Desc = "遁地深度（米）",
        Step = 1,
        Value = { Min = 5, Max = 30, Default = 15 },
        Callback = function(v) CFG.PlayerDist = v end,
    })

    S2:Slider({
        Title = "替身贴背距离",
        Step = 0.1,
        Value = { Min = 0.5, Max = 4, Default = 1.1 },
        Callback = function(v) CFG.BackOffset = v end,
    })

    S2:Slider({
        Title = "每轮打几只",
        Step = 1,
        Value = { Min = 1, Max = 20, Default = 5 },
        Callback = function(v) CFG.MobCount = v end,
    })

    S2:Slider({
        Title = "攻击间隔（秒）",
        Desc = "低于 0.15 容易被检测",
        Step = 0.01,
        Value = { Min = 0.15, Max = 1, Default = 0.2 },
        Callback = function(v) CFG.AttackDelay = v end,
    })
end

-- ============ 物品页 ============
do
    local S = ItemTab:Section({ Title = "自动收集", Desc = "按下方勾选项收集" })

    S:Toggle({
        Title = "启动自动收集",
        Value = false,
        Callback = function(v)
            CFG.ItemFarm = v
            if v then task.spawn(PROTECT.Guard(itemFarmLoop)) end
        end,
    })

    S:Slider({
        Title = "单件超时（秒）",
        Step = 10,
        Value = { Min = 30, Max = 300, Default = 120 },
        Callback = function(v) CFG.ItemTimeout = v end,
    })

    S:Button({
        Title = "扫描当前可捡物品",
        Icon = "search",
        Justify = "Center",
        Callback = function()
            local list = scanItems(nil)
            log("可捡 %d 件：", #list)
            for _, it in ipairs(list) do
                log("  - %s @ %s", it.name, tostring(it.cframe.Position))
            end
        end,
    })

    S:Button({
        Title = "一次性收集所有勾选项",
        Icon = "package",
        Justify = "Center",
        Callback = function()
            task.spawn(function() collectAllWanted() end)
        end,
    })

    -- 物品开关（每项一个 Section 下 Toggle）
    local items = {}
    for name in pairs(ITEM_CAPS) do table.insert(items, name) end
    table.sort(items)

    local S2 = ItemTab:Section({
        Title = "收集开关",
        Desc = "关闭 = 不捡（共 " .. #items .. " 种）",
        Box = true,
        Opened = true,
    })

    for _, name in ipairs(items) do
        S2:Toggle({
            Title = name,
            Desc = ("上限 %d"):format(ITEM_CAPS[name]),
            Value = true,
            Callback = function(v) WANT[name] = v end,
        })
    end
end

-- ============ 防护页 ============
do
    local S = ProtectTab:Section({ Title = "总开关", Desc = "关闭后所有防护失效" })

    S:Toggle({
        Title = "防风总开关",
        Desc = "被踢回归 / 反 AFK / 静音报错 / 随机化",
        Value = true,
        Callback = function(v)
            CFG.Protect = v
            log("防护：%s", v and "开启" or "关闭")
        end,
    })

    S:Toggle({
        Title = "行为随机化",
        Desc = "攻击间隔 ±35% 抖动",
        Value = true,
        Callback = function(v) CFG.Jitter = v and 0.35 or 0 end,
    })

    S:Toggle({
        Title = "隐藏脚本特征",
        Desc = "getgenv / getcallingscript 屏蔽",
        Value = true,
        Callback = function(v) CFG.HideTrace = v end,
    })

    local S2 = ProtectTab:Section({ Title = "反挂机", Desc = "Idled 自动响应 + 定时微动" })
    S2:Toggle({
        Title = "反 AFK",
        Value = true,
        Callback = function(v) CFG.AntiAfk = v end,
    })
    S2:Slider({
        Title = "最小间隔（秒）",
        Step = 5,
        Value = { Min = 10, Max = 60, Default = 25 },
        Callback = function(v) CFG.AntiAfkMin = v end,
    })
    S2:Slider({
        Title = "最大间隔（秒）",
        Step = 5,
        Value = { Min = 30, Max = 120, Default = 45 },
        Callback = function(v) CFG.AntiAfkMax = v end,
    })

    local S3 = ProtectTab:Section({ Title = "被踢自动回归", Desc = "检测到踢出/掉线后自动重连" })
    S3:Toggle({
        Title = "被踢自动回归",
        Value = true,
        Callback = function(v) CFG.AutoRejoin = v end,
    })
    S3:Dropdown({
        Title = "回归方式",
        Values = {
            { Title = "rejoin - 原地重连", Callback = function() CFG.RejoinMode = "rejoin" end },
            { Title = "hop - 换服务器",      Callback = function() CFG.RejoinMode = "hop"    end },
            { Title = "place - 回主游戏",   Callback = function() CFG.RejoinMode = "place"  end },
        },
        Value = nil,
        AllowNone = true,
    })
    S3:Slider({
        Title = "重连上限",
        Desc = "防死循环被踢",
        Step = 1,
        Value = { Min = 5, Max = 50, Default = 20 },
        Callback = function(v) CFG.MaxRejoin = v end,
    })
    S3:Slider({
        Title = "重连延迟（秒）",
        Step = 1,
        Value = { Min = 1, Max = 15, Default = 3 },
        Callback = function(v) CFG.RejoinDelay = v end,
    })

    local S4 = ProtectTab:Section({ Title = "静音 / 崩溃保护", Desc = "吞掉报错弹窗" })
    S4:Toggle({
        Title = "静音错误",
        Desc = "吞掉 error / warn",
        Value = true,
        Callback = function(v) CFG.MuteErrors = v end,
    })
    S4:Toggle({
        Title = "拦截崩溃弹窗",
        Desc = "FuncLib.pcall",
        Value = true,
        Callback = function(v) CFG.MuteFuncLib = v end,
    })

    local S5 = ProtectTab:Section({ Title = "周期休息", Desc = "降低行为特征" })
    S5:Slider({
        Title = "休息间隔（秒）",
        Step = 30,
        Value = { Min = 60, Max = 900, Default = 300 },
        Callback = function(v) CFG.RestEvery = v end,
    })
    S5:Slider({
        Title = "休息时长（秒）",
        Step = 5,
        Value = { Min = 5, Max = 60, Default = 15 },
        Callback = function(v) CFG.RestDuration = v end,
    })

    local S6 = ProtectTab:Section({ Title = "诊断", Desc = "测试 / 日志" })
    S6:Button({
        Title = "立即测试防护",
        Icon = "flask-conical",
        Justify = "Center",
        Callback = function()
            log("防护总开关=%s 反AFK=%s 自动回归=%s 模式=%s",
                tostring(CFG.Protect), tostring(CFG.AntiAfk),
                tostring(CFG.AutoRejoin), CFG.RejoinMode)
        end,
    })
    S6:Button({
        Title = "查看错误日志",
        Icon = "file-text",
        Justify = "Center",
        Callback = function()
            local n = PROTECT.DumpErrors()
            log("共 %d 条", n)
        end,
    })
end

-- ============ 设置页 ============
do
    local S = ConfigTab:Section({ Title = "关于", Desc = "YBA ALL-IN-ONE" })
    S:Section({
        Title = "自动刷怪 · 物品收集 · 反检测防护",
        TextSize = 16,
        TextTransparency = 0.35,
    })
    S:Section({
        Title = "参考 WHITE-HUB-V2 真实实现\nUI 用 WindUI (v1.6.x)\n快捷键：右上角按钮开关窗口",
        TextSize = 14,
        TextTransparency = 0.45,
    })

    ConfigTab:Button({
        Title = "重置所有防护默认值",
        Icon = "rotate-ccw",
        Justify = "Center",
        Callback = function()
            CFG.Protect = true
            CFG.AntiAfk = true
            CFG.AutoRejoin = true
            CFG.MuteErrors = true
            CFG.MuteFuncLib = true
            CFG.HideTrace = true
            CFG.Jitter = 0.35
            CFG.RejoinMode = "hop"
            log("已重置")
        end,
    })
end

log("加载完成 · WindUI 已就绪")

-- UI 建完，现在才开启静音（启动阶段保持不静音，方便排查）
PROTECT.EnableMute()
