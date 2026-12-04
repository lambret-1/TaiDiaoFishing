# 鱼系统（DOC-FISH）

> 修订记录：第 6 版 / 依据 v2.0.0（3D 画质重做）/ 变更摘要：§11.4 纹理槽位对齐代码——鱼体 PBR albedo + normal + roughness 三槽位、粗糙度贴图三档取值、鳍半透 0.62、眼球高光独立节点；§11.3 LOD 策略补纯策略与脏距离兜底口径。既有 §1–§10、§12–§14 口径不变。
>
> 上一版（第 5 版）：§12 三水域鱼种权重与稀有度、§13 图鉴成体 / 幼体口径、§14 断线判定公式。
>
> 目的：定义四种目标鱼的模型规格、动画层与表现流程。
> 上游：[DOC-SCALE](../SCALE-CAMERA.md)（真实体长）、[ADR-003](ADR/ADR-003-asset-pipeline.md)（资产契约）、[DOC-PERF](../PERFORMANCE-BUDGET.md)（预算）。

---

## 1. 鱼种与真实体长

| 鱼种 | 幼体 | 成体 | 出现场景 |
|---|---|---|---|
| 鲫鱼 crucian | 0.10 [[scale.fish.crucian.juvenile]]m（8–12cm） | 0.15–0.25m（均值 0.20 [[scale.fish.crucian.adult]]） | 休闲/标准的主口 |
| 鲤鱼 carp | 0.20 [[scale.fish.carp.juvenile]]m（15–25cm） | 0.40–0.70m（均值 0.55 [[scale.fish.carp.adult]]） | 标准/大师的大鱼 |
| 草鱼 grass | 0.32 [[scale.fish.grass.juvenile]]m（25–40cm） | 0.60–0.85m（均值 0.72 [[scale.fish.grass.adult]]） | 大师池 |
| 青鱼 black | 0.38 [[scale.fish.black.juvenile]]m（30–45cm） | 0.60–1.00m（均值 0.80 [[scale.fish.black.adult]]） | 大师池稀有 |

体长不是随机数：由 `proportion.json` 区间内随机，并全程参与屏幕尺寸换算（[DOC-SCALE §3.2](../SCALE-CAMERA.md)）。

## 2. 细节要求

必须可辨（在 60pt 屏长下仍能看出）：

| 部位 | 要求 | 判定 |
|---|---|---|
| 鳞片 | 有重叠层次与高光差异，不是纯色噪点 | 200% 放大截图中鳞缘可辨 |
| 侧线 | 从头后延伸至尾柄，连续 | 侧视截图可见一条完整线 |
| 鳃盖 | 有明暗转折与后缘线 | 头部近景可见 |
| 眼 | 有虹膜/瞳孔/湿润高光（左上受光） | 近景可见高光点 |
| 鳍 | 半透，鳍条可分 | 背鳍与尾鳍在逆光下有透光 |

## 3. 面数与骨骼预算（玩法用中模）

| 鱼种 | 三角面 | 骨骼数 | 说明 |
|---|---|---|---|
| 鲫鱼 | 12000 [[fish.tris.crucian]] | 18 [[fish.bones.crucian]] | 体型短圆，鳍少 |
| 鲤鱼 | 20000 [[fish.tris.carp]] | 22 [[fish.bones.carp]] | 需口须与红尾细节 |
| 草鱼 | 26000 [[fish.tris.grass]] | 22 | 细长，背鳍长 |
| 青鱼 | 30000 [[fish.tris.black]] | 22 | 粗壮，鳞厚 |

展示用高模（入护橱窗）允许 ×2 面数，但**同一时刻最多 1 条**，且不可与水面 pass 同帧（入护为独立界面）。

## 4. 动画层

| 层 | 内容 | 驱动 | 频率 |
|---|---|---|---|
| 巡航 | 身体正弦扭动 + 尾摆 + 微转向 | 骨骼 | 2.5–3.5Hz（小鱼）/ 1.2–1.8Hz（大鱼） |
| 吸饵 | 头部下压 + 张口 + 前移 2–4cm | 骨骼 + 位移 | 与真口窗口同步 |
| 挣扎 | 左右摆幅 ×1.6 + 躯干 S 形 | 骨骼 + 顶点形变 | 3.2Hz，遛鱼期 |
| 出水 | 弓身 + 甩尾 + 嘴张 | 骨骼 | 单次 0.9s |
| 水下鱼影 | 半透明轮廓 + 深度雾 | 材质 | 常驻（仅遛鱼期） |

