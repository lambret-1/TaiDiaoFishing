# 渲染规范（DOC-RENDER）

> 修订记录：第 5 版 / 依据 v2.0.0（2D/3D 去设备化 + 3D 画质重做）/ 变更摘要：新增 §2.1 镜头口径（42mm / 机位 1.35m / 俯角 16° / FOV 60° 契约区间 58–62° / 水面占屏与浮漂落点）、§2.2 水面 PBR 三槽位与贴图来源、§2.3 鱼体 PBR 槽位；§3.2 阴影口径对齐代码（deferred + 软边）；既有 §3.3 / §3.4 后处理定稿不变。
>
> 上一版（第 4 版）：§3.4 后处理定稿（R4）——Tonemap / Bloom / 轻 DOF 三项可单独关，关 DOF 复位景深参数；§3.5 场景美术锚点（R4）。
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
| 鱼体 | 贴图（albedo） | 0.0 | 0.42（无粗糙度贴图槽位时回退常量） | 中（0.6 强度鳞片法线） | 湿润感靠 specular，不靠提高亮度；三槽位见 §2.3 |
| 鱼鳍 | 深色面片（alpha） | 0.0 | 0.55 | 中 | 半透 0.62，双面，不写深度 |
| 水面 | 深度渐变贴图 | 0.02 | 0.08 | 程序化双速法线 | 三槽位见 §2.2，细节见 [DOC-WATER](../WATER-SYSTEM.md) |
| 竿身 | `#1C1A1B` | 0.15 | 0.35 | 无 | 锥形 |

统一规则：所有材质 `lightingModel = .physicallyBased`；除水面外禁止 `SCNProgram`（见 [ADR-001 §4](ADR/ADR-001-3d-engine.md) 第 4 条）。

### 2.1 镜头口径（v2.0.0）

镜头由 `Scene3DBuilder` 单一装配入口写入名为 `mainCamera` 的相机节点；实时视图、首启预览卡、离屏快照三处共用同一装配结果（见 [DOC-ARCH §7.2](../ARCHITECTURE.md)），快照测试按节点名回读下列契约。

| 参数 | 值 | 区间 / 说明 |
|---|---|---|
| 等效焦距 | 42 [[camera.focal]] mm | 35–50mm：不用广角（拉扁鱼体），不用长焦（压缩水线） |
| 机位高度 | 1.35 [[camera.eyeHeight]] m | 钓手坐姿视角，区间 1.2–1.6m |
| 机位俯角 | 16 [[camera.pitch]] ° | 区间 12–20°：太小看不到水面，太大变俯视 |
| 垂直视场角 FOV | 60 [[camera.fov]] ° | 契约区间 58–62°；超出区间由快照契约断言拦截 |
| 水面占屏 | 0.62 [[camera.waterRatio]] 屏高 | 区间 0.55–0.65；水线落在画面上 1/3 附近 |
| 浮漂静止落点 | 0.62 [[camera.floatDropRatio]] 屏高（距底边） | 区间 0.60–0.70；漂位是构图锚点，不为好看改 |

机位为岸边第三人称固定视角，不做自由视角、不做第一人称（沿用 [DOC-SCALE §3.5](../SCALE-CAMERA.md)）。

### 2.2 水面 PBR 三槽位（v2.0.0）

水面材质为 `physicallyBased`，三个贴图槽位全部由 `WaterFactory` 程序化生成（无 DCC 资产时的可替换槽位，贴图来源与算法见 [DOC-WATER §10](../WATER-SYSTEM.md)）：

| 槽位 | 内容 | 贴图来源 / 口径 |
|---|---|---|
| diffuse（基色） | 深度渐变贴图：近岸浅 `#3E8FA8` → 远水深 `#0B2434`，纵向 4×256 烘进贴图 | 视深颜色差不靠片元着色器改色：避免 shader modifier 的 uniform 传递在目标设备编译失败导致整片水面变黑 |
| transparent（透明度） | 透明度渐变贴图：近岸 0.55（看得穿水体）→ 深处 0.92（积深偏不透明），4×256 灰度 | 等效深度修正；`blendMode = .alpha`、`writesToDepthBuffer = false`、双面 |
| normal（法线） | 512 [[water.normal.sizePx]] px 可平铺法线，双速滚动 0.02 [[water.normal.scroll1]] / 0.035 [[water.normal.scroll2]] uv/s | 两层不同速度叠加出水波层次，单层滚动会显得整片平移 |

反射不走镜像 pass：赋 `scene.lightingEnvironment` 程序化天空图（IBL），Fresnel 由 PBR 自然产生，F0 = 0.04 [[water.fresnel.f0]]；`metalness 0.02`、`roughness 0.08`，保留 IBL 反射但不做镜面硬反射。

### 2.3 鱼体 PBR 槽位（v2.0.0）

