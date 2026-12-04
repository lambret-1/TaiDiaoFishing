# 台钓·看漂 · 3D 版游戏设计文档（DOC-GD）

> 修订记录：第 3 版 / 依据 R5「内容与长线」（v1.9.0，tag `v1.9.0-content`）/ 变更摘要：新增 §7 水域、§8 装备、§9 图鉴、§10 成就、§11 每日任务、§12 经济六节；既有 §1–§6 判定真值不变。
>
> 目的：定义 3D 版《台钓·看漂》的玩法真值（判定内核不变，表现层重制）。
> 适用范围：玩法设计、模拟层（Simulation）、UI/HUD、测试用例设计。
> 口径所有权：本文负责「判定与数值」，表现参数归 [DOC-RENDER]、尺寸归 [DOC-SCALE]、性能归 [DOC-PERF]。
> 唯一参数源：[PARAMS.json](PARAMS.json)（下文数值均带 `数值 [[参数id]]` 标注，校验脚本会逐条比对）。

---

## 1. 一句话定位

一竿、一漂、一水面。玩家 90% 的时间在**看漂**：分辨真口与假口，在真口窗口内提竿；3D 只负责把「漂尖那半目的动作」拍清楚。

## 2. 核心循环

```
抛竿 → 待口（水面呼吸感） → 鱼进窝（鱼星/水纹） → 漂相（真/假）
   → 提竿判定 → 中鱼 → 遛鱼（鱼影/挣扎） → 入护（鱼体展示 + 记档） → 抛竿
```

| 阶段 | 玩家输入 | 系统真值 | 成功条件 |
|---|---|---|---|
| 待口 | 无 | 引擎 idle 计时 | —— |
| 进窝 | 无 | `fishEntered` | —— |
| 漂相 | 看 | 相位 + 目标位移（目） | 识别真假 |
| 提竿 | 点水面（[DOC-UI §3](../UI-UX-SPEC.md)） | 状态机 `lift()` | 真口窗口内 → 中鱼 |
| 遛鱼 | 无（自动） | 展示层 | —— |
| 入护 | 无 | `StatsStore.record` | 记档成功 |

核心原则三条（不可被表现层改写）：

1. **无报点**：屏幕上永不出现「真口/假口」文字、颜色、图标提示。只有漂相本体、震动、音效。
2. **判定只看状态机**：`lift()` 不读任何渲染量、不读帧率、不读滤镜当前值。
3. **墙钟计时**：真口窗口以真实秒计时，见 [DOC-ARCH §5](../ARCHITECTURE.md)。

## 3. 三档钓场

| 档位 | 定位 | 真口窗口（小鱼） | 假口密度 | 大鱼概率 |
|---|---|---|---|---|
| 休闲钓场 | 新手，口多窗宽 | 0.45 [[bite.window.casual.small.min]]–0.70 [[bite.window.casual.small.max]] s | 0–1 次 | 0.12 |
| 标准鱼情 | 主推档 | 0.25 [[bite.window.standard.small.min]]–0.45 [[bite.window.standard.small.max]] s | 1–3 次 | 0.20 |
| 大师池 | 高难，假口密 | 0.20 [[bite.window.master.small.min]]–0.30 [[bite.window.master.small.max]] s | 2–5 次 | 0.28 |

大鱼窗口（同一档位内的「大物口」）：标准档 0.50 [[bite.window.standard.big.min]]–0.70 [[bite.window.standard.big.max]] s；休闲 0.70–0.90 s；大师 0.35–0.45 s。大鱼窗口更长是因为大鱼吸饵后「含着不动」，化绍新口径的送标/缓沉更慢。

## 4. 漂相表（唯一真值）

### 4.1 真口 / 假口

| 漂相 | 类别 | 目标位移（目，负=下沉） | 判据 | 玩家正确处置 |
|---|---|---|---|---|
| 顿口 dip | 真口 | 小鱼 −1.25 / 大鱼 −1.0 | 短促有力下沉 | 提竿 |
| 顶漂 rise | 真口 | 小鱼 +1.2 / 大鱼 +1.8 | 上送 | 提竿 |
| 移漂 drift | 真口 | −0.3 + 横移 24–60pt | 横向走漂 | 提竿 |
| 黑漂 blackSlip | 真口 | −3.0 | 整体没入 | 提竿 |
| 轻点轻触 lightTouch | 假口 | −0.25 | 试探 | 稳住 |
| 连续点动 nod | 假口 | −0.35 | 试探加深 | 稳住 |
| 乱口 panic | 假口 | −0.15 ± 0.35 抖动 | 杂鱼闹窝 | 稳住 |

