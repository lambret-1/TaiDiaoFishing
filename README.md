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
- 反馈三件套：浮漂视觉（目格位移）+ 震动 + 系统音效
- 渔获、连竿、大鱼统计本地持久化

## 下载安装（未签名 IPA）

GitHub Actions 每次推送到 `main` 自动构建并发布 Release：

1. 打开 [Releases](https://github.com/lambret-1/TaiDiaoFishing/releases)，下载 `App-unsigned.ipa`
2. 未签名包需自签或侧载安装（AltStore / Sideloadly / 巨魔等）
3. iOS 16+，iPhone 竖屏

## 本地开发

```bash
brew install xcodegen
xcodegen generate          # 生成 FishingGame.xcodeproj（已 gitignore）
open FishingGame.xcodeproj
```

## CI 流水线

`.github/workflows/build.yml`：checkout → 读 `VERSION` → 安装 XcodeGen → 生成工程 → `xcodebuild`（`CODE_SIGNING_ALLOWED=NO`）→ `Payload/` 打包 `App-unsigned.ipa` → 按 `VERSION` 打 `v*` 标签发布 Release（含字节数），失败时上传 `xcodebuild.log` 工件。
