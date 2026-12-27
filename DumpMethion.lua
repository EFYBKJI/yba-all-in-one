-- ============================================================
--  Methion 源码 Dump 工具 v2.0
--  ----------------------------------------------------------
--  目标：把 wearedevs VM 混淆的 Methion 在运行时解出来。
--
--  原理（关键）：
--    wearedevs v1.0.0 混淆器把源码编译成 VM 指令流，字符串藏在
--    `local d = {...}` 数组里，启动时用一个洗牌循环重新排列。
--    洗牌完的 d 表就是「明文标识符表」。
--
--    所以只要在 Methion 跑起来之后，找到那个 d 表（和 q 查表函数），
--    就能把 808 个已解码字符串全部 dump 出来。
--    然后配合「它调用了哪些 Remote / 点了哪些按钮」的行为日志，
--    就能反推出逻辑。
--
--  用法：
--    1) 先执行：loadstring(game:HttpGet("...DumpMethion.lua"))()
--    2) 再执行 Methion 脚本
--    3) 执行 DUMP_METHION()         → 打印所有抓到的东西
--    4) 执行 DUMP_STRINGS()         → 只打印解出来的字符串表
--    5) 执行 DUMP_BEHAVIOR()        → 只打印行为日志
--    6) 执行 DUMP_SAVE()            → 尝试写文件（如果执行器支持）
-- ============================================================

print("[DUMP] ==========================================")
print("[DUMP] Methion Dump 工具 v2.0 已加载")
print("[DUMP] 现在去执行 Methion，然后 DUMP_METHION()")
print("[DUMP] ==========================================")

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local BEHAVIOR = {}   -- 行为日志
local STRINGS  = {}   -- 解出来的字符串表
local SOURCES  = {}   -- hook 到的源码

getgenv().DUMP_BEHAVIOR = BEHAVIOR
getgenv().DUMP_STRINGS  = STRINGS

local function blog(tag, s)
    s = tostring(s)
    table.insert(BEHAVIOR, { tag = tag, text = s, t = tick() })
    print(("[DUMP][%s] %s"):format(tag, s))
end

-- ============================================================
--  1. 抓 Methion 源码（HttpGet 拉一份）
-- ============================================================
local function fetchSource()
    local urls = {
        "https://raw.githubusercontent.com/Methions/External/refs/heads/main/Methion",
    }
    for _, u in ipairs(urls) do
        local ok, s = pcall(function() return game:HttpGet(u) end)
        if ok and type(s) == "string" and #s > 10000 then
            return s, u
        end
    end
    return nil
end

-- ============================================================
--  2. 把 d 表从源码里正则提出来（静态部分）
-- ============================================================
local function extractTable(src)
    local start = src:find("local d={", 1, true)
    if not start then return nil end
    local depth, i = 0, start
    while i <= #src do
        local c = src:sub(i, i)
        if c == "{" then depth = depth + 1
        elseif c == "}" then
            depth = depth - 1
            if depth == 0 then break end
        end
        i = i + 1
    end
    return src:sub(start, i)
end

-- 八进制转义解出字符串
local function octalDecode(s)
    local out = {}
    local j = 1
    while j <= #s do
        local ch = s:sub(j, j)
        if ch == "\\" and s:sub(j+1, j+3):match("^%d%d%d$") then
            local v = tonumber(s:sub(j+1, j+3), 8)
            if v then table.insert(out, string.char(v)) else table.insert(out, ch) end
            j = j + 4
        else
            table.insert(out, ch); j = j + 1
        end
    end
    return table.concat(out)
end

-- ============================================================
--  3. 在运行时找到 d 表
--     做法：搜索 getfenv/getgenv 里有 808 个字符串元素的表
--     洗牌完成后那个表里的内容就是明文
-- ============================================================
local function findDecodedTable()
    local candidates = {}
    local function scan(env, name)
        if type(env) ~= "table" then return end
        for k, v in pairs(env) do
            if type(v) == "table" then
                local count = 0
                local sample = nil
                for kk, vv in pairs(v) do
                    if type(kk) == "number" and type(vv) == "string" then
                        count = count + 1
                        if not sample then sample = vv end
                    end
                end
                -- 找出接近 808 个字符串元素的表
                if count >= 500 and count <= 1200 then
                    candidates[#candidates+1] = {
                        name = tostring(name) .. "." .. tostring(k),
                        tbl = v,
                        count = count,
                    }
                end
            end
        end
    end
    scan(getgenv and getgenv() or {}, "getgenv")
    pcall(function() scan(getfenv and getfenv() or {}, "getfenv") end)
    return candidates
end

