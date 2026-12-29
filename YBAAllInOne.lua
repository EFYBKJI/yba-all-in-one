--[[
============================================================
  YBA ALL-IN-ONE  v4.0
  ----------------------------------------------------------
  Auto Farm · Item Collector · Auto Sell · Protect
  参考: WHITE-HUB-V2 (CombatFarm.lua / Farm.lua / AutoPrestige.lua / Inventory.lua)
  UI  : WindUI (外部库)
============================================================
--]]

local SCRIPT_VERSION = "v4.6-20261228"
print("[YBA] ==========================================")
print("[YBA] YBA ALL-IN-ONE " .. SCRIPT_VERSION .. " 启动")
print("[YBA] ==========================================")

repeat task.wait(1) until game:IsLoaded()

local Players           = game:GetService("Players")
local Workspace         = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local CoreGui           = game:GetService("CoreGui")
local VirtualUser       = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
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

local function refreshChar(c)
    Char = c or Player.Character
    if not Char then return end
    HRP      = Char:WaitForChild("HumanoidRootPart", 10) or HRP
    RemoteFn = Char:WaitForChild("RemoteFunction", 10) or RemoteFn
    RemoteEv = Char:WaitForChild("RemoteEvent", 10) or RemoteEv
end

Player.CharacterAdded:Connect(function(c)
    task.wait(1)
    refreshChar(c)
end)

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
    -- ★ 速度（你重点要的）
    FollowSpeed = 0.05,      -- 跟随怪的位置刷新间隔（越小越快）
    AttackBurst = 1,         -- 每次循环攻击几次（1=正常）
    FollowEachFrame = true,  -- 每帧都贴背（true=最快）
    LoopDelay   = 3,
    Skills      = {},
    SelectedQuest = "",

    -- 物品
    ItemFarm    = false,
    ItemTimeout = 120,
    ItemReach   = 0.6,
    -- 收集方式: "teleport"(传送逐个) | "sweep"(横着扫) | "hop"(跳着收)
    CollectMode = "teleport",   -- 收集模式: teleport / sweep / hop
    -- ★ 传送方式（玩家可选）
    --   "fly"    = 平滑飞行（TweenService，最防检测）
    --   "coord"  = 直接坐标瞬移（最快，但可能被检测）
    --   "drop"   = 高处下落传送（先传天上再落下来，学别人的）
    TeleportMode = "fly",
    DropHeight = 80,            -- 高空下落模式：从多高开始掉

    -- ★ 安全区（没有目标物品时去这儿躲）
    SafeSpot    = CFrame.new(978, -42, -49),
    SafeMode    = "sky",        -- "sky" 天上躲 / "spot" 固定点
    SkyHeight   = 500,          -- 天上躲避的高度

    -- 自动出售
    AutoSell    = false,
    SellWhenFull = true,     -- 某物品到上限就卖
    SellInterval = 60,       -- 每隔多少秒尝试卖一次
    MerchantName = "ShiftPlox, The Travelling Merchant",

    -- 防护
    Protect     = true,
    AntiAfk     = true,
    AntiAfkMin  = 25,
    AntiAfkMax  = 45,
    AutoRejoin  = true,
    RejoinMode  = "hop",
    MainPlaceId = 2809202155,
    MaxRejoin   = 20,
    RejoinDelay = 3,
    MuteErrors  = true,
    MuteFuncLib = true,
    HideTrace   = true,
    Jitter      = 0.35,
    RestEvery   = 300,
    RestDuration= 15,

    -- 平滑飞行（照抄 MYSCRIPT 的 VIRTUAL CFRAME BYPASS）
    UseFly      = true,      -- 用 TweenService 平滑飞行代替瞬移
    FlySpeed    = 150,       -- 飞行速度 studs/s（默认 150，MYSCRIPT 同款）

    -- 行为风控（防被检测违规踢）
    Throttle    = true,      -- 限速：两次传送之间要有间隔
    MinTeleportGap = 0.8,    -- 两次传送最小间隔（秒）
    MaxTeleportPerMin = 30,  -- 每分钟最多传送到几次
    DipOnTeleport = true,    -- 传送时下沉一下，避免"瞬移"特征
    DipDepth    = 4,         -- 下沉深度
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
--  3. 物品表（英文名 + 中文名）
-- ============================================================
local ITEM_CAPS = {
    ["Gold Coin"]                      = { cap = 45, zh = "金币" },
    ["Rokakaka"]                       = { cap = 25, zh = "洛卡卡卡" },
    ["Pure Rokakaka"]                  = { cap = 10, zh = "纯洛卡卡卡" },
    ["Mysterious Arrow"]               = { cap = 25, zh = "神秘箭" },
    ["Diamond"]                        = { cap = 30, zh = "钻石" },
    ["Ancient Scroll"]                 = { cap = 10, zh = "古代卷轴" },
    ["Caesar's Headband"]              = { cap = 10, zh = "凯撒的头带" },
    ["Stone Mask"]                     = { cap = 10, zh = "石鬼面" },
    ["Rib Cage of The Saint's Corpse"] = { cap = 20, zh = "圣人的肋骨" },
    ["Quinton's Glove"]                = { cap = 10, zh = "昆顿的手套" },
    ["Zeppeli's Hat"]                  = { cap = 10, zh = "齐贝林的帽子" },
    ["Lucky Arrow"]                    = { cap = 10, zh = "幸运箭" },
    ["Lucky Stone Mask"]               = { cap = 10, zh = "幸运石鬼面" },
    ["Clackers"]                       = { cap = 10, zh = "响板" },
    ["Steel Ball"]                     = { cap = 10, zh = "钢球" },
    ["Dio's Diary"]                    = { cap = 10, zh = "迪奥的日记" },
}

-- 收集开关（默认全收）
local WANT = {}
-- 出售开关（默认全卖）
local SELL = {}
for k in pairs(ITEM_CAPS) do
    WANT[k] = true
    SELL[k] = true
end

-- ============================================================
--  4. 防护模块
-- ============================================================
local PROTECT = {}
local _errLog = {}

local kicked = false
local rejoinCount = 0

-- ============================================================
--  4.5 自动重载：被踢后下次进服自动恢复脚本
--  ----------------------------------------------------------
--  用执行器的 queue_on_teleport 注册"下次进服自动执行"的代码。
--  这样被踢（267/ErrorPrompt/断线）之后，重新进服会自动跑脚本，
--  不需要玩家手动再执行一次。
-- ============================================================

local AUTOLOAD_URL = "https://raw.githubusercontent.com/EFYBKJI/yba-all-in-one/main/YBAAllInOne.lua"

local function getQueueFunc()
    local funcs = {
        queue_on_teleport,
        syn and syn.queue_on_teleport,
        fluxus and fluxus.queue_on_teleport,
        krnl and krnl.queue_on_teleport,
        getgenv and getgenv().queue_on_teleport,
        Oxygen and Oxygen.queue_on_teleport,
        Codex and Codex.queue_on_teleport,
        is_sirhurt_closure and queue_on_teleport,
    }
    for _, f in ipairs(funcs) do
        if type(f) == "function" then return f end
    end
    return nil
end

local _pendingReload = false

local function queueAutoReload()
    local qf = getQueueFunc()
    if not qf then
        log("[重载] 执行器不支持 queue_on_teleport，跳过")
        return false
    end
    local code = ('loadstring(game:HttpGet("%s?v=" .. os.time()))()'):format(AUTOLOAD_URL)
    local ok = pcall(function() qf(code) end)
    if ok then
        _pendingReload = true
        log("[重载] 已注册：下次进服自动执行脚本")
    else
        log("[重载] queue_on_teleport 调用失败")
    end
    return ok
end

-- 启动时就注册（这样即使不是被踢，正常换服也能恢复）
if CFG.Protect and CFG.AutoRejoin then
    task.spawn(function()
        task.wait(3)
        queueAutoReload()
    end)
end

local function doRejoin(reason)
    if not CFG.Protect or not CFG.AutoRejoin then return end
    -- 被踢前重新注册一次（确保下次进服自动恢复）
    pcall(queueAutoReload)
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

