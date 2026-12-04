# 测试计划（DOC-TEST）

> 修订记录：第 5 版 / 依据 v2.0.0（3D 重做与去设备化）/ 变更摘要：新增 §3.3「P-x 离屏快照验收」（3 光照 × 3 画质 9 张 3D + 2D 基线、CI artifact `render-snapshots`、人工逐张登记 Q-01…、两轮对照口径）；Q-02 改为用户选择 + 会话级回落口径；§4 T-01 / T-02 标注未实测 / 未执行；§5 回归范围补快照契约用例。
>
> 上一版（第 4 版）：§3.2 R5 内容用例 C-01…C-06——水域权重、装备影响、图鉴解锁、成就触发、任务每日刷新、旧档迁移；对应 `ContentProgressTests.swift`、`GearBalanceTests.swift`。
>
> 目的：把「稳定 60 帧 / 输入 <50ms / 存档 100% 恢复」变成可执行、可判定的验收。
> 上游：[DOC-PERF](../PERFORMANCE-BUDGET.md)、[DOC-UI](../UI-UX-SPEC.md)、[DOC-GD](../GAME-DESIGN.md)。

---

## 1. 缺陷四级定义

| 等级 | 定义 | 例 |
|---|---|---|
| 阻断 | 崩溃/存档丢失/无法继续 | 启动闪退、渔获清零 |
| 严重 | 核心玩法失真或指标不达标 | 真口窗口被拉长、黑漂不可见、输入 >100ms |
| 一般 | 体验瑕疵但可玩 | 提示位置偏移、音效延迟可感知 |
| 轻微 | 观感 | 文案措辞、图标不齐 |

## 2. 量化基线

| 指标 | 基线 | 测量方法 | 谁测 |
|---|---|---|---|
| 帧率 | 60fps，波动 ≤ 5% [[test.fpsShare]] | `CADisplayLink` 采样 60s，统计 P95 与标准差 | 专项测试 |
| 输入时延 | ≤ 0.05 [[input.latencyMax]] s | 240fps 录屏数帧（按下 → 画面变化） | 专项测试 |
| 音画同步 | ≤ 2 [[audio.syncFrames]] 帧 | 240fps 录屏，音频波形起点 vs 动作首帧 | 音频设计师 |
| 存档恢复 | 100 [[save.recoveryRate]] % | 强杀 20 次 + 人为损坏主档 10 次 | 功能测试 |
| 加载 | 冷启动首帧 ≤ 2.5s，场景切换 ≤ 1.2s | Instruments App Launch | 性能审查 |
| 过冲 | ≤ 0.15 目 | 单测 | 代码审查 |

## 3. 功能用例（回归集）

| 编号 | 用例 | 判过 |
|---|---|---|
| F-01 | 真口窗口内提竿 | 中鱼计数 +1 |
| F-02 | 窗口耗尽 | 吐饵 + 鱼离窝 |
| F-03 | 假口提竿 | 惊鱼 + 连竿清零 |
| F-04 | 空竿 | 不计数、不惩罚 |
| F-05 | 连点 5 次 | 判定 1 次 |
| F-06 | 引导浮层停留 60s | 关闭后无吐饵 |
| F-07 | 强杀后重启 | 渔获完整 |
| F-08 | 主档损坏 | 回退备份并提示 |
| F-09 | 调 8 钓 2 | 窗口变短、幅度变小 |
| F-10 | 钓 0 目 | 露目 0，不崩溃 |
| F-11 | 黑漂全程 | 漂体没入、露目 0 |
| F-12 | 未中鱼待口 3 分钟 | 不出现鱼体 |

### 3.1 R4 画质 / 渲染 / 存档用例