### 4.2 时间窗口

窗口 = 从相位开始到 `missedWindow` 的时长，取值见 §3 表；实际值 = 配置区间内随机 × 调钓窗口系数（§5.3）。

### 4.3 假口幅度

假口目标位移同样乘以调钓幅度系数（§5.2）。理由：钓钝时假口也应被压小，否则「钓钝抗小鱼」这条真实经验在游戏里不成立。

假口单次动作时长 0.10 [[bite.fake.action.min]]–0.15 [[bite.fake.action.max]] s，动作之间留 0.25–0.60 s 间隙（漂回位，给玩家「这不是口」的判断时间）。

## 5. 调目 / 钓目（V-06 保留为 3D 资产）

### 5.1 取值范围

- 调目：1 [[tuning.floatEyes.min]]–8 [[tuning.floatEyes.max]] 目，默认 4 [[tuning.floatEyes.default]]。
- 钓目：0 [[tuning.fishEyes.min]]–8 [[tuning.fishEyes.max]] 目，默认 2 [[tuning.fishEyes.default]]。
- 静止露目 = 钓目（0 视为平水，上限 7 目）。

### 5.2 真口幅度系数

```
amp = 1 − (钓目 − 2) × 0.06 − (调目 − 4) × 0.03
    钳制在 0.65 … 1.20
```

系数：钓目项 0.06 [[tuning.amp.kFish]] /目，调目项 0.03 [[tuning.amp.kFloat]] /目，下钳 0.65 [[tuning.amp.clampLo]]，上钳 1.20 [[tuning.amp.clampHi]]。
默认 调4钓2 → 系数恰为 1.000，保证既有判定手感与已验收数值不变。

### 5.3 窗口与黑漂速度系数

```
window = 1 − (调目 − 4) × 0.05      钳制 0.80 … 1.16
black  = 1 + (钓目 − 2) × 0.05 − (调目 − 4) × 0.02   钳制 0.85 … 1.20
```

窗口项 0.05 [[tuning.window.k]] /目；黑漂钓目项 0.05 [[tuning.black.kFish]] /目。含义：调高目更钝 → 窗口更短（更难）；钓高目更钝 → 黑漂拉漂更慢（给玩家反应时间，但幅度先变小）。

### 5.4 三档推荐值

| 档位 | 推荐 | 理由 |
|---|---|---|
| 休闲 | 调 4 钓 3 | 钓高一点，假口全被压小 |
| 标准 | 调 4 钓 2 | 中性基线 |
| 大师 | 调 5 钓 2 | 调高目，窗口更短、更吃眼力 |

## 6. 成长与经济

| 维度 | 规则 | 存储 |
|---|---|---|
| 尾数 | 每中鱼 +1 | `StatsStore.totalFish` |
| 连竿 | 中鱼 +1，空竿/惊鱼/吐饵归零 | `bestStreak` 取历史最大 |
| 大鱼 | `isBig` 计数 | `bigFish` |
| 渔获档案 | 最近 50 条，含鱼种、体长、体重 | `recent` |
| 体重 | 按体长三次方估算（`CaughtFish.generate`） | 随档 |

无充值、无体力、无抽卡。单机离线。

## 7. 水域（三档钓场，R5）

三档钓场在既有三档难度（casual / standard / master）之上叠加一组表现与鱼情系数；系数只作用于等待时长、窗口与水下表现，不改 §4 漂相判据。