-- 4.7.5 传送限速器（防行为风控）
PROTECT._tpTimes = {}
PROTECT.CanTeleport = function()
    if not CFG.Throttle then return true end
    local now = tick()
    -- 清掉一分钟前的记录
    local kept = {}
    for _, t in ipairs(PROTECT._tpTimes) do
        if now - t < 60 then table.insert(kept, t) end
    end
    PROTECT._tpTimes = kept

    -- 次数超限？
    if #PROTECT._tpTimes >= CFG.MaxTeleportPerMin then
        return false
    end
    -- 距离上次太近？
    local last = PROTECT._tpTimes[#PROTECT._tpTimes]
    if last and (now - last) < CFG.MinTeleportGap then
        return false
    end
    return true
end

PROTECT.RecordTeleport = function()
    table.insert(PROTECT._tpTimes, tick())
end

-- 带限速的传送（推荐所有传送都走这个）
PROTECT.Teleport = function(cf)
    if not cf then return false end
    if not PROTECT.CanTeleport() then
        task.wait(0.3)
        if not PROTECT.CanTeleport() then return false end
    end
    -- 下沉一下再传（躲开"瞬移"检测）
    if CFG.DipOnTeleport and HRP then
        local dip = HRP.CFrame - Vector3.new(0, CFG.DipDepth, 0)
        pcall(function() HRP.CFrame = dip end)
        task.wait(0.05)
    end
    pcall(function() HRP.CFrame = cf end)
    PROTECT.RecordTeleport()
    return true
end

PROTECT.Jitter = function(base)
    if not CFG.Protect then return base end
    local f = 1 + (math.random() * 2 - 1) * CFG.Jitter
    return math.max(0.1, base * f)
end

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

PROTECT.SetupAntiAfk()
PROTECT.SetupKickListener()
PROTECT.SetupHideTrace()
PROTECT.SetupFeatureBlock()
PROTECT.SetupRest()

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

-- ============================================================
--  5.05 经验读取（打一只怪 +10 exp）
--  ----------------------------------------------------------
--    YBA 的 PlayerStats 里通常有 Exp / Experience / Level 等字段
--    自动探测存在的字段，读不到就返回 nil
-- ============================================================
local _expField = nil

local function findExpField()
    if _expField then return _expField end
    local s = Player:FindFirstChild("PlayerStats")
    if not s then return nil end
    for _, name in ipairs({"Exp", "Experience", "EXP", "XP", "TotalExp"}) do
        local f = s:FindFirstChild(name)
        if f then _expField = f; return f end
    end
    return nil
end

local function getExp()
    local f = findExpField()
    if not f then return nil end
    local ok, v = pcall(function() return tonumber(f.Value) end)
    return ok and v or nil
end

-- 经验是否增加（用来判断怪有没有被打死）
local function expIncreased(before)
    local now = getExp()
    if not now or not before then return false end
    return now > before
end

-- ============================================================
--  5.1 传送：虚拟 CFrame 平滑飞行（照抄 MYSCRIPT 的 bypass 方案）
--      ----------------------------------------------------------
--      为什么不用瞬移：瞬移（直接改 HRP.CFrame）会被服务端的位置
--      校验判定为"异常位移"。MYSCRIPT 的做法是用 TweenService 在
--      一个 CFrameValue 上做线性插值，然后每帧 Heartbeat 把 HRP
--      贴到插值结果上 —— 位移是连续的，不触发瞬移检测。
-- ============================================================

local _flight = nil          -- 当前飞行状态
local _bannedCoords = {}     -- 已捡过的坐标（防重复传送）
local BAN_TTL = 45           -- 黑名单 45 秒过期（照抄 MYSCRIPT）
local _lastCacheRefresh = 0
local CACHE_REFRESH_INTERVAL = 1.25

local TweenService = game:GetService("TweenService")

-- 清理飞行
local function cleanupFlight()
    if not _flight then return end
    pcall(function() if _flight.tween then _flight.tween:Cancel() end end)
    pcall(function() if _flight.conn then _flight.conn:Disconnect() end end)
    pcall(function() if _flight.cframeValue then _flight.cframeValue:Destroy() end end)
    _flight = nil
end

-- 坐标黑名单（防重复跳同一个点）
local function banCoord(pos)
    table.insert(_bannedCoords, { pos = pos, time = tick() })
end

local function isCoordBanned(pos)
    local now = tick()
    for i = #_bannedCoords, 1, -1 do
        if now - _bannedCoords[i].time > BAN_TTL then
            table.remove(_bannedCoords, i)
        end
    end
    for _, e in ipairs(_bannedCoords) do
        if (pos - e.pos).Magnitude < 3 then return true end
    end
    return false
end

-- 速度（studs/s）—— 照抄 MYSCRIPT 的 FlySpeed 概念
local function getFlySpeed()
    return CFG.FlySpeed or 150
end

-- ★ 核心：平滑飞过去（不瞬移）
--    返回 true = 到了
local function flyTo(targetCF, timeout)
    if not HRP or not targetCF then return false end

    cleanupFlight()

    local char = Player.Character
    local hrp  = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end

    local cframeValue = Instance.new("CFrameValue")
    cframeValue.Name = "YBA_VirtualCFrame"
    cframeValue.Value = hrp.CFrame
    cframeValue.Parent = Player

    local dist = (targetCF.Position - hrp.Position).Magnitude
    local travelTime = math.max(dist / getFlySpeed(), 0.05)

    local tween = TweenService:Create(
        cframeValue,
        TweenInfo.new(travelTime, Enum.EasingStyle.Linear),
        { Value = targetCF }
    )

    local conn = RunService.Heartbeat:Connect(function()
        if not char or not char.Parent then return end
        local curHRP = char:FindFirstChild("HumanoidRootPart")
        if not curHRP or not cframeValue.Parent then return end

        curHRP.CFrame = cframeValue.Value
        -- 清零速度：否则角色会继续滑
        curHRP.AssemblyLinearVelocity  = Vector3.zero
        curHRP.AssemblyAngularVelocity = Vector3.zero

        -- noclip：飞行中穿墙
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part ~= curHRP then
                part.CanCollide = false
            end
        end
    end)

    _flight = { cframeValue = cframeValue, tween = tween, conn = conn }

    local finished = false
    tween.Completed:Once(function() finished = true end)
    tween:Play()

    local t0 = tick()
    local maxWait = timeout or (travelTime + 5)

    while not finished do
        if tick() - t0 > maxWait then
            cleanupFlight()
            return false
        end
        if not _flight then return false end
        local cur = Player.Character
        if not cur or not cur:FindFirstChild("HumanoidRootPart") then
            cleanupFlight()
            return false
        end
        RunService.Heartbeat:Wait()
    end

    cleanupFlight()
    return true
end

-- ★ 硬传送：直接改 CFrame（用于 NPC 对话 / 快速定位）
--    MYSCRIPT 的"虚拟CFrame"方案是给物品拾取用的（防瞬移检测）
--    NPC 对话不需要平滑飞 —— 你要求"直接坐标传过去"
local function hardTeleport(cf)
    if not HRP or not cf then return false end
    -- 走限速（防止整体传送频率异常）
    if PROTECT and PROTECT.CanTeleport then
        if not PROTECT.CanTeleport() then
            task.wait(0.25)
        end
    end
    local ok = pcall(function() HRP.CFrame = cf end)
    if PROTECT and PROTECT.RecordTeleport then PROTECT.RecordTeleport() end
    return ok
end

-- ============================================================
--  5.2 三种传送方式（玩家可选）
--  ----------------------------------------------------------
--    fly   = 平滑飞行（TweenService，最防检测）
--    coord = 直接坐标瞬移（最快，但有检测风险）
--    drop  = 高空下落（先传天上，再掉下来 —— 你看到别人那个做法）
-- ============================================================

-- 高空下落：先传送到目标正上方，然后自由落体到目标
local function dropTeleport(targetCF)
    if not HRP or not targetCF then return false end
    local char = Player.Character
    local hrp  = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end

    local pos = targetCF.Position
    local skyCF = CFrame.new(pos.X, pos.Y + (CFG.DropHeight or 80), pos.Z)

    -- ① 先到天上
    pcall(function() hrp.CFrame = skyCF end)
    task.wait(0.15)

    -- ② 让角色自由落下（重力会带下去）
    local t0 = tick()
    local arrived = false
    while tick() - t0 < 4 do
        local cur = char:FindFirstChild("HumanoidRootPart")
        if not cur then break end
        if (cur.Position - pos).Magnitude < 4 then
            arrived = true
            break
        end
        task.wait(0.05)
    end

    -- ③ 落到附近就算到了；没到就再直接落一次
    if not arrived then
        local cur = char:FindFirstChild("HumanoidRootPart")
        if cur then pcall(function() cur.CFrame = targetCF end) end
    end
    return true
end

-- 普通传送（按玩家选择的 CFG.TeleportMode 分发）
local function teleport(cf)
    if not HRP or not cf then return false end

    local mode = CFG.TeleportMode or "fly"

    if mode == "fly" then
        return flyTo(cf)
    elseif mode == "coord" then
        return hardTeleport(cf)
    elseif mode == "drop" then
        return dropTeleport(cf)
    end

    -- 兜底走飞行
    return flyTo(cf)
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

local function getMoney()
    local ok, v = pcall(function() return Player.PlayerStats.Money.Value end)
    return ok and v or 0
end

-- ============================================================
--  6. 通用点击工具（对话 / 选项都要用）
--     - firesignal 优先
--     - VirtualInputManager 物理点击兜底
--     - 两者都失败则返回 false
-- ============================================================
local function clickGuiButton(btn)
    if not btn then return false end
    local ok = false

    -- 方法 1：firesignal
    if typeof(firesignal) == "function" then
        pcall(function()
            firesignal(btn.MouseButton1Click)
            if btn.Activated then firesignal(btn.Activated) end
        end)
        ok = true
    end

    -- 方法 2：物理点击（屏幕坐标）
    pcall(function()
        local pos  = btn.AbsolutePosition
        local size = btn.AbsoluteSize
        if size.X > 0 and size.Y > 0 then
            local x = pos.X + size.X / 2
            local y = pos.Y + size.Y / 2
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true,  game, 1)
            task.wait(0.05)
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
            ok = true
        end
    end)

    return ok
end

