# 台钓·看漂 · 3D 版架构文档（DOC-ARCH）

> 修订记录：第 5 版 / 依据 v2.0.0（2D/3D 去设备化）/ 变更摘要：§7 改写为「用户选择 + 会话级技术回落」，删除机型分档默认表；补 §7.2 场景装配单一入口与离屏快照复用口径。
>
> 上一版（第 4 版）：§3.1 内容层 `FishingGame/Content/*` 分层与依赖方向、§6.1 ProfileStore 存档链路与独立键空间、§6.2 切水域时序。
>
> 目的：给出可据此写代码的分层、模块边界、调用方向与帧循环。
> 适用范围：客户端全部模块；文档不负责具体美术参数（见 [DOC-RENDER]）。
> 上游：[DOC-GD](../GAME-DESIGN.md)（玩法真值）、[ADR-001](ADR/ADR-001-3d-engine.md)（引擎选型）。
> 下游：`FishingGame/Rendering/`（3D 表现层）、`FishingGame/Game/`（现有判定内核）。

---

## 1. 分层

| 层 | 职责 | 允许依赖 | 禁止 |
|---|---|---|---|
| Render | SceneKit 场景、材质、水、鱼、后处理 | Simulation（只读）、Assets | 写判定状态、读输入 |
| Simulation | 漂相状态机、调钓、存档模型 | 无（纯 Swift，可单测） | 依赖 UIKit/SpriteKit/SceneKit |
| Input | 触摸 → 提竿事件、去抖 | Simulation | 直接改渲染节点 |
| Audio | 音效/BGM 播放、总线音量 | 事件总线 | 影响判定 |
| Persistence | 存档读写、降级恢复 | 无 | 依赖 UI |
| UI | SwiftUI HUD、设置、提示横幅 | Simulation（@Published） | 承载判定逻辑 |

依赖方向恒为单向：`UI → Simulation → (无)`，`Render → Simulation（只读）`。反向依赖视为缺陷。

## 2. 模块依赖图

```
                ┌──────────────┐
                │   UI (SwiftUI)│
                └──────┬───────┘
                       │ @ObservedObject 只读
                ┌──────▼───────┐        ┌──────────────┐
                │ GameViewModel │◀───────│ Input (touches)
                └──┬───────┬───┘        └──────────────┘
                   │       │ events
        ┌──────────▼──┐  ┌─▼─────────────┐
        │ BiteEngine  │  │ SceneEvents   │
        │ (纯逻辑)     │  │ 队列（一次性） │
        └─────────────┘  └─┬─────────────┘
                           │ drain
                  ┌────────▼─────────┐
                  │ Render (SceneKit)│──▶ SCNScene / SCNProgram
                  └────────┬─────────┘
                           │ 只读
                  ┌────────▼─────────┐
                  │ Audio / Haptics  │
                  └──────────────────┘
```

## 3. 类职责表

