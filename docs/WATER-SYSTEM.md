# 水面系统（DOC-WATER）

> 修订记录：第 6 版 / 依据 v2.0.0（3D 画质重做）/ 变更摘要：§10.4 按决策 D-06 改为「等效折射」口径——禁用 SCNTechnique COLOR/DEPTH 多通道，深度/透明度渐变烘进贴图、反射走 IBL；§10.3 双速拆为法线层 + rippleSheen 波纹高光层；§10.6 三档画质开关对齐 `QualityTier` 低/中/高；真·屏幕空间折射列入 [DOC-ROADMAP §5.3](../ROADMAP-3D.md) 后续项，本文不保留未决实现承诺。
>
> 上一版（第 5 版）：§11「氛围联动（R4）」——昼夜/阴雨三预设对水面色、雾、环境光与远景剪影的联动清单、切换过渡时长；雨丝条数与透明度上限。
>
> 目的：把「水面」做成可实现的工程件：网格怎么建、顶点怎么动、折射怎么算、漂怎么贴水。
> 上游：[ADR-002](ADR/ADR-002-water-rendering.md)（方案与阶梯）、[DOC-RENDER](../RENDER-SPEC.md)（色彩）。

---

## 1. 组成

| 部件 | 实现 | 预算 |
|---|---|---|
| 水面网格 | 128 [[water.grid.resolution]] × 128 顶点平面，Y-up | 32k 三角面 |
| 顶点波纹 | 3 条正弦叠加（CPU 每帧写顶点 / 或 Metal 顶点函数） | 3ms 内 |
| 法线 | 可平铺法线贴图双速滚动 + 波面解析导数混合 | 512 [[water.normal.sizePx]] px |
| 折射 | 等效折射（决策 D-06，禁用 SCNTechnique）：透明面 + 深度/透明度渐变贴图 + 法线双速扰动，不采样场景 COLOR/DEPTH | 0 额外 pass |
| 反射 | IBL：程序化天空图赋 `scene.lightingEnvironment`，Fresnel 由 PBR 自然产生；降级链见 §10.5 | 0–3ms |
| 焦散 | 512 [[water.caustic.tile]] px 可平铺噪声，UV 滚动 | 极低 |
| 接触与水花 | CPU 判定 + 粒子 | 见 §5 |

## 2. 顶点位移（唯一公式）

```
h(x,z,t) = A1·sin(2π x/λ1 + 2π t/T1)
         + A2·sin(2π x/λ2 + 2π t/T2 + 1.3)
         + A3·sin(2π z/λ3 + 2π t/T3 + 2.1)

A  = 2.5 / 1.5 / 0.8 pt        λ = 110 / 150 / 62 pt        T = 2.8 / 3.6 / 1.9 s
```

法线：对 x、z 求偏导得切向量，叉乘得法线（解析式，无需差分）。
约束：位移只在 y 轴，禁止顶点做水平位移（会撕裂 UV 与折射）。

## 3. 着色（片元）

```
base      = mix(shallow #2C6E9E, deep #0C3556, saturate(depth / maxDepth))
fresnel   = F0 + (1 − F0)·(1 − NdotV)^5        F0 = 0.04
sunGlint  = pow(max(dot(R, L), 0), 220) × 0.22
color     = base + fresnel × skyColor + sunGlint + caustic
```

禁止：把 fresnel 当「整体提亮」；`F0` 固定 0.04，不允许按场景调。

## 4. 深度修正（等效折射口径）

v2.0.0 不做采样场景 COLOR/DEPTH 的屏幕空间折射：深度观感由下列等效件承担（3D 路径，实现细节见 §10.4）：

```
baseColor = mix(shallow #3E8FA8, deep #0B2434, 视深)   // 烘进 diffuse 渐变贴图
alpha     = mix(0.55, 0.92, 视深)                       // 烘进 transparent 渐变贴图
disturb   = 法线双速滚动产生的表面扰动                    // 偏移上限 0.02 [[water.refract.maxUv]] 屏幕比例
```

- 岸线/前景不做折射采样，避免漏色；等效件只改水色、透明度与表面扰动，不偏移水下物体位置。
- 降级判据：低画质档关闭法线/反射/焦散（见 §10.6）；运行时降级必须写日志并本地计数，不许静默。
- 真·屏幕空间折射（`SCNTechnique` COLOR/DEPTH 多通道）为后续项，见 [DOC-ROADMAP §5.3](../ROADMAP-3D.md)，本节不保留未决实现承诺。