-- ============================================================
--  4. 抓行为：RemoteEvent / ProximityPrompt / 输入
-- ============================================================
local function hookBehavior()
    -- 4.1 Remote 调用
    pcall(function()
        local oldNc
        oldNc = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                local args = {...}
                local a1 = tostring(args[1] or "")
                if a1:find("Dialogue") or a1:find("Attack") or a1:find("Prompt")
                   or a1:find("Talk") or a1:find("Sell") or a1:find("Trade")
                   or a1:find("Quest") or a1 == "PressedPlay" then
                    local parts = {}
                    for i = 1, math.min(6, #args) do
                        local v = args[i]
                        if type(v) == "table" then
                            local kv = {}
                            for kk, vv in pairs(v) do
                                kv[#kv+1] = tostring(kk) .. "=" .. tostring(vv)
                            end
                            parts[i] = "{" .. table.concat(kv, ",") .. "}"
                        else
                            parts[i] = tostring(v)
                        end
                    end
                    blog("Remote", ("%s.%s(%s)"):format(
                        tostring(self.Name), method, table.concat(parts, ", ")))
                end
            end
            return oldNc(self, ...)
        end))
    end)

    -- 4.2 ProximityPrompt 触发
    pcall(function()
        if typeof(fireproximityprompt) == "function" then
            local oldFire = fireproximityprompt
            fireproximityprompt = function(prompt, ...)
                local pname = prompt and prompt.Parent and prompt.Parent.Name or "?"
                blog("Prompt", ("fireproximityprompt → %s (ObjectText=%s, HoldDuration=%s)"):format(
                    tostring(pname), tostring(prompt and prompt.ObjectText),
                    tostring(prompt and prompt.HoldDuration)))
                return oldFire(prompt, ...)
            end
        end
    end)

    -- 4.3 VirtualInputManager 键盘 / 鼠标
    pcall(function()
        local VIM = game:GetService("VirtualInputManager")
        local oldKey = VIM.SendKeyEvent
        VIM.SendKeyEvent = function(self, down, key, typed, ...)
            blog("Key", ("SendKeyEvent down=%s key=%s"):format(tostring(down), tostring(key)))
            return oldKey(self, down, key, typed, ...)
        end
    end)
    pcall(function()
        local VIM = game:GetService("VirtualInputManager")
        local oldMouse = VIM.SendMouseButtonEvent
        VIM.SendMouseButtonEvent = function(self, x, y, btn, down, ...)
            blog("Mouse", ("SendMouseButtonEvent (%s,%s) down=%s"):format(
                tostring(x), tostring(y), tostring(down)))
            return oldMouse(self, x, y, btn, down, ...)
        end
    end)

    -- 4.4 firesignal
    pcall(function()
        if typeof(firesignal) == "function" then
            local oldFS = firesignal
            firesignal = function(sig, ...)
                local name = "?"
                pcall(function() name = sig:GetFullName():sub(1, 60) end)
                blog("Signal", "firesignal " .. tostring(name))
                return oldFS(sig, ...)
            end
        end
    end)

    -- 4.5 位置变化（传送检测）
    pcall(function()
        local lastPos = nil
        task.spawn(function()
            while true do
                task.wait(0.15)
                local c = LocalPlayer.Character
                local hrp = c and c:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local p = hrp.Position
                    if lastPos and (p - lastPos).Magnitude > 30 then
                        blog("Teleport", ("跳 %.0f 格 → %s"):format(
                            (p - lastPos).Magnitude, tostring(p)))
                    end
                    lastPos = p
                end
            end
        end)
    end)

    -- 4.6 DialogueGui 选项内容
    pcall(function()
        task.spawn(function()
            local had = false
            while true do
                task.wait(0.2)
                local gui = LocalPlayer.PlayerGui:FindFirstChild("DialogueGui")
                local now = gui ~= nil
                if now and not had then
                    blog("Dialogue", "DialogueGui 出现")
                    task.spawn(function()
                        task.wait(0.4)
                        local g = LocalPlayer.PlayerGui:FindFirstChild("DialogueGui")
                        if not g then return end
                        local opts = g:FindFirstChild("Options", true)
                        if opts then
                            for _, o in ipairs(opts:GetChildren()) do
                                local btn = o:IsA("GuiButton") and o or o:FindFirstChildWhichIsA("GuiButton", true)
                                if btn then
                                    blog("Dialogue", ("  选项 %s : %s"):format(
                                        o.Name, tostring(btn.Text)))
                                end
                            end
                        end
                        local cc = g:FindFirstChild("ClickContinue", true)
                        if cc then
                            blog("Dialogue", ("  ClickContinue: %s"):format(tostring(cc.Text)))
                        end
                    end)
                elseif (not now) and had then
                    blog("Dialogue", "DialogueGui 消失")
                end
                had = now
            end
        end)
    end)