| 类/结构 | 层 | 职责 | 文件 |
|---|---|---|---|
| `BiteEngine` | Simulation | 状态机、窗口、幅度真值 | `FishingGame/Game/BiteEngine.swift` |
| `FloatPhase` | Simulation | 漂相枚举、目标位移、抖动幅度 | `Game/FloatPhase.swift` |
| `TuningSetup` | Simulation | 调钓参数与三个系数 | `Models/TuningSetup.swift` |
| `MotionFilter` / `SpringSolver` | Render | 表示层平滑（不参与判定） | `Game/MotionFilter.swift` |
| `GameViewModel` | 桥接 | dt 累加、固定步进、事件队列、横幅 | `Game/GameViewModel.swift` |
| `FishingScene`（旧） | Render | SpriteKit 2D 场景（回退用） | `Game/FishingScene.swift` |
| `FishingScene3D`（新） | Render | SceneKit 场景装配、水面、鱼、HUD 锚点 | `Rendering/FishingScene3D.swift` |
| `WaterSurface` | Render | 水面网格、法线、折射/反射材质 | `Rendering/WaterSurface.swift` |
| `FishNode3D` | Render | 鱼模型 + 骨骼动画 + 水下鱼影 | `Rendering/FishNode3D.swift` |
| `HudOverlay` | UI | SwiftUI 叠加层（横幅、露目、尾数） | `Views/GameView.swift` |
| `StatsStore` | Persistence | 主档/备份/降级恢复 | `Models/GameStats.swift` |
| `WaterZone` | Content | 三档水域表现参数与鱼种权重（纯值类型） | `FishingGame/Content/WaterZone.swift` |
| `Gear` / `GearLoadout` / `GearMath` | Content | 装备三线三档与断线概率、总价、购装局数估算 | `FishingGame/Content/Gear.swift` |
| `CodexCatalog` / `CodexRules` | Content | 图鉴 8 条、稀有度、登记口径 | `FishingGame/Content/Codex.swift` |
| `AchievementCatalog` / `AchievementEngine` | Content | 14 个成就定义与解锁评估 | `FishingGame/Content/Achievements.swift` |
| `DailyTaskFactory` / `EconomyEngine` | Content | 每日任务生成与售价 / 奖励 / 负担能力 | `FishingGame/Content/DailyTasks.swift`、`Content/Economy.swift` |
| `PlayerProfile` / `ProfileStore` | Persistence | v2 个人档案：金币 / 装备 / 图鉴 / 成就 / 任务 | `FishingGame/Content/PlayerProfile.swift` |

### 3.1 内容层分层与依赖方向（R5）

| 层 | 目录 | 职责 | 允许依赖 | 禁止 |
|---|---|---|---|---|
| Content | `FishingGame/Content/*` | 静态数值口径（水域 / 装备 / 图鉴 / 成就 / 任务 / 经济）、纯函数判定、`PlayerProfile` 模型 | Foundation、Combine、`Game/VisualSpec.swift` 枚举类型 | import UIKit / SpriteKit / SceneKit；持有渲染节点；读输入 |
| Game | `FishingGame/Game/*` | 判定内核（`BiteEngine` / `FloatPhase` / `TuningSetup`）、`GameViewModel` 桥接 | Content（只读引用）、Models | 反向被 Content 依赖 |
| Views | `FishingGame/Views/*` | SwiftUI 页面与 HUD | Game（@ObservedObject 只读）、Content（只读展示） | 承载判定逻辑 |

依赖方向恒为单向：`Content → Game → Views`（Views 可只读引用 Content 类型）。**禁止反向**：Content 不得 import Game 或 Views，Game 不得持有 Views 类型；跨层只传值类型（struct / enum / Set / [String: …]），不传视图模型与渲染节点。Content 内纯逻辑（权重、断线概率、经济、成就评估）不依赖随机数，可在 `FishingGameTests` 确定性单测。

## 4. 数据结构（可直接落类型定义）

```swift
struct EngineSnapshot {          // 渲染层只读镜像
    let phase: FloatPhase
    let offsetEyes: Double
    let driftX: Double
    let restEyes: Int
    let fishVisible: Bool
    let currentFishIsBig: Bool
}

enum SceneEvent {
    case ripple, splash(bigFish: Bool), scareFlash
    case baitBite, fishFlee, fishEntered, fishLeft
    case press
    case hookedShow(speciesKey: String, big: Bool)
}
```

## 5. 帧循环与线程

### 5.1 线程

| 工作 | 线程 | 说明 |
|---|---|---|
| 触摸事件 | 主线程 | `touchesBegan` 直接调用 `pressFeedback()` + `lift()` |
| 判定推进 | 主线程 | `tick(dt)` |
| 渲染提交 | 主线程（SceneKit 内部 Renderer 线程） | `SCNView` 默认 |
| 存档写盘 | 主线程（UserDefaults 原子写） | 单次 < 1ms |
| 音频合成 | 后台串行队列 | `AudioEngine.prepareQueue` |

### 5.2 固定步长