## 5. 浮漂接触、涟漪与水花

- 接触：`floatY ≤ 波面 y(x)` 即入水（公式见 [ADR-002 §5](ADR/ADR-002-water-rendering.md)）。
- 水线环：跟随波面高度，半径 = 漂身直径 + 4pt。
- 涟漪：3 环，寿命 0.8 [[water.ripple.life]] s，缩放 4.0/3.4/2.8，透明度 0.7→0。
- 水花：预算 28 [[water.splash.budget]] 颗，重力 980 pt/s²，初速 220–340 pt/s（中鱼）、90–150（提竿）。
- 鱼星（未中鱼的环境暗示）：2–3 颗/次，半径 0.8–1.6pt，透明度 0.22，上浮 16–30pt / 0.9–1.4s。

## 6. 帧时间归属

| 项 | 归属 | 上限 |
|---|---|---|
| 顶点波纹更新 | CPU（渲染线程） | 1.0ms |
| 水面着色 | GPU | 2.0ms |
| 折射 pass | GPU | 1.5ms |
| 反射 pass（high） | GPU | 2.5ms |
| 粒子 | CPU | 0.5ms |

合计不得超过 render 预算 9 [[perf.frame.render]] ms。

## 7. 禁止项

1. 禁止每帧重建网格几何体（只更新顶点缓冲）。
2. 禁止用「降低水面高度/减少波纹」来规避漂尖辨识问题。
3. 禁止把反射做成全屏镜面（必须有菲涅尔衰减与波纹破碎）。
4. 禁止焦散 alpha > 0.06（会盖住漂身）。

## 8. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 波面连续 | 录屏逐帧看水线 | 无跳变、无撕裂 |
| 等效深度修正 | 近岸放参照物 | 岸线不漏色；真机表现未执行（本轮无真机） |
| 低端机帧率 | XR 连跑 5 分钟 | ≥58fps，无降级抖动；**未执行（本轮无真机）**，模拟器与 CI 帧时间不计入 |
| 漂贴水 | 黑漂全程录屏 | 水线环始终贴住 |

## 9. 水下叠层与体积光（U-01）

### 9.1 层与顺序（唯一允许的叠法）

| 序 | 层 | zPosition（2D 表示层同序） | 允许数量 |
|---|---|---|---|
| 1 | 水体垂直渐变 | 1.0 | 1 层 [[water.gradient.layers]] |
| 2 | 体积光柱 | 2.2 | ≤ 2 层 [[water.shaft.count]] |
| 3 | 鱼影 / 鱼体 | 4.0 | —— |
| 4 | 水面高光 / 水线 | 5.2 | —— |
| 5 | HUD（SwiftUI 覆盖层） | 屏上层 | —— |

**硬约束**：光柱必须在水体之后、鱼之前；任何情况下不得盖住鱼体。

### 9.2 体积光参数

| 参数 | 值 | 说明 |
|---|---|---|
| 峰值不透明度 | 0.06 [[water.shaft.peakAlpha]] | α 上限，禁止再提高 |
| 横向软边 | 束宽的 0.45 [[water.shaft.softEdge]] | α 沿束宽 0→峰值→0 平滑衰减（sin² 包络） |
| 纵向衰减 | 水面 1.0 → 水底 0.0 [[water.shaft.bottomDecay]] | 随水深线性到 0 |
| 混合模式 | additive | 只加亮，不做遮挡 |
| 摆动 | ±0.06 rad / 7.0s | 只摆不变亮：α 恒为峰值，禁止闪烁式加亮 |

实现要点：软边与纵向衰减烘焙进一张 64×128 的 1D 渐变纹理，用 add 混合的 `SKSpriteNode` / SceneKit 平面承载；
**禁止**用矩形 shape + 圆角 + 半透明填充冒充光柱（2026-12-02 真机截图即此类问题）。

### 9.3 水体本身

- 只允许一层垂直渐变：水面亮（`waterShallow`）→ 中段（`submerged`）→ 水底暗（`waterDeep`），色相连续。
- **禁止**多层半透明矩形叠加、禁止横向条带（原 `causticBands` 已删除）。
- 禁止用「加深水体」来提升鱼的可辨识度（鱼的可见性由 [DOC-FISH §10](FISH-SYSTEM.md) 负责）。

### 9.4 阴影

- 只允许浮漂 / 鱼在特定条件下投射 **1 层**软阴影：不透明度 ≤ 0.12 [[water.shadow.maxAlpha]]，模糊半径 ≥ 6pt [[water.shadow.blurPt]]。
- 禁止场景里出现无来源的块状暗斑。

