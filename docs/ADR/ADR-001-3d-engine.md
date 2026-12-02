# ADR-001 · 3D 引擎与着色器路径

> 修订记录：第 2 版 / 依据审查意见 D-010（初版把「SceneKit 支持平面反射」写成既成事实）/ 变更摘要：改为「能力阶梯 + 逐级降级」，并复核 RealityKit 版本门槛。
>
> 状态：已接受（CR-3D-001）｜决策人：主程｜影响范围：全部渲染代码。

## 1. 背景

目标 iOS 16+、iPhone 竖屏、单机、稳定 60 帧。现有工程是 SwiftUI + SpriteKit（2D 表示层），判定内核（`BiteEngine`）已验证。要求重制为 3D 生产级画面，且判定内核零改动接入。

## 2. 候选

| 方案 | 说明 |
|---|---|
| A. SceneKit + Metal 自定义着色器 + SpriteKit/SwiftUI HUD | 系统框架，无第三方依赖 |
| B. RealityKit（CustomMaterial）+ SwiftUI | 新框架，API 现代 |
| C. Unity / Unreal 导出 | 包体大、CI 复杂 |
| D. 纯 Metal 自研渲染器 | 可控但工作量爆炸 |

## 3. 判据（权重）

| 判据 | 权重 | 说明 |
|---|---|---|
| 帧率可控性 | 30% | 能否按 [DOC-PERF](../PERFORMANCE-BUDGET.md) 的 16.67 [[perf.frame.total]] ms 预算收敛 |
| 着色器可控性 | 25% | 水面折射/反射、焦散、后处理是否可写片元逻辑 |
| SwiftUI 集成成本 | 15% | 与现有 HUD/设置/导航栈共存 |
| 开发成本 | 15% | 单人可维护 |
| 包体 | 10% | 无引擎运行时膨胀 |
| iOS 16 可用性 | 5% | 部署目标硬约束 |

打分（5 分制）：A 4.55 / B 3.6 / C 2.8 / D 2.4。

## 4. 决策

**选 A：SceneKit 承载场景与动画，Metal 着色器承载水与后处理，HUD 用 SwiftUI 叠加。**

技术结论（逐条可查证）：

1. **SceneKit 原生只有材质与光照，没有屏幕空间折射。** 折射必须自己做：
   - 路径 1（首选）：`SCNTechnique` 多通道。第一遍渲染场景到 COLOR，第二遍水面用 `SCNProgram`（片元）采样 COLOR + DEPTH，用屏幕 UV + 深度差做折射偏移，水面几何单独一个 `categoryBitMask`。
   - 路径 2（降级）：不做折射，只做「半透明 + 法线扰动 + 菲涅尔 + 深度染色」，视觉可接受但看不到水下折射错位。
2. **平面实时反射不是 SceneKit 的现成能力。** 可用 `SCNTechnique` 再渲一遍镜像相机（成本约 +1 个 pass），或退化为：`lightingEnvironment`（IBL）+ 菲涅尔高光 + 太阳反射带贴图。默认走退化路径，反射作为可选开关。
3. **RealityKit 版本门槛复核**：iOS 16 上 RealityKit 只能通过 `ARView`（`cameraMode = .nonAR`）承载，SwiftUI 侧的 `RealityView` 是 iOS 18+ API；且 `CustomMaterial` 的自定义几何/表面着色器能力在 iOS 16 与 18 之间差异大。故 RealityKit 列为**后续迁移项**，迁移前置条件是「最低部署版本 ≥ 18.0」。
4. **SceneKit + Metal 的现实风险**：`SCNProgram` 与 PBR 材质混用在部分机型上有已知不稳定；因此水与后处理**独占** `SCNProgram`，其余物体用系统 PBR 材质，二者不混用在同一节点。
5. `SCNTechnique` 的 depth 采样在 iOS 16 可用，但需要显式声明 `DEPTH` 目标；实现前必须先过 [DOC-TEST §4](../TEST-PLAN.md) 的技术验证用例（T-01）。

## 5. 后果

正面：无第三方依赖、包体可控、判定内核零改动、HUD 沿用 SwiftUI。
负面：水面效果靠自己写 pass；需要维护两套渲染路径（3D 主路径 + 2D 回退）。
必须配套：
- 回退开关 `rendererMode`（[DOC-ARCH §7](../ARCHITECTURE.md)）；
- 水面能力阶梯与降级判据（[ADR-002](ADR-002-water-rendering.md)）；
- 每次改水材质必跑 [DOC-TEST](../TEST-PLAN.md) 的 T-01/T-02。

## 6. 放弃理由

- B（RealityKit）：iOS 16 组合下 SwiftUI 集成与着色器可控性都不达标，迁移成本后置更低。
- C（Unity）：包体 + CI（GitHub Actions macOS runner 打 IPA）复杂度不可接受。
- D（纯 Metal）：水域、鱼、UI 锚点、动画全自研，单人无法在轮次内交付。

## 7. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 引擎可用 | 灰盒场景跑起来，FPS 稳定 | 60fps 波动 ≤ 5% [[test.fpsShare]] |
| 着色器可控 | 水面片元里能读到场景 COLOR/DEPTH | 折射错位肉眼可见且无闪烁 |
| RealityKit 门槛 | 文档与部署目标一致性检查 | `IPHONEOS_DEPLOYMENT_TARGET=16.0` 时无 iOS 18 API |