```
每帧：
  dt = clamp(now − last, 0, 0.25)            // motion.maxCatchUp = 0.25 [[motion.maxCatchUp]]
  accumulator = min(accumulator + dt, 0.25)
  while accumulator >= 1/120 {               // motion.fixedStep = 0.008333 [[motion.fixedStep]]
      engine.update(dt: 1/120)
      accumulator -= 1/120
  }
```

判定与渲染解耦：渲染掉帧只影响画面流畅度，不影响窗口时长。恢复前台时 `pendingClockReset` 让场景重置 `lastTime`，避免一次巨量 dt。

### 5.3 遮挡与暂停

引导浮层、漂相说明页、App 退后台 → `suspend()`：不推进 `elapsed`、不消费 accumulator、不产生 `missedWindow`。关闭后 `resume()` 从暂停点继续。

## 6. 数据流（一次提竿）

```
Touch.Began(x>60pt, y<=水面)
  → ViewModel.pressFeedback()  → SceneEvent.press   → 竿稍抖 + 水花（同帧）
  → ViewModel.lift()
      → 去抖 0.12 [[input.debounce]] s（不足则丢弃）
      → BiteEngine.lift() → LiftOutcome
          → .hooked：StatsStore.record → SceneEvent.hookedShow → 渲染跃水 → 横幅
          → .scaredFish：SceneEvent.fishFlee → 逃窜 → 横幅
          → .emptyHook：横幅
```

### 6.1 ProfileStore 存档链路（R5）

`ProfileStore.shared` 负责 v2 个人档案（金币、已解锁水域、拥有 / 已装备装备、图鉴、成就、任务、连续无断线局数等），与既有 `StatsStore`（渔获统计）分属两条独立链路。

| 环节 | 键 / 动作 | 说明 |
|---|---|---|
| 主档 | UserDefaults `taidiao.profile.v2` | 每次 `save()` 先把当前主档复制到备份档，再原子写入新主档 |
| 备份档 | UserDefaults `taidiao.profile.v2.bak` | 主档解码失败时回退备份档；备份可用则不整档清零 |
| 默认档 | `PlayerProfile.default` | 主档与备份均不可解析时返回安全默认值（仅初始水域 / 初始三件套 / 零进度） |
| 迁移标记 | UserDefaults `taidiao.profile.migrated.v2` | `schemaVersion < 2` 或来自默认档时补写一次；重复加载幂等，不重复标记 |
| 旧统计档 | UserDefaults `taidiao.stats.v1` | **由 `StatsStore` 独占**：ProfileStore 全程不读、不写、不重置该键；v1.8 旧档升级时既有渔获统计原样保留 |

`decode(_:)` 缺字段补默认、坏字节返 `nil`；`resetProgress()` 只清 v2 档案，不动 `StatsStore`。两套键空间互不覆盖：切水域、换装备、图鉴解锁、成就入账、任务进度全部落 v2 档案；尾数 / 大鱼数 / 连竿最大 / 最近渔获列表仍落 `taidiao.stats.v1`。

### 6.2 切水域时序（R5）

```
选择水域（ZoneSelectView）
  → ProfileStore 记录 selectedZone / unlockedZones
  → 清当前局：待口计时、漂相相位、中鱼 / 遛鱼状态、鱼影与鱼体节点全部复位
  → 按新水域装配 ZoneEnvironment（水深 / 雾 / 延迟 / 底质色 / 植被密度）
  → 保留：StatsStore 渔获统计、ProfileStore 图鉴、成就、任务进度、金币、拥有装备
```

切水域只清空「当前这一局」的对局状态，不清任何长线进度；三档水域的表现与鱼情参数口径见 [DOC-GD §7]，选种规则见 [DOC-FISH §12]。

## 7. 渲染选择与会话级技术回落（v2.0.0 去设备化）

| 开关 | 默认 | 取值 / 行为 |
|---|---|---|
| `rendererMode`（持久键 `taidiao.renderer`） | `scene3d` | `spritekit`（2D 经典）/ `scene3d`（3D 沉浸）；用户在首启风格页或设置页显式选择，持久化、重启保持；`spritekit` 时装配旧 `FishingScene`，判定内核与 HUD 完全复用 |
| 画质档 `QualityTier`（持久键 `taidiao.qualityTier`） | `medium` | `low` / `medium` / `high`；承接原 `waterQuality` 三档水面能力；旧键 `auto/basic/standard` 迁移为 `medium/low/medium`，旧键只读用于迁移与诊断导出 |