### 9.5 验收（U-01）

| 条目 | 方法 | 判过 |
|---|---|---|
| 无硬边光带 | 真机截图取水面下区域，测横向 α 梯度 | 无 1px 级阶跃（相邻列 α 差 ≤ 0.01） |
| 光柱层数 | 代码检索光柱节点数 | ≤ 2，且 α 峰值 ≤ 0.06 |
| 鱼不被盖 | 遛鱼期截图 | 鱼体像素未被任何半透明层压低对比 |
| 水体无横带 | 截图画水平亮度曲线 | 无周期性横向起伏 |

## 10. SceneKit 水面实现（R2）

本章是 3D 路径（`renderer=scene3d`）的水面实现口径；§1–§9 的 2D/SpriteKit 表现与水下叠层约束继续有效，两者通过 [DOC-ROADMAP §1](../ROADMAP-3D.md) 的回退开关并存。

### 10.1 网格与分段

| 项 | 标准档（tier3 / 标准档） | 降级档（tier2） | 说明 |
|---|---|---|---|
| 水面边长 | 44 [[water.mesh.sizeM]] m（见方，Y-up，远边压到远景剪影之后） | 同左 | 覆盖钓手视角内可见水域，边界由岸线几何遮挡 |
| 网格分段 | 96 [[water.mesh.segments.hi]] 段 | 64 [[water.mesh.segments.lo]] 段 | 每边分段数；分段只更新顶点缓冲，禁止每帧重建几何体（沿用 §7 第 1 条） |

网格拓扑为均匀三角化平面；顶点位移只发生在 y 轴，禁止水平位移（沿用 §2 约束，避免撕裂 UV 与折射）。

### 10.2 三组 Gerstner 波

波面高度由三条 Gerstner 波叠加（解析式，CPU 顶点函数或 Metal 顶点阶段计算）：

```
h(p, t) = Σᵢ Aᵢ · sin(kᵢ · dot(Dᵢ, p) − ωᵢ · t)

kᵢ = 2π / λᵢ
Dᵢ = 单位方向向量（水平）
ωᵢ = 由波速与波长折算的角频率
```

| 波 | 波长 λᵢ | 振幅 Aᵢ | 角色 |
|---|---|---|---|
| 波 1（短波碎浪） | 0.8 [[water.gerstner.wl1]] m | 0.008 [[water.gerstner.amp1]] m | 高频细波纹，贡献法线细节 |
| 波 2（中波） | 1.6 [[water.gerstner.wl2]] m | 0.012 [[water.gerstner.amp2]] m | 中频起伏，主导水线滚动 |
| 波 3（长波） | 3.2 [[water.gerstner.wl3]] m | 0.02 [[water.gerstner.amp3]] m | 低频涌浪，决定漂身随波俯仰 |

方向约束：三组波的方向向量两两夹角 ≥ 35 [[water.gerstner.dirSpread]] °，禁止三波同向（同向会形成单向搓板纹，水线呈规则条带）。振幅按短波→长波递增，避免长波被短波掩盖。

### 10.3 法线贴图与双速滚动

| 项 | 值 | 说明 |
|---|---|---|
| 法线贴图尺寸 | 512 [[water.normal.sizePx]] px | 可平铺（seamless），线性过滤，双线性 |
| 法线层滚动速度 | 0.02 [[water.normal.scroll1]] uv/s | 慢速层，与短波对应，作用于水面法线贴图 |
| rippleSheen 波纹高光层 | 0.035 [[water.normal.scroll2]] uv/s，additive 0.12 | 快速层：独立贴面片，两频干涉正弦纹理，贴水面抬高 2mm 避免与水面 z-fighting；与法线层速度错开 |
| 菲涅尔 F0 | 0.04 [[water.fresnel.f0]] | 固定值，不按场景调（沿用 §3 禁止项） |

双速含义：法线层 0.02 uv/s 负责水面凹凸滚动，波纹高光层 0.035 uv/s 负责水光流动；两层不同速度叠加才有「水面在动」的层次，单层滚动会显得整片平移。法线再与 §10.2 波面解析导数混合；禁止只用解析导数而不贴法线（远距离波纹会发平）。

### 10.4 等效折射（决策 D-06：禁用 SCNTechnique）

