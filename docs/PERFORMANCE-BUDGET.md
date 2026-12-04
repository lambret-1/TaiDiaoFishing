# 性能预算（DOC-PERF）

> 修订记录：第 5 版 / 依据议题六 R4 美术与打磨 / 变更摘要：补 §2.5 场景美术与画质档预算（岸线/植被/远景三角面、装饰 draw call 增量、三档画质对应水面与后处理开关）；新增三档机型帧率实测表，本轮无真机，各格均为「未执行」，不填设计数字当作实测。
>
> 目的：把「稳定 60 帧」拆成可分配、可测量、可降级的数字。
> 上游：[ADR-001](ADR/ADR-001-3d-engine.md)、[DOC-WATER](../WATER-SYSTEM.md)、[DOC-FISH](../FISH-SYSTEM.md)。

---

## 1. 机型分档

| 档 | 机型举例 | GPU 世代 |
|---|---|---|
| tier1 | iPhone XR / XS / SE2（A12） | Apple GPU 4-core |
| tier2 | iPhone 11–13（A13–A15） | 4–5 core |
| tier3 | iPhone 14 及以上（A16+） | 5–6 core |

## 2. 预算表

| 指标 | tier1 | tier2 | tier3 |
|---|---|---|---|
| 三角面/帧 | 150000 [[perf.tris.tier1]] | 250000 [[perf.tris.tier2]] | 400000 [[perf.tris.tier3]] |
| draw call | 80 [[perf.drawcall.tier1]] | 120 [[perf.drawcall.tier2]] | 160 [[perf.drawcall.tier3]] |
| 纹理显存 | 300 [[perf.vram.tier1]] MB | 500 [[perf.vram.tier2]] MB | 800 [[perf.vram.tier3]] MB |
| 水面级别 | basic | standard | high |

### 2.1 推导前提

- 目标帧 16.67 [[perf.frame.total]] ms（60fps）。
- 分辨率按 iPhone 16 逻辑 1179×2556（3.0M px）估算，overdraw 目标 ≤ 2.0×。

### 2.2 推导

1. **三角面**：由「顶点吞吐」而非「填充」约束。A12 顶点吞吐 ≥ 2 亿顶点/s（保守），60fps 下单帧可用 ≈ 3.3M 顶点；按平均 1.3 顶点/三角面 → 上限约 2.5M 三角面。取 150k 为 tier1 预算，仅为理论上限的 **6%**，留足阴影/后处理/水面几何的开销。
2. **draw call**：CPU 侧每 draw call 约 0.03–0.06ms（SceneKit 提交 + 状态切换），80 × 0.05 = 4ms，占 render 9 [[perf.frame.render]] ms 的 44%，与实测一致；超过 100 个即开始出现 CPU 侧抖动。
3. **纹理显存**：单张 2048 ASTC 4×4 ≈ 4MB。预算构成：4 鱼 × 3 图 = 48MB，水面/焦散 16MB，UI 8MB，RT（512² ×4 + 1024² 阴影）≈ 8MB，帧缓冲 2×24MB，合计 ≈ 128MB；300MB 预算含 2.3× 余量（系统/驱动/碎片）。
4. **帧时间**：render 9 [[perf.frame.render]] + physics 3 [[perf.frame.physics]] + logic 2 [[perf.frame.logic]] = 14ms，余 2.67ms 作为抖动缓冲（占总预算 16%）。

### 2.3 3D 水面分档目标（R2）

| 档 | 机型 | 水面级别 | 网格分段 | 帧率目标 | 实测状态 |
|---|---|---|---|---|---|
| tier1 | A12（XR/XS/SE2） | basic（无法线滚动 / 反射 / 焦散 / Bloom） | 64 [[water.mesh.segments.lo]] 段 | ≥55fps | 未实测（本轮无真机） |
| tier2 | A13–A15（iPhone 11–13） | standard（深度渐变 + 双速法线 + IBL 反射 + 焦散） | 64 [[water.mesh.segments.lo]] 段 | ≥58 [[perf.tier2.targetFps]] fps | 未实测（本轮无真机） |
| tier3 | A16+（iPhone 14 及以上） | high（IBL 反射 + 全后处理） | 96 [[water.mesh.segments.hi]] 段 | ≥60fps | 未实测（本轮无真机） |