规则：动画只由「行为层状态」驱动（`hidden/cruise/flee/hooked`），**不得由漂相相位反向驱动**（否则会出现「漂动=鱼动」的作弊提示）。

## 5. 出水与入护

```
中鱼 → 水面爆水（水花 12–16 颗）→ 鱼体跃出（0.46s 上升 + 0.10s 滞空 + 0.38s 落水）
     → 水下鱼影（2.6s，随挣扎摆动）→ 顶部横幅展示鱼体缩略 + 名称/体长/体重
```

- 跃水高度：小鱼 150pt、大鱼 210pt（按屏幕点，不按米，避免大鱼出画）。
- 禁止在未中鱼时出现鱼体：只允许鱼星（2–3 颗小气泡）与水纹。
- 入护展示必须给出：写实贴图/模型、鱼种名、体长（cm）、体重（斤/两）。

## 6. 水下鱼影

- 透明度：随深度 0.95 → 0.62（下限，保证可见）。
- 染色：向 submerged `#123F63` 混合 ≤ 0.62。
- 轮廓：保留鳍与尾的剪影可辨，禁止糊成一团。

## 7. 现阶段过渡用法（无 3D 模型）

1. `FishNode3D` 先加载 USDZ；缺失则用**现有 12 张写实 PNG** 做 billboard（始终面向相机）。
2. billboard 尺寸 = 真实体长 × PPU，保证比例正确（[DOC-SCALE](../SCALE-CAMERA.md)）。
3. billboard 摆尾用 `SKWarpGeometry` 等价方案（SceneKit 侧用顶点着色器做纵向弯折，幅度 ±3% 身长）。
4. manifest 必须标 `placeholder: true`，UI 不得宣称「3D 写实模型」。

## 8. 禁止项

1. 禁止用几何体/emoji/单色剪影冒充真实鱼（灰盒必须标 placeholder）。
2. 禁止整张图硬平移当游动（必须有形变或骨骼）。
3. 禁止鱼体在任何非中鱼状态下出现在水面以上。
4. 禁止为了「好看」放大鱼体（比例以 [DOC-SCALE](../SCALE-CAMERA.md) 为准，入画下限 60pt 是唯一例外）。

## 9. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 面数 | 导入时统计（`tools/check_assets.py`） | ≤ §3 表 |
| 鳞片/侧线/鳃盖 | 200% 截图人工比对 | 三项均可辨 |
| 比例 | 同屏放浮漂与鱼，量像素 | 与真实体长误差 ≤ 10% |
| 未中鱼不露鱼 | 录屏 3 分钟待口 | 无鱼体出现 |
| 出水不穿帮 | 逐帧看跃水 | 无水线撕裂、无鱼体穿水底 |

## 10. 水下可见性与体波（U-02 / U-03）

### 10.1 可见性铁律（U-02）

| 约束 | 值 | 判定 |
|---|---|---|
| 鱼体 alpha（遛鱼 / 水下阶段） | 恒 1.0 | 禁止用整体透明度做「水下感」 |
| 深度雾混色上限 | 0.25 [[fish.fog.maxBlend]] | 只调色相，不改 alpha |
| 与水体背景明度对比 | ≥ 3.0 [[fish.contrast.min]] : 1 | 取鱼体亮部与背景水面以下底色比较 |
| 深色鱼（草/青）背光轮廓 | 0.13 [[fish.rim.dark]] | 轮廓层放大 1.07，浅色描边 |
| 浅色鱼（鲫/鲤）暗边 | 0.08 [[fish.outline.light]] | 轮廓层放大 1.07，深色描边 |
| 中鱼后可见鱼体时限 | 0.3s [[fish.reveal.seconds]] | 从提竿命中计时 |

渲染顺序：水体渐变 → 体积光（≤2 层）→ 鱼影 / 鱼体 → 水面高光 → HUD（见 [DOC-WATER §9](WATER-SYSTEM.md)）。
鱼体永远渲染在任何半透明遮罩**之上**。

### 10.2 体波（U-03）

| 参数 | 值 | 说明 |
|---|---|---|
| 波长 | 0.8L [[fish.wave.lengthL]] | L = 体长；沿体轴从头顶到尾传播 |
| 头端摆幅 | 0.033×图高 [[fish.wave.ampHead]] | ≈0.015L（峰峰 0.03L） |
| 尾端摆幅 | 0.18×图高 [[fish.wave.ampTail]] | ≈0.081L（峰峰 0.16L） |
| 相位 | 尾滞后于头 | 位移 = 摆幅(u)·sin(phase − k·u)，k = 2π/0.8 |
| 网格 | 12×4（SKWarpGeometryGrid 或骨骼 6 段） | 网格太粗会变成「折两下」 |