-- 点"继续"推进对话
local function advanceDialogue(dlg)
    dlg = dlg or (Player.PlayerGui and Player.PlayerGui:FindFirstChild("DialogueGui"))
    if not dlg then return false end

    -- 1) ClickContinue 按钮
    local cc = dlg:FindFirstChild("ClickContinue", true)
    if cc and cc:IsA("GuiButton") and cc.Visible then
        clickGuiButton(cc)
        return true
    end

    -- 2) 物理点屏幕中央偏下（YBA 的对话推进）
    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(0, 8, 0, true, nil, 1)
        task.wait(0.04)
        VirtualInputManager:SendMouseButtonEvent(0, 8, 0, false, nil, 1)
    end)
    return false
end

-- 等待并点击某个选项（Option1 / Option6 / 文本匹配）
local function waitAndClickOption(targetName, timeout, fallbackText)
    timeout = timeout or 5
    local t0 = tick()
    while tick() - t0 < timeout do
        local dlg = Player.PlayerGui and Player.PlayerGui:FindFirstChild("DialogueGui")
        if dlg then
            local opts = dlg:FindFirstChild("Options", true)
            if opts and #opts:GetChildren() > 0 then
                -- 1) 精确名字
                local opt = opts:FindFirstChild(targetName)
                if opt then
                    local btn = opt:IsA("GuiButton") and opt or opt:FindFirstChildWhichIsA("GuiButton", true)
                    if btn and btn.Visible ~= false then
                        clickGuiButton(btn)
                        return true
                    end
                end
                -- 2) 文本匹配
                if fallbackText then
                    for _, c in ipairs(opts:GetChildren()) do
                        local btn = c:IsA("GuiButton") and c or c:FindFirstChildWhichIsA("GuiButton", true)
                        if btn and btn.Visible ~= false then
                            local txt = btn:IsA("TextButton") and btn.Text or ""
                            if txt:lower():find(fallbackText:lower(), 1, true) then
                                clickGuiButton(btn)
                                return true
                            end
                        end
                    end
                end
                -- 3) Option6 特殊：点最后一个
                if targetName == "Option6" then
                    local kids = opts:GetChildren()
                    local last = kids[#kids]
                    if last then
                        local btn = last:IsA("GuiButton") and last or last:FindFirstChildWhichIsA("GuiButton", true)
                        if btn and btn.Visible ~= false then
                            clickGuiButton(btn)
                            return true
                        end
                    end
                end
            end
            advanceDialogue(dlg)
        end
        task.wait(0.15)
    end
    return false
end

-- ============================================================
--  7. 按等级选任务
-- ============================================================
-- ============================================================
--  6.5 提示通知（右下角）
-- ============================================================
local _notifyGui = nil

local function notify(title, content, color)
    pcall(function()
        if not _notifyGui then
            local sg = Instance.new("ScreenGui")
            sg.Name = "YBA_Notify"
            sg.ResetOnSpawn = false
            sg.Parent = Player:WaitForChild("PlayerGui")
            _notifyGui = sg
        end
        local frame = Instance.new("Frame")
        frame.Size = UDim2.new(0, 260, 0, 62)
        frame.Position = UDim2.new(1, -280, 1, -90)
        frame.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
        frame.BackgroundTransparency = 0.1
        frame.BorderSizePixel = 0
        frame.Parent = _notifyGui

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 8)
        corner.Parent = frame

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(1, -16, 0, 22)
        t.Position = UDim2.new(0, 8, 0, 6)
        t.BackgroundTransparency = 1
        t.Text = title
        t.TextColor3 = color or Color3.fromRGB(255, 200, 60)
        t.TextSize = 15
        t.Font = Enum.Font.GothamBold
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Parent = frame

        local c = Instance.new("TextLabel")
        c.Size = UDim2.new(1, -16, 0, 30)
        c.Position = UDim2.new(0, 8, 0, 28)
        c.BackgroundTransparency = 1
        c.Text = content
        c.TextColor3 = Color3.fromRGB(220, 220, 220)
        c.TextSize = 13
        c.Font = Enum.Font.Gotham
        c.TextXAlignment = Enum.TextXAlignment.Left
        c.TextWrapped = true
        c.Parent = frame

        task.delay(4, function()
            pcall(function() frame:Destroy() end)
        end)
    end)
end

-- ============================================================
--  6.6 等级检测：任务要求 vs 当前等级
-- ============================================================
local function checkQuestLevel(questName)
    local lv = getLevel()
    local req = tonumber(questName:match("Lvl%.%s*(%d+)"))
    if not req then return true, lv, 0 end
    if lv < req then
        return false, lv, req
    end
    return true, lv, req
end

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
--  8. 传送到任务 NPC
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

    hardTeleport(targetCF + Vector3.new(0, 3, 0))
    task.wait(0.4)
    log("已传送到 NPC: %s", questName)
    return true
end

-- ============================================================
--  9. 自动对话接任务（含"点击弹出对话框"这一步）
-- ============================================================
-- ============================================================
--  9.5 模拟键盘互动（长按 E）—— 对话弹出主通道
-- ============================================================
-- YBA 的 NPC 用 ProximityPrompt，需要「站到范围里 + 按住 E」才会弹对话框。
-- fireproximityprompt 只是执行器跳过的函数，有些情况服务端不认。
-- 所以这里用 VirtualInputManager 真的模拟键盘按 E（长按）。

local PROX_KEY = Enum.KeyCode.E          -- 互动键（Roblox 默认 E）
local PROX_HOLD = 0.35                    -- 长按秒数

-- 找 NPC 身上的 ProximityPrompt
-- 找 NPC 的 ProximityPrompt（多层兜底）
local function findPromptFor(questName)
    local dialogues = Workspace:FindFirstChild("Dialogues")
    if dialogues then
        local node = dialogues:FindFirstChild(questName, true)
        if node then
            local p = node:FindFirstChildWhichIsA("ProximityPrompt", true)
            if p then return p end
        end
    end

    -- 兜底 1：直接用 questName 在 workspace 里搜索
    local direct = Workspace:FindFirstChild(questName, true)
    if direct then
        local p = direct:FindFirstChildWhichIsA("ProximityPrompt", true)
        if p then return p end
    end

    -- 兜底 2：按 Dialogues 里 Dialogue.Value 的值去找 NPC
    if dialogues then
        local node = dialogues:FindFirstChild(questName, true)
        if node then
            local dv = node:FindFirstChild("Dialogue", true)
            if dv and dv.Value then
                local npcName = tostring(dv.Value)
                local living = Workspace:FindFirstChild("Living")
                if living then
                    local npc = living:FindFirstChild(npcName, true)
                    if npc then
                        local p = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
                        if p then return p end
                    end
                end
                -- 再全局搜
                local found = Workspace:FindFirstChild(npcName, true)
                if found then
                    return found:FindFirstChildWhichIsA("ProximityPrompt", true)
                end
            end
        end
    end

    -- 兜底 3：遍历 workspace 所有 ProximityPrompt，找 ObjectText 匹配的
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("ProximityPrompt") then
            local ot = tostring(obj.ObjectText or "")
            if ot ~= "" and (ot:find(questName, 1, true) or questName:find(ot, 1, true)) then
                return obj
            end
        end
    end
    return nil
end

-- 用真实键盘事件按 E（先按下、保持 HoldDuration、再松开）
local function pressInteractKey(hold)
    hold = hold or PROX_HOLD
    pcall(function()
        VirtualInputManager:SendKeyEvent(true,  PROX_KEY, false, game)  -- 按下
    end)
    task.wait(hold)
    pcall(function()
        VirtualInputManager:SendKeyEvent(false, PROX_KEY, false, game)  -- 松开
    end)
end

-- 尝试用键盘把对话框顶出来；成功返回 true
-- 逻辑：站在 NPC 附近 → 连按 3 次 E（每次间隔 0.6~1.0s）→ 看 DialogueGui 在不在
-- 找到 prompt 的世界位置（不管挂在 BasePart 还是 Model 上）
local function getPromptCFrame(prompt)
    if not prompt then return nil end
    local p = prompt.Parent
    -- 情况 1：prompt 直接挂在 BasePart
    if p and p:IsA("BasePart") then return p.CFrame end
    -- 情况 2：挂在 Model 上，找 HumanoidRootPart 或 PrimaryPart
    if p and p:IsA("Model") then
        local h = p:FindFirstChild("HumanoidRootPart") or p.PrimaryPart
        if h then return h.CFrame end
        for _, c in ipairs(p:GetDescendants()) do
            if c:IsA("BasePart") then return c.CFrame end
        end
    end
    -- 情况 3：更深的嵌套，向上找
    local cur = p
    while cur and cur ~= Workspace do
        if cur:IsA("Model") then
            local h = cur:FindFirstChild("HumanoidRootPart") or cur.PrimaryPart
            if h then return h.CFrame end
        end
        cur = cur.Parent
    end
    return nil
end