| 槽位 | 内容 | 口径 |
|---|---|---|
| diffuse（albedo） | 写实成体贴图 `fish_<species>_adult`；贴图缺失退水下染色基准纯色，不崩 | 柱面 UV：u 沿体轴（0=尾柄，1=吻端），v = 0.5 + 0.5·cosθ |
| normal（法线） | 程序化鳞片高度场法线，256px，8×6 平铺，强度 0.6 | 过大会让鳞片凸起像硬壳；细节见 [DOC-FISH §11.4](../FISH-SYSTEM.md) |
| roughness（粗糙度） | 程序化三档灰度贴图：腹部 0.70 / 鳞区中段 0.55 / 鳍根 0.35；无贴图槽位时回退常量 0.42 | 白=粗糙、黑=光滑；细微波纹扰动避免大面积平整色块 |

鱼体 `metalness 0.0`，透明度恒 1.0——水下感只由深度雾混色承担，禁止用整体透明度做水下感（[DOC-FISH §10.1](../FISH-SYSTEM.md)）。鳍为独立双面半透面片，透明度 0.62，不写深度，避免薄片遮挡鱼体造成硬边。

## 3. 光照

### 3.1 三套预设

| 预设 | 太阳色温 | 太阳照度(lx) | 天空环境光（相对） | 曝光 | 用途 |
|---|---|---|---|---|---|
| 正午 daylight | 5600 [[render.light.dayK]] K | 10000 [[render.light.dayLux]] lx | 0.45 | 0.0 [[render.tonemap.exposure]] | 默认 |
| 黄昏 dusk | 3200 [[render.light.duskK]] K | 3000 [[render.light.duskLux]] lx | 0.30（偏橙） | 1.15 | 情绪场 |
| 阴雨 overcast | 7500 [[render.light.overcastK]] K | 5000 [[render.light.overcastLux]] lx | 0.70（大面积柔光） | 1.05 | 低对比 |

预设切换：色温、照度与环境光在 1.2 [[render.light.transitionSec]] s 内线性插值过渡，禁止跳变；过渡期间曝光锚定上表值，不随插值漂移。

主光方向固定：方位 35°、高度角 72°（钓手身后偏左上），保证漂尾在左上受光、右下有暗部——**这个方向不允许为好看而改**，因为它决定了「漂尖是否好认」。

### 3.2 阴影

- 主光为平行光，投射 deferred 阴影（`shadowMode = .deferred`），软边半径 6 [[water.shadow.blurPt]] pt、采样 8 片，bokeh 边缘柔化；禁止多重阴影。
- 只有浮漂与岸线景物投影到水面，鱼不投（水下无直射阴影，改用雾化，见 [DOC-FISH §10.1](../FISH-SYSTEM.md)）。

### 3.3 Tonemap 与后处理

| 项 | 参数 | 区间 | 说明 |
|---|---|---|---|
| Tonemap | ACES 近似（Narkowicz 曲线） | —— | 单调、不偏色；为近似实现，非官方 ACES 原色变换 |
| 高光压缩系数 | 0.15 [[render.tonemap.accent]] | 0.10–0.20 | ACES 近似曲线的高光压缩权重，仅作用于 >1.0 的 HDR 高光段 |
| 曝光 | 0.0 [[render.tonemap.exposure]] EV | 0.0–1.2 | 单场景只允许 ±0.2 微调；+1EV 会把天空/水面线性值推过 1.0 削顶成白（快照实测） |
| Bloom 阈值 | 0.8 [[render.bloom.threshold]] | 0.75–0.95 | 只作用于高光（水线、太阳反射、漂尾） |
| Bloom 强度 | 0.25 [[render.bloom.intensity]] | 0.05–0.60 | 过 0.60 视为过曝 |
| DOF | 焦点取近焦 8.0 [[render.dof.nearM]] m / 远焦 20.0 [[render.dof.farM]] m 中值，f/8 保守光圈、6 叶片，背景模糊半径 ≤ 3.0 [[render.dof.blurPt]] pt | 只压远景，不压近景鱼体与浮漂 | 只用于天空与远岸 |
| 暗角 | 0.06 | 0–0.10 | —— |

**后处理降级**：HDR/Bloom 后处理链初始化失败（`SCNTechnique` 不可用或编译失败）时，直通无后处理路径——Tonemap 与 Bloom 全部跳过，输出线性转 sRGB 的直出画面；禁止黑屏、禁止纯色兜底、禁止丢帧。降级必须写日志并本地计数，与 [DOC-WATER §10.6](../WATER-SYSTEM.md) 降级开关表合并执行。

### 3.4 后处理定稿（R4）

| 项 | 定稿口径 | 参数 |
|---|---|---|
| Tonemap | ACES 近似（Narkowicz 曲线），单调不偏色；曝光 0.0 [[render.tonemap.exposure]] EV | 高光压缩系数沿用 0.15 [[render.tonemap.accent]] |
| Bloom | 阈值 0.8 [[render.bloom.threshold]]，强度 0.25 [[render.bloom.intensity]]；只作用于水线、太阳反射、漂尾等高光 | 过 0.60 视为过曝（沿用 §3.3） |
| 轻 DOF | 仅作用于远景（天空与远岸），不压近景鱼体与浮漂；景深下限 8.0 [[render.dof.nearM]] m、上限 20.0 [[render.dof.farM]] m，焦点取二者中值，f/8 保守光圈、6 叶片，模糊半径 ≤ 3.0 [[render.dof.blurPt]] pt | 近景（漂、≤3m 鱼）自然落在焦内 |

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