### 10.3 三态行为

| 状态 | 速度 | 摆尾频率 | 过渡 |
|---|---|---|---|
| 巡游 cruise | 0.15–0.30 m/s [[fish.speed.cruise]] | 1.2–3.0Hz [[fish.tail.hz]] | 0.2–0.4s [[fish.state.transition]] |
| 试探 probe（距饵 <0.35m） | 0.05–0.10 m/s [[fish.speed.probe]] | 同上，短停 0.3–0.6s | 同上 |
| 受惊 flee | 0.60–0.90 m/s [[fish.speed.flee]] | 3.0Hz | 直线 + 一次急转 |

转向：弧线（半径 ≥1.5L），角速度 ≤ 90°/s [[fish.turn.maxDegPerSec]]，侧倾 ≤ 12° [[fish.tilt.maxDeg]]。
**禁止**原地瞬间转向、禁止「整张图平移 + 轻微旋转」冒充游动。

### 10.4 验收（U-02 / U-03）

| 条目 | 方法 | 判过 |
|---|---|---|
| 鱼可辨 | 遛鱼期真机截图，取鱼体与背景亮度 | 对比 ≥ 3:1 |
| 无透明鱼 | 代码检索鱼体 alpha 赋值 | 遛鱼/水下分支恒 1.0 |
| 行波可辨 | 逐帧看身体中段 | 中段有可见起伏，尾相位滞后于头 |
| 转向平滑 | 录屏 | 无瞬移、无角度跳变，侧倾 ≤12° |
| 速度分档 | 录屏量位移/时长 | 落在三态区间内 |

## 11. 3D 程序化鱼（R3）

> 本节为 R3 程序化网格实现的口径；USDZ 高模接入后按 [DOC-PIPE §9](../CONTENT-PIPELINE.md) 同槽位替换，本节数值不变。

### 11.1 网格规格

椭圆截面沿体轴放样，头朝 +X、背朝 +Y。

| LOD | 体轴分段 | 截面边数 | 几何规模 | 说明 |
|---|---|---|---|---|
| LOD0 | 32 [[fish3d.mesh.axial.lod0]] 段 | 12 [[fish3d.mesh.radial]] 边 | 顶点 429、三角面 774（+鳍 ≤ 3000 [[fish3d.mesh.trisBudget]]） | 近景放样网格，鳍为附加面片 |
| LOD1 | 12 [[fish3d.mesh.axial.lod1]] 段 | 12 [[fish3d.mesh.radial]] 边 | 约 288 三角面 | 中距简化放样 |
| LOD2 | — | — | 双面 billboard（2 面） | **placeholder**：贴图 billboard，禁止宣称「3D 写实模型」 |

### 11.2 形态系数表

体高 = 体长 × depth；体宽 = 体高 × 0.52 [[fish3d.morph.widthRatio]]。四鱼 depth（体高/体长）由 `fish3d.morph.*` 参数驱动：

| 鱼种 | depth（体高/体长） | 参数 |
|---|---|---|
| 鲫鱼 crucian | 0.42 [[fish3d.morph.crucian.depth]] | `fish3d.morph.crucian.depth` |
| 鲤鱼 carp | 0.34 [[fish3d.morph.carp.depth]] | `fish3d.morph.carp.depth` |
| 草鱼 grass | 0.25 [[fish3d.morph.grass.depth]] | `fish3d.morph.grass.depth` |
| 青鱼 black | 0.28 [[fish3d.morph.black.depth]] | `fish3d.morph.black.depth` |

### 11.3 LOD 阈值表

按相机到鱼的距离切换：

| 距离区间 | LOD |
|---|---|
| ≤ 3.0 [[fish3d.mesh.lod.nearM]] m | LOD0 |
| ≤ 6.0 [[fish3d.mesh.lod.farM]] m | LOD1 |
| > 6.0 m | LOD2（双面 billboard） |

策略实现为纯值类型 `FishLODPolicy`（不依赖 SCNNode，可单测固定距离序列核对档位）；距离为脏值 / 非有限值时回退 LOD0，禁止拿不可信距离切到低模。

### 11.4 PBR 纹理槽位（v2.0.0）

鱼体材质 `lightingModel = .physicallyBased`，三槽位分别由 `FishTextureFactory` 生成或取用：