local function openDialogueByKey(prompt, questName)
    -- 先确保站进了 prompt 的激活范围（用 hardTeleport 直达）
    if prompt then
        local targetCF = getPromptCFrame(prompt)
        if targetCF and HRP then
            local d = (HRP.Position - targetCF.Position).Magnitude
            local maxD = prompt.MaxActivationDistance or 8
            log("[%s] NPC 距离 %.1f（激活距离 %.1f）", questName, d, maxD)
            if d > maxD * 0.7 then
                -- 直接坐标传送（不走平滑飞行，否则等太久）
                hardTeleport(targetCF + Vector3.new(0, 3, 0))
                task.wait(0.35)
                log("[%s] 已传送到 NPC", questName)
            end
        end
    end

    -- 先试执行器 API（最快；HoldDuration=0 时直接成功）
    if prompt then
        pcall(function() fireproximityprompt(prompt) end)
        task.wait(0.25)
        if Player.PlayerGui:FindFirstChild("DialogueGui") then
            log("[%s] fireproximityprompt 成功弹框", questName)
            return true
        end
    end

    -- fireproximityprompt 不够 → 真的长按 E，连按 3 次
    for i = 1, 3 do
        pressInteractKey(PROX_HOLD)
        task.wait(0.6 + math.random() * 0.4)
        if Player.PlayerGui:FindFirstChild("DialogueGui") then
            log("[%s] 长按 E 第 %d 次成功弹框", questName, i)
            return true
        end
    end

    -- 再兜底：直接用 RemoteEvent PromptTriggered
    pcall(function()
        if RemoteEv then
            RemoteEv:FireServer("PromptTriggered", prompt)
        end
    end)
    task.wait(0.3)
    if Player.PlayerGui:FindFirstChild("DialogueGui") then
        log("[%s] PromptTriggered 成功弹框", questName)
        return true
    end

    return false
end