| 水域 | 水深 | 水下雾浓度 | 漂相传导延迟 | 窗口系数 | 口密系数 | 打窝收敛 |
|---|---|---|---|---|---|---|
| 休闲塘 pond | 1.2 [[zone.pond.depthM]] m | 0.10 [[zone.pond.fogDensity]] | 40 [[zone.pond.latencyMs]] ms | 1.15 [[zone.pond.windowScale]] | 1.20 [[zone.pond.biteRateScale]] | 不要求打窝 |
| 水库 reservoir | 3.0 [[zone.reservoir.depthM]] m | 0.18 [[zone.reservoir.fogDensity]] | 60 [[zone.reservoir.latencyMs]] ms | 1.00 [[zone.reservoir.windowScale]] | 1.00 [[zone.reservoir.biteRateScale]] | 0.70 [[zone.reservoir.chumIdleScale]] |
| 巨物塘 giant | 4.0 [[zone.giant.depthM]] m | 0.25 [[zone.giant.fogDensity]] | 80 [[zone.giant.latencyMs]] ms | 0.85 [[zone.giant.windowScale]] | 0.80 [[zone.giant.biteRateScale]] | 不要求打窝 |

鱼种权重（每档独立归一，和为 1；按前缀累计确定性选种，不用随机数断言，口径见 [DOC-FISH §12]）：

| 水域 | 鲫鱼 crucian | 鲤鱼 carp | 草鱼 grass | 青鱼 black |
|---|---|---|---|---|
| 休闲塘 pond | 0.70 [[zone.pond.species.crucian]] | 0.25 [[zone.pond.species.carp]] | 0.05 [[zone.pond.species.grass]] | 0.00 [[zone.pond.species.black]] |
| 水库 reservoir | 0.20 [[zone.reservoir.species.crucian]] | 0.45 [[zone.reservoir.species.carp]] | 0.30 [[zone.reservoir.species.grass]] | 0.05 [[zone.reservoir.species.black]] |
| 巨物塘 giant | 0.00 [[zone.giant.species.crucian]] | 0.20 [[zone.giant.species.carp]] | 0.30 [[zone.giant.species.grass]] | 0.50 [[zone.giant.species.black]] |

水库为唯一要求打窝的水域：未打窝时等待时长放大，打窝后按 0.70 [[zone.reservoir.chumIdleScale]] 收敛；水深越大、雾越浓、信号到漂尾越晚（延迟硬上限 80 ms）。

## 8. 装备（竿 / 线 / 漂 三线三档，R5）

### 8.1 竿 RodTier

| 档位 | 抛距 | 控鱼力 | 断线阈值 | 售价 |
|---|---|---|---|---|
| 入门 entry（3.6 m / 37 调） | 8.0 [[gear.rod.entry.castM]] m | 0.80 [[gear.rod.entry.power]] | 5.0 [[gear.rod.entry.breakKg]] kg | 600 [[gear.rod.entry.price]] 金币 |
| 中档 mid（4.5 m / 28 调） | 11.0 [[gear.rod.mid.castM]] m | 1.00 [[gear.rod.mid.power]] | 6.5 [[gear.rod.mid.breakKg]] kg | 1600 [[gear.rod.mid.price]] 金币 |
| 顶级 top（5.4 m / 19 调） | 14.0 [[gear.rod.top.castM]] m | 1.25 [[gear.rod.top.power]] | 8.0 [[gear.rod.top.breakKg]] kg | 3200 [[gear.rod.top.price]] 金币 |

### 8.2 线 LineTier

| 档位 | 拉力 | 窗口系数 | 售价 |
|---|---|---|---|
| 细线 light（1.0 号） | 2.2 [[gear.line.light.tensionKg]] kg | 1.08 [[gear.line.light.windowScale]] | 600 [[gear.line.light.price]] 金币 |
| 标准 normal（1.5 号） | 3.4 [[gear.line.normal.tensionKg]] kg | 1.00 [[gear.line.normal.windowScale]] | 1200 [[gear.line.normal.price]] 金币 |
| 粗线 heavy（2.0 号） | 4.6 [[gear.line.heavy.tensionKg]] kg | 0.94 [[gear.line.heavy.windowScale]] | 2400 [[gear.line.heavy.price]] 金币 |

线越细拉力越弱，但真口窗口更长（细线口更清）；粗线相反。

### 8.3 浮漂 BobberTier

