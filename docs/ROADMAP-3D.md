# 3D 迁移路线（DOC-ROADMAP）

> 修订记录：第 2 版 / 依据审查意见 D-048（初版准出条件写成「效果满意」，不可判定）/ 变更摘要：每个阶段改为「可在当前仓库验证」的硬条件 + 回滚点。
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
| 准出 | ① `renderer=scene3d` 能完整玩 F-01–F-05；② `renderer=spritekit` 同样可玩；③ tier1 帧率 ≥55fps；④ 单测全绿 |
| 可回滚点 | tag `v1.5.0-3d-graybox` |
| 失败兜底 | 3D 场景起不来 → 默认回 spritekit，不阻塞发版 |

## 2. 阶段二 · 材质与水（R2）

| 项 | 内容 |
|---|---|
| 交付 | 水面 standard 级别（折射 + 法线 + 焦散）、三套光照、Tonemap/Bloom |
| 准出 | ① T-01 通过（折射无闪烁、无漏色）；② tier2 帧率 ≥58fps；③ 曝光/死黑达标（[DOC-RENDER §6](../RENDER-SPEC.md)） |
| 可回滚点 | tag `v1.6.0-3d-water` |
| 失败兜底 | SCNTechnique 不稳 → 降 basic，水面效果降级但不回退引擎 |

## 3. 阶段三 · 鱼与动画（R3）

| 项 | 内容 |
|---|---|
| 交付 | 四种鱼 LOD0–2 USDZ、骨骼动画、出水、入护展示、水下鱼影 |
| 准出 | ① manifest 全绿（`check_assets.py`）；② 鱼体比例误差 ≤10%；③ 未中鱼不出鱼；④ tier2 ≥58fps |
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