| 编号 | 用例 | 判过 |
|---|---|---|
| Q-01 | 画质档切换（低 / 中 / 高） | 切换后水面档位、反射/焦散、后处理开关与 [DOC-PERF §2.5](../PERFORMANCE-BUDGET.md) 表一致；不崩溃、不掉帧到 50fps 以下 |
| Q-02 | 渲染选择与会话回落 | 全新安装默认 `scene3d` + 中画质，不按机型 / 芯片判定；用户在首启风格页 / 设置页自选并持久化、重启保持；已有显式选择不被迁移覆盖；3D 技术异常仅本次会话回落 2D，不写持久偏好（[DOC-ARCH §7.1](../ARCHITECTURE.md)） |
| Q-03 | 设置持久化 | 后端、画质档、光照预设、音量写入 UserDefaults；模拟重启加载后取值一致 |
| Q-04 | 后处理开关 | Tonemap / Bloom / DOF 可单独关；关闭 DOF 后景深 near/far 与模糊半径复位，不留残留参数 |
| S-01 | 强退恢复 | 写入一批渔获后重新从持久化加载：总尾数、大鱼数、最近渔获列表完全一致（代码级单测 `SaveRestoreTests` 覆盖；真机强杀轮次未执行） |
| S-02 | 损坏降级不丢档 | 主档替换为损坏字节：加载不崩溃；可解析字段按现有降级策略保留，不整档清零；备份可用时回退备份；全损时返回安全默认值并置 `didRecoverFromDamage` |
| S-03 | 空存档首次加载 | 无存档字节时首次加载返回零值（总尾数 0、大鱼数 0、最近渔获空），不崩溃 |

### 3.2 R5 内容 / 长线用例

| 编号 | 用例 | 判过 |
|---|---|---|
| C-01 | 水域权重与系数 | 三水域注入固定 `unit` 选种，返回鱼种与 [DOC-FISH §12] 权重表逐段一致；水深 / 雾 / 延迟 / 窗口系数 / 口密系数与 [DOC-GD §7] 表一致（40 [[zone.pond.latencyMs]] / 60 [[zone.reservoir.latencyMs]] / 80 [[zone.giant.latencyMs]] ms；0.10 [[zone.pond.fogDensity]] / 0.18 [[zone.reservoir.fogDensity]] / 0.25 [[zone.giant.fogDensity]]）；全零权重段返回 `.crucian`，断言不依赖随机数 |
| C-02 | 装备影响与扣款 | 换竿后抛距 = `rod.castM`（8.0 [[gear.rod.entry.castM]] / 11.0 [[gear.rod.mid.castM]] / 14.0 [[gear.rod.top.castM]] m）；有效窗口 = `line.windowScale × bobber.sensitivity`；断线阈值 = `min(rod.breakKg, line.tensionKg)`；阈值内断线概率 0.02，超出按 `0.02 + excess/threshold × 1.5` 线性放大且上限 0.90；商店成交后扣币 = 售价，余额不足不可购，`replacing(itemID:)` 对未知 id 返回 nil |
| C-03 | 图鉴解锁 | 8 条按成体 / 幼体分别登记；重复登记只更新 `maxLengthM` 与 `count`、不重置 `firstCaughtAt`；草 / 青幼体稀有度降一档；未解锁条目不显示名称与数据 |
| C-04 | 成就触发 | 14 个成就按 `ProgressSnapshot` 顺序评估：连竿 3 [[ach.streak.target]] 尾、单尾 5.0 [[ach.bigFish.kg]] kg、夜钓 20 [[ach.night.startHour]] 时–5 [[ach.night.endHour]] 时、连续 5 [[ach.noBreak.rounds]] 局无断线、图鉴 8/8、当日 3 条任务等阈值逐条断言；已解锁项不重复发奖 |
| C-05 | 任务每日刷新 | 每日生成 3 [[task.daily.count]] 条；4 [[task.daily.resetHour]] 时换日；同 `dayKey + seed` 幂等；尾数型 5 [[task.catch.count]] 尾、指定鱼种型 1 [[task.species.count]] 尾、限时型 90 [[task.timed.seconds]] s 内 3 [[task.timed.count]] 尾；进度文案形如 3/5；奖励落在 80 [[econ.task.rewardMin]]–200 [[econ.task.rewardMax]] 金币且确定性取值 |
| C-06 | 旧档迁移 | v1.8 旧档升级后 `taidiao.stats.v1` 渔获统计原样保留（不读 / 不写 / 不重置）；v2 档案按主档 → 备份档 → 默认档链路加载；主档坏字节回退备份，备份全损返回安全默认；缺字段补默认、不整档清零；金币 / 图鉴 / 成就 / 任务 / 拥有装备重进后一致 |

### 3.3 P-x 离屏快照验收（v2.0.0）