| 档位 | 吃铅 | 灵敏度 | 抗风 | 售价 |
|---|---|---|---|---|
| 小号 small | 1.2 [[gear.bobber.small.leadG]] g | 1.15 [[gear.bobber.small.sensitivity]] | 0.60 [[gear.bobber.small.windResist]] | 700 [[gear.bobber.small.price]] 金币 |
| 中号 mid | 1.8 [[gear.bobber.mid.leadG]] g | 1.00 [[gear.bobber.mid.sensitivity]] | 0.80 [[gear.bobber.mid.windResist]] | 1500 [[gear.bobber.mid.price]] 金币 |
| 大号 large | 2.5 [[gear.bobber.large.leadG]] g | 0.85 [[gear.bobber.large.sensitivity]] | 1.00 [[gear.bobber.large.windResist]] | 2800 [[gear.bobber.large.price]] 金币 |

吃铅越大越抗风，但灵敏度越低（越钝）。

### 8.4 组合口径

- 有效窗口系数 = 线.windowScale × 漂.sensitivity（再乘水域窗口系数，见 §7）。
- 断线阈值 = min(竿.breakKg, 线.tensionKg)；真正决定拉力的是线组，竿只贡献控鱼力。
- 抛距 = 竿.castM；风阻 = 漂.windResist。
- 初始新手套装：入门竿 + 细线 + 小号漂（`GearLoadout.newbie`）。

## 9. 图鉴（R5）

图鉴固定 8 条，顺序为：鲫成 / 鲫幼 / 鲤成 / 鲤幼 / 草成 / 草幼 / 青成 / 青幼；条目键为 `"鱼种.阶段"`（`adult` / `juvenile`），成体与幼体分别解锁。

| 鱼种 | 成体稀有度 | 幼体稀有度 | 售价倍率依据 |
|---|---|---|---|
| 鲫鱼 crucian | 普通 common | 普通 common | 1.00 [[econ.rarity.normal]] |
| 鲤鱼 carp | 普通 common | 普通 common | 1.00 [[econ.rarity.normal]] |
| 草鱼 grass | 稀有 rare | 普通 common（幼体降一档） | 1.15 [[econ.rarity.rare]] |
| 青鱼 black | 史诗 epic | 稀有 rare（幼体降一档） | 1.35 [[econ.rarity.epic]] |

稀有度规则：鲫 / 鲤恒为普通；草成体为稀有；青成体为史诗；幼体在成体基础上降一档（史诗 → 稀有，稀有 → 普通，普通仍普通）。成体 / 幼体的体长口径见 [DOC-FISH §13]。

## 10. 成就（14 个，R5）

成就按 `AchievementCatalog.all` 顺序评估，新解锁项一次给出；奖励金币区间 50–300。

| ID | 标题 | 详情 / 阈值 | 奖励金币 |
|---|---|---|---|
| `firstFish` | 初入护 | 钓获第 1 尾鱼 | 50 |
| `streak3` | 连竿能手 | 单次连竿达到 3 [[ach.streak.target]] 尾 | 80 |
| `big5kg` | 公斤级 | 单尾达到 5.0 [[ach.bigFish.kg]] kg | 150 |
| `allSpecies` | 四鱼集齐 | 钓到全部四种鱼 | 200 |
| `nightFish` | 夜钓行者 | 夜间时段 20:00–05:00（20 [[ach.night.startHour]] 时–5 [[ach.night.endHour]] 时，含跨零点）钓获一尾 | 80 |
| `noBreak5` | 稳如磐石 | 连续 5 [[ach.noBreak.rounds]] 局无断线 | 100 |
| `codex8` | 图鉴大成 | 解锁图鉴 8/8 | 150 |
| `total10` | 十尾入护 | 累计钓获 10 尾 | 60 |
| `total50` | 五十尾达人 | 累计钓获 50 尾 | 120 |
| `zone3` | 走遍三塘 | 解锁全部三处钓场 | 150 |
| `gearTop` | 顶级装备 | 拥有一套顶级装备 | 200 |
| `task3` | 勤勉钓手 | 当日完成 3 条任务 | 100 |
| `giantFish` | 巨物邂逅 | 在巨物塘钓获一尾 | 250 |
| `midnightFish` | 午夜守钓 | 在 00:00–04:00 钓获一尾 | 300 |

