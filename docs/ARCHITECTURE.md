# 台钓·看漂 · 3D 版架构文档（DOC-ARCH）

> 修订记录：第 3 版 / 依据议题六 R4 美术与打磨 / 变更摘要：补 §7.1 默认渲染策略与健康守卫——按机型分档默认后端/画质档、迁移幂等不覆盖显式选择、MTL 不可用或 2s 无首帧回落 2D 并记原因、仅提示一次。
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

## 7. 回退开关（迁移期必须有）

| 开关 | 默认 | 行为 |
|---|---|---|
| `rendererMode`（UserDefaults `taidiao.renderer`） | `scene3d` | `spritekit` 时装配旧 `FishingScene`，判定内核与 HUD 完全复用 |
| `waterQuality` | `auto` | 低端机自动降 `basic`（关折射，仅法线 + 假反射） |

回退约束：两条渲染路径**共用** `GameViewModel` 与 `BiteEngine`，不得各自复制判定。

### 7.1 默认渲染策略与健康守卫（R4）

**机型分档默认值**（首次启动、用户未做过显式选择时套用）：

| 机型分档 | 硬件标识 | 默认后端 | 默认画质档 |
|---|---|---|---|
| A15 及以上 | `iPhone14,x` 起；模拟器计入此档 | `scene3d` | 中 |
| A14 及以下 | 其余真机 | `spritekit` | 低 |

**迁移与覆盖规则**：

1. `migrateIfNeeded` 幂等：重复调用不产生第二份偏好、不重复写盘；已存在用户显式选择（后端 / 画质档）时，默认策略与迁移逻辑**不得覆盖**该选择。
2. 用户在设置页手动选定的后端与画质档为最高优先级，机型分档只决定「无显式选择时」的初值。

**健康守卫（运行时回落）**：

- Metal（MTL）不可用，或 3D 场景启动后 2s 内未出首帧 → 回落 `spritekit` 2D 路径；回落原因写入日志与诊断计数，顶部非阻断提示仅出现一次（横幅 2.5s 自动淡出，见 [DOC-UI §5.1](../UI-UX-SPEC.md)）。
- 回落不重置用户显式选择；若用户显式选了 3D 而守卫触发，本次会话用 2D，下次启动再按策略重试并留痕。
- 守卫只回退表示层，判定内核、HUD 与存档链路不变。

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
