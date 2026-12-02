# TaiDiaoFishing · 台钓·看漂

真实台钓漂相模拟的 iOS 钓鱼小游戏：**核心玩法就是盯浮漂、抓真口、提竿**。

- 规则内核：化绍新台钓教学口径（顿口/顶漂/移漂/黑漂为真口，轻点/连点/乱口为假口）→ `skills/hua-shaoxin-perspective/`
- 工程结构：Paul Hudson 的 SpriteKit + SwiftUI 实践 → `skills/paul-hudson-perspective/`
- 设计文档：`docs/GAME-DESIGN.md`（漂相表与时间参数）、`docs/ARCHITECTURE.md`（结构树与数据流）

## 玩法

| 漂相 | 判定 | 处置 |
|---|---|---|
| 顿口 / 顶漂 / 移漂 / 黑漂 | 真口 | 果断提竿 |
| 轻点轻触 / 连续点动 / 乱口 | 假口 | 稳住别提（提了惊鱼） |
| 提竿晚了 | 真口窗口耗尽 | 鱼吐饵跑掉 |

- 三档钓场：休闲（窗口宽）/ 标准（真口 250–450ms）/ 大师（窗口 200–300ms，假口多）
- 反馈三件套：浮漂视觉（目格位移，静止露 2 目）+ 震动 + 运行时合成音效（环境底噪 / 中鱼水花）
- **不报点**：屏幕上不显示「真口/假口」，只靠看漂判断（震动仅提示「有口」）
- 渔获、连竿、大鱼统计本地持久化（主档 + 备份，损坏自动降级恢复）

## 下载安装（未签名 IPA）

GitHub Actions 每次推送到 `main` 自动构建并发布 Release：

1. 打开 [Releases](https://github.com/lambret-1/TaiDiaoFishing/releases)，下载 `App-unsigned.ipa`
2. 未签名包需自签或侧载安装（AltStore / Sideloadly / 巨魔等）
3. iOS 16+，iPhone 竖屏

## 本地开发

版本号由环境注入（`project.yml` 不写死版本）：

```bash
brew install xcodegen
export MARKETING_VERSION=$(tr -d '[:space:]' < VERSION)
export CURRENT_PROJECT_VERSION=1
xcodegen generate          # 生成 FishingGame.xcodeproj（已 gitignore）
open FishingGame.xcodeproj
```

单元测试（状态机 / 提竿判定 / 滤镜峰值与过冲）：

```bash
xcodebuild test -project FishingGame.xcodeproj -scheme FishingGame \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

## CI 流水线

`.github/workflows/build.yml`：

1. checkout → 读 `VERSION`（校验 `MAJOR.MINOR.PATCH`）→ 注入 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`
2. 闸门：源码中出现 `SKShapeNode.fillTexture` 直接失败（真机闪退路径回归防护）
3. 安装 XcodeGen → 生成工程 → `xcodebuild`（`CODE_SIGNING_ALLOWED=NO`）
4. 校验产物 `Info.plist` 版本号必须等于 `VERSION`，不一致直接失败
5. 跑单元测试（无可用模拟器时跳过并告警）
6. `Payload/` 打包 `App-unsigned.ipa` → 按 `VERSION` 打 `v*` 标签发布 Release（含字节数）
7. 任一步失败上传 `xcodebuild.log` / `test.log` 工件