## 11. 每日任务（R5）

- 每日生成 3 [[task.daily.count]] 条；以本地时间 4 [[task.daily.resetHour]] 时为换日界（跨零点不清档），同日同种子幂等。
- 三条模板：
  1. 尾数型 `catchCount`：钓获 5 [[task.catch.count]] 尾；
  2. 指定鱼种型 `targetSpecies`：钓获 1 [[task.species.count]] 尾指定鱼种；
  3. 限时型 `timedCatch`：90 [[task.timed.seconds]] 秒内入护 3 [[task.timed.count]] 尾。
- 任务进度按尾实时累计（形如 3/5）；完成后写入时间戳，当日不再重复计奖。
- 单条奖励 80 [[econ.task.rewardMin]]–200 [[econ.task.rewardMax]] 金币，按类型与序号确定性取值，不用随机数。

## 12. 经济（R5）

### 12.1 鱼获售价

售价 = 重量(kg) × 鱼种单价 × 稀有倍率，向下取整、最低 1 金币。

| 鱼种 | 单价（金币/kg） |
|---|---|
| 鲫鱼 crucian | 30 [[econ.price.crucian]] |
| 鲤鱼 carp | 45 [[econ.price.carp]] |
| 草鱼 grass | 60 [[econ.price.grass]] |
| 青鱼 black | 90 [[econ.price.black]] |

### 12.2 装备价格区间

- 竿：600 [[gear.rod.entry.price]]–3200 [[gear.rod.top.price]] 金币；
- 线：600 [[gear.line.light.price]]–2400 [[gear.line.heavy.price]] 金币；
- 漂：700 [[gear.bobber.small.price]]–2800 [[gear.bobber.large.price]] 金币。

### 12.3 平衡红线与成长曲线

- 新手保护：新手套装在休闲塘 10 分钟至少上鱼 3 [[econ.balance.newbieCatches]] 尾。
- 高端防碾压：顶级套装在巨物塘面对 5 kg 以上鱼，仍须保留 0.08 [[econ.balance.topBreakChance]] 的断线概率下限。
- 成长曲线红线（模型估算，非真机实测值）：首件可购买装备 ≤3 局；全套装解锁 ≥25 局。该局数由 `EconomyEngine.roundsToAfford` 按当时每局均收入向上取整估算，真机验收以 [DOC-TEST] C-02 / C-06 回传数据为准。

## 13. 禁止项

1. 禁止任何形式的真/假口文字、颜色、图标、音高提示（唯一反馈：视觉漂相 + 震动 + 音效）。
2. 禁止把真口窗口写进渲染层（渲染掉帧不得改变窗口）。
3. 禁止用「降低幅度」来规避黑漂可见性（黑漂必须能看到 −3.0 目）。
4. 禁止在未中鱼时露出鱼体（只允许极淡水纹/鱼星，见 [DOC-FISH §6](../FISH-SYSTEM.md)）。
5. 禁止在提示层遮挡浮漂、鱼体与水面倒影带（见 [DOC-UI §4](../UI-UX-SPEC.md)）。

## 14. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 漂相表实现一致 | 单测遍历 `FloatPhase.targetOffset` 与本文 §4.1 表 | 全部相等 |
| 窗口按墙钟 | 单测：3 秒内每帧 dt=1/60 推进，统计窗口实际时长 | 误差 ≤ 1 帧 |
| 无报点 | 代码检索 HUD 文案 + 人工录屏 | 无「真口/假口」字样 |
| 调钓生效 | 单测：调 8 窗口系数 < 1.0；钓 8 幅度系数 < 1.0 | 断言成立 |
| 假口也被缩放 | 单测：钓 8 时 nod 位移绝对值 < 0.35 | 断言成立 |

## 15. 上游条款引用

- 参数源：`docs/PARAMS.json`
- 判定实现：`FishingGame/Game/BiteEngine.swift`、`FloatPhase.swift`
- 调钓实现：`FishingGame/Models/TuningSetup.swift`
- 尺寸/镜头：[DOC-SCALE](../SCALE-CAMERA.md)
- UI 命中与提示：[DOC-UI](../UI-UX-SPEC.md)
