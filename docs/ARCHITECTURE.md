# 架构与结构树

## 目录结构

```
TaiDiaoFishing/
├── .github/workflows/build.yml      # CI：XcodeGen → xcodebuild(未签名) → 单测 → 打包 IPA → Release
├── project.yml                       # XcodeGen 工程定义（版本号由环境注入，不写死）
├── VERSION                           # 版本唯一来源（CI 读取并注入 MARKETING_VERSION，打 v* tag）
├── FishingGame/                      # App 源码（iOS 16+，SwiftUI + SpriteKit）
│   ├── FishingGameApp.swift          # 入口 + RootView（NavigationStack 宿主、动态字体桥）
│   ├── Assets.xcassets/              # AppIcon（1024 单尺寸）与资源目录
│   ├── Views/
│   │   ├── HomeView.swift            # 首页：战绩、钓场难度（持久化）、设置入口
│   │   ├── GameView.swift            # 对局页（独立 fullScreenCover）：SKView 容器 + HUD + 提竿区
│   │   ├── FloatGuideView.swift      # 漂相说明页（独立 fullScreenCover）
│   │   ├── OnboardingOverlay.swift   # 首局引导浮层（显示期间挂起引擎）
│   │   └── SettingsView.swift        # 设置页（独立 fullScreenCover）：音效/震动/口径/版本
│   ├── Game/
│   │   ├── BiteEngine.swift          # 咬口状态机：idle→approach→fake→window→cooldown（纯逻辑）
│   │   ├── FloatPhase.swift          # 漂相枚举（真假口判定、目标位移、乱口抖动幅度）
│   │   ├── GameViewModel.swift       # 桥接：引擎事件 → HUD；固定步长推进；挂起/恢复
│   │   ├── FishingScene.swift        # SpriteKit 场景：水天、浮漂、鱼影、子线、特效
│   │   ├── FloatNode.swift           # 立漂节点：漂脚/漂身/漂尾 7 目格
│   │   ├── RigNode.swift             # 线组：主线/子线/太空豆/漂座/铅皮座/八字环/鱼钩/饵
│   │   ├── FishBodyNode.swift        # 鱼体解剖节点 + FishBehavior（巡航/受惊/吸附）
│   │   ├── ShorelineNode.swift       # 岸线：芦苇/荷叶/泥岸/漂浮物
│   │   ├── MotionFilter.swift        # 表示层滤镜：弹簧位移 + 过冲限幅 + 横移 + 倾角
│   │   ├── SpringSolver.swift        # 弹簧积分器（ω=33、ζ=0.72，1/120 子步）
│   │   └── VisualSpec.swift          # 画面参数单一真值（镜头/光照/水面/漂/鱼/动效）
│   ├── Models/
│   │   └── GameStats.swift           # 渔获生成 + 战绩持久化（主档 + 备份 + 降级恢复）
│   └── Support/
│       ├── DesignSystem.swift        # 设计令牌（颜色/间距/圆角/动态字号）+ AppVersion
│       ├── AudioEngine.swift         # 运行时合成音频（环境/水花/惊鱼），后台预合成
│       └── Haptics.swift             # 震动（常驻发生器 + prepare 预热）
├── FishingGameTests/
│   └── BiteEngineTests.swift         # 状态机 / 提竿判定 / 滤镜峰值与过冲 / 弹簧安定 回归用例
├── skills/
│   ├── hua-shaoxin-perspective/      # 人物 Skill：化绍新·台钓判断（规则内核）
│   └── paul-hudson-perspective/      # 人物 Skill：Paul Hudson·Swift 工程判断
└── docs/
    ├── ARCHITECTURE.md               # 本文件
    └── GAME-DESIGN.md                # 漂相表、时间参数、难度曲线
```

## 分层与数据流

```
玩家输入（提竿按钮 / 点水面抬手）
        │
        ▼
GameViewModel.lift() ──► BiteEngine.lift() ──► LiftOutcome
        │                                       （正口 / 惊鱼 / 空竿）
        ▼
HUD 更新（@Published 离散量） + SceneEvent（水花/波纹/惊鱼特效）

SKView 渲染循环（每帧）
        │
        ▼
GameViewModel.tick(dt) ──► 固定步长 1/120 子步 ──► BiteEngine.update()
        │                                          （判定按墙钟推进，与帧率无关）
        ▼
MotionFilter（弹簧 + 过冲限幅）──► displayOffset ──► FishingScene.render()
```

关键约定：

- **BiteEngine 是纯逻辑**，不依赖 SpriteKit/SwiftUI，可单测；时间参数全部集中在 `BiteParameters`。
  判定由 1/120s 固定步长驱动，真口窗口（200–900ms）按墙钟计时，掉帧不影响窗口长度。
- **GameViewModel 只发布离散量**（漂相、露目、计数、结果卡），连续量由场景每帧拉取，避免 60fps 触发 SwiftUI 刷新。
- **表示层与判定隔离**：`MotionFilter` 只读取引擎的阶跃真值，峰值必须能到达真值，过冲限制在 0.15 目（±10%）内。
- **挂起语义**：引导浮层、漂相说明页、退到后台统一 `suspend()`，遮挡期间不推进计时也不判定；恢复时重置场景时钟。
- **导航约定**：GameView / SettingsView / FloatGuideView 均为独立 `fullScreenCover`，自带返回（按钮 + 边缘左滑），不共用首页导航栈。
- **版本单一来源**：`VERSION` 文件 → CI 注入 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` → App 内 `AppVersion` 读取 Info.plist，
  代码中不出现任何硬编码版本号；CI 会校验产物 Info.plist 与 `VERSION` 一致后才发布。
- **存档约定**：主档 + 备份双写，解码失败按「主档严格 → 主档逐条降级 → 备份快照 → 初始化」顺序恢复，并写 os_log。
