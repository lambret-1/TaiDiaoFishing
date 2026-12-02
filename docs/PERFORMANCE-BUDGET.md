# 性能预算（DOC-PERF）

> 修订记录：第 2 版 / 依据审查意见 D-033（初版三档数字无推导，属拍脑袋；且未说明降级开关与帧时间的关系）/ 变更摘要：补 §2.2 推导、§4 降级开关表、§5 测量方法。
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

## 3. 帧时间分配

| 项 | 预算 | 归属 |
|---|---|---|
| 阴影 pass | 1.0ms | render |
| 水面 pass（含折射） | 2.0–4.0ms | render |
| 鱼（1 高模 + 3 中模） | 2.0ms | render |
| 后处理（Bloom/DOF/Tonemap） | 1.5ms | render |
| 场景其余 | 1.5ms | render |
| 物理（SceneKit 约束 + 自研弹簧 120Hz） | 3ms | physics |
| 判定 + HUD 数据 | 2ms | logic |

## 4. 降级开关表

| 开关 | 关掉省 | 触发条件 |
|---|---|---|
| 水面折射 | 1.5ms | 连续 3s < 55fps |
| 平面反射 | 2.5ms | tier1 直接关 |
| Bloom | 0.6ms | 同上 |
| DOF | 0.5ms | 同上 |
| 阴影 | 1.0ms | 极端（< 50fps 持续 5s） |
| 背景鱼 3→1 条 | 0.8ms | 同上 |

降级必须**写日志 + 上报一次**（本地计数即可），不许静默。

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
