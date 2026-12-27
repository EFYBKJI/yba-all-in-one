# YBA ALL-IN-ONE

Roblox — Your Bizarre Adventure 自动化脚本：刷怪 / 物品收集 / 反检测防护。

## 功能

- **自动刷怪** — 按等级自动选任务 → 传送 NPC → 自动对话 → 接任务 → 打怪 → 循环
- **遁地分身** — 替身贴怪后背 1.1m，人物沉到地下 15m，怪打不到你
- **自动收集** — 16 种物品独立勾选，只捡你想要的
- **防护** — 被踢自动重连 / 反 AFK / 静音报错 / 行为随机化

## 用法

在 Roblox 执行器中运行：

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/<USER>/<REPO>/main/YBAAllInOne.lua"))()
```

UI 用 Fluent 库，按 `RightShift` 最小化窗口。

## 参考

逻辑对齐 [WHITE-HUB-V2](https://github.com/WHITEDRAGONx/WHITE-HUB-V2) 的真实实现
（`CombatFarm.lua` / `Farm.lua` / `AutoPrestige.lua`）。
