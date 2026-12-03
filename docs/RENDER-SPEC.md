# 渲染规范（DOC-RENDER）

> 修订记录：第 4 版 / 依据议题六 R4 美术与打磨 / 变更摘要：§3.4 后处理定稿（R4）——Tonemap / Bloom / 轻 DOF 三项可单独关，关 DOF 复位景深参数；§3.5 场景美术锚点（R4）——岸线几何、芦苇/植被、风摆、浸润带与远景视差参数入库。
>
> 目的：定义 3D 画面的材质、色彩、光照与后处理口径，使不同人做出来的画面一致。
> 适用范围：所有 3D 资产材质、场景光照、后处理；不含水面算法（见 [DOC-WATER](../WATER-SYSTEM.md)）。
> 上游：[DOC-SCALE](../SCALE-CAMERA.md)（尺寸）、[ADR-001](ADR/ADR-001-3d-engine.md)（引擎）。

---

## 1. 色彩管理

| 项 | 规定 |
|---|---|
| 工作空间 | 线性（linear sRGB primaries），SceneKit `SCNView` 走 extended linear |
| 输入贴图 | 基色/Albedo = sRGB；法线/粗糙度/金属度/AO = 线性（不二次 gamma） |
| 输出 | 显示用 sRGB，经 tonemap（ACES 近似，见 §3.3） |
| 背景 | 天空为场景几何（渐变 + 太阳），禁止用纯色 clear color 兜底 |

禁止：在片元里手写 `pow(color, 2.2)` 二次校正；一次 gamma 只能出现在贴图采样入口或最终输出。

## 2. PBR 材质规范

| 材质 | 基色 | 金属度 | 粗糙度 | 法线 | 备注 |
|---|---|---|---|---|---|
| 漂身（纳米漆面） | `#E24A5B` | 0.0 | 0.28 | 弱（0.15） | 缎面高光，不许镜面 |
| 漂尾红目 | `#FF2E43` | 0.0 | 0.45 | 无 | 自发光 0.18 |
| 漂尾黑目 | `#14161A` | 0.0 | 0.50 | 无 | —— |
| 漂脚（碳脚） | `#111214` | 0.2 | 0.35 | 无 | —— |
| 鱼体 | 贴图 | 0.0 | 0.42 | 强（1.0） | 湿润感靠 specular，不靠提高亮度 |
| 鱼鳍 | 贴图（alpha） | 0.0 | 0.55 | 中 | 半透，双面 |
| 水面 | 程序化 | 0.0 | 0.05 | 程序化 | 见 [DOC-WATER](../WATER-SYSTEM.md) |
| 竿身 | `#1C1A1B` | 0.15 | 0.35 | 无 | 锥形 |

统一规则：所有材质 `lightingModel = .physicallyBased`；除水面外禁止 `SCNProgram`（见 [ADR-001 §4](ADR/ADR-001-3d-engine.md) 第 4 条）。

## 3. 光照

### 3.1 三套预设

| 预设 | 太阳色温 | 太阳照度(lx) | 天空环境光（相对） | 曝光 | 用途 |
|---|---|---|---|---|---|
| 正午 daylight | 5600 [[render.light.dayK]] K | 10000 [[render.light.dayLux]] lx | 0.45 | 1.0 [[render.tonemap.exposure]] | 默认 |
| 黄昏 dusk | 3200 [[render.light.duskK]] K | 3000 [[render.light.duskLux]] lx | 0.30（偏橙） | 1.15 | 情绪场 |
| 阴雨 overcast | 7500 [[render.light.overcastK]] K | 5000 [[render.light.overcastLux]] lx | 0.70（大面积柔光） | 1.05 | 低对比 |

预设切换：色温、照度与环境光在 1.2 [[render.light.transitionSec]] s 内线性插值过渡，禁止跳变；过渡期间曝光锚定上表值，不随插值漂移。

主光方向固定：方位 35°、高度角 72°（钓手身后偏左上），保证漂尾在左上受光、右下有暗部——**这个方向不允许为好看而改**，因为它决定了「漂尖是否好认」。

### 3.2 阴影

- 只有浮漂与竿投影到水面，鱼不投（水下无直射阴影，改用雾化）。
- 阴影贴图 1024×1024，软阴影半径 2pt，禁止多重阴影。

### 3.3 Tonemap 与后处理

| 项 | 参数 | 区间 | 说明 |
|---|---|---|---|
| Tonemap | ACES 近似（Narkowicz 曲线） | —— | 单调、不偏色；为近似实现，非官方 ACES 原色变换 |
| 高光压缩系数 | 0.15 [[render.tonemap.accent]] | 0.10–0.20 | ACES 近似曲线的高光压缩权重，仅作用于 >1.0 的 HDR 高光段 |
| 曝光 | 1.0 [[render.tonemap.exposure]] EV | 0.8–1.2 | 单场景只允许 ±0.2 微调 |
| Bloom 阈值 | 0.8 [[render.bloom.threshold]] | 0.75–0.95 | 只作用于高光（水线、太阳反射、漂尾） |
| Bloom 强度 | 0.4 [[render.bloom.intensity]] | 0.05–0.60 | 过 0.60 视为过曝 |
| DOF | 焦距点 = 浮漂平面，f/8 近似，背景模糊半径 ≤ 3pt | —— | 只用于天空与远岸 |
| 暗角 | 0.06 | 0–0.10 | —— |