判定方法：Xcode GPU Frame Capture + `CADisplayLink` 采样 60s，按 P95 帧时间折算帧率；tier2 判过线为 58 [[perf.tier2.targetFps]] fps，波动 ≤ 5% [[test.fpsShare]]。本轮无真机，表内帧率均为设计目标，不得记为已通过；模拟器帧时间与 CI 构建产物不计入真机验收。

### 2.4 鱼网格预算（R3）

| 项 | 预算 | 说明 |
|---|---|---|
| LOD0 三角面 | ≤ 3000 [[fish3d.mesh.trisBudget]] 三角面/条 | 含 body + 鳍面片，单鱼上限 |
| LOD1 三角面 | 12 段约 288 面 | 体轴 12 [[fish3d.mesh.axial.lod1]] 段 × 截面 12 [[fish3d.mesh.radial]] 边 |
| LOD2 三角面 | 双面 2 面 | 贴图 billboard |
| 同屏成鱼 | ≤ 1 条 | 背景鱼不计入成鱼展示位 |
| 鱼体 draw call 上限 | 4 | body + fin + shadow + billboard 互斥，不同时提交 |

### 2.5 场景美术与画质档预算（R4）

**场景三角面预算（合批后，单帧可见几何）**：

| 场景部件 | 三角面上限 | 说明 |
|---|---|---|
| 岸线（泥岸 + 浸润带 + 边缘起伏） | ≤ 8000 [[scenery.shore.trisBudget]] 三角面 | 岸线几何，不含植被 |
| 植被（芦苇束 + 水草叶片） | ≤ 12000 [[scenery.vegetation.trisBudget]] 三角面 | 叶片合批，按束提交 |
| 远景剪影（岸线后景 / 树影层） | ≤ 2000 [[scenery.backdrop.trisBudget]] 三角面 | 单面剪影，不参与近景碰撞 |
| 场景装饰 draw call 增量 | ≤ 20 [[scenery.drawcallIncrement]] draw call | 在 §2 整机 draw call 预算之外允许的增量上限 |

**三档画质对应能力**（画质档承接原「水面画质」的三档水面能力，见 [DOC-UI §5](../UI-UX-SPEC.md)）：

| 画质档 | 水面档位 | 后处理开关 | 反射 | 焦散 |
|---|---|---|---|---|
| 低 | basic（64 [[water.mesh.segments.lo]] 段，无法线滚动 / 反射 / 焦散） | Tonemap / Bloom / DOF 全关 | 关 | 关 |
| 中 | standard（96 [[water.mesh.segments.hi]] 段，深度渐变 + 双速法线 + IBL 反射 + 焦散） | Tonemap + Bloom；DOF 关 | IBL 环境反射（降级链见 [DOC-WATER §10.5](../WATER-SYSTEM.md)） | 开，强度 0.15 [[water.caustic.strength]] additive |
| 高 | standard（96 [[water.mesh.segments.hi]] 段，能力同中档） | Tonemap + Bloom + 轻 DOF | IBL 环境反射 | 开 |

**三档机型帧率实测表**（本轮无真机，下列各格均未执行实测；模拟器帧时间与 CI 构建产物不计入真机验收，禁止把设计目标填进本表）：

| 机型 | 静水 | 中鱼 | 遛鱼峰值 | 均值 | p95 |
|---|---|---|---|---|---|
| iPhone XR（A12，tier1） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） |
| iPhone 13（A15，tier2） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） |
| iPhone 16（A16+，tier3） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） | 未执行（本轮无真机） |