**为什么不走 SCNTechnique**：SceneKit 的 `SCNTechnique` 需要 COLOR/DEPTH 多通道渲染，并在自定义 shader 中采样场景颜色与深度；本地无 macOS 与真机可做编译/运行验证，该多通道一旦在 iOS 16 上编译失败，结果是黑屏或零输出，排障代价不可接受。决策 D-06 因此**不使用** `SCNTechnique` 多通道，折射观感由下列等效件承担，当前实现未采样场景 COLOR/DEPTH：

| 子项 | 等效实现（代码事实） | 基准值 |
|---|---|---|
| 深度颜色 | 深度渐变贴图烘进 diffuse：近岸浅水 → 远水深水，4×256 纵向渐变，`wrapS/T = .clamp`；不用片元着色器改 diffuse，避免 shader modifier 的 uniform 传递不确定性 | 浅 `#3E8FA8` → 深 `#0B2434` |
| 透明度渐变 | 透明度渐变贴图烘进 transparent：灰度 = 不透明度，近岸看穿水体、远水积深偏不透明；`blendMode = .alpha`、`writesToDepthBuffer = false`、双面 | 浅 0.55 → 深 0.92 |
| 表面扰动 | 法线双速滚动（§10.3）作为表面扰动口径，扰动上限 0.02 [[water.refract.maxUv]] 屏幕比例，超出即钳制 | 0.02 [[water.refract.maxUv]] |
| 反射 / Fresnel | IBL：程序化渐变天空 + 太阳光晕图赋 `scene.lightingEnvironment.contents`，PBR 自动出 Fresnel；`metalness 0.02`、`roughness 0.08`，不做镜面硬反射 | 见 §10.5 |

**为什么烘贴图而不是片元插值**：视深若走 fragment modifier 取值，uniform 传递在目标设备编译失败时整片水面变黑；贴图方案零运行时 shader 取值风险，观感等价。

**后续项**：真·屏幕空间折射（`SCNTechnique` COLOR/DEPTH 多通道）列入 [DOC-ROADMAP §5.3](../ROADMAP-3D.md)，需先具备 macOS 编译验证环境；在此之前不得在文档或 UI 中宣称已实现 SSR。

**未实测项（本轮无真机）**：等效水面在真机上的无闪烁、无漏色表现尚未验证。判定方法：近岸放置参照物并录屏，逐帧检查岸线边缘不漏底色、水线处无帧间跳变；判过标准同 §8「折射深度修正」。模拟器与 CI 构建结果不计入真机验收。

### 10.5 反射与焦散

**反射 / IBL**：当前 3D 路径走反射探针（IBL）——`EnvironmentTextureFactory` 按光照预设程序化生成 512×256 环境天空图（上半天顶色 → 下半天际色，右侧叠加径向太阳光晕），赋给 `scene.lightingEnvironment.contents`；PBR 材质据此自动出 Fresnel 反射，不需要手写反射向量。

**反射降级链**（按优先级逐级取用，上一级不可用才降级，每次降级写日志，禁止静默）：

| 级 | 实现 | 分辨率 | 强度 |
|---|---|---|---|
| 1 | 反射探针（IBL / 环境反射） | 512×256 程序化环境图 | 随 Fresnel |
| 2 | 平面反射 RT（镜像 pass，预留口径） | 512 [[water.reflect.rtPx]] px | 随 Fresnel |
| 3 | 关闭反射，只留天空底色混合 | —— | —— |

反射强度随 Fresnel 在 0.25 [[water.reflect.min]] – 0.45 [[water.reflect.max]] 之间取值：掠射角取上限，俯视接近垂直取下限；禁止把反射做成全屏镜面（沿用 §7 第 3 条）。

**焦散**：水底一张 additive 动画贴图（尺寸 0.92× 水面，位于水面下 0.55m，不写深度缓冲），`lightingModel = .constant`：

| 项 | 值 | 说明 |
|---|---|---|
| 混合模式 | additive | 只加亮，不遮挡 |
| 强度上限 | 0.15 [[water.caustic.strength]] | α/加色系数上限，禁止再提高（与 §7 第 4 条旧口径并存：2D 路径 α ≤ 0.06，3D 路径 additive ≤ 0.15） |
| UV 滚动速度 | 0.05 [[water.caustic.speed]] uv/s | 可平铺噪声（256×256 三频干涉），慢速漂移 |
| 贴图平铺基准 | 512 [[water.caustic.tile]] px | 噪声平铺尺度 |

### 10.6 三档画质开关（v2.0.0，对齐 `QualityTier`）

