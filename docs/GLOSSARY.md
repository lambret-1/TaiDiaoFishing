# 术语与参数索引（DOC-GLOSSARY）

> 修订记录：第 2 版 / 依据审查意见 D-051（初版参数散落在各文档，同一数值出现两种写法）/ 变更摘要：整篇改为由 `PARAMS.json` 生成的唯一口径表。
>
> 目的：给出全项目唯一的术语定义与参数索引，任何文档之间的数值冲突以本文为准。
> 适用范围：全部设计/技术/测试文档与代码常量。
> 生成方式：`python3 tools/gen_glossary.py`（禁止手改本文件）。
> 校验：`python3 tools/check_docs.py`。

---

## 1. 术语表

| 术语 | 定义 |
|---|---|
| 漂相 | 浮漂在水面的动作形态，真口四种（顿口/顶漂/移漂/黑漂）、假口三种（轻点/连点/乱口） |
| 真口窗口 | 从真口相位开始到鱼吐饵离场的时长，玩家必须在此窗口内提竿 |
| 调目 | 空钩半水时浮漂露出的目数，越高越钝 |
| 钓目 | 挂饵找底后静止露出的目数，越大越钝 |
| 露目 | 任意时刻实际露出水面的目数，= 钓目 + 位移，连续量 |
| PPU | Points Per Unit，1 米对应的屏幕点数，全项目唯一换算基准 |
| 判定内核 | BiteEngine + FloatPhase + TuningSetup，纯逻辑、可单测、不依赖渲染 |
| 回退开关 | rendererMode，可在 3D 与旧 SpriteKit 表示层之间切换 |
| 降级 | 能力不足时自动切到低配实现并写日志，不允许静默 |
| 报点 | 屏幕直接告诉玩家真口/假口，本项目明令禁止 |
| IBL | Image-Based Lighting，基于环境贴图的光照反射；本项目用程序化天空图赋 scene.lightingEnvironment，PBR 据此自动出 Fresnel 反射 |
| 深度渐变 | 水面近岸浅、远水深的颜色与透明度渐变，烘进 diffuse / transparent 贴图，等效承担视深观感，不走片元改色 |
| 会话级回落 | 3D 技术异常时仅本次会话切到 2D，内存态不落盘；下次启动按持久选择重新评估，不写禁用偏好 |
| 离屏快照 | 不经过实时视图，由同一装配入口离屏渲染出的 1080×1920 帧图，用于矩阵验收与前后对照；CI 收进 render-snapshots artifact |

## 2. 参数索引（唯一口径）

