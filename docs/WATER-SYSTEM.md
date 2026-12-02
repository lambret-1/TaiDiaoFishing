# 水面系统（DOC-WATER）

> 修订记录：第 2 版 / 依据审查意见 D-021（初版缺顶点着色器实现与深度修正公式）/ 变更摘要：补 §2 网格与顶点位移公式、§4 折射深度修正、§6 帧时间归属。
>
> 目的：把「水面」做成可实现的工程件：网格怎么建、顶点怎么动、折射怎么算、漂怎么贴水。
> 上游：[ADR-002](ADR/ADR-002-water-rendering.md)（方案与阶梯）、[DOC-RENDER](../RENDER-SPEC.md)（色彩）。

---

## 1. 组成

| 部件 | 实现 | 预算 |
|---|---|---|
| 水面网格 | 128 [[water.grid.resolution]] × 128 顶点平面，Y-up | 32k 三角面 |
| 顶点波纹 | 3 条正弦叠加（CPU 每帧写顶点 / 或 Metal 顶点函数） | 3ms 内 |
| 法线 | 由波纹解析导数直接算，不采样法线贴图 | 0 贴图带宽 |
| 折射 | SCNTechnique 第二遍，采样 COLOR+DEPTH | +1 pass |
| 反射 | 见阶梯（镜像 pass / IBL + 反射带） | 0–3ms |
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

## 4. 折射（深度修正）

```
uv      = fragCoord.xy / resolution
uvOffset= normal.xz × k                k = 0.02（标准）/ 0（basic）
depthGap= depthAt(uv) − fragDepth
useRefr = depthGap > 0.02 m            // 岸线/前景不折射，避免漏色
refrCol = sampleSceneColor(uv + uvOffset × step(useRefr))
```

降级判据：
- `SCNTechnique` 不可用 → 直通 basic（无折射）；
- 连续 3 秒 < 55fps → 运行时降级并写日志（不许静默）。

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
| 折射深度修正 | 近岸放参照物 | 岸线不漏色 |
| 低端机 | XR 连跑 5 分钟 | ≥58fps，无降级抖动 |
| 漂贴水 | 黑漂全程录屏 | 水线环始终贴住 |