-- ============================================================
--  9. 自动对话接任务
--    步骤：键盘按 E 弹框 → 点「继续」推进 → 点选项接任务
-- ============================================================
local function acceptQuest(questName)
    local dialogues = Workspace:FindFirstChild("Dialogues")
    local dlgNode   = dialogues and dialogues:FindFirstChild(questName, true)
    if not dlgNode then return false end

    local dlgVal = dlgNode:FindFirstChild("Dialogue", true)
    if not dlgVal then return false end
    local npcDialogue = dlgVal.Value

    local beforeP, beforeM = readQuest()
    local prompt = findPromptFor(questName)

    log("[%s] 开始对话：prompt=%s npc=%s",
        questName, tostring(prompt ~= nil), tostring(npcDialogue))

    -- 先检查 Dialogues 里有没有这个节点
    local dlgRow = Workspace:FindFirstChild("Dialogues")
    if dlgRow then
        log("[%s] Dialogues 有 %d 个子项", questName, #dlgRow:GetChildren())
    else
        log("[%s] ⚠ workspace.Dialogues 不存在！", questName)
    end

    -- ===== 第 0 步：弹出对话框（键盘按 E 为主）=====
    if not openDialogueByKey(prompt, questName) then
        log("[%s] 对话框未弹出，继续尝试远程推进", questName)
    else
        log("[%s] 对话框已弹出 ✓", questName)
    end

    local dlgCheck = Player.PlayerGui:FindFirstChild("DialogueGui")
    log("[%s] DialogueGui=%s", questName, tostring(dlgCheck ~= nil))

    -- ===== 第 1 步：先用 GUI 点击（最接近真人）=====
    local gui = Player.PlayerGui:FindFirstChild("DialogueGui")
    if gui then
        for i = 1, 12 do
            -- 优先点选项（接任务）
            local clickedOpt = waitAndClickOption("Option1", 1.2, "accept")
            if not clickedOpt then
                -- 没选项就点"继续"
                advanceDialogue(gui)
            end
            task.wait(0.15)

            -- 点完看任务有没有被接
            local p, m = readQuest()
            if (m or 0) > 0 and (p ~= beforeP or m ~= beforeM) then
                log("[%s] 对话成功（GUI 点击）", questName)
                return true
            end

            -- 对话窗口关了就是走完了
            if not Player.PlayerGui:FindFirstChild("DialogueGui") then
                local p2, m2 = readQuest()
                if (m2 or 0) > 0 then
                    log("[%s] 对话完成（窗口已关闭）", questName)
                    return true
                end
                break
            end
        end
    end

    -- ===== 第 2 步：Remote 兜底 =====
    for i = 1, 10 do
        pcall(function()
            if RemoteEv then
                RemoteEv:FireServer("EndDialogue", {
                    ["NPC"] = npcDialogue, ["Dialogue"] = "Dialogue" .. i, ["Option"] = "Option1",
                })
            end
        end)
        task.wait(0.08)
        local p, m = readQuest()
        if (m or 0) > 0 and (p ~= beforeP or m ~= beforeM) then
            log("[%s] 对话成功（Remote）", questName)
            return true
        end
    end

    log("[%s] 对话失败", questName)
    return false
end

-- ============================================================
--  10. 替身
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
--  11. 找最近的怪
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

-- 按名字找所有存活的怪（用于"不丢失目标"）
local function findAllEnemies(name)
    local living = Workspace:FindFirstChild("Living")
    local out = {}
    if not living then return out end
    for _, npc in pairs(living:GetChildren()) do
        if npc.Name == name then
            local nh = npc:FindFirstChild("HumanoidRootPart")
            local h  = npc:FindFirstChildWhichIsA("Humanoid")
            if nh and h and h.Health > 0 then
                table.insert(out, { model = npc, hrp = nh, hum = h })
            end
        end
    end
    return out
end

-- ============================================================
--  12. 战斗核心（实时跟随目标，不丢怪）
-- ============================================================
local function killEnemy(enemyName)
    local enemy = findEnemy(enemyName)
    if not enemy then return false end

    local oldPos = HRP.CFrame
    local standPart = ensureStand()
    if not standPart then
        log("替身召唤失败，使用无替身模式")
    end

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

    -- ★ 经验检测：打一只 +10 exp，用来判断怪打死
    local expBefore = getExp()

    local startT = tick()
    while CFG.Enabled and tick() - startT < 60 and not killed do
        -- 经验涨了 → 说明怪已经死了
        if expIncreased(expBefore) then
            killed = true
            log("经验 +%d，怪已死", (getExp() or 0) - (expBefore or 0))
            break
        end
        -- 每次都重新找最近的活怪（不丢失目标）
        local all = findAllEnemies(enemyName)
        if #all == 0 then killed = true break end

        -- 选距离最近的
        local best = all[1]
        local bestD = math.huge
        for _, e in ipairs(all) do
            local d = (HRP.Position - e.hrp.Position).Magnitude
            if d < bestD then bestD, best = d, e end
        end

        local eHRP = best.hrp
        local eHum = best.hum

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

        -- 攻击（可以一次打多次，用 AttackBurst 控制）
        for _ = 1, (CFG.AttackBurst or 1) do
            if CollectionService:HasTag(best.model, "Blocking") then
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
        end

        -- 跟随速度：默认走 AttackDelay，但可以按 FollowSpeed 更快刷新
        local waitT = CFG.AttackDelay
        if CFG.FollowEachFrame then
            waitT = CFG.FollowSpeed or 0.05
        end
        task.wait(PROTECT.Jitter(waitT))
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
--  13. 物品扫描（3 重过滤：真物品 / 已勾选 / 未到上限）
-- ============================================================
-- 物品是否"坏"（照抄 MYSCRIPT 的 isInvalidItemPart）
local function isInvalidItemPart(obj)
    if not obj then return true end
    local cur = obj
    while cur and cur ~= Workspace do
        if cur:IsA("Backpack") then return true end
        if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then return true end
        cur = cur.Parent
    end
    return false
end

-- 扫描可捡物品（照抄 MYSCRIPT 的 resolveItemFromPrompt + getNearestItem）
-- 物品扫描（带调试：找不到时会打印为什么）
local function scanItems(nameFilter, debugMode)
    local out = {}
    local spawns = Workspace:FindFirstChild("Item_Spawns")
    if not spawns then
        if debugMode then log("[扫描] 找不到 workspace.Item_Spawns") end
        return out
    end
    local items = spawns:FindFirstChild("Items")
    if not items then
        if debugMode then log("[扫描] 找不到 Item_Spawns.Items") end
        return out
    end

    local dropped = 0  -- 被过滤掉的数量（调试用）

    for _, model in pairs(items:GetChildren()) do
        pcall(function()
            if not model:IsA("Model") then return end
            local mesh = model:FindFirstChild("MeshPart")
            local prompt = model:FindFirstChild("ProximityPrompt")
            if not mesh or not prompt then
                dropped = dropped + 1
                if debugMode then log("[扫描] %s 缺 MeshPart/Prompt", tostring(model.Name)) end
                return
            end

            local objName = prompt.ObjectText
            if nameFilter and objName ~= nameFilter then return end
            if not nameFilter and not WANT[objName] then
                dropped = dropped + 1
                if debugMode then log("[扫描] %s 不在勾选里", tostring(objName)) end
                return
            end

            -- 关键：真物品的 MaxActivationDistance 应该是 8，但不同版本可能不同
            -- 这里放宽：只要 <= 15 就认为是真物品（诱饵通常是 0 或超大）
            local mad = prompt.MaxActivationDistance
            if mad and mad > 15 then
                dropped = dropped + 1
                if debugMode then log("[扫描] %s 诱饵 (距离=%s)", tostring(objName), tostring(mad)) end
                return
            end

            -- MYSCRIPT 的过滤：透明物品不捡
            if mesh.Transparency >= 1 then return end

            -- MYSCRIPT 的过滤：prompt 必须 enabled
            if not prompt.Enabled then return end

            -- MYSCRIPT 的过滤：在背包里或在 NPC 身上的不算
            if isInvalidItemPart(model) then return end

            -- MYSCRIPT 的过滤：坐标黑名单（刚捡过的）
            if isCoordBanned(mesh.Position) then return end

            -- 上限检查
            local info = ITEM_CAPS[objName]
            if info and countItem(objName) >= info.cap then return end

            table.insert(out, {
                cframe = mesh.CFrame,
                prompt = prompt,
                name   = objName,
                model  = model,
            })
        end)
    end

    if debugMode then
        log("[扫描] 找到 %d 件（过滤掉 %d）", #out, dropped)
    end
    return out
end

-- ============================================================
--  14. 收一个物品
-- ============================================================
-- 拾取单个物品 —— 照抄 MYSCRIPT 的 moveToItemAndPickup
local function collectOne(item)
    -- ① 校验物品还活着（可能被别人捡了 / 消失）
    local mesh = item.model and item.model:FindFirstChild("MeshPart")
    local prompt = item.model and item.model:FindFirstChild("ProximityPrompt")
    if not mesh or not prompt or not item.model.Parent then
        return false
    end

    -- ② 坐标黑名单：同一个位置 45 秒内不再跳（防"一直跳"）
    if isCoordBanned(mesh.Position) then
        return false
    end

    local oldPos = HRP.CFrame
    local got = false
    local gotConn
    if Player.Backpack then
        gotConn = Player.Backpack.ChildAdded:Connect(function() got = true end)
    end

    -- ③ 按 CFG.TeleportMode 传过去（三种方式都支持）
    local targetCF = CFrame.new(mesh.Position + Vector3.new(0, 1.2, 0))
    local arrived = teleport(targetCF)

    if not arrived then
        if gotConn then gotConn:Disconnect() end
        return false
    end

    -- ④ 到达后锚定 + 清零速度（照抄 MYSCRIPT）
    local char = Player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        hrp.Anchored = true
        hrp.CFrame = targetCF
        hrp.AssemblyLinearVelocity  = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end
    task.wait(0.35)

    -- ⑤ 强制 prompt 属性（照抄 MYSCRIPT）
    pcall(function()
        prompt.RequiresLineOfSight = false
        prompt.HoldDuration = 0
    end)

    -- ⑥ 触发
    pcall(function() fireproximityprompt(prompt, 0) end)
    task.wait(0.15)

    if hrp then hrp.Anchored = false end

    -- ⑦ 确认是否拿到（prompt 消失 = 拿到了）
    local pickedUp = not prompt:IsDescendantOf(workspace)
    if not pickedUp and not got then
        -- 兜底：长按 E
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
        end)
        task.wait(0.25)
        pcall(function()
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
        end)
        task.wait(0.2)
        pickedUp = not prompt:IsDescendantOf(workspace) or got
    end

    -- ⑧ 确认框：绿字按钮
    local screenGui = Player.PlayerGui:FindFirstChild("ScreenGui")
    if screenGui then
        for _, btn in pairs(screenGui:GetDescendants()) do
            if btn:IsA("ImageButton") then
                local part = btn:FindFirstChild("Part")
                if part and part.TextColor3 == Color3.new(0, 1, 0) then
                    for _ = 1, 5 do
                        pcall(function()
                            firesignal(btn.MouseButton1Click)
                        end)
                        task.wait(0.1)
                        if not Player.PlayerGui:FindFirstChild("ScreenGui") then break end
                    end
                end
            end
        end
    end

    task.wait(0.2)
    if gotConn then gotConn:Disconnect() end

    -- ⑨ 拾取成功 → 记黑名单（照抄 MYSCRIPT 的 banCoordinate）
    if pickedUp then
        banCoord(mesh.Position)
    end

    return pickedUp
end

-- ============================================================
--  15. 收集模式：teleport / sweep / hop
-- ============================================================
-- 模式 1：传送逐个（默认）—— 用 collectOne，稳
local function collectTeleport(name, need)
    local t0 = tick()
    log("收集 %s ×%d (传送模式)", name, need)
    while CFG.Enabled and tick() - t0 < CFG.ItemTimeout do
        if countItem(name) >= need then return true end
        local list = scanItems(name)
        if #list == 0 then
            task.wait(1)
        else
            -- 先捡最近的那个
            table.sort(list, function(a, b)
                return (a.cframe.Position - HRP.Position).Magnitude
                     < (b.cframe.Position - HRP.Position).Magnitude
            end)
            collectOne(list[1])
            task.wait(0.3)
        end
        task.wait(0.3)
    end
    return countItem(name) >= need
end

-- 模式 2：横扫（沿物品排列方向线性扫）
local function collectSweep(name, need)
    local t0 = tick()
    log("收集 %s ×%d (横扫模式)", name, need)
    while CFG.Enabled and tick() - t0 < CFG.ItemTimeout do
        if countItem(name) >= need then return true end
        local list = scanItems(name)
        if #list == 0 then
            task.wait(1)
        else
            -- 按 X 排序
            table.sort(list, function(a, b)
                return a.cframe.Position.X < b.cframe.Position.X
            end)
            for _, item in ipairs(list) do
                if countItem(name) >= need then break end
                -- 直接跳到这个物品
                teleport(item.cframe - Vector3.new(0, 6, 0))
                task.wait(0.2)
                if collectOne(item) then
                    task.wait(0.1)
                end
                task.wait(0.15)
            end
        end
        task.wait(0.3)
    end
    return countItem(name) >= need
end

-- 模式 3：跳跃模式（两段跳）
local function collectHop(name, need)
    local t0 = tick()
    log("收集 %s ×%d (跳跃模式)", name, need)
    while CFG.Enabled and tick() - t0 < CFG.ItemTimeout do
        if countItem(name) >= need then return true end
        local list = scanItems(name)
        if #list == 0 then
            task.wait(1)
        else
            -- 取最近的
            local near, bestD = list[1], math.huge
            for _, it in ipairs(list) do
                local d = (it.cframe.Position - HRP.Position).Magnitude
                if d < bestD then bestD, near = d, it end
            end
            -- 两段跳：中间点 + 目标
            local mid = HRP.CFrame:Lerp(near.cframe, 0.5) + Vector3.new(0, 8, 0)
            teleport(mid)
            task.wait(0.08)
            teleport(near.cframe - Vector3.new(0, 6, 0))
            task.wait(0.2)
            collectOne(near)
        end
        task.wait(0.3)
    end
    return countItem(name) >= need
end

-- 分发
local function collectItem(name, need)
    if CFG.CollectMode == "sweep" then
        return collectSweep(name, need)
    elseif CFG.CollectMode == "hop" then
        return collectHop(name, need)
    else
        return collectTeleport(name, need)
    end
end

-- ============================================================
--  16. 自动出售（找商人 NPC 对话卖）
-- ============================================================
local function findMerchantPrompt()
    local dialogues = Workspace:FindFirstChild("Dialogues")
    if dialogues then
        local merchant = dialogues:FindFirstChild(CFG.MerchantName, true)
        if merchant then
            local p = merchant:FindFirstChildWhichIsA("ProximityPrompt", true)
            if p then return p, merchant end
        end
    end
    -- 兜底：全 workspace 搜
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("Model") and (obj.Name:find("ShiftPlox") or obj.Name:find("Merchant")) then
            local p = obj:FindFirstChildWhichIsA("ProximityPrompt", true)
            if p then return p, obj end
        end
    end
    return nil, nil
end

-- ============================================================
--  16.1 出售（照抄 MYSCRIPT 的 processSellQueue）
--      ----------------------------------------------------------
--      MYSCRIPT 的做法：
--        1. 把物品装备到手上（hum:EquipTool）
--        2. 直接 FireServer("EndDialogue", {...}) 走远程
--        3. 根本不点 GUI
--      这样不会因为"连续点按钮"被判定异常而 267 踢出。
-- ============================================================

local function sellOneItem(itemName)
    local countBefore = countItem(itemName)
    if countBefore <= 0 then return false end

    -- ① 找到 tool 并装备到手上（必须装备，服务端才能识别要卖哪个）
    local tool = nil
    if Player.Backpack then tool = Player.Backpack:FindFirstChild(itemName) end
    if not tool and Char then tool = Char:FindFirstChild(itemName) end
    if not tool then
        log("找不到物品: %s", itemName)
        return false
    end

    local hum = Char and Char:FindFirstChildWhichIsA("Humanoid")
    if hum and tool.Parent == Player.Backpack then
        pcall(function() hum:EquipTool(tool) end)
        task.wait(0.45)     -- MYSCRIPT 用 0.45
    end

    -- ② 传送/飞到商人位置
    local prompt, merchant = findMerchantPrompt()
    if not prompt then
        log("找不到商人（搜索 %s）", CFG.MerchantName)
        return false
    end

    -- 用 prompt 的世界位置（商家可能挂在 Model 上）
    local promptCF = nil
    if prompt.Parent and prompt.Parent:IsA("BasePart") then
        promptCF = prompt.Parent.CFrame
    elseif prompt.Parent and prompt.Parent:IsA("Model") then
        local h = prompt.Parent:FindFirstChild("HumanoidRootPart") or prompt.Parent.PrimaryPart
        if h then promptCF = h.CFrame end
    end

    -- 用 hardTeleport 直达（平滑飞太慢，会被后面的超时打断）
    if promptCF and HRP then
        local d = (HRP.Position - promptCF.Position).Magnitude
        log("商人距离 %.1f", d)
        if d > 8 then
            hardTeleport(promptCF + Vector3.new(0, 3, 0))
            task.wait(0.5)
            log("已传送到商人")
        end
    end

    -- ③ ★ 核心：走 RemoteEvent（MYSCRIPT 的做法）
    --    每次重新获取 RemoteEv（角色可能重生过）
    local charNow = Player.Character
    local remoteNow = charNow and charNow:FindFirstChild("RemoteEvent")
    local sent = false
    pcall(function()
        if remoteNow then
            remoteNow:FireServer("EndDialogue", {
                Option   = "Option1",
                Dialogue = "Dialogue5",
                NPC      = "Merchant",
            })
            sent = true
        end
    end)
    task.wait(0.35)
    log("出售远程: %s", sent and "已发送" or "发送失败")

    -- ④ 验证：数量少了就算成功
    task.wait(0.6)
    local countAfter = countItem(itemName)
    if countAfter < countBefore then
        log("卖出成功: %s (%d → %d)", itemName, countBefore, countAfter)
        return true
    end

    -- ⑤ 兜底：走 GUI 对话（如果远程不通）
    log("远程未生效，尝试 GUI 对话: %s", itemName)
    local dlgOpen = false
    pcall(function() fireproximityprompt(prompt) end)
    task.wait(0.3)
    dlgOpen = Player.PlayerGui:FindFirstChild("DialogueGui") ~= nil

    if not dlgOpen then
        for i = 1, 2 do
            pressInteractKey(PROX_HOLD)
            task.wait(0.7)
            if Player.PlayerGui:FindFirstChild("DialogueGui") then
                dlgOpen = true
                break
            end
        end
    end

    if dlgOpen then
        task.wait(0.4)
        local step1 = waitAndClickOption("Option1", 5, "sell")
        task.wait(0.5)
        if step1 then
            local step2 = waitAndClickOption("Option1", 5, "deal")
            task.wait(0.5)
            if step2 then
                waitAndClickOption("Option6", 5, "all")
                task.wait(1.2)
                countAfter = countItem(itemName)
                if countAfter < countBefore then
                    log("卖出成功（GUI）: %s (%d → %d)", itemName, countBefore, countAfter)
                    return true
                end
            end
        end
    end

    log("卖出失败: %s", itemName)
    return false
end

local function sellAll()
    if not CFG.AutoSell then return 0 end

    -- 收集要卖的东西（按价值排序：贵的先卖）
    local list = {}
    for name in pairs(ITEM_CAPS) do
        if SELL[name] and countItem(name) > 0 then
            table.insert(list, name)
        end
    end
    if #list == 0 then return 0 end

    -- ★ 按数量从多到少排（MYSCRIPT 的思路：优先处理量大的）
    table.sort(list, function(a, b)
        return countItem(a) > countItem(b)
    end)

    log("自动出售：%d 类物品", #list)

    -- ★ 关键：一次只卖一个，且每次卖完等一会儿，防 267 踢出
    local sold = 0
    for _, name in ipairs(list) do
        if not CFG.AutoSell then break end
        if sellOneItem(name) then
            sold = sold + 1
        end
        -- 每次卖完间隔（防频率异常）
        task.wait(1.2 + math.random() * 0.8)
    end

    log("出售完成：%d/%d", sold, #list)
    return sold
end

-- 检测是否"物品界面满了"（决定要不要先卖再收）
local function anyItemFull()
    for name, info in pairs(ITEM_CAPS) do
        if WANT[name] and countItem(name) >= info.cap then
            return true, name
        end
    end
    return false, nil
end

-- ============================================================
--  17. 主循环
-- ============================================================
local _lastLevelWarn = 0

local function farmLoop()
    while CFG.Enabled do
        local quest = CFG.AutoLevel and pickQuest() or CFG.SelectedQuest
        if not quest or quest == "" then
            notify("没有可选任务", "等级不足或未选择任务", Color3.fromRGB(255, 120, 120))
            task.wait(2) continue
        end

        local data = questInfo[quest]
        if not data then task.wait(2) continue end

        -- ★ 等级检测：任务要求 > 当前等级 → 右下角提示
        local okLv, curLv, reqLv = checkQuestLevel(quest)
        if not okLv then
            if tick() - _lastLevelWarn > 10 then
                _lastLevelWarn = tick()
                log("等级不足: 当前 %d，需要 %d", curLv, reqLv)
                notify(
                    ("等级不足（需要 Lv.%d）"):format(reqLv),
                    ("当前 Lv.%d，无法接此任务"):format(curLv),
                    Color3.fromRGB(255, 180, 60)
                )
            end
            task.wait(2) continue
        end

        -- ========== 关键：先判断任务状态，不要盲跳 ==========
        local p, m = readQuest()
        local questActive = (m or 0) > 0 and (p or 0) < (m or 0)

        if questActive then
            -- 任务在跑：直接打，不去 NPC
            log("任务进行中 %d/%d，直接开打", p, m)
        else
            -- 没有任务 或 已完成 → 去 NPC 接
            if not gotoQuestNPC(quest) then task.wait(2) continue end

            -- 只有在对话框真的弹出来后才继续
            local opened = acceptQuest(quest)
            if not opened then
                log("对话没成功，2 秒后重试")
                task.wait(2)
                continue
            end

            -- 等任务激活（最多 5 秒）
            local ok, t0 = false, tick() + 5
            while tick() < t0 do
                local cp, cm = readQuest()
                if (cm or 0) > 0 then ok = true break end
                task.wait(0.2)
            end
            if not ok then
                log("任务未激活，重试")
                task.wait(2)
                continue
            end
        end

        -- ========== 执行任务 ==========
        if data.enemy then
            local count = 0
            while CFG.Enabled and count < CFG.MobCount do
                -- 每次循环检查任务是否完成
                local cp, cm = readQuest()
                if (cm or 0) > 0 and cp >= cm then
                    log("任务完成 %d/%d", cp, cm)
                    break
                end

                -- 找怪 → 传送 → 打
                local enemy = findEnemy(data.enemy)
                if not enemy then
                    log("没找到 %s，等刷新", data.enemy)
                    task.wait(2)
                else
                    local ok = killEnemy(data.enemy)
                    count = count + 1
                    if ok then
                        log("击杀 %s 完成（%d/%d）", data.enemy, count, CFG.MobCount)
                    end
                    task.wait(1)
                end

                -- 满了就先去卖
                if CFG.AutoSell and CFG.SellWhenFull then
                    local full, fullItem = anyItemFull()
                    if full then
                        log("物品满了（%s）→ 暂停刷怪去卖", tostring(fullItem))
                        sellAll()
                        task.wait(0.5)
                    end
                end
            end
        elseif data.item then
            collectItem(data.item, data.amount)
        end

        -- ========== 交任务（只有任务完成才交）==========
        if CFG.Enabled then
            local cp, cm = readQuest()
            if (cm or 0) > 0 and cp >= cm then
                task.wait(0.5)
                gotoQuestNPC(quest)
                acceptQuest(quest)
                task.wait(CFG.LoopDelay)
            else
                task.wait(1)
            end
        end
    end
end

-- ============================================================
--  17.4 物品 ESP（照抄 MYSCRIPT 的 applyESP）
-- ============================================================
local _espObjects = {}

local function applyESP(part, name)
    if _espObjects[part] then return end
    if not part or part.Transparency == 1 then return end
    if isCoordBanned(part.Position) or isInvalidItemPart(part) then return end

    local bgui = Instance.new("BillboardGui")
    bgui.Name = "YBA_Item_ESP"
    bgui.AlwaysOnTop = true
    bgui.Size = UDim2.new(0, 140, 0, 32)
    bgui.Adornee = part

    local text = Instance.new("TextLabel")
    text.Parent = bgui
    text.BackgroundTransparency = 1
    text.Size = UDim2.new(1, 0, 1, 0)
    text.Text = name
    text.TextColor3 = Color3.fromRGB(0, 255, 255)
    text.TextSize = 14
    text.Font = Enum.Font.GothamBold
    text.TextStrokeTransparency = 0

    bgui.Parent = part
    _espObjects[part] = bgui
end

local function clearESP()
    for part, gui in pairs(_espObjects) do
        if gui then gui:Destroy() end
        _espObjects[part] = nil
    end
end

-- 每帧刷新 ESP（只在开启时）
task.spawn(function()
    while true do
        task.wait(0.5)
        if CFG.ItemESP then
            local list = scanItems(nil)
            for _, it in ipairs(list) do
                local mesh = it.model and it.model:FindFirstChild("MeshPart")
                if mesh then applyESP(mesh, it.name) end
            end
        else
            clearESP()
        end
    end
end)

-- ============================================================
--  17.5 物品收集循环（修：不再疯狂跳）
-- ============================================================
-- ============================================================
--  17.3 安全区：没有目标物品时躲起来
--  ----------------------------------------------------------
--    "sky"  = 飞到天上（默认，别人打不到）
--    "spot" = 传送到固定安全点 SafeSpot
-- ============================================================
local function goSafeZone()
    if not HRP then return end
    if CFG.SafeMode == "spot" then
        pcall(function() HRP.CFrame = CFG.SafeSpot end)
    else
        local p = HRP.Position
        local sky = CFrame.new(p.X, (CFG.SkyHeight or 500), p.Z)
        pcall(function() HRP.CFrame = sky end)
    end
    if PROTECT and PROTECT.RecordTeleport then PROTECT.RecordTeleport() end
end

local function itemFarmLoop()
    local lastPos = nil
    local stuckCount = 0
    local idleSince = tick()   -- 多久没捡到东西了

    while CFG.Enabled and CFG.ItemFarm do
        -- 满物品 → 先去卖，回来继续
        if CFG.AutoSell and CFG.SellWhenFull then
            local full, fullItem = anyItemFull()
            if full then
                log("物品满了（%s）→ 暂停收集，先去卖", tostring(fullItem))
                sellAll()
                task.wait(0.5)
            end
        end

        local list = scanItems(nil)
        if #list == 0 then
            -- ★ 没有目标物品 → 去安全区躲
            if tick() - idleSince > 2 then
                goSafeZone()
                idleSince = tick()
            end
            task.wait(1)
        else
            -- 按距离排序，从近到远
            table.sort(list, function(a, b)
                return (a.cframe.Position - HRP.Position).Magnitude
                     < (b.cframe.Position - HRP.Position).Magnitude
            end)

            local target = list[1]

            -- 防卡：同一位置跳太多次就跳过这个物品
            local curPos = target.cframe.Position
            if lastPos and (curPos - lastPos).Magnitude < 1 then
                stuckCount = stuckCount + 1
                if stuckCount > 3 then
                    log("跳过卡住的物品: %s", target.name)
                    -- 标记该物品为已处理（用 model 名字+位置做 key）
                    stuckCount = 0
                    task.wait(0.5)
                end
            else
                stuckCount = 0
            end
            lastPos = curPos

            if collectOne(target) then idleSince = tick() end
            task.wait(0.4)
        end
        task.wait(0.4)
    end
end

-- ============================================================
--  18. WindUI
-- ============================================================
local WINDUI_URL = "https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"
print("[YBA] [1/4] 开始加载 WindUI: " .. WINDUI_URL)

local windSrc, done = nil, false
task.spawn(function()
    local ok, r = pcall(game.HttpGet, game, WINDUI_URL)
    if ok then windSrc = r end
    done = true
end)

local waited = 0
while not done and waited < 30 do
    task.wait(0.5); waited = waited + 0.5
end
if not done then error("[YBA][FATAL] WindUI 下载超时 30s") end
if type(windSrc) ~= "string" or #windSrc < 1000 then
    error("[YBA][FATAL] WindUI 源码异常")
end
print("[YBA] [2/4] 下载完成，大小: " .. #windSrc .. " 字节")

local windFn, windErr = loadstring(windSrc)
if not windFn then error("[YBA][FATAL] WindUI 编译失败: " .. tostring(windErr)) end
print("[YBA] [3/4] 编译通过，开始执行")

local WindUI = windFn()
if not WindUI then error("[YBA][FATAL] WindUI 返回 nil") end
print("[YBA] [4/4] WindUI 就绪，版本: " .. tostring(WindUI.Version or "?"))

-- 选主题（Midnight = 深蓝）
pcall(function() WindUI:SetTheme("Midnight") end)

local Window = WindUI:CreateWindow({
    Title = "YBA ALL-IN-ONE",
    Author = "Auto Farm · Protect · Collector",
    Folder = "YBAAllInOne",
    Icon = "swords",
    NewElements = true,
    HideSearchBar = true,
    Size = UDim2.fromOffset(620, 460),
    Topbar = { Height = 44, ButtonsType = "Mac" },
    OpenButton = {
        Title = "YBA 面板",
        CornerRadius = UDim.new(1, 0),
        StrokeThickness = 2,
        Enabled = true,
        Draggable = true,
        OnlyMobile = false,
        Scale = 0.5,
        Color = ColorSequence.new(Color3.fromHex("#7C3AED"), Color3.fromHex("#F43F5E")),
    },
})

Window:Tag({
    Title = "v4.6",
    Icon = "shield",
    Color = Color3.fromHex("#1c1c1c"),
    Border = true,
})

-- ============ 标签页 ============
local FarmTab    = Window:Tab({ Title = "刷怪", Icon = "solar:sword-bold",     IconShape = "Square", Border = true })
local ItemTab    = Window:Tab({ Title = "物品", Icon = "solar:box-bold",      IconShape = "Square", Border = true })
local SellTab    = Window:Tab({ Title = "出售", Icon = "solar:cart-bold",     IconShape = "Square", Border = true })
local ProtectTab = Window:Tab({ Title = "防护", Icon = "solar:shield-bold",   IconShape = "Square", Border = true })
local ConfigTab  = Window:Tab({ Title = "设置", Icon = "solar:settings-bold", IconShape = "Square", Border = true })

-- ============ 刷怪页 ============
do
    local S = FarmTab:Section({ Title = "刷怪控制", Desc = "自动传送 → 接任务 → 打怪 → 循环" })

    S:Toggle({
        Title = "启动刷怪",
        Desc = "总开关",
        Value = false,
        Callback = function(v)
            CFG.Enabled = v
            if v then
                -- ★ 启动立刻跳一次（不用手动传送）
                task.spawn(PROTECT.Guard(function()
                    task.wait(0.3)
                    local q = CFG.AutoLevel and pickQuest() or CFG.SelectedQuest
                    if q and q ~= "" then
                        log("启动刷怪 → 立刻传送到 NPC: %s", q)
                        gotoQuestNPC(q)
                    end
                end))
                task.spawn(PROTECT.Guard(farmLoop))
            end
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
        Title = "立即对话（含点击弹出）",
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
        Step = 0.01,
        Value = { Min = 0.15, Max = 1, Default = 0.2 },
        Callback = function(v) CFG.AttackDelay = v end,
    })

    -- ★ 速度调节（你重点要的）
    S2:Toggle({
        Title = "每帧贴背（最快）",
        Desc = "开启后攻击循环不再等 AttackDelay，改为按 FollowSpeed 刷新",
        Value = true,
        Callback = function(v) CFG.FollowEachFrame = v end,
    })

    S2:Slider({
        Title = "跟随刷新间隔（秒）",
        Desc = "越小越快，但太快可能被检测",
        Step = 0.01,
        Value = { Min = 0.02, Max = 0.3, Default = 0.05 },
        Callback = function(v) CFG.FollowSpeed = v end,
    })

    S2:Slider({
        Title = "每次循环攻击次数",
        Step = 1,
        Value = { Min = 1, Max = 5, Default = 1 },
        Callback = function(v) CFG.AttackBurst = v end,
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

    S:Dropdown({
        Title = "收集模式",
        Desc  = "选择物品收集方式",
        Values = { "传送逐个", "横扫模式", "跳跃模式" },
        Value = "传送逐个",
        Multi = false,
        Callback = function(v)
            local map = {
                ["传送逐个"] = "teleport",
                ["横扫模式"] = "sweep",
                ["跳跃模式"] = "hop",
            }
            CFG.CollectMode = map[v] or "teleport"
            log("收集模式 → %s (%s)", v, CFG.CollectMode)
        end,
    })

    S:Slider({
        Title = "单件超时（秒）",
        Step = 10,
        Value = { Min = 30, Max = 300, Default = 120 },
        Callback = function(v) CFG.ItemTimeout = v end,
    })

    S:Dropdown({
        Title = "★ 传送方式",
        Desc  = "自己选喜欢的方式",
        Values = { "平滑飞行", "直接坐标", "高空下落" },
        Value = "平滑飞行",
        Multi = false,
        Callback = function(v)
            local map = {
                ["平滑飞行"] = "fly",
                ["直接坐标"] = "coord",
                ["高空下落"] = "drop",
            }
            CFG.TeleportMode = map[v] or "fly"
            log("传送方式 → %s (%s)", v, CFG.TeleportMode)
        end,
    })

    S:Slider({
        Title = "飞行速度",
        Step = 10,
        Value = { Min = 50, Max = 350, Default = 150 },
        Callback = function(v) CFG.FlySpeed = v end,
    })

    S:Slider({
        Title = "高空下落高度",
        Step = 10,
        Value = { Min = 30, Max = 200, Default = 80 },
        Callback = function(v) CFG.DropHeight = v end,
    })

    S:Toggle({
        Title = "物品 ESP",
        Desc = "在物品上方显示名字",
        Value = false,
        Callback = function(v) CFG.ItemESP = v end,
    })

    S:Dropdown({
        Title = "安全区模式",
        Desc  = "没有目标物品时躲哪",
        Values = { "天上", "固定安全点" },
        Value = "天上",
        Multi = false,
        Callback = function(v)
            local map = { ["天上"] = "sky", ["固定安全点"] = "spot" }
            CFG.SafeMode = map[v] or "sky"
            log("安全区模式 → %s", v)
        end,
    })

    S:Slider({
        Title = "天上躲避高度",
        Step = 50,
        Value = { Min = 200, Max = 2000, Default = 500 },
        Callback = function(v) CFG.SkyHeight = v end,
    })

    S:Button({
        Title = "扫描当前可捡物品",
        Icon = "search",
        Justify = "Center",
        Callback = function()
            -- 带 debug：会打印被过滤的原因（方便排查）
            local list = scanItems(nil, true)
            log("可捡 %d 件：", #list)
            for _, it in ipairs(list) do
                log("  - %s @ %s", it.name, tostring(it.cframe.Position))
            end
            -- 也打印 workspace 结构，方便排查
            local sp = Workspace:FindFirstChild("Item_Spawns")
            if sp then
                log("Item_Spawns 存在，子项: ")
                for _, c in ipairs(sp:GetChildren()) do
                    log("  %s (%s)", c.Name, c.ClassName)
                end
            else
                log("workspace.Item_Spawns 不存在！")
                log("workspace 直接子项：")
                for _, c in ipairs(Workspace:GetChildren()) do
                    log("  %s", c.Name)
                end
            end
        end,
    })

    S:Button({
        Title = "一次性收集所有勾选项",
        Icon = "package",
        Justify = "Center",
        Callback = function()
            task.spawn(function()
                for name in pairs(ITEM_CAPS) do
                    if WANT[name] then
                        collectItem(name, ITEM_CAPS[name].cap)
                    end
                end
            end)
        end,
    })

    -- 物品开关 → 多选下拉（点击展开，可多选）
    local items = {}
    for name in pairs(ITEM_CAPS) do table.insert(items, name) end
    table.sort(items)

    -- 构造下拉列表项（中文名）
    local dropValues = {}
    for _, name in ipairs(items) do
        local info = ITEM_CAPS[name]
        table.insert(dropValues, ("%s（%s）"):format(info.zh, name))
    end

    local S2 = ItemTab:Section({
        Title = "收集开关（点击展开多选）",
        Desc = ("共 " .. #items .. " 种，点开后可选"),
        Box = true,
        Opened = true,
    })

    S2:Dropdown({
        Title = "要收集哪些物品",
        Desc  = "点击展开，多选；不选 = 不捡",
        Values = dropValues,
        Value  = nil,
        AllowNone = true,
        Multi  = true,
        Callback = function(selection)
            -- 全部关掉，再按选中的打开
            for k in pairs(WANT) do WANT[k] = false end
            if type(selection) == "table" then
                for _, v in ipairs(selection) do
                    local eng = tostring(v):match("（(.+)）")
                    if eng then WANT[eng] = true end
                end
            elseif type(selection) == "string" then
                local eng = selection:match("（(.+)）")
                if eng then WANT[eng] = true end
            end
            log("收集选择已更新")
        end,
    })
end

-- ============ 出售页 ============
do
    local S = SellTab:Section({ Title = "自动出售", Desc = "找商人 NPC 对话卖东西" })

    S:Toggle({
        Title = "启动自动出售",
        Desc = "满物品或达到间隔时自动去卖",
        Value = false,
        Callback = function(v) CFG.AutoSell = v end,
    })

    S:Toggle({
        Title = "物品满时先卖再收",
        Value = true,
        Callback = function(v) CFG.SellWhenFull = v end,
    })

    S:Slider({
        Title = "自动卖间隔（秒）",
        Step = 10,
        Value = { Min = 30, Max = 300, Default = 60 },
        Callback = function(v) CFG.SellInterval = v end,
    })

    S:Button({
        Title = "立即出售全部",
        Icon = "shopping-cart",
        Justify = "Center",
        Callback = function()
            task.spawn(function() sellAll() end)
        end,
    })

    -- 出售开关 → 多选下拉
    local items = {}
    for name in pairs(ITEM_CAPS) do table.insert(items, name) end
    table.sort(items)

    local S2 = SellTab:Section({
        Title = "出售开关（点击展开多选）",
        Desc = ("共 " .. #items .. " 种"),
        Box = true,
        Opened = true,
    })

    -- 用字符串 Values
    local sellDropValues = {}
    for _, name in ipairs(items) do
        local info = ITEM_CAPS[name]
        table.insert(sellDropValues, ("%s（%s）"):format(info.zh, name))
    end

    S2:Dropdown({
        Title = "要出售哪些物品",
        Desc  = "点击展开，多选；不选 = 不卖",
        Values = sellDropValues,
        Value  = nil,
        AllowNone = true,
        Multi  = true,
        Callback = function(selection)
            for k in pairs(SELL) do SELL[k] = false end
            if type(selection) == "table" then
                for _, v in ipairs(selection) do
                    local eng = tostring(v):match("（(.+)）")
                    if eng then SELL[eng] = true end
                end
            elseif type(selection) == "string" then
                local eng = selection:match("（(.+)）")
                if eng then SELL[eng] = true end
            end
            log("出售选择已更新")
        end,
    })
end

-- ============ 防护页 ============
do
    local S = ProtectTab:Section({ Title = "总开关", Desc = "关闭后所有防护失效" })

    S:Toggle({
        Title = "防风总开关",
        Value = true,
        Callback = function(v) CFG.Protect = v; log("防护：%s", v and "开启" or "关闭") end,
    })
    S:Toggle({ Title = "行为随机化", Value = true, Callback = function(v) CFG.Jitter = v and 0.35 or 0 end })
    S:Toggle({ Title = "隐藏脚本特征", Value = true, Callback = function(v) CFG.HideTrace = v end })

    local S2 = ProtectTab:Section({ Title = "反挂机" })
    S2:Toggle({ Title = "反 AFK", Value = true, Callback = function(v) CFG.AntiAfk = v end })
    S2:Slider({ Title = "最小间隔", Step = 5, Value = { Min = 10, Max = 60, Default = 25 }, Callback = function(v) CFG.AntiAfkMin = v end })
    S2:Slider({ Title = "最大间隔", Step = 5, Value = { Min = 30, Max = 120, Default = 45 }, Callback = function(v) CFG.AntiAfkMax = v end })

    local S3 = ProtectTab:Section({ Title = "被踢自动回归" })
    S3:Toggle({ Title = "被踢自动回归", Value = true, Callback = function(v) CFG.AutoRejoin = v end })
    S3:Dropdown({
        Title = "回归方式",
        Values = {
            { Title = "rejoin - 原地重连", Callback = function() CFG.RejoinMode = "rejoin" end },
            { Title = "hop - 换服务器",      Callback = function() CFG.RejoinMode = "hop"    end },
            { Title = "place - 回主游戏",   Callback = function() CFG.RejoinMode = "place"  end },
        },
        Value = nil, AllowNone = true,
    })
    S3:Slider({ Title = "重连上限", Step = 1, Value = { Min = 5, Max = 50, Default = 20 }, Callback = function(v) CFG.MaxRejoin = v end })
    S3:Slider({ Title = "重连延迟", Step = 1, Value = { Min = 1, Max = 15, Default = 3 }, Callback = function(v) CFG.RejoinDelay = v end })

    local S4 = ProtectTab:Section({ Title = "静音 / 崩溃保护" })
    S4:Toggle({ Title = "静音错误", Value = true, Callback = function(v) CFG.MuteErrors = v end })
    S4:Toggle({ Title = "拦截崩溃弹窗", Value = true, Callback = function(v) CFG.MuteFuncLib = v end })

    local S5 = ProtectTab:Section({ Title = "周期休息" })
    S5:Slider({ Title = "休息间隔", Step = 30, Value = { Min = 60, Max = 900, Default = 300 }, Callback = function(v) CFG.RestEvery = v end })
    S5:Slider({ Title = "休息时长", Step = 5, Value = { Min = 5, Max = 60, Default = 15 }, Callback = function(v) CFG.RestDuration = v end })

    local S5b = ProtectTab:Section({ Title = "行为风控（防检测）" })
    S5b:Toggle({
        Title = "传送限速",
        Desc = "两次传送之间强制间隔，避免被判定瞬移",
        Value = true,
        Callback = function(v) CFG.Throttle = v end,
    })
    S5b:Slider({
        Title = "两次传送最小间隔（秒）",
        Step = 0.1,
        Value = { Min = 0.3, Max = 3, Default = 0.8 },
        Callback = function(v) CFG.MinTeleportGap = v end,
    })
    S5b:Slider({
        Title = "每分钟最多传送次数",
        Step = 1,
        Value = { Min = 10, Max = 60, Default = 30 },
        Callback = function(v) CFG.MaxTeleportPerMin = v end,
    })
    S5b:Toggle({
        Title = "传送时下沉",
        Desc = "传送前先往下沉一下，躲开瞬移特征",
        Value = true,
        Callback = function(v) CFG.DipOnTeleport = v end,
    })
    S5b:Slider({
        Title = "下沉深度",
        Step = 1,
        Value = { Min = 1, Max = 10, Default = 4 },
        Callback = function(v) CFG.DipDepth = v end,
    })

    local S6 = ProtectTab:Section({ Title = "诊断" })
    S6:Button({
        Title = "立即测试防护",
        Icon = "flask-conical",
        Justify = "Center",
        Callback = function()
            log("防护=%s 反AFK=%s 自动回归=%s 模式=%s", tostring(CFG.Protect), tostring(CFG.AntiAfk), tostring(CFG.AutoRejoin), CFG.RejoinMode)
        end,
    })
    S6:Button({
        Title = "查看错误日志",
        Icon = "file-text",
        Justify = "Center",
        Callback = function() local n = PROTECT.DumpErrors(); log("共 %d 条", n) end,
    })
end

-- ============ 设置页 ============
do
    local S = ConfigTab:Section({ Title = "关于", Desc = "YBA ALL-IN-ONE " .. SCRIPT_VERSION })
    S:Section({
        Title = "自动刷怪 · 物品收集 · 自动出售 · 反检测防护\nUI: WindUI 主题 Midnight",
        TextSize = 16,
        TextTransparency = 0.35,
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
PROTECT.EnableMute()
