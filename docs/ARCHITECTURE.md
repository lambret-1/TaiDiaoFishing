# 架构与结构树

## 目录结构

```
TaiDiaoFishing/
├── .github/workflows/build.yml      # CI：XcodeGen → xcodebuild(未签名) → 打包 IPA → Release
├── project.yml                       # XcodeGen 工程定义（生成 FishingGame.xcodeproj，不入库）
├── VERSION                          # 版本号（CI 读取并打 v* tag）
├── FishingGame/                     # App 源码（iOS 16+，SwiftUI + SpriteKit）
│   ├── FishingGameApp.swift          # 入口 + RootView（NavigationStack 宿主）
│   ├── Views/
│   │   ├── HomeView.swift            # 首页：战绩、钓场难度选择、设置入口
│   │   ├── GameView.swift            # 对局页（独立 fullScreenCover）：SKView 容器 + HUD + 提竿区
│   │   └── SettingsView.swift        # 设置页（独立 fullScreenCover）：声音/震动/口径说明
│   ├── Game/
│   │   ├── BiteEngine.swift          # 咬口状态机：idle→approach→fake→window→cooldown
│   │   ├── FloatPhase.swift          # 漂相枚举（真假口判定，化绍新口径）
│   │   ├── GameViewModel.swift       # 桥接：引擎事件 → HUD 状态 / 场景事件
│   │   ├── FishingScene.swift        # SpriteKit 场景：水天、浮漂、鱼影、子线、特效
│   │   └── FloatNode.swift           # 立漂节点：漂脚/漂身/漂尾 6 目格
│   ├── Models/
│   │   └── GameStats.swift           # 渔获生成 + 战绩持久化（UserDefaults）
│   └── Support/
│       ├── DesignSystem.swift        # 设计令牌（DSColor/间距/圆角/字号/按钮样式）
│       └── Haptics.swift             # 震动与系统音效（设置可开关）
├── skills/
│   ├── hua-shaoxin-perspective/      # 人物 Skill：化绍新·台钓判断（规则内核）
│   └── paul-hudson-perspective/      # 人物 Skill：Paul Hudson·Swift 工程判断
└── docs/
    ├── ARCHITECTURE.md               # 本文件
    └── GAME-DESIGN.md                # 漂相表、时间参数、难度曲线
```

## 分层与数据流

```
玩家输入（提竿按钮 / 点水面）
        │
        ▼
GameViewModel.lift() ──► BiteEngine.lift() ──► LiftOutcome
        │                                       （正口 / 惊鱼 / 空竿）
        ▼
HUD 更新（@Published 离散量） + SceneEvent（水花/波纹/惊鱼特效）

SKView 渲染循环（每帧）
        │
        ▼
GameViewModel.tick(dt) ──► BiteEngine.update(dt) ──► [EngineEvent]
        │
        ▼
FishingScene.render()（拉取 offsetEyes/driftX 等连续量，直接绘制浮漂位移）
```

关键约定：

- **BiteEngine 是纯逻辑**，不依赖 SpriteKit/SwiftUI，可单测；时间参数全部集中在 `BiteParameters`。
- **GameViewModel 只发布离散量**（漂相、露目数、计数、提示语），连续量由场景每帧拉取，避免 60fps 触发 SwiftUI 刷新。
- **导航约定**：GameView 与 SettingsView 均为独立 `fullScreenCover`，自带返回（按钮 + 边缘左滑），不共用首页导航栈。

## 构建与 CI

- 本地开发：`brew install xcodegen && xcodegen generate`，打开 `FishingGame.xcodeproj`。
- CI（macos-15 runner）：XcodeGen 生成工程 → `xcodebuild -configuration Release CODE_SIGNING_ALLOWED=NO` → `.app` 装入 `Payload/` 压成 `App-unsigned.ipa` → 按 `VERSION` 打 `v*` 标签并发布 Release。
- `.gitignore` 忽略生成的 `FishingGame.xcodeproj/` 与所有构建产物。