**后处理降级**：HDR/Bloom 后处理链初始化失败（`SCNTechnique` 不可用或编译失败）时，直通无后处理路径——Tonemap 与 Bloom 全部跳过，输出线性转 sRGB 的直出画面；禁止黑屏、禁止纯色兜底、禁止丢帧。降级必须写日志并本地计数，与 [DOC-WATER §10.6](../WATER-SYSTEM.md) 降级开关表合并执行。

### 3.4 后处理定稿（R4）

| 项 | 定稿口径 | 参数 |
|---|---|---|
| Tonemap | ACES 近似（Narkowicz 曲线），单调不偏色；曝光 1.0 [[render.tonemap.exposure]] EV | 高光压缩系数沿用 0.15 [[render.tonemap.accent]] |
| Bloom | 阈值 0.8 [[render.bloom.threshold]]，强度 0.4 [[render.bloom.intensity]]；只作用于水线、太阳反射、漂尾等高光 | 过 0.60 视为过曝（沿用 §3.3） |
| 轻 DOF | 仅作用于远景（天空与远岸），不压近景鱼体与浮漂；景深下限 8.0 [[render.dof.nearM]] m、上限 20.0 [[render.dof.farM]] m，模糊半径 ≤ 3.0 [[render.dof.blurPt]] pt | 焦距点仍为浮漂平面（沿用 §3.3） |

- 三项（Tonemap / Bloom / DOF）可在设置中单独开关，互不连带。
- **关闭 DOF 必须复位景深参数**：near / far 焦距与模糊半径回到默认值，禁止沿用上次开启时的残留参数继续参与采样。
- DOF 关闭后近远景清晰度一致；不允许用 DOF 虚化替代模型面数不足（沿用 §4 第 4 条）。

### 3.5 场景美术锚点（R4）

| 部件 | 锚点 | 参数 |
|---|---|---|
| 岸线长度 | 4.0 [[scenery.shore.lengthM]] m | 覆盖钓手视角内可见水岸 |
| 岸线宽度 | 0.75 [[scenery.shore.widthM]] m | 泥岸带横向宽度 |
| 岸线边缘起伏 | 0.04 [[scenery.shore.edgeM]] m | 边缘不规则起伏幅度，禁止直线硬边 |
| 芦苇 | 每束 7 [[scenery.reed.blades]] 片，共 8 [[scenery.reed.bundles]] 束 | 两侧错落排布，不压漂周清场带 |
| 植被高度 | 0.4 [[scenery.veg.heightMin]] – 1.2 [[scenery.veg.heightMax]] m | 草叶/芦苇叶高度区间 |
| 风摆 | 摆幅 3.0 [[scenery.wind.amplitudeDeg]] °，摆动频率 0.6 [[scenery.wind.hzMin]] – 1.0 [[scenery.wind.hzMax]] Hz | 只摆不变亮，禁止叶片闪烁 |
| 水陆浸润带 | 高 0.15 [[scenery.wetband.heightM]] m | 贴水线上沿的暗色过渡带 |
| 远景视差 | 0.2 [[scenery.backdrop.parallax]] 比例 | 远景剪影相对岸线的视差位移系数 |

场景三角面与 draw call 预算见 [DOC-PERF §2.5](../PERFORMANCE-BUDGET.md)。

## 4. 后处理禁止项

1. 禁止 HDR 溢出（任何像素 RGB 任一通道 > 1.0 持续出现，即判定过曝；允许水线高光 ≤ 3 帧）。
2. 禁止暗部死黑（亮度 < 0.02 的面积超过画面 15%）。
3. 禁止色偏溢出（饱和通道 > 0.98 且另两通道 < 0.05 的大色块）。
4. 禁止用后处理锐化补偿模型面数不足。
5. 禁止把 Bloom 当「氛围灯」全身铺。

## 5. 表示层动效（判定无关，但必须稳定）

| 项 | 值 | 说明 |
|---|---|---|
| 主位移弹簧 ω | 33 [[motion.spring.omega]] | 决定跟手速度 |
| 阻尼比 ζ | 0.72 [[motion.spring.zeta]] | 欠阻尼但不过冲 |
| 允许过冲 | 0.15 [[motion.overshoot]] 目 | 越过目标 ≤0.165 目（含 10% 容差） |
| 水下段视差 | 0.08 [[motion.parallax]] 目/目 | 折射错位的视觉补偿 |
| 抖动幅度 | 仅乱口 ±0.35 目 | 单一定义在 `FloatPhase.jitterAmplitude` |

弹簧必须满足：3 目阶跃的过冲 ≤ 0.15 目；安定时间（±2%）≤ 220ms。超规格即为缺陷（回归用例见 [DOC-TEST §3](../TEST-PLAN.md)）。

## 6. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 曝光 | 截图取直方图，检查 >1.0 通道占比 | < 0.3% 像素 |
| 死黑 | 直方图最左 bin 占比 | < 15% 面积 |
| 过冲 | 单测：3 目阶跃采样 | ≤ 0.165 目 |
| 光照一致 | 三套预设各截一张，漂尾左上受光 | 人工比对通过 |
| 材质规范 | 反射/粗糙度抽查 | 与 §2 表一致 |

## 7. 上游条款引用

- 参数源：`docs/PARAMS.json`
- 引擎与着色器边界：[ADR-001](ADR/ADR-001-3d-engine.md)
- 水面着色：[DOC-WATER](../WATER-SYSTEM.md)
- 性能预算（Bloom/DOF 的开销归属）：[DOC-PERF §3](../PERFORMANCE-BUDGET.md)