| 编号 | 用例 | 判过 |
|---|---|---|
| P-01 | 快照矩阵出图 | 离屏渲染 3 光照预设（正午 / 黄昏 / 阴雨）× 3 画质档（低 / 中 / 高）= 9 张 3D 快照，外加 1 张 2D 基线；规格 1080×1920；用例 `Scene3DSnapshotTests.testRenderNineSnapshots` / `testRender2DBaseline`；CI 把快照收进 artifact，名 `render-snapshots`（release.yml「Collect / Upload render snapshots」，保留 14 天） |
| P-02 | 镜头与构图契约 | `testCameraCompositionContract` / `testWaterNodeExistsWithGeometry` / `testSkyAndBackdropPresent` 断言：FOV 落在 58–62°、机位 1.35 [[camera.eyeHeight]] m、俯角 16 [[camera.pitch]] °、中画质 HDR 开启、水面节点带几何、天穹与远景剪影存在；契约不达标即单测红 |
| P-03 | 人工逐张查看 | 9 张 3D + 2D 基线逐张登记观感问题，编号 Q-01、Q-02…（按水面 / 光照 / 鱼体 / 后处理 / 构图分类）；每张记录光照 × 画质坐标、问题描述与严重级 |
| P-04 | 两轮对照口径 | 第一轮对照设计规格（[DOC-RENDER](../RENDER-SPEC.md) / [DOC-WATER](../WATER-SYSTEM.md) / [DOC-FISH](../FISH-SYSTEM.md)）；第二轮与上一版 artifact 前后对照，记录回退 / 改善项；CI 与模拟器快照只作结构与契约证据，观感结论待真机复核，不得记为真机通过 |

## 4. 技术验证用例（3D 迁移前置）

| 编号 | 验证 | 门槛 | 状态 / 不过怎么办 |
|---|---|---|---|
| T-01 | 等效水面真机表现（法线扰动 / 无漏色；真·SSR 为后续项，见 [DOC-ROADMAP §5.3](../ROADMAP-3D.md) 与 [ADR-002](ADR/ADR-002-water-rendering.md)） | 无闪烁、无漏色 | **未执行（本轮无真机）**；CI 快照仅作结构证据，不作真机观感结论 |
| T-02 | tier1 机型跑满水面 | ≥58fps 持续 5 分钟 | **未执行（本轮无真机）**；不把设计目标填作实测；降级口径见 [DOC-WATER §10.6](../WATER-SYSTEM.md) |
| T-03 | USDZ 加载与骨骼动画 | 加载 ≤300ms，动画无抖动 | 回落 billboard |
| T-04 | 3D 场景内点击水面提竿 | 命中准确、时延 ≤50ms | 改为全屏手势层 |
| T-05 | 3D + SwiftUI HUD 叠加 | 无坐标错位、无掉帧 | HUD 改 UIKit 承载 |

## 5. 回归范围（每次发版必跑）

1. 单测：`BiteEngineTests`、`ProportionAndTuningTests`、`RendererModeTests`、`Fish3DTests`、`SaveRestoreTests`、`Scene3DSnapshotTests` 全绿。
2. F-01–F-12 全跑。
3. 离屏快照：9 张 3D + 2D 基线出图成功，artifact `render-snapshots` 可下载；契约断言（P-02）通过。
4. 三档机型帧率抽样（XR / 13 / 16）——**未执行（本轮无真机）**，留待真机轮次。
5. 存档损坏注入 1 次。
6. 文档校验：`python3 tools/check_docs.py` 0 error；`python3 tools/check_assets.py` 0 error。

## 6. 真机矩阵

| 机型 | 系统 | 用途 |
|---|---|---|
| iPhone XR | iOS 16/17 | tier1 底线 |
| iPhone 13 | iOS 17 | tier2 主测 |
| iPhone 16 | iOS 18 | tier3 画质 |

## 7. 禁止项

1. 禁止用模拟器结果代替真机帧率结论。
2. 禁止「看起来没问题」作为判过依据（必须给数据或录屏帧号）。
3. 禁止跳过存档损坏注入。

## 8. 验收方法

| 条目 | 判过 |
|---|---|
| 单测 | 全绿，0 failure |
| 基线 | §2 全项达标 |
| 技术验证 | T-01–T-05 全部通过或已按降级路线处置 |
| 文档 | check_docs 0 error |
