# 3D 迁移路线（DOC-ROADMAP）

> 修订记录：第 4 版 / 依据议题七 R3（鱼与动画收口状态登记）/ 变更摘要：R3 准出标记「代码已落地，真机验收未执行」；登记未实测项 U-3D-01 鱼体对比度、U-3D-02 LOD 切换目视、U-3D-03 体长像素比对；R1/R2 保持「已落代码待真机验收」。
>
> 目的：分阶段把 2D 表示层换成 3D，同时把判定内核当资产保护起来。
> 上游：[ADR-001](ADR/ADR-001-3d-engine.md)、[DOC-PERF](../PERFORMANCE-BUDGET.md)、[DOC-TEST](../TEST-PLAN.md)。

---

## 0. 不变式（全阶段有效）

1. `BiteEngine` / `FloatPhase` / `TuningSetup` / `StatsStore` 不改行为（只允许新增只读接口）。
2. 任意时刻 `rendererMode=spritekit` 必须能跑通完整玩法（回退开关，CI 不删）。
3. 每阶段结束必须有 tag，可回滚。

## 1. 阶段一 · 灰盒（R1）

| 项 | 内容 |
|---|---|
| 交付 | `Rendering/FishingScene3D.swift`、`WaterSurface`（basic）、`FloatNode3D`（灰盒）、`HudOverlay` 复用、输入层接入 |
| 技术 | SceneKit 场景 + 正交/透视相机（[DOC-SCALE §3.5](../SCALE-CAMERA.md)）+ 平面网格水面 + 判定内核只读接入 |
| 准出条件 | ① `renderer=scene3d` 能完整玩 F-01–F-05；② `renderer=spritekit` 同样可玩；③ tier1 帧率 ≥55fps；④ 单测全绿 |
| 准出状态（R1） | ① 双路径可玩（scene3d / spritekit）——已落代码，待真机验收；② Debug HUD（FPS / p95 帧时间 / 输入延迟）——已落代码，待真机验收；③ renderer 切换单测——已落代码，待单测与 CI 验收；④ 双路径编译通过——已落代码，待 CI 编译验收 |
| Debug HUD 参数 | FPS 取 1.0 [[debug.hud.windowSec]] s 滑动均值；p95 帧时间统计窗口 120 [[debug.hud.p95Frames]] 帧；设置页长按版本号 1.0 [[debug.hud.longPressSec]] s 开启隐藏项 |
| 可回滚点 | tag `v1.5.0-3d-graybox` |
| 失败兜底 | 3D 场景起不来 → 默认回 spritekit，不阻塞发版 |

## 2. 阶段二 · 材质与水（R2）

| 项 | 内容 |
|---|---|
| 交付 | 水面 standard 级别（折射 + 法线 + 焦散）、三套光照、Tonemap/Bloom |
| 准出条件 | ① T-01 通过（折射无闪烁、无漏色）；② tier2 帧率 ≥58fps；③ 曝光/死黑达标（[DOC-RENDER §6](../RENDER-SPEC.md)） |
| 准出状态（R2） | ① 水面标准档（Gerstner 波 + 双速法线 + 屏幕空间折射 + 反射降级链 + 焦散）——已落代码，待真机验收；② 三套光照预设（日光/黄昏/阴雨）——已落代码，待真机验收；③ HDR/Bloom 后处理——已落代码，待真机验收 |
| 未实测项 | **T-01 折射真机表现**：无闪烁、无漏色，本轮无真机未实测；判定方法见 [DOC-WATER §10.7](../WATER-SYSTEM.md)。**T-02 真机帧率**：tier2 P95 ≥ 58 [[perf.tier2.targetFps]] fps，本轮无真机未实测；判定方法见 [DOC-PERF §2.3](../PERFORMANCE-BUDGET.md)。两项在真机验收前不得记为通过 |
| 可回滚点 | tag `v1.6.0-3d-water` |
| 失败兜底 | SCNTechnique 不稳 → 降 basic，水面效果降级但不回退引擎 |

## 3. 阶段三 · 鱼与动画（R3）

| 项 | 内容 |
|---|---|
| 交付 | 四种鱼 LOD0–2 USDZ、骨骼动画、出水、入护展示、水下鱼影 |
| 准出 | ① manifest 全绿（`check_assets.py`）；② 鱼体比例误差 ≤10%；③ 未中鱼不出鱼；④ tier2 ≥58fps |
| 准出状态（R3） | 程序化网格 / 体波 / 三态 / LOD / 出场演出 / 诊断导出——代码已落地，真机验收未执行；R1、R2 各项保持「已落代码待真机验收」 |
| 未实测项 | **U-3D-01 鱼体对比度**（真机截图比对鱼体与背景明度）：未执行；**U-3D-02 LOD 切换目视**（≤3.0m LOD0、≤6.0m LOD1、>6.0m LOD2 三档目视切换）：未执行；**U-3D-03 体长像素比对**（同屏浮漂与鱼量像素，换算误差 ≤10%）：未执行。连同 R2 的 **T-01 折射**、**T-02 真机帧率**，本轮均未执行；真机验收前不得记为通过，措辞一律记「未执行」 |
| 可回滚点 | tag `v1.7.0-3d-fish` |
| 失败兜底 | 模型不可用 → billboard（现有 12 张写实 PNG），manifest 标 placeholder |

## 4. 阶段四 · 美术与打磨（R4）

| 项 | 内容 |
|---|---|
| 交付 | 岸线/芦苇/水草、后处理定稿、音效与三套 BGM、设置页画质档、性能验收 |
| 准出 | ① 三档机型全部 ≥58fps；② 音画 ≤2 帧；③ 输入 ≤50ms；④ 存档 100% 恢复；⑤ 文档校验 0 error |
| 可回滚点 | tag `v1.8.0-3d-gold` |
| 失败兜底 | 画质项逐个开关降级（[DOC-PERF §4](../PERFORMANCE-BUDGET.md)） |

## 5. 后续迁移项（RealityKit）

- 前置：最低部署版本 ≥ iOS 18（`RealityView` 可用）+ [ADR-001](ADR/ADR-001-3d-engine.md) 重评。
- 触发条件：A16+ 机型占比 ≥ 60%，且 SceneKit 水面维护成本超过重写成本。
- 迁移方式：只换渲染层，判定内核与 HUD 不动。

## 6. 轮次承诺

| 轮次 | 承诺 | 超期处置 |
|---|---|---|
| R1 | 灰盒可玩 + 回退开关 | 超 1 轮 → 降级为「只做水面 + 浮漂 3D，鱼继续 2D」 |
| R2 | 水面 standard | 超 1 轮 → 锁 basic 发版 |
| R3 | 四鱼接入 | 超 1 轮 → 先发 2 鱼（鲫/鲤），草/青用 billboard |
| R4 | 打磨定稿 | 超 1 轮 → 按「画质项可缺、指标不可缺」发版 |

## 7. 验收方法

| 条目 | 方法 |
|---|---|
| 每阶段准出 | 对照本节表格逐条打勾，证据（录屏/日志/单测输出）附在纪要 |
| 回滚有效 | 每阶段结束用上一 tag 构建一次，确认能装能玩 |
| 不变式 | CI 里保留 spritekit 路径编译检查 |
