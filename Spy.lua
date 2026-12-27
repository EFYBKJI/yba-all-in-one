-- ============================================================
--  Methion 行为抓取器 (Spy)
--  在 Methion 运行前执行，会 hook 关键接口并把调用打印出来
--  目的：搞清楚它怎么做 NPC 对话 / 自动出售 / 物品收集
-- ============================================================

print("[SPY] ==========================================")
print("[SPY] Methion 行为抓取器已加载")
print("[SPY] 现在去执行 Methion，抓到的调用会打印在这里")
print("[SPY] ==========================================")

local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")
local LocalPlayer = Players.LocalPlayer

local LOG_KEY = "SPY_LOG"
getgenv()[LOG_KEY] = {}

local function spyLog(tag, msg)
    local line = ("[SPY][%s] %s"):format(tag, tostring(msg))
    print(line)
    table.insert(getgenv()[LOG_KEY], line)
end

-- ============================================================
--  1. 抓 RemoteEvent / RemoteFunction 调用
-- ============================================================
pcall(function()
    local oldNc
    oldNc = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local method = getnamecallmethod()
        if method == "FireServer" or method == "InvokeServer" then
            local args = {...}
            -- 只记录我们能识别的（EndDialogue / Attack / 等）
            local a1 = tostring(args[1] or "")
            if a1:find("Dialogue") or a1:find("Attack") or a1:find("Prompt")
               or a1:find("Talk") or a1:find("Sell") or a1:find("Trade")
               or a1 == "PressedPlay" then
                local summary = {}
                for i = 1, math.min(5, #args) do
                    local v = args[i]
                    if type(v) == "table" then
                        local parts = {}
                        for k, vv in pairs(v) do
                            parts[#parts+1] = tostring(k).."="..tostring(vv)
                        end
                        summary[i] = "{"..table.concat(parts, ",").."}"
                    else
                        summary[i] = tostring(v)
                    end
                end
                spyLog("Remote", ("%s.%s(%s)"):format(
                    self.Name or "?", method, table.concat(summary, ", ")))
            end
        end
        return oldNc(self, ...)
    end))
end)

-- ============================================================
--  2. 抓 ProximityPrompt 触发
-- ============================================================
pcall(function()
    if typeof(fireproximityprompt) == "function" then
        local oldFire = fireproximityprompt
        fireproximityprompt = function(prompt, ...)
            local name = prompt and prompt.Parent and prompt.Parent.Name or "?"
            spyLog("Prompt", ("fireproximityprompt on %s (ObjectText=%s)"):format(
                name, tostring(prompt and prompt.ObjectText)))
            return oldFire(prompt, ...)
        end
    end
end)

-- 抓 ProximityPrompt 的 Triggered 事件
pcall(function()
    for _, obj in ipairs(game:GetDescendants()) do
        if obj:IsA("ProximityPrompt") then
            obj.Triggered:Connect(function(playerWho)
                if playerWho == LocalPlayer then
                    spyLog("Prompt", ("ProximityPrompt TRIGGERED: %s (ObjectText=%s, HoldDuration=%s)"):format(
                        obj:GetFullName(), tostring(obj.ObjectText), tostring(obj.HoldDuration)))
                end
            end)
        end
    end
end)

-- ============================================================
--  3. 抓鼠标 / 键盘输入（模拟点击用的）
-- ============================================================
pcall(function()
    local oldSendKey = VirtualInputManager.SendKeyEvent
    VirtualInputManager.SendKeyEvent = function(self, isDown, keyCode, isTyped, ...)
        spyLog("Key", ("SendKeyEvent down=%s key=%s"):format(tostring(isDown), tostring(keyCode)))
        return oldSendKey(self, isDown, keyCode, isTyped, ...)
    end
end)

pcall(function()
    local oldSendMouse = VirtualInputManager.SendMouseButtonEvent
    VirtualInputManager.SendMouseButtonEvent = function(self, x, y, button, isDown, ...)
        spyLog("Mouse", ("SendMouseButtonEvent x=%s y=%s down=%s"):format(
            tostring(x), tostring(y), tostring(isDown)))
        return oldSendMouse(self, x, y, button, isDown, ...)
    end
end)

-- ============================================================
--  4. 抓 firesignal（点按钮用）
-- ============================================================
pcall(function()
    if typeof(firesignal) == "function" then
        local oldFS = firesignal
        firesignal = function(signal, ...)
            local ok, name = pcall(function()
                return signal and (signal:GetFullName()):sub(1, 60) or "?"
            end)
            spyLog("Signal", ("firesignal %s"):format(tostring(name)))
            return oldFS(signal, ...)
        end
    end
end)

-- ============================================================
--  5. 抓 Character 位置变化（看它怎么传送的）
-- ============================================================
pcall(function()
    local lastPos = nil
    task.spawn(function()
        while true do
            task.wait(0.2)
            local c = LocalPlayer.Character
            local hrp = c and c:FindFirstChild("HumanoidRootPart")
            if hrp then
                local p = hrp.Position
                if lastPos then
                    local d = (p - lastPos).Magnitude
                    if d > 30 then
                        spyLog("Teleport", ("跳了 %.0f 格 → %s"):format(d, tostring(p)))
                    end
                end
                lastPos = p
            end
        end
    end)
end)

-- ============================================================
--  6. 抓 DialogueGui 出现 / 消失
-- ============================================================
pcall(function()
    task.spawn(function()
        local had = false
        while true do
            task.wait(0.2)
            local now = LocalPlayer.PlayerGui:FindFirstChild("DialogueGui") ~= nil
            if now ~= had then
                if now then
                    spyLog("Dialogue", "DialogueGui 出现")
                    -- 打印里面的选项
                    task.spawn(function()
                        task.wait(0.5)
                        local gui = LocalPlayer.PlayerGui:FindFirstChild("DialogueGui")
                        if gui then
                            local opts = gui:FindFirstChild("Options", true)
                            if opts then
                                for _, o in ipairs(opts:GetChildren()) do
                                    local btn = o:IsA("GuiButton") and o or o:FindFirstChildWhichIsA("GuiButton", true)
                                    if btn then
                                        spyLog("Dialogue", ("  选项 %s : %s"):format(o.Name, tostring(btn.Text)))
                                    end
                                end
                            end
                            local cc = gui:FindFirstChild("ClickContinue", true)
                            if cc then
                                spyLog("Dialogue", ("  ClickContinue: %s"):format(tostring(cc.Text)))
                            end
                        end
                    end)
                else
                    spyLog("Dialogue", "DialogueGui 消失")
                end
                had = now
            end
        end
    end)
end)

-- ============================================================
--  7. 导出日志
-- ============================================================
getgenv().SPY_DUMP = function()
    print("[SPY] ========== 完整日志 ==========")
    for _, line in ipairs(getgenv()[LOG_KEY]) do
        print(line)
    end
    print("[SPY] ========== 结束 ==========")
    return #getgenv()[LOG_KEY]
end

print("[SPY] 抓取器就绪。跑完 Methion 后执行 SPY_DUMP() 看完整日志")