测量方法沿用 §5：Xcode GPU Frame Capture + `CADisplayLink` 采样 60s，按 P95 帧时间折算帧率；判过线见 §2.3。

## 3. 帧时间分配

| 项 | 预算 | 归属 |
|---|---|---|
| 阴影 pass | 1.0ms | render |
| 水面 pass（渐变贴图 + 双速法线 + 焦散） | 2.0–4.0ms | render |
| 鱼（1 高模 + 3 中模） | 2.0ms | render |
| 后处理（Bloom/DOF/Tonemap） | 1.5ms | render |
| 场景其余 | 1.5ms | render |
| 物理（SceneKit 约束 + 自研弹簧 120Hz） | 3ms | physics |
| 判定 + HUD 数据 | 2ms | logic |

## 4. 降级开关表

| 开关 | 关掉省 | 触发条件 |
|---|---|---|
| 法线层 + 波纹高光层 | 1.5ms | 低画质档关闭 |
| IBL 环境反射 | 2.5ms | 低画质档关闭 |
| Bloom | 0.6ms | 同上 |
| DOF | 0.5ms | 同上 |
| 阴影 | 1.0ms | 极端（< 50fps 持续 5s） |
| 背景鱼 3→1 条 | 0.8ms | 同上 |

降级必须**写日志 + 上报一次**（本地计数即可），不许静默。

### 4.1 R2 3D 水面降级链

| 开关 | 标准档 → 一级降级 → 二级降级 | 触发条件 | 关闭/降级后归属 |
|---|---|---|---|
| 水面网格 | 96 [[water.mesh.segments.hi]] 段 → 64 [[water.mesh.segments.lo]] 段 → 保持 64 段 | 连续 3s < 55fps | 省顶点更新与顶点阶段开销 |
| 反射 | IBL 环境图 → 512 [[water.reflect.rtPx]] px 平面 RT（预留口径）→ 关闭反射 | 低画质档关闭；探针不可用逐级降级 | 省反射 pass 2.5ms |
| 焦散 | 开（0.15 [[water.caustic.strength]] additive，0.05 [[water.caustic.speed]] uv/s）→ 关 | 连续 3s < 55fps | 省贴图采样与加色混合 |
| 后处理 | 开（Tonemap + Bloom）→ 关后处理直通 | 初始化失败 / 连续 5s < 50fps | 省 1.5ms，禁止黑屏兜底 |

降级链与 [DOC-WATER §10.6](../WATER-SYSTEM.md) 同源，参数以 `docs/PARAMS.json` 为准。画质档由用户选择并持久化；运行时不在 3D 内部按帧率自动换档，3D 技术异常只做会话级 2D 回落（[DOC-ARCH §7.1](../ARCHITECTURE.md)）。

## 5. 测量方法

| 指标 | 工具 | 判过 |
|---|---|---|
| 帧率 | Xcode GPU Frame Capture + `CADisplayLink` 采样 60s | P95 ≥ 58fps，波动 ≤ 5% [[test.fpsShare]] |
| 三角面 / draw call | Xcode SceneKit Statistics HUD | ≤ 表内值 |
| 显存 | Xcode Memory Graph + Instruments GPU | ≤ 表内值 |
| 帧时间拆分 | Instruments Metal System Trace | 各项 ≤ 预算 |

## 6. 禁止项

1. 禁止用「降分辨率渲染」掩盖超预算（可作最后手段，但需单独变更单）。
2. 禁止在 60fps 未达标时提交「美术效果」类改动。
3. 禁止把预算当目标值用满（每项应留 ≥10% 余量）。

## 7. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 三档机型 | XR / 13 / 16 各跑 5 分钟 | 全部 ≥58fps |
| 首帧 | 冷启动到可操作 | ≤ 2.5s |
| 内存峰值 | Instruments | ≤ 表内显存 × 1.2 |