水面能力、反射、焦散与后处理开关统一由用户选择的画质档 `QualityTier` 出口（`low / medium / high`），不再按机型自动分档；档位持久化，2D 路径不消费后处理，已存档位保留、切回 3D 继续生效。

| 能力 | 低（low） | 中（medium，默认） | 高（high） |
|---|---|---|---|
| 水面网格分段 | 64 [[water.mesh.segments.lo]] 段 | 96 [[water.mesh.segments.hi]] 段 | 96 [[water.mesh.segments.hi]] 段 |
| 水面档位 | basic：单层色 + 顶点波，无法线滚动 / 反射 / 焦散 | standard：深度渐变 + 透明度渐变 + 双速法线 + IBL + 焦散 | standard，同中档 |
| 反射（IBL 探针） | 关 | 开 | 开 |
| 焦散层 | 关 | 开，强度 0.15 [[water.caustic.strength]] additive | 开 |
| 后处理 | Tonemap / Bloom / DOF 全关 | Tonemap + Bloom；DOF 关 | Tonemap + Bloom + 轻 DOF 全开 |

运行时口径：3D 技术异常（无 Metal 设备 / 首帧看门狗超时）只做**会话级** 2D 回落，不回写持久画质档（见 [DOC-ARCH §7.1](../ARCHITECTURE.md)）；不在 3D 内部按帧率自动切换水面档。任何降级/回落必须写日志并本地计数上报一次，禁止静默；开关口径与 [DOC-PERF §2.5](../PERFORMANCE-BUDGET.md) 表合并执行，不允许两套口径。

### 10.7 R2 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 波面连续（3D） | 模拟器录屏逐帧看水线 | 无跳变、无撕裂、无单向搓板纹 |
| 法线双速滚动 | 截取相隔 2s 的两帧法线投影 | 两层错开漂移，速度比符合 0.02 [[water.normal.scroll1]] : 0.035 [[water.normal.scroll2]] |
| 等效扰动上限 | 抓帧读法线扰动 offset | 绝对值 ≤ 0.02 [[water.refract.maxUv]] 屏幕比例 |
| 反射降级链 | 逐级屏蔽探针/RT 复现 | 每级切换有日志，画面不黑屏、不崩 |
| 真机帧率与折射 | **未实测（本轮无真机）**：真机连跑 5 分钟，GPU Frame Capture + CADisplayLink 采样 | tier2 P95 ≥ 58 [[perf.tier2.targetFps]] fps；岸线不漏色、水线无闪烁 |

## 11. 氛围联动（R4）

### 11.1 三预设联动清单

三套光照预设（正午 daylight / 黄昏 dusk / 阴雨 overcast，色温与照度见 [DOC-RENDER §3.1](../RENDER-SPEC.md)）切换时，以下水面与氛围要素必须同步过渡，不允许只有主光变色而水体/剪影留在旧预设：

| 预设 | 水面色 | 雾 | 环境光 | 远景剪影 |
|---|---|---|---|---|
| 正午 daylight | 浅近岸 `waterShallow` → 深远水 `waterDeep`，对比清晰 | 轻薄，远景可辨 | 0.45 相对环境光 | 远景轮廓清楚，视差 0.2 [[scenery.backdrop.parallax]] |
| 黄昏 dusk | 水面偏暖橙反射，深水区压暗 | 中厚，远景柔和 | 0.30 偏橙 | 远景剪影偏暗、边缘柔化 |
| 阴雨 overcast | 水面低对比、灰蓝统一 | 厚雾，远景淡出 | 0.70 大面积柔光 | 远景剪影低对比，叠雨丝层 |

切换过渡：色温、照度、水面色、雾与远景剪影在 1.2 [[render.light.transitionSec]] s 内线性插值，禁止跳变（沿用 [DOC-RENDER §3.1](../RENDER-SPEC.md)）。

### 11.2 雨丝层

| 项 | 口径 | 参数 |
|---|---|---|
| 雨丝条数 | ≤ 600 [[atmosphere.rain.count]] 条 | 同屏固定条数上限，单 draw call 线段雨幕 |
| 雨丝透明度 | ≤ 0.25 [[atmosphere.rain.alpha]] α | 禁止压暗漂尾与鱼体辨识度 |
| 出现条件 | 仅阴雨 overcast 预设出现；正午 / 黄昏预设整层隐藏 | —— |
| 隐藏开销 | 雨丝整层隐藏（非阴雨档）时 `isHidden=true`，SceneKit 不为其派发 draw call，每帧推进也直接跳过 | —— |
