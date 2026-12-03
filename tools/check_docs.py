#!/usr/bin/env python3
"""文档一致性校验（CR-3D-001 交付物）。

四件事（缺一即非零退出）：
1. 数值与唯一参数源 docs/PARAMS.json 不一致即报错。文档写法：`600 [[ppu.base]]`
2. 文档出现「待定 / 待补充 / TBD / 视情况 / 此处略」等断点词即报错。
3. 交叉引用编号（[DOC-xxx §n] / [ADR-00n]）不存在即报错；
   并反向检查每个参数至少被一篇文档引用（防止参数表与正文两套口径）。
4. 代码 ↔ 参数同源：扫 FishingGame/**/*.swift 中带 `// PARAM:<id>` 行尾标记的常量，
   数值与 PARAMS.json 比对；漂移或标记了不存在的 id 即报错。只扫带标记的行。

用法：
    python3 tools/check_docs.py            # 校验 docs/ 与代码同源
    python3 tools/check_docs.py --list     # 只打印文档与参数索引
"""

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
PARAMS_PATH = DOCS / "PARAMS.json"

# 文档编号 → 相对路径（交叉引用白名单）
DOC_IDS = {
    "DOC-GD": "GAME-DESIGN.md",
    "DOC-ARCH": "ARCHITECTURE.md",
    "DOC-RENDER": "RENDER-SPEC.md",
    "DOC-WATER": "WATER-SYSTEM.md",
    "DOC-FISH": "FISH-SYSTEM.md",
    "DOC-SCALE": "SCALE-CAMERA.md",
    "DOC-PIPE": "CONTENT-PIPELINE.md",
    "DOC-PERF": "PERFORMANCE-BUDGET.md",
    "DOC-UI": "UI-UX-SPEC.md",
    "DOC-AUDIO": "AUDIO-DESIGN.md",
    "DOC-TEST": "TEST-PLAN.md",
    "DOC-RELEASE": "RELEASE-PROCESS.md",
    "DOC-ROADMAP": "ROADMAP-3D.md",
    "DOC-GLOSSARY": "GLOSSARY.md",
    "ADR-001": "ADR/ADR-001-3d-engine.md",
    "ADR-002": "ADR/ADR-002-water-rendering.md",
    "ADR-003": "ADR/ADR-003-asset-pipeline.md",
}

FORBIDDEN = ["待定", "待补充", "TBD", "视情况", "此处略", "稍后补充", "TODO"]

VALUE_TAG = re.compile(r"(-?\d+(?:\.\d+)?)\s*\[\[([a-zA-Z0-9_.]+)\]\]")
REF_TAG = re.compile(r"\[(DOC-[A-Z]+|ADR-\d{3})(?:\s*§[0-9.]+)?\]")

SWIFT_ROOT = ROOT / "FishingGame"
SWIFT_PARAM_ID = re.compile(r"//\s*PARAM:([a-zA-Z0-9_.]+)")
SWIFT_CONST = re.compile(
    r"static\s+let\s+\w+\s*(?::\s*[A-Za-z_][\w.]*\s*)?=\s*(-?\d+(?:\.\d+)?)"
)


def load_params():
    data = json.loads(PARAMS_PATH.read_text(encoding="utf-8"))
    return data["params"]


def close_enough(doc_value: float, param_value: float) -> bool:
    if param_value == 0:
        return abs(doc_value) < 1e-9
    if float(param_value).is_integer() and float(doc_value).is_integer():
        return int(doc_value) == int(param_value)
    return abs(doc_value - param_value) / abs(param_value) <= 0.005


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--list", action="store_true")
    args = parser.parse_args()

    if not PARAMS_PATH.exists():
        print("FAIL 缺少 docs/PARAMS.json")
        return 2
    params = load_params()

    if args.list:
        for key, meta in sorted(params.items()):
            print(f"{key:32s} {meta['value']} {meta['unit']}")
        return 0

    errors = []
    used = set()
    files = sorted(p for p in DOCS.rglob("*.md"))
    doc_files = [p for p in files if "REVIEW" not in p.parts]

    for path in doc_files:
        text = path.read_text(encoding="utf-8")
        rel = path.relative_to(ROOT).as_posix()

        for word in FORBIDDEN:
            if word in text:
                line = next((i + 1 for i, l in enumerate(text.splitlines()) if word in l), 0)
                errors.append(f"[断点词] {rel}:{line} 出现「{word}」")

        for match in VALUE_TAG.finditer(text):
            raw, key = match.group(1), match.group(2)
            if key not in params:
                errors.append(f"[未知参数] {rel} 引用了不存在的 [[{key}]]")
                continue
            used.add(key)
            if not close_enough(float(raw), params[key]["value"]):
                errors.append(
                    f"[数值不一致] {rel} 写 {raw} [[{key}]]，PARAMS 为 {params[key]['value']} {params[key]['unit']}"
                )

        for match in REF_TAG.finditer(text):
            ref = match.group(1)
            if ref not in DOC_IDS:
                errors.append(f"[悬空引用] {rel} 引用了未登记的 {ref}")
                continue
            if not (DOCS / DOC_IDS[ref]).exists():
                errors.append(f"[缺失文档] {rel} 引用 {ref}，但 docs/{DOC_IDS[ref]} 不存在")

    # 第四件事：代码 ↔ 参数同源（只扫带 // PARAM: 标记的 Swift 常量行）
    code_refs = 0
    swift_files = sorted(SWIFT_ROOT.rglob("*.swift")) if SWIFT_ROOT.exists() else []
    for path in swift_files:
        rel = path.relative_to(ROOT).as_posix()
        for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            id_match = SWIFT_PARAM_ID.search(line)
            if not id_match:
                continue
            param_id = id_match.group(1)
            const_match = SWIFT_CONST.search(line)
            if not const_match:
                errors.append(f"[代码漂移] {rel}:{lineno} PARAM:{param_id} 行内未解析到数值常量")
                continue
            code_value = const_match.group(1)
            code_refs += 1
            if param_id not in params:
                errors.append(
                    f"[代码漂移] {rel}:{lineno} PARAM:{param_id} 在 PARAMS.json 不存在"
                )
                continue
            if not close_enough(float(code_value), params[param_id]["value"]):
                errors.append(
                    f"[代码漂移] {rel}:{lineno} 写 {code_value}，"
                    f"PARAMS 为 {params[param_id]['value']} {params[param_id]['unit']}"
                )

    for key in params:
        if key not in used:
            errors.append(f"[未被引用] 参数 {key} 未出现在任何文档正文")

    print(f"文档数 {len(doc_files)}，参数数 {len(params)}，已引用 {len(used)}，代码同源标记 {code_refs}")
    if errors:
        print(f"\n共 {len(errors)} 处问题：")
        for err in errors:
            print(" -", err)
        return 1
    print("PASS 文档数值与 PARAMS 一致；无断点词；交叉引用全部有效；参数无孤儿；代码同源标记无漂移。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