回退约束：两条渲染路径**共用** `GameViewModel` 与 `BiteEngine`，不得各自复制判定。

### 7.1 用户选择 + 会话级技术回落

**选择优先级**：

1. 用户显式选择（首启风格页 / 设置页）为最高优先级，持久化、重启保持；
2. 全新安装、无持久记录时固定默认 `scene3d` + `medium`，**不按机型 / 芯片 / GPU 世代判定**；
3. `migrateIfNeeded` 幂等：重复调用不产生第二份偏好、不重复写盘；已存在显式选择（后端 / 画质档）时，默认策略与迁移逻辑**不得覆盖**该选择；
4. 3D 技术异常只做**会话级**回落：`RenderPreference.sessionPrefersSpriteKit` 为内存态，不落盘；下次启动按持久选择重新评估。

**健康守卫（运行时回落）**：

- 启动探测 Metal 默认设备；无设备 → 本次会话走 `spritekit`，不进 3D 初始化。
- 首帧看门狗 5.0 [[render.watchdogSec]] s：窗口内帧计数为 0 即判未起帧，本次会话回落 `spritekit`；回落原因写入日志与诊断计数，顶部非阻断横幅 2.5s 自动淡出（见 [DOC-UI §5.1](../UI-UX-SPEC.md)）。
- 回落不重置用户显式选择；若用户显式选了 3D 而守卫触发，本次会话用 2D，下次启动再按持久选择重试并留痕。
- 守卫只回退表示层，判定内核、HUD 与存档链路不变。

### 7.2 场景装配单一入口与快照复用

- `Scene3DBuilder.makeScene(lighting:quality:)` 是 3D 场景的唯一装配入口：天空 / 光照 / 水面 / 岸线植被 / 远景剪影 / 浮漂默认位置统一在此组装；节点名固定（`mainCamera` / `skyDome` / `water` / `backdropSilhouette` / `floatDefault`），供快照断言与运行时定位。
- 装配出的 `SCNScene` 自包含：不读 `UserDefaults`、不持 `GameViewModel`，只吃 `lighting` 与 `quality` 两个入参。
- 三处复用同一装配路径：实时 3D 视图、首启风格页 3D 预览卡、离屏快照（`Scene3DSnapshots`）。快照与实时画面走同一场景定义，避免「验收场景」和「实际场景」两套几何 / 光照口径。

## 8. 禁止项

1. 禁止 Render 层写 `BiteEngine` 状态（只读镜像）。
2. 禁止在 `tick` 内做任何 O(节点数) 遍历（节点更新走渲染循环）。
3. 禁止把 `dt` 直接用于判定（必须固定步进）。
4. 禁止在 `update` 里创建 `CGPath`/`SKShapeNode` 等逐帧对象。
5. 禁止跨层直接持有对方单例（除 `StatsStore.shared`、`AudioEngine.shared`）。

## 9. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 分层依赖 | `grep -rn "import SceneKit" FishingGame/Game` | 无命中（Simulation 不依赖引擎） |
| 固定步长 | 单测：注入 dt=0.25 后窗口总时长等于配置 | 误差 ≤ 1 步 |
| 回退可用 | 切 `renderer=spritekit` 启动 | 能进对局且判定正常 |
| 暂停不吐饵 | 引导浮层停留 60s | 关闭后无 `missedWindow` |

## 10. 上游条款引用

- 玩法真值：[DOC-GD](../GAME-DESIGN.md)
- 引擎选型：[ADR-001](ADR/ADR-001-3d-engine.md)
- 性能预算与降级表：[DOC-PERF](../PERFORMANCE-BUDGET.md)
- 发布与版本：[DOC-RELEASE](../RELEASE-PROCESS.md)
