#!/usr/bin/env python3
"""由 docs/PARAMS.json 生成 docs/GLOSSARY.md（唯一口径表）。

为什么要生成：参数一旦有两处手写就会漂移。这里保证 GLOSSARY 与 PARAMS 永远同源，
且每个参数都带 `数值 [[id]]` 标注，供 tools/check_docs.py 反向校验。

用法：python3 tools/gen_glossary.py
"""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PARAMS = ROOT / "docs" / "PARAMS.json"
OUT = ROOT / "docs" / "GLOSSARY.md"

TERMS = [
    ("漂相", "浮漂在水面的动作形态，真口四种（顿口/顶漂/移漂/黑漂）、假口三种（轻点/连点/乱口）"),
    ("真口窗口", "从真口相位开始到鱼吐饵离场的时长，玩家必须在此窗口内提竿"),
    ("调目", "空钩半水时浮漂露出的目数，越高越钝"),
    ("钓目", "挂饵找底后静止露出的目数，越大越钝"),
    ("露目", "任意时刻实际露出水面的目数，= 钓目 + 位移，连续量"),
    ("PPU", "Points Per Unit，1 米对应的屏幕点数，全项目唯一换算基准"),
    ("判定内核", "BiteEngine + FloatPhase + TuningSetup，纯逻辑、可单测、不依赖渲染"),
    ("回退开关", "rendererMode，可在 3D 与旧 SpriteKit 表示层之间切换"),
    ("降级", "能力不足时自动切到低配实现并写日志，不允许静默"),
    ("报点", "屏幕直接告诉玩家真口/假口，本项目明令禁止"),
    ("IBL", "Image-Based Lighting，基于环境贴图的光照反射；本项目用程序化天空图赋 scene.lightingEnvironment，PBR 据此自动出 Fresnel 反射"),
    ("深度渐变", "水面近岸浅、远水深的颜色与透明度渐变，烘进 diffuse / transparent 贴图，等效承担视深观感，不走片元改色"),
    ("会话级回落", "3D 技术异常时仅本次会话切到 2D，内存态不落盘；下次启动按持久选择重新评估，不写禁用偏好"),
    ("离屏快照", "不经过实时视图，由同一装配入口离屏渲染出的 1080×1920 帧图，用于矩阵验收与前后对照；CI 收进 render-snapshots artifact"),
]


def main() -> int:
    data = json.loads(PARAMS.read_text(encoding="utf-8"))
    params = data["params"]

    lines = []
    lines.append("# 术语与参数索引（DOC-GLOSSARY）")
    lines.append("")
    lines.append("> 修订记录：第 2 版 / 依据审查意见 D-051（初版参数散落在各文档，同一数值出现两种写法）/ 变更摘要：整篇改为由 `PARAMS.json` 生成的唯一口径表。")
    lines.append(">")
    lines.append("> 目的：给出全项目唯一的术语定义与参数索引，任何文档之间的数值冲突以本文为准。")
    lines.append("> 适用范围：全部设计/技术/测试文档与代码常量。")
    lines.append("> 生成方式：`python3 tools/gen_glossary.py`（禁止手改本文件）。")
    lines.append("> 校验：`python3 tools/check_docs.py`。")
    lines.append("")
    lines.append("---")
    lines.append("")
    lines.append("## 1. 术语表")
    lines.append("")
    lines.append("| 术语 | 定义 |")
    lines.append("|---|---|")
    for term, desc in TERMS:
        lines.append(f"| {term} | {desc} |")
    lines.append("")
    lines.append("## 2. 参数索引（唯一口径）")
    lines.append("")
    lines.append("| 参数 | 值 | 单位 | 允许区间 | 默认 | 来源条款 |")
    lines.append("|---|---|---|---|---|---|")
    for key in sorted(params):
        meta = params[key]
        rng = meta.get("range", [])
        rng_text = f"{rng[0]}–{rng[1]}" if len(rng) == 2 else "—"
        lines.append(
            f"| `{key}` | {meta['value']} [[{key}]] | {meta['unit']} | {rng_text} | {meta['default']} | {meta['source']} |"
        )
    lines.append("")
    lines.append("## 3. 口径冲突处理")
    lines.append("")
    lines.append("1. 文档之间数值不一致 → 以本表为准，当场改文档，并在审查记录登记 D 编号。")
    lines.append("2. 本表与代码不一致 → 以本表为准改代码；若代码先改，必须同步改 `PARAMS.json` 后重新生成本表。")
    lines.append("3. 新增参数 → 先加 `PARAMS.json` + 来源条款，再在文档正文引用，最后跑校验。")
    lines.append("")
    lines.append("## 4. 禁止项")
    lines.append("")
    lines.append("1. 禁止手改本文件（每次校验都会与生成结果比对）。")
    lines.append("2. 禁止在文档里出现没有 `[[参数id]]` 标注的关键数值（比例、时长、预算、阈值）。")
    lines.append("3. 禁止同一个物理量定义两个参数名。")
    lines.append("")
    lines.append("## 5. 验收方法")
    lines.append("")
    lines.append("| 条目 | 方法 | 判过 |")
    lines.append("|---|---|---|")
    lines.append("| 同源 | 重跑生成脚本后 `git diff` | 无差异 |")
    lines.append("| 完整 | `check_docs.py --list` 与本文行数一致 | 一致 |")
    lines.append("| 无孤儿 | `check_docs.py` | 0 error |")
    lines.append("")

    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"生成 {OUT.relative_to(ROOT)}：{len(params)} 个参数，{len(TERMS)} 条术语")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