end

-- ============================================================
--  5. hook string.char（混淆器拼字符串时会用）
-- ============================================================
local CHAR_BUF = {}
local function hookStringChar()
    pcall(function()
        local oldChar = string.char
        string.char = function(...)
            local r = oldChar(...)
            if #r >= 2 then
                CHAR_BUF[#CHAR_BUF+1] = r
                if #CHAR_BUF > 3000 then table.remove(CHAR_BUF, 1) end
            end
            return r
        end
    end)
end

-- ============================================================
--  6. hook loadstring / load
-- ============================================================
local function hookLoad()
    pcall(function()
        local oldLoad = loadstring
        loadstring = function(s, ...)
            if type(s) == "string" and #s > 200 then
                SOURCES[#SOURCES+1] = s
                blog("Load", ("loadstring %d 字节"):format(#s))
            end
            return oldLoad(s, ...)
        end
    end)
    pcall(function()
        local oldLoad = load
        load = function(s, ...)
            if type(s) == "string" and #s > 200 then
                SOURCES[#SOURCES+1] = s
                blog("Load", ("load %d 字节"):format(#s))
            end
            return oldLoad(s, ...)
        end
    end)
end

-- ============================================================
--  7. 导出函数
-- ============================================================
getgenv().DUMP_STRINGS = function()
    print("[DUMP] ========== 字符串表 ==========")
    local found = findDecodedTable()
    if #found == 0 then
        print("[DUMP] 没找到解码后的字符串表")
        return
    end
    for _, cand in ipairs(found) do
        print(("[DUMP] 候选表 %s（%d 项）"):format(cand.name, cand.count))
        local shown = 0
        for k, v in pairs(cand.tbl) do
            if type(v) == "string" then
                shown = shown + 1
                print(("  [%s] %s"):format(tostring(k), v))
                if shown >= 900 then break end
            end
        end
    end
end

getgenv().DUMP_BEHAVIOR = function()
    print("[DUMP] ========== 行为日志 ==========")
    for _, e in ipairs(BEHAVIOR) do
        print(("[DUMP][%s] %s"):format(e.tag, e.text))
    end
    print(("[DUMP] 共 %d 条"):format(#BEHAVIOR))
end

getgenv().DUMP_SAVE = function()
    pcall(function()
        if writefile then
            local f = "DUMP_Methion_behavior.txt"
            local lines = {}
            for _, e in ipairs(BEHAVIOR) do
                lines[#lines+1] = ("[%s] %s"):format(e.tag, e.text)
            end
            writefile(f, table.concat(lines, "\n"))
            print("[DUMP] 已保存: " .. f)
        end
    end)
end

getgenv().DUMP_METHION = function()
    print("[DUMP] ==========================================")
    print("[DUMP] 全部结果")
    print("[DUMP] ==========================================")
    print("")
    print("【1】字符串表（解码后的 d 表）")
    getgenv().DUMP_STRINGS()
    print("")
    print("【2】行为日志（它调了什么）")
    getgenv().DUMP_BEHAVIOR()
    print("")
    print("【3】loadstring 抓到的源码")
    print(("共 %d 条"):format(#SOURCES))
    for i, s in ipairs(SOURCES) do
        print(("--- 源码 %d（%d 字节）---"):format(i, #s))
        print(s:sub(1, 2000))
    end
    print("")
    print("【4】string.char 拼出的字符串（前 200）")
    local seen = {}
    local n = 0
    for _, s in ipairs(CHAR_BUF) do
        if not seen[s] and #s >= 3 then
            seen[s] = true
            n = n + 1
            print(("%3d  %s"):format(n, s))
            if n >= 200 then break end
        end
    end
    print("[DUMP] ========== 结束 ==========")
end

-- ============================================================
--  8. 立刻做静态分析
-- ============================================================
hookBehavior()
hookStringChar()
hookLoad()

local src, url = fetchSource()
if src then
    blog("INFO", ("拿到 Methion 源码 %d 字节（%s）"):format(#src, tostring(url)))
    local tbl = extractTable(src)
    if tbl then
        blog("INFO", ("d 表 %d 字节"):format(#tbl))
        local raw = {}
        for s in tbl:gmatch('"([^"]*)"') do
            raw[#raw+1] = octalDecode(s)
        end
        blog("INFO", ("共 %d 个字符串条目（未洗牌，是密文）"):format(#raw))
    end
else
    blog("WARN", "拿不到 Methion 源码（可能加速器问题）")
end

print("[DUMP] 准备好了。现在跑 Methion，跑完执行 DUMP_METHION()")