| 槽位 | 贴图来源 | 内容与口径 |
|---|---|---|
| diffuse（albedo） | `fish_<species>_adult` / `_juvenile` 写实贴图；缺失退水下染色基准纯色，不崩 | 鳞片主色、侧线、鳍条、吻部斑点；柱面 UV：u 沿体轴（0=尾柄，1=吻端），v = 0.5 + 0.5·cosθ（θ 为截面环绕角） |
| normal | 程序化鳞片高度场法线，256px，8×6 平铺，强度 0.6 | 过大会让鳞片凸起像硬壳；透明 + 法线纹理随各向异性强弱调整 |
| roughness | 程序化三档灰度贴图：腹部 0.70 / 鳞区中段 0.55 / 鳍根 0.35；无贴图槽位时回退常量 0.42 | 白=粗糙、黑=光滑；细微波纹扰动避免大面积平整色块；`metalness 0.0`，鱼体透明度恒 1.0 |

鳍为独立双面面片：`doubleSided = true`、`transparency 0.62`、`writesToDepthBuffer = false`，避免半透薄片遮挡鱼体造成硬边；鳍色取鱼种基准色加深一档，背鳍/腹鳍/尾鳍共用半透材质，鳍条可分。

眼球为独立节点（挂 `bodyNode` 跟随体波，不随面形变）：瞳孔小球 + 受光高光小球（glint，半径 0.35× 眼球、白色自发光 0.9），高光位置固定朝主光方向，不在 body 贴图里画死眼白。

后续接入 USDZ 高模时，body/fin/eye 三个槽位按同一名称替换（mesh 名映射见 [DOC-PIPE §9](../CONTENT-PIPELINE.md)），不改场景装配代码。

### 11.5 体波 3D 口径

| 项 | 值 | 说明 |
|---|---|---|
| 波长 | 0.8L [[fish.wave.lengthL]] | L = 体长，沿体轴从头向尾传播 |
| 头端横向位移峰峰值 | 0.03L [[fish3d.wave.ppHeadL]] | 顶点横向位移，峰峰值 |
| 尾端横向位移峰峰值 | 0.18L [[fish3d.wave.ppTailL]] | 顶点横向位移，峰峰值 |
| 相位 | 尾滞后于头 | 位移 = 摆幅(u)·sin(phase − k·u)，k = 2π/0.8 |

与 2D 贴图口径的换算：2D 摆幅以 ×图高计（[[fish.wave.ampHead]] / [[fish.wave.ampTail]]），尾端 0.18×0.45 ≈ 0.081L 幅值 → 0.162L 峰峰；3D 取 0.18L 峰峰是补偿透视缩短。两者不是两套口径，而是同一波形的两种量纲。

### 11.6 出场时间轴

| 阶段 | 时长 / 数量 | 参数 |
|---|---|---|
| 跃水上升 | 0.46 [[fish.breach.rise.sec]] s | `fish.breach.rise.sec` |
| 滞空 | 0.10 [[fish.breach.hang.sec]] s | `fish.breach.hang.sec` |
| 落水 | 0.38 [[fish.breach.fall.sec]] s | `fish.breach.fall.sec` |
| 水下鱼影 | 0.94–1.40s（随挣扎摆动） | 沿用 §6 鱼影层 |
| 入护前完整鱼体展示 | 1.2 [[fish.breach.showcase.sec]] s | `fish.breach.showcase.sec` |
| 落水水花 | 14 [[fish.breach.splash.count]] 颗 | `fish.breach.splash.count` |
| 鱼影最低 alpha | 0.62 [[fish.shadow.alpha]] | 鱼影独立剪影层，不是鱼体本身 |

重申可见性铁律：鱼体 alpha 恒 1.0，禁止用整体透明度做水下感；深度雾混色 ≤ 0.25 [[fish.fog.maxBlend]]，只调色相不改 alpha。

### 11.7 验收（R3）

| 条目 | 方法（单测名） | 判过 |
|---|---|---|
| 四鱼体长换算误差 ≤10% | `Fish3DTests.testLOD0MeasuredLengthWithinTolerance` | CI 单测通过 |
| LOD 三档按距离切换 | `Fish3DTests.testLODPolicyThresholds` | CI 单测通过 |
| 体波峰峰值在区间内 | `Fish3DTests.testWaveParametersInRange` | CI 单测通过 |
| 网格规格与法线朝外 | `Fish3DTests.testLOD0MeshSpec` / `Fish3DTests.testDepthRatiosMatchSpec` | CI 单测通过 |
| 未中鱼鱼节点数 0 | `FishPresenceTests.testNotHookedFishNodeCountAlwaysZero` | CI 单测通过 |
| 中鱼 0.3s 内可见 | `FishPresenceTests.testHookedVisibleWithinRevealWindow` | CI 单测通过 |
| 出场时间轴（0.94s / 1.2s） | `FishPresenceTests.testDirectorTimelineBreachUnderwaterShowcaseFinished` | CI 单测通过 |