| 参数 | 值 | 单位 | 允许区间 | 默认 | 来源条款 |
|---|---|---|---|---|---|
| `ach.bigFish.kg` | 5 [[ach.bigFish.kg]] | kg | 5–5 | 5 | R5 议题七 内容与长线 |
| `ach.night.endHour` | 5 [[ach.night.endHour]] | h | 5–5 | 5 | R5 议题七 内容与长线 |
| `ach.night.startHour` | 20 [[ach.night.startHour]] | h | 20–20 | 20 | R5 议题七 内容与长线 |
| `ach.noBreak.rounds` | 5 [[ach.noBreak.rounds]] | 局 | 5–5 | 5 | R5 议题七 内容与长线 |
| `ach.streak.target` | 3 [[ach.streak.target]] | 尾 | 3–3 | 3 | R5 议题七 内容与长线 |
| `atmosphere.rain.alpha` | 0.25 [[atmosphere.rain.alpha]] | α | 0.1–0.25 | 0.25 | R4 议题六 |
| `atmosphere.rain.count` | 600 [[atmosphere.rain.count]] | 条 | 200–600 | 600 | R4 议题六 |
| `audio.bgm.crossfadeSec` | 0.8 [[audio.bgm.crossfadeSec]] | s | 0.8–1.5 | 0.8 | R4 议题六 |
| `audio.syncFrames` | 2 [[audio.syncFrames]] | 帧 | 1–2 | 2 | DOC-AUDIO §5 |
| `bite.fake.action.max` | 0.15 [[bite.fake.action.max]] | s | 0.12–0.18 | 0.15 | DOC-GD §4.3 |
| `bite.fake.action.min` | 0.1 [[bite.fake.action.min]] | s | 0.08–0.15 | 0.1 | DOC-GD §4.3 |
| `bite.window.casual.small.max` | 0.7 [[bite.window.casual.small.max]] | s | 0.65–0.8 | 0.7 | DOC-GD §4.2 |
| `bite.window.casual.small.min` | 0.45 [[bite.window.casual.small.min]] | s | 0.4–0.55 | 0.45 | DOC-GD §4.2 |
| `bite.window.master.small.max` | 0.3 [[bite.window.master.small.max]] | s | 0.28–0.35 | 0.3 | DOC-GD §4.2 |
| `bite.window.master.small.min` | 0.2 [[bite.window.master.small.min]] | s | 0.18–0.25 | 0.2 | DOC-GD §4.2 |
| `bite.window.standard.big.max` | 0.7 [[bite.window.standard.big.max]] | s | 0.65–0.8 | 0.7 | DOC-GD §4.2 |
| `bite.window.standard.big.min` | 0.5 [[bite.window.standard.big.min]] | s | 0.45–0.6 | 0.5 | DOC-GD §4.2 |
| `bite.window.standard.small.max` | 0.45 [[bite.window.standard.small.max]] | s | 0.4–0.5 | 0.45 | DOC-GD §4.2 |
| `bite.window.standard.small.min` | 0.25 [[bite.window.standard.small.min]] | s | 0.22–0.3 | 0.25 | DOC-GD §4.2 |
| `camera.eyeHeight` | 1.35 [[camera.eyeHeight]] | m | 1.2–1.6 | 1.2 | DOC-SCALE §4.2 |
| `camera.floatDropRatio` | 0.62 [[camera.floatDropRatio]] | 屏高比 | 0.6–0.7 | 0.62 | DOC-SCALE §4.1 |
| `camera.focal` | 42 [[camera.focal]] | mm(等效) | 35–50 | 50 | DOC-SCALE §4.2 |
| `camera.fov` | 60 [[camera.fov]] | deg | 58–62 | 60 | DOC-RENDER §2.1 |
| `camera.pitch` | 16 [[camera.pitch]] | deg | 12–20 | 12 | DOC-SCALE §4.2 |
| `camera.waterRatio` | 0.62 [[camera.waterRatio]] | 屏高比 | 0.55–0.65 | 0.62 | DOC-SCALE §4.1 |
| `ci.waitBeforeCheck` | 60 [[ci.waitBeforeCheck]] | s | 60–120 | 60 | DOC-RELEASE §4 |
| `debug.hud.longPressSec` | 1.0 [[debug.hud.longPressSec]] | s | 0.8–1.5 | 1.0 | DOC-ROADMAP §1 |
| `debug.hud.p95Frames` | 120 [[debug.hud.p95Frames]] | 帧 | 60–240 | 120 | DOC-ROADMAP §1 |
| `debug.hud.windowSec` | 1.0 [[debug.hud.windowSec]] | s | 0.5–2.0 | 1.0 | DOC-ROADMAP §1 |
| `econ.balance.newbieCatches` | 3 [[econ.balance.newbieCatches]] | 尾 | 3–3 | 3 | R5 议题七 内容与长线 |
| `econ.balance.topBreakChance` | 0.08 [[econ.balance.topBreakChance]] | 1 | 0.08–0.08 | 0.08 | R5 议题七 内容与长线 |
| `econ.price.black` | 90 [[econ.price.black]] | 金币 | 90–90 | 90 | R5 议题七 内容与长线 |
| `econ.price.carp` | 45 [[econ.price.carp]] | 金币 | 45–45 | 45 | R5 议题七 内容与长线 |
| `econ.price.crucian` | 30 [[econ.price.crucian]] | 金币 | 30–30 | 30 | R5 议题七 内容与长线 |
| `econ.price.grass` | 60 [[econ.price.grass]] | 金币 | 60–60 | 60 | R5 议题七 内容与长线 |
| `econ.rarity.epic` | 1.35 [[econ.rarity.epic]] | × | 1.35–1.35 | 1.35 | R5 议题七 内容与长线 |
| `econ.rarity.normal` | 1 [[econ.rarity.normal]] | × | 1–1 | 1 | R5 议题七 内容与长线 |
| `econ.rarity.rare` | 1.15 [[econ.rarity.rare]] | × | 1.15–1.15 | 1.15 | R5 议题七 内容与长线 |
| `econ.task.rewardMax` | 200 [[econ.task.rewardMax]] | 金币 | 200–200 | 200 | R5 议题七 内容与长线 |
| `econ.task.rewardMin` | 80 [[econ.task.rewardMin]] | 金币 | 80–80 | 80 | R5 议题七 内容与长线 |
| `fish.bones.carp` | 22 [[fish.bones.carp]] | 骨骼 | 18–28 | 22 | DOC-FISH §4 |
| `fish.bones.crucian` | 18 [[fish.bones.crucian]] | 骨骼 | 14–24 | 18 | DOC-FISH §4 |
| `fish.breach.fall.sec` | 0.38 [[fish.breach.fall.sec]] | s | 0.3–0.46 | 0.38 | R3 议题七 |
| `fish.breach.hang.sec` | 0.1 [[fish.breach.hang.sec]] | s | 0.06–0.16 | 0.1 | R3 议题七 |
| `fish.breach.rise.sec` | 0.46 [[fish.breach.rise.sec]] | s | 0.36–0.56 | 0.46 | R3 议题七 |
| `fish.breach.showcase.sec` | 1.2 [[fish.breach.showcase.sec]] | s | 1.0–1.6 | 1.2 | R3 议题七 |
| `fish.breach.splash.count` | 14 [[fish.breach.splash.count]] | 颗 | 12–16 | 14 | R3 议题七 |
| `fish.contrast.min` | 3.0 [[fish.contrast.min]] | 对比比 | 3.0–8.0 | 3.0 | DOC-FISH §10.1 |
| `fish.fog.maxBlend` | 0.25 [[fish.fog.maxBlend]] | 比例 | 0–0.25 | 0.25 | DOC-FISH §10.1 |
| `fish.outline.light` | 0.08 [[fish.outline.light]] | α | 0.06–0.1 | 0.08 | DOC-FISH §10.1 |
| `fish.reveal.seconds` | 0.3 [[fish.reveal.seconds]] | s | 0–0.3 | 0.3 | DOC-FISH §10.1 |
| `fish.rim.dark` | 0.13 [[fish.rim.dark]] | α | 0.1–0.15 | 0.13 | DOC-FISH §10.1 |
| `fish.shadow.alpha` | 0.62 [[fish.shadow.alpha]] | α | 0.5–0.75 | 0.62 | R3 议题七 |
| `fish.speed.cruise` | 0.3 [[fish.speed.cruise]] | m/s | 0.15–0.3 | 0.3 | DOC-FISH §10.3 |
| `fish.speed.flee` | 0.9 [[fish.speed.flee]] | m/s | 0.6–0.9 | 0.9 | DOC-FISH §10.3 |
| `fish.speed.probe` | 0.1 [[fish.speed.probe]] | m/s | 0.05–0.1 | 0.1 | DOC-FISH §10.3 |
| `fish.state.transition` | 0.4 [[fish.state.transition]] | s | 0.2–0.4 | 0.4 | DOC-FISH §10.3 |
| `fish.tail.hz` | 3.0 [[fish.tail.hz]] | Hz | 1.2–3.0 | 3.0 | DOC-FISH §10.3 |
| `fish.texture.size` | 2048 [[fish.texture.size]] | px | 1024–4096 | 2048 | DOC-PIPE §5 |
| `fish.tilt.maxDeg` | 12 [[fish.tilt.maxDeg]] | ° | 0–12 | 12 | DOC-FISH §10.3 |
| `fish.tris.black` | 30000 [[fish.tris.black]] | 三角面 | 24000–36000 | 30000 | DOC-FISH §3 |
| `fish.tris.carp` | 20000 [[fish.tris.carp]] | 三角面 | 16000–26000 | 20000 | DOC-FISH §3 |
| `fish.tris.crucian` | 12000 [[fish.tris.crucian]] | 三角面 | 8000–16000 | 12000 | DOC-FISH §3 |
| `fish.tris.grass` | 26000 [[fish.tris.grass]] | 三角面 | 20000–32000 | 26000 | DOC-FISH §3 |
| `fish.turn.maxDegPerSec` | 90 [[fish.turn.maxDegPerSec]] | °/s | 45–90 | 90 | DOC-FISH §10.3 |
| `fish.wave.ampHead` | 0.033 [[fish.wave.ampHead]] | ×图高 | 0.02–0.05 | 0.033 | DOC-FISH §10.2 |
| `fish.wave.ampTail` | 0.18 [[fish.wave.ampTail]] | ×图高 | 0.16–0.2 | 0.18 | DOC-FISH §10.2 |
| `fish.wave.lengthL` | 0.8 [[fish.wave.lengthL]] | ×体长 | 0.6–1.0 | 0.8 | DOC-FISH §10.2 |
| `fish3d.mesh.axial.lod0` | 32 [[fish3d.mesh.axial.lod0]] | 段 | 16–32 | 24 | R3 议题七 |
| `fish3d.mesh.axial.lod1` | 12 [[fish3d.mesh.axial.lod1]] | 段 | 8–16 | 12 | R3 议题七 |
| `fish3d.mesh.lod.farM` | 6.0 [[fish3d.mesh.lod.farM]] | m | 4.0–8.0 | 6.0 | R3 议题七 |
| `fish3d.mesh.lod.nearM` | 3.0 [[fish3d.mesh.lod.nearM]] | m | 2.0–4.0 | 3.0 | R3 议题七 |
| `fish3d.mesh.radial` | 12 [[fish3d.mesh.radial]] | 边 | 8–16 | 12 | R3 议题七 |
| `fish3d.mesh.trisBudget` | 3000 [[fish3d.mesh.trisBudget]] | 三角面 | 1000–6000 | 3000 | R3 议题七 |
| `fish3d.morph.black.depth` | 0.28 [[fish3d.morph.black.depth]] | ×体长 | 0.24–0.34 | 0.28 | R3 议题七 |
| `fish3d.morph.carp.depth` | 0.34 [[fish3d.morph.carp.depth]] | ×体长 | 0.3–0.4 | 0.34 | R3 议题七 |
| `fish3d.morph.crucian.depth` | 0.42 [[fish3d.morph.crucian.depth]] | ×体长 | 0.36–0.48 | 0.42 | R3 议题七 |
| `fish3d.morph.grass.depth` | 0.25 [[fish3d.morph.grass.depth]] | ×体长 | 0.22–0.3 | 0.25 | R3 议题七 |
| `fish3d.morph.widthRatio` | 0.52 [[fish3d.morph.widthRatio]] | ×体高 | 0.42–0.62 | 0.52 | R3 议题七 |
| `fish3d.wave.ppHeadL` | 0.03 [[fish3d.wave.ppHeadL]] | ×体长 | 0.02–0.05 | 0.03 | R3 议题七 |
| `fish3d.wave.ppTailL` | 0.18 [[fish3d.wave.ppTailL]] | ×体长 | 0.14–0.22 | 0.18 | R3 议题七 |
| `gear.bobber.large.leadG` | 2.5 [[gear.bobber.large.leadG]] | g | 2.5–2.5 | 2.5 | R5 议题七 内容与长线 |
| `gear.bobber.large.price` | 2800 [[gear.bobber.large.price]] | 金币 | 2800–2800 | 2800 | R5 议题七 内容与长线 |
| `gear.bobber.large.sensitivity` | 0.85 [[gear.bobber.large.sensitivity]] | × | 0.85–0.85 | 0.85 | R5 议题七 内容与长线 |
| `gear.bobber.large.windResist` | 1 [[gear.bobber.large.windResist]] | × | 1–1 | 1 | R5 议题七 内容与长线 |
| `gear.bobber.mid.leadG` | 1.8 [[gear.bobber.mid.leadG]] | g | 1.8–1.8 | 1.8 | R5 议题七 内容与长线 |
| `gear.bobber.mid.price` | 1500 [[gear.bobber.mid.price]] | 金币 | 1500–1500 | 1500 | R5 议题七 内容与长线 |
| `gear.bobber.mid.sensitivity` | 1 [[gear.bobber.mid.sensitivity]] | × | 1–1 | 1 | R5 议题七 内容与长线 |
| `gear.bobber.mid.windResist` | 0.8 [[gear.bobber.mid.windResist]] | × | 0.8–0.8 | 0.8 | R5 议题七 内容与长线 |
| `gear.bobber.small.leadG` | 1.2 [[gear.bobber.small.leadG]] | g | 1.2–1.2 | 1.2 | R5 议题七 内容与长线 |
| `gear.bobber.small.price` | 700 [[gear.bobber.small.price]] | 金币 | 700–700 | 700 | R5 议题七 内容与长线 |
| `gear.bobber.small.sensitivity` | 1.15 [[gear.bobber.small.sensitivity]] | × | 1.15–1.15 | 1.15 | R5 议题七 内容与长线 |
| `gear.bobber.small.windResist` | 0.6 [[gear.bobber.small.windResist]] | × | 0.6–0.6 | 0.6 | R5 议题七 内容与长线 |
| `gear.line.heavy.price` | 2400 [[gear.line.heavy.price]] | 金币 | 2400–2400 | 2400 | R5 议题七 内容与长线 |
| `gear.line.heavy.tensionKg` | 4.6 [[gear.line.heavy.tensionKg]] | kg | 4.6–4.6 | 4.6 | R5 议题七 内容与长线 |
| `gear.line.heavy.windowScale` | 0.94 [[gear.line.heavy.windowScale]] | × | 0.94–0.94 | 0.94 | R5 议题七 内容与长线 |
| `gear.line.light.price` | 600 [[gear.line.light.price]] | 金币 | 600–600 | 600 | R5 议题七 内容与长线 |
| `gear.line.light.tensionKg` | 2.2 [[gear.line.light.tensionKg]] | kg | 2.2–2.2 | 2.2 | R5 议题七 内容与长线 |
| `gear.line.light.windowScale` | 1.08 [[gear.line.light.windowScale]] | × | 1.08–1.08 | 1.08 | R5 议题七 内容与长线 |
| `gear.line.normal.price` | 1200 [[gear.line.normal.price]] | 金币 | 1200–1200 | 1200 | R5 议题七 内容与长线 |
| `gear.line.normal.tensionKg` | 3.4 [[gear.line.normal.tensionKg]] | kg | 3.4–3.4 | 3.4 | R5 议题七 内容与长线 |
| `gear.line.normal.windowScale` | 1 [[gear.line.normal.windowScale]] | × | 1–1 | 1 | R5 议题七 内容与长线 |
| `gear.rod.entry.breakKg` | 5 [[gear.rod.entry.breakKg]] | kg | 5–5 | 5 | R5 议题七 内容与长线 |
| `gear.rod.entry.castM` | 8 [[gear.rod.entry.castM]] | m | 8–8 | 8 | R5 议题七 内容与长线 |
| `gear.rod.entry.power` | 0.8 [[gear.rod.entry.power]] | × | 0.8–0.8 | 0.8 | R5 议题七 内容与长线 |
| `gear.rod.entry.price` | 600 [[gear.rod.entry.price]] | 金币 | 600–600 | 600 | R5 议题七 内容与长线 |
| `gear.rod.mid.breakKg` | 6.5 [[gear.rod.mid.breakKg]] | kg | 6.5–6.5 | 6.5 | R5 议题七 内容与长线 |
| `gear.rod.mid.castM` | 11 [[gear.rod.mid.castM]] | m | 11–11 | 11 | R5 议题七 内容与长线 |
| `gear.rod.mid.power` | 1 [[gear.rod.mid.power]] | × | 1–1 | 1 | R5 议题七 内容与长线 |
| `gear.rod.mid.price` | 1600 [[gear.rod.mid.price]] | 金币 | 1600–1600 | 1600 | R5 议题七 内容与长线 |
| `gear.rod.top.breakKg` | 8 [[gear.rod.top.breakKg]] | kg | 8–8 | 8 | R5 议题七 内容与长线 |
| `gear.rod.top.castM` | 14 [[gear.rod.top.castM]] | m | 14–14 | 14 | R5 议题七 内容与长线 |
| `gear.rod.top.power` | 1.25 [[gear.rod.top.power]] | × | 1.25–1.25 | 1.25 | R5 议题七 内容与长线 |
| `gear.rod.top.price` | 3200 [[gear.rod.top.price]] | 金币 | 3200–3200 | 3200 | R5 议题七 内容与长线 |
| `input.debounce` | 0.12 [[input.debounce]] | s | 0.1–0.15 | 0.12 | DOC-UI §3.2 |
| `input.edgeZone` | 60 [[input.edgeZone]] | pt | 48–72 | 60 | DOC-UI §3.1 |
| `input.latencyMax` | 0.05 [[input.latencyMax]] | s | 0.05–0.05 | 0.05 | DOC-UI §3.3 |
| `motion.fixedStep` | 0.008333 [[motion.fixedStep]] | s | 0.008–0.0084 | 0.008333 | DOC-ARCH §5.2 |
| `motion.maxCatchUp` | 0.25 [[motion.maxCatchUp]] | s | 0.2–0.3 | 0.25 | DOC-ARCH §5.2 |
| `motion.overshoot` | 0.15 [[motion.overshoot]] | 目 | 0.12–0.18 | 0.15 | DOC-RENDER §5 |
| `motion.parallax` | 0.08 [[motion.parallax]] | 目/目 | 0.05–0.12 | 0.08 | DOC-RENDER §5 |
| `motion.spring.omega` | 33 [[motion.spring.omega]] | rad/s | 28–40 | 33 | DOC-RENDER §5 |
| `motion.spring.zeta` | 0.72 [[motion.spring.zeta]] | 无量纲 | 0.65–0.8 | 0.72 | DOC-RENDER §5 |
| `perf.drawcall.tier1` | 80 [[perf.drawcall.tier1]] | draw call | 60–100 | 80 | DOC-PERF §2 |
| `perf.drawcall.tier2` | 120 [[perf.drawcall.tier2]] | draw call | 100–140 | 120 | DOC-PERF §2 |
| `perf.drawcall.tier3` | 160 [[perf.drawcall.tier3]] | draw call | 140–200 | 160 | DOC-PERF §2 |
| `perf.frame.logic` | 2 [[perf.frame.logic]] | ms | 1–3 | 2 | DOC-PERF §3 |
| `perf.frame.physics` | 3 [[perf.frame.physics]] | ms | 2–4 | 3 | DOC-PERF §3 |
| `perf.frame.render` | 9 [[perf.frame.render]] | ms | 8–11 | 9 | DOC-PERF §3 |
| `perf.frame.total` | 16.67 [[perf.frame.total]] | ms | 16.67–16.67 | 16.67 | DOC-PERF §3 |
| `perf.tier2.targetFps` | 58 [[perf.tier2.targetFps]] | fps | 55–60 | 58 | DOC-PERF §2.3 |
| `perf.tris.tier1` | 150000 [[perf.tris.tier1]] | 三角面/帧 | 120000–200000 | 150000 | DOC-PERF §2 |
| `perf.tris.tier2` | 250000 [[perf.tris.tier2]] | 三角面/帧 | 200000–300000 | 250000 | DOC-PERF §2 |
| `perf.tris.tier3` | 400000 [[perf.tris.tier3]] | 三角面/帧 | 350000–500000 | 400000 | DOC-PERF §2 |
| `perf.vram.tier1` | 300 [[perf.vram.tier1]] | MB | 256–384 | 300 | DOC-PERF §2 |
| `perf.vram.tier2` | 500 [[perf.vram.tier2]] | MB | 384–600 | 500 | DOC-PERF §2 |
| `perf.vram.tier3` | 800 [[perf.vram.tier3]] | MB | 600–1024 | 800 | DOC-PERF §2 |
| `ppu.base` | 600 [[ppu.base]] | pt/m | 520–680 | 600 | DOC-SCALE §2.1 |
| `render.bloom.intensity` | 0.25 [[render.bloom.intensity]] | 强度 | 0.05–0.6 | 0.25 | DOC-RENDER §3.3 |
| `render.bloom.threshold` | 0.8 [[render.bloom.threshold]] | 亮度阈值 | 0.75–0.95 | 0.8 | DOC-RENDER §3.3 |
| `render.dof.blurPt` | 3.0 [[render.dof.blurPt]] | pt | 1.0–3.0 | 3.0 | R4 议题六 |
| `render.dof.farM` | 20.0 [[render.dof.farM]] | m | 14.0–24.0 | 20.0 | R4 议题六 |
| `render.dof.nearM` | 8.0 [[render.dof.nearM]] | m | 6.0–12.0 | 8.0 | R4 议题六 |
| `render.light.dayK` | 5600 [[render.light.dayK]] | K | 5000–6500 | 5600 | DOC-RENDER §3.1 |
| `render.light.dayLux` | 10000 [[render.light.dayLux]] | lx | 8000–12000 | 10000 | DOC-RENDER §3.1 |
| `render.light.duskK` | 3200 [[render.light.duskK]] | K | 2800–3600 | 3200 | DOC-RENDER §3.1 |
| `render.light.duskLux` | 3000 [[render.light.duskLux]] | lx | 2000–4000 | 3000 | DOC-RENDER §3.1 |
| `render.light.overcastK` | 7500 [[render.light.overcastK]] | K | 6500–8000 | 7500 | DOC-RENDER §3.1 |
| `render.light.overcastLux` | 5000 [[render.light.overcastLux]] | lx | 3000–6000 | 5000 | DOC-RENDER §3.1 |
| `render.light.transitionSec` | 1.2 [[render.light.transitionSec]] | s | 1.0–2.0 | 1.2 | DOC-RENDER §3.1 |
| `render.tonemap.accent` | 0.15 [[render.tonemap.accent]] | 无量纲 | 0.1–0.2 | 0.15 | DOC-RENDER §3.3 |
| `render.tonemap.exposure` | 0.0 [[render.tonemap.exposure]] | EV | 0.0–1.2 | 0.0 | DOC-RENDER §3 |
| `render.watchdogSec` | 5.0 [[render.watchdogSec]] | s | 3.0–10.0 | 5.0 | DOC-ARCH §7.1 |
| `save.recoveryRate` | 100 [[save.recoveryRate]] | % | 100–100 | 100 | DOC-TEST §3 |
| `scale.fish.black.adult` | 0.8 [[scale.fish.black.adult]] | m | 0.6–1.0 | 0.8 | DOC-SCALE §3.2 |
| `scale.fish.black.juvenile` | 0.38 [[scale.fish.black.juvenile]] | m | 0.3–0.45 | 0.38 | DOC-FISH §1 |
| `scale.fish.carp.adult` | 0.55 [[scale.fish.carp.adult]] | m | 0.4–0.7 | 0.55 | DOC-SCALE §3.2 |
| `scale.fish.carp.juvenile` | 0.2 [[scale.fish.carp.juvenile]] | m | 0.15–0.25 | 0.2 | DOC-FISH §1 |
| `scale.fish.crucian.adult` | 0.2 [[scale.fish.crucian.adult]] | m | 0.15–0.25 | 0.2 | DOC-SCALE §3.2 |
| `scale.fish.crucian.juvenile` | 0.1 [[scale.fish.crucian.juvenile]] | m | 0.08–0.12 | 0.1 | DOC-FISH §1 |
| `scale.fish.grass.adult` | 0.72 [[scale.fish.grass.adult]] | m | 0.6–0.85 | 0.72 | DOC-SCALE §3.2 |
| `scale.fish.grass.juvenile` | 0.32 [[scale.fish.grass.juvenile]] | m | 0.25–0.4 | 0.32 | DOC-FISH §1 |
| `scale.fish.minOnScreen` | 60 [[scale.fish.minOnScreen]] | pt | 60–120 | 60 | DOC-SCALE §3.3 |
| `scale.float.bodyDiameter` | 0.012 [[scale.float.bodyDiameter]] | m | 0.008–0.012 | 0.012 | DOC-SCALE §3.1 |
| `scale.float.eyeSegments` | 7 [[scale.float.eyeSegments]] | 目 | 7–7 | 7 | DOC-SCALE §3.1 |
| `scale.float.eyeWidth` | 0.009 [[scale.float.eyeWidth]] | m | 0.006–0.012 | 0.009 | DOC-SCALE §3.1 |
| `scale.float.length` | 0.35 [[scale.float.length]] | m | 0.3–0.4 | 0.35 | DOC-SCALE §3.1 |
| `scale.line.main` | 0.15 [[scale.line.main]] | mm | 0.1–0.2 | 0.15 | DOC-SCALE §3.4 |
| `scale.line.minVisible` | 1.0 [[scale.line.minVisible]] | pt | 1.0–1.5 | 1.0 | DOC-SCALE §3.4 |
| `scale.rod.length` | 4.5 [[scale.rod.length]] | m | 3.6–5.4 | 4.5 | DOC-SCALE §3.5 |
| `scenery.backdrop.parallax` | 0.2 [[scenery.backdrop.parallax]] | 比例 | 0.1–0.3 | 0.2 | R4 议题六 |
| `scenery.backdrop.trisBudget` | 2000 [[scenery.backdrop.trisBudget]] | 三角面 | 800–3000 | 2000 | R4 议题六 |
| `scenery.drawcallIncrement` | 20 [[scenery.drawcallIncrement]] | draw call | 8–20 | 20 | R4 议题六 |
| `scenery.reed.blades` | 7 [[scenery.reed.blades]] | 片/束 | 5–9 | 7 | R4 议题六 |
| `scenery.reed.bundles` | 8 [[scenery.reed.bundles]] | 束 | 4–12 | 8 | R4 议题六 |
| `scenery.shore.edgeM` | 0.04 [[scenery.shore.edgeM]] | m | 0.03–0.05 | 0.04 | R4 议题六 |
| `scenery.shore.lengthM` | 4.0 [[scenery.shore.lengthM]] | m | 3.0–6.0 | 4.0 | R4 议题六 |
| `scenery.shore.trisBudget` | 8000 [[scenery.shore.trisBudget]] | 三角面 | 4000–12000 | 8000 | R4 议题六 |
| `scenery.shore.widthM` | 0.75 [[scenery.shore.widthM]] | m | 0.6–0.9 | 0.75 | R4 议题六 |
| `scenery.veg.heightMax` | 1.2 [[scenery.veg.heightMax]] | m | 0.9–1.5 | 1.2 | R4 议题六 |
| `scenery.veg.heightMin` | 0.4 [[scenery.veg.heightMin]] | m | 0.3–0.6 | 0.4 | R4 议题六 |
| `scenery.vegetation.trisBudget` | 12000 [[scenery.vegetation.trisBudget]] | 三角面 | 6000–18000 | 12000 | R4 议题六 |
| `scenery.wetband.heightM` | 0.15 [[scenery.wetband.heightM]] | m | 0.1–0.2 | 0.15 | R4 议题六 |
| `scenery.wind.amplitudeDeg` | 3.0 [[scenery.wind.amplitudeDeg]] | ° | 1.0–3.0 | 3.0 | R4 议题六 |
| `scenery.wind.hzMax` | 1.0 [[scenery.wind.hzMax]] | Hz | 0.8–1.2 | 1.0 | R4 议题六 |
| `scenery.wind.hzMin` | 0.6 [[scenery.wind.hzMin]] | Hz | 0.4–0.8 | 0.6 | R4 议题六 |
| `task.catch.count` | 5 [[task.catch.count]] | 条 | 5–5 | 5 | R5 议题七 内容与长线 |
| `task.daily.count` | 3 [[task.daily.count]] | 条 | 3–3 | 3 | R5 议题七 内容与长线 |
| `task.daily.resetHour` | 4 [[task.daily.resetHour]] | h | 4–4 | 4 | R5 议题七 内容与长线 |
| `task.species.count` | 1 [[task.species.count]] | 条 | 1–1 | 1 | R5 议题七 内容与长线 |
| `task.timed.count` | 3 [[task.timed.count]] | 条 | 3–3 | 3 | R5 议题七 内容与长线 |
| `task.timed.seconds` | 90 [[task.timed.seconds]] | s | 90–90 | 90 | R5 议题七 内容与长线 |
| `test.fpsShare` | 5 [[test.fpsShare]] | % | 5–5 | 5 | DOC-TEST §2 |
| `tuning.amp.clampHi` | 1.2 [[tuning.amp.clampHi]] | 倍 | 1.15–1.3 | 1.2 | DOC-GD §5.2 |
| `tuning.amp.clampLo` | 0.65 [[tuning.amp.clampLo]] | 倍 | 0.6–0.7 | 0.65 | DOC-GD §5.2 |
| `tuning.amp.kFish` | 0.06 [[tuning.amp.kFish]] | 1/目 | 0.04–0.08 | 0.06 | DOC-GD §5.2 |
| `tuning.amp.kFloat` | 0.03 [[tuning.amp.kFloat]] | 1/目 | 0.02–0.05 | 0.03 | DOC-GD §5.2 |
| `tuning.black.kFish` | 0.05 [[tuning.black.kFish]] | 1/目 | 0.04–0.07 | 0.05 | DOC-GD §5.3 |
| `tuning.fishEyes.default` | 2 [[tuning.fishEyes.default]] | 目 | 2–2 | 2 | DOC-GD §5.1 |
| `tuning.fishEyes.max` | 8 [[tuning.fishEyes.max]] | 目 | 8–8 | 8 | DOC-GD §5.1 |
| `tuning.fishEyes.min` | 0 [[tuning.fishEyes.min]] | 目 | 0–0 | 0 | DOC-GD §5.1 |
| `tuning.floatEyes.default` | 4 [[tuning.floatEyes.default]] | 目 | 4–4 | 4 | DOC-GD §5.1 |
| `tuning.floatEyes.max` | 8 [[tuning.floatEyes.max]] | 目 | 8–8 | 8 | DOC-GD §5.1 |
| `tuning.floatEyes.min` | 1 [[tuning.floatEyes.min]] | 目 | 1–1 | 1 | DOC-GD §5.1 |
| `tuning.window.k` | 0.05 [[tuning.window.k]] | 1/目 | 0.03–0.05 | 0.05 | DOC-GD §5.3 |
| `ui.bannerDuration` | 1.6 [[ui.bannerDuration]] | s | 1.2–1.6 | 1.6 | DOC-UI §4.2 |
| `ui.bannerHeight` | 44 [[ui.bannerHeight]] | pt | 40–56 | 44 | DOC-UI §4.2 |
| `ui.bannerMaxShare` | 0.08 [[ui.bannerMaxShare]] | 屏高比 | 0.06–0.08 | 0.08 | DOC-UI §4.2 |
| `ui.bannerOpacity` | 0.7 [[ui.bannerOpacity]] | alpha | 0.6–0.75 | 0.7 | DOC-UI §4.2 |
| `ui.touchTarget` | 44 [[ui.touchTarget]] | pt | 44–48 | 44 | DOC-UI §4.3 |
| `water.caustic.speed` | 0.05 [[water.caustic.speed]] | uv/s | 0.02–0.08 | 0.05 | DOC-WATER §10.5 |
| `water.caustic.strength` | 0.15 [[water.caustic.strength]] | additive | 0–0.15 | 0.15 | DOC-WATER §10.5 |
| `water.caustic.tile` | 512 [[water.caustic.tile]] | px | 256–1024 | 512 | DOC-WATER §4 |
| `water.fresnel.f0` | 0.04 [[water.fresnel.f0]] | 无量纲 | 0.02–0.06 | 0.04 | DOC-WATER §10.3 |
| `water.gerstner.amp1` | 0.008 [[water.gerstner.amp1]] | m | 0.004–0.012 | 0.008 | DOC-WATER §10.2 |
| `water.gerstner.amp2` | 0.012 [[water.gerstner.amp2]] | m | 0.008–0.016 | 0.012 | DOC-WATER §10.2 |
| `water.gerstner.amp3` | 0.02 [[water.gerstner.amp3]] | m | 0.012–0.024 | 0.02 | DOC-WATER §10.2 |
| `water.gerstner.dirSpread` | 35 [[water.gerstner.dirSpread]] | ° | 35–90 | 35 | DOC-WATER §10.2 |
| `water.gerstner.wl1` | 0.8 [[water.gerstner.wl1]] | m | 0.6–1.0 | 0.8 | DOC-WATER §10.2 |
| `water.gerstner.wl2` | 1.6 [[water.gerstner.wl2]] | m | 1.2–2.0 | 1.6 | DOC-WATER §10.2 |
| `water.gerstner.wl3` | 3.2 [[water.gerstner.wl3]] | m | 2.4–4.0 | 3.2 | DOC-WATER §10.2 |
| `water.gradient.layers` | 1 [[water.gradient.layers]] | 层 | 1–1 | 1 | DOC-WATER §9.1 |
| `water.grid.resolution` | 128 [[water.grid.resolution]] | 顶点/边 | 96–192 | 128 | DOC-WATER §2 |
| `water.mesh.segments.hi` | 64 [[water.mesh.segments.hi]] | 段 | 32–128 | 64 | DOC-WATER §10.1 |
| `water.mesh.segments.lo` | 64 [[water.mesh.segments.lo]] | 段 | 32–96 | 64 | DOC-WATER §10.1 |
| `water.mesh.sizeM` | 44 [[water.mesh.sizeM]] | m | 4–60 | 44 | DOC-WATER §10.1 |
| `water.normal.scroll1` | 0.02 [[water.normal.scroll1]] | uv/s | 0.01–0.04 | 0.02 | DOC-WATER §10.3 |
| `water.normal.scroll2` | 0.035 [[water.normal.scroll2]] | uv/s | 0.02–0.05 | 0.035 | DOC-WATER §10.3 |
| `water.normal.sizePx` | 512 [[water.normal.sizePx]] | px | 256–1024 | 512 | DOC-WATER §10.3 |
| `water.reflect.max` | 0.45 [[water.reflect.max]] | 强度 | 0.3–0.5 | 0.45 | DOC-WATER §10.5 |
| `water.reflect.min` | 0.25 [[water.reflect.min]] | 强度 | 0.15–0.3 | 0.25 | DOC-WATER §10.5 |
| `water.reflect.rtPx` | 512 [[water.reflect.rtPx]] | px | 256–512 | 512 | DOC-WATER §10.5 |
| `water.refract.maxUv` | 0.02 [[water.refract.maxUv]] | 屏幕比例 | 0.01–0.02 | 0.02 | DOC-WATER §10.4 |
| `water.ripple.life` | 0.8 [[water.ripple.life]] | s | 0.6–1.2 | 0.8 | DOC-WATER §5 |
| `water.shadow.blurPt` | 6 [[water.shadow.blurPt]] | pt | 6–20 | 6 | DOC-WATER §9.4 |
| `water.shadow.maxAlpha` | 0.12 [[water.shadow.maxAlpha]] | α | 0–0.12 | 0.12 | DOC-WATER §9.4 |
| `water.shaft.bottomDecay` | 0.0 [[water.shaft.bottomDecay]] | α | 0–0.02 | 0.0 | DOC-WATER §9.2 |
| `water.shaft.count` | 2 [[water.shaft.count]] | 层 | 0–2 | 2 | DOC-WATER §9.1 |
| `water.shaft.peakAlpha` | 0.06 [[water.shaft.peakAlpha]] | α | 0–0.06 | 0.06 | DOC-WATER §9.2 |
| `water.shaft.softEdge` | 0.45 [[water.shaft.softEdge]] | ×束宽 | 0.3–0.6 | 0.45 | DOC-WATER §9.2 |
| `water.splash.budget` | 28 [[water.splash.budget]] | 粒子 | 24–40 | 28 | DOC-WATER §5 |
| `zone.giant.biteRateScale` | 0.8 [[zone.giant.biteRateScale]] | × | 0.8–0.8 | 0.8 | R5 议题七 内容与长线 |
| `zone.giant.depthM` | 4 [[zone.giant.depthM]] | m | 4–4 | 4 | R5 议题七 内容与长线 |
| `zone.giant.fogDensity` | 0.25 [[zone.giant.fogDensity]] | 1 | 0.25–0.25 | 0.25 | R5 议题七 内容与长线 |
| `zone.giant.latencyMs` | 80 [[zone.giant.latencyMs]] | ms | 80–80 | 80 | R5 议题七 内容与长线 |
| `zone.giant.species.black` | 0.5 [[zone.giant.species.black]] | 1 | 0.5–0.5 | 0.5 | R5 议题七 内容与长线 |
| `zone.giant.species.carp` | 0.2 [[zone.giant.species.carp]] | 1 | 0.2–0.2 | 0.2 | R5 议题七 内容与长线 |
| `zone.giant.species.crucian` | 0 [[zone.giant.species.crucian]] | 1 | 0–0 | 0 | R5 议题七 内容与长线 |
| `zone.giant.species.grass` | 0.3 [[zone.giant.species.grass]] | 1 | 0.3–0.3 | 0.3 | R5 议题七 内容与长线 |
| `zone.giant.windowScale` | 0.85 [[zone.giant.windowScale]] | × | 0.85–0.85 | 0.85 | R5 议题七 内容与长线 |
| `zone.pond.biteRateScale` | 1.2 [[zone.pond.biteRateScale]] | × | 1.2–1.2 | 1.2 | R5 议题七 内容与长线 |
| `zone.pond.depthM` | 1.2 [[zone.pond.depthM]] | m | 1.2–1.2 | 1.2 | R5 议题七 内容与长线 |
| `zone.pond.fogDensity` | 0.1 [[zone.pond.fogDensity]] | 1 | 0.1–0.1 | 0.1 | R5 议题七 内容与长线 |
| `zone.pond.latencyMs` | 40 [[zone.pond.latencyMs]] | ms | 40–40 | 40 | R5 议题七 内容与长线 |
| `zone.pond.species.black` | 0 [[zone.pond.species.black]] | 1 | 0–0 | 0 | R5 议题七 内容与长线 |
| `zone.pond.species.carp` | 0.25 [[zone.pond.species.carp]] | 1 | 0.25–0.25 | 0.25 | R5 议题七 内容与长线 |
| `zone.pond.species.crucian` | 0.7 [[zone.pond.species.crucian]] | 1 | 0.7–0.7 | 0.7 | R5 议题七 内容与长线 |
| `zone.pond.species.grass` | 0.05 [[zone.pond.species.grass]] | 1 | 0.05–0.05 | 0.05 | R5 议题七 内容与长线 |
| `zone.pond.windowScale` | 1.15 [[zone.pond.windowScale]] | × | 1.15–1.15 | 1.15 | R5 议题七 内容与长线 |
| `zone.reservoir.biteRateScale` | 1 [[zone.reservoir.biteRateScale]] | × | 1–1 | 1 | R5 议题七 内容与长线 |
| `zone.reservoir.chumIdleScale` | 0.7 [[zone.reservoir.chumIdleScale]] | × | 0.7–0.7 | 0.7 | R5 议题七 内容与长线 |
| `zone.reservoir.depthM` | 3 [[zone.reservoir.depthM]] | m | 3–3 | 3 | R5 议题七 内容与长线 |
| `zone.reservoir.fogDensity` | 0.18 [[zone.reservoir.fogDensity]] | 1 | 0.18–0.18 | 0.18 | R5 议题七 内容与长线 |
| `zone.reservoir.latencyMs` | 60 [[zone.reservoir.latencyMs]] | ms | 60–60 | 60 | R5 议题七 内容与长线 |
| `zone.reservoir.species.black` | 0.05 [[zone.reservoir.species.black]] | 1 | 0.05–0.05 | 0.05 | R5 议题七 内容与长线 |
| `zone.reservoir.species.carp` | 0.45 [[zone.reservoir.species.carp]] | 1 | 0.45–0.45 | 0.45 | R5 议题七 内容与长线 |
| `zone.reservoir.species.crucian` | 0.2 [[zone.reservoir.species.crucian]] | 1 | 0.2–0.2 | 0.2 | R5 议题七 内容与长线 |
| `zone.reservoir.species.grass` | 0.3 [[zone.reservoir.species.grass]] | 1 | 0.3–0.3 | 0.3 | R5 议题七 内容与长线 |
| `zone.reservoir.windowScale` | 1 [[zone.reservoir.windowScale]] | × | 1–1 | 1 | R5 议题七 内容与长线 |

## 3. 口径冲突处理

1. 文档之间数值不一致 → 以本表为准，当场改文档，并在审查记录登记 D 编号。
2. 本表与代码不一致 → 以本表为准改代码；若代码先改，必须同步改 `PARAMS.json` 后重新生成本表。
3. 新增参数 → 先加 `PARAMS.json` + 来源条款，再在文档正文引用，最后跑校验。

## 4. 禁止项

1. 禁止手改本文件（每次校验都会与生成结果比对）。
2. 禁止在文档里出现没有 `[[参数id]]` 标注的关键数值（比例、时长、预算、阈值）。
3. 禁止同一个物理量定义两个参数名。

## 5. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 同源 | 重跑生成脚本后 `git diff` | 无差异 |
| 完整 | `check_docs.py --list` 与本文行数一致 | 一致 |
| 无孤儿 | `check_docs.py` | 0 error |