## 12. 三水域鱼种权重与稀有度（R5）

选种为确定性前缀累计：`species(forUnit:)` 按权重表前缀累计，`unit ∈ [0,1)` 落在哪段返回哪一档；`unit ≥ 累计和` 时返回最后一个非零权重鱼种；全零权重返回 `.crucian`。测试注入固定 unit 断言，不用随机数。

| 水域 | 鲫鱼 crucian | 鲤鱼 carp | 草鱼 grass | 青鱼 black |
|---|---|---|---|---|
| 休闲塘 pond | 0.70 [[zone.pond.species.crucian]] | 0.25 [[zone.pond.species.carp]] | 0.05 [[zone.pond.species.grass]] | 0.00 [[zone.pond.species.black]] |
| 水库 reservoir | 0.20 [[zone.reservoir.species.crucian]] | 0.45 [[zone.reservoir.species.carp]] | 0.30 [[zone.reservoir.species.grass]] | 0.05 [[zone.reservoir.species.black]] |
| 巨物塘 giant | 0.00 [[zone.giant.species.crucian]] | 0.20 [[zone.giant.species.carp]] | 0.30 [[zone.giant.species.grass]] | 0.50 [[zone.giant.species.black]] |

稀有度与售价倍率（口径同 [DOC-GD §9]）：

| 鱼种 | 成体 | 幼体 | 普通 | 稀有 | 史诗 |
|---|---|---|---|---|---|
| 鲫 / 鲤 | 普通 | 普通 | 1.00 [[econ.rarity.normal]] | — | — |
| 草 | 稀有 | 普通（降一档） | 1.00 [[econ.rarity.normal]] | 1.15 [[econ.rarity.rare]] | — |
| 青 | 史诗 | 稀有（降一档） | — | 1.15 [[econ.rarity.rare]] | 1.35 [[econ.rarity.epic]] |

## 13. 图鉴成体 / 幼体口径（R5）

图鉴固定 8 条：鲫成、鲫幼、鲤成、鲤幼、草成、草幼、青成、青幼；条目键为 `"speciesKey.stageKey"`，阶段键 `adult`（成体）/ `juvenile`（幼体）。

- 成体判据：`CaughtFish.isBig == true` 落入成体条目；幼体判据：`isBig == false` 落入幼体条目。
- 每条快照记录：首获时间戳 `firstCaughtAt`、最大体长 `maxLengthM`、累计尾数 `count`；重复登记只更新最大值与计数，不重置首获时间。
- 体长区间沿用 §1 表：幼体取各鱼种幼体下限–上限，成体取成体均值口径；条目未解锁前在图鉴页隐藏名称与数据。
- 幼体稀有度在成体基础上降一档：史诗 → 稀有，稀有 → 普通，普通保持普通。

## 14. 断线判定（R5）

断线阈值由装备组合决定：

```
thresholdKg = min(竿.breakKg, 线.tensionKg)
excess      = fishWeightKg − thresholdKg
```

断线概率（`GearMath.breakChance(fishWeightKg:thresholdKg:)`，唯一口径）：

- `excess ≤ 0`（鱼重未超阈值）：基础风险 0.02（2%）；
- `excess > 0`：`min(0.90, 0.02 + excess / thresholdKg × 1.5)`，即超出部分按比例线性放大，概率上限 0.90（90%）。

| 装备项 | 参与阈值的字段 | 参数 |
|---|---|---|
| 竿 entry / mid / top | breakKg | 5.0 [[gear.rod.entry.breakKg]] / 6.5 [[gear.rod.mid.breakKg]] / 8.0 [[gear.rod.top.breakKg]] kg |
| 线 light / normal / heavy | tensionKg | 2.2 [[gear.line.light.tensionKg]] / 3.4 [[gear.line.normal.tensionKg]] / 4.6 [[gear.line.heavy.tensionKg]] kg |

竿的 `power`（0.80 [[gear.rod.entry.power]] / 1.00 [[gear.rod.mid.power]] / 1.25 [[gear.rod.top.power]]）只影响遛鱼控鱼表现，不进入断线阈值计算。平衡红线：顶级套装面对巨物塘 5 kg 以上鱼时，断线概率下限仍保留 0.08 [[econ.balance.topBreakChance]]（见 [DOC-GD §12.3]）。
