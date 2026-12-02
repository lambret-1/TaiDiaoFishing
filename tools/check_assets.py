#!/usr/bin/env python3
"""资产清单校验（ADR-003 / DOC-PIPE 的可执行判据）。

检查：
1. manifest.json 结构与命名（`^(fish|float|rod)_[a-z0-9_]+$`）。
2. 鱼资产必须有 body/fin/eye 槽位、lengthM 与 PARAMS 一致、tris 在 DOC-FISH 预算内。
3. 声明了 file 的资产必须真实存在于 assets/ 目录；声明了 fallback 的必须能在
   Assets.xcassets 找到对应 imageset。
4. placeholder=true 时不允许声明 file（防止「假装有模型」）。

用法：python3 tools/check_assets.py
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "assets" / "manifest.json"
PARAMS = ROOT / "docs" / "PARAMS.json"
XCASSETS = ROOT / "FishingGame" / "Assets.xcassets"

NAME_RE = re.compile(r"^(fish|float|rod|water)_[a-z0-9_]+$")
TRI_BUDGET = {"crucian": 12000, "carp": 20000, "grass": 26000, "black": 30000}


def main() -> int:
    errors = []
    if not MANIFEST.exists():
        print("FAIL 缺少 assets/manifest.json")
        return 2
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    params = json.loads(PARAMS.read_text(encoding="utf-8"))["params"]
    assets = data.get("assets", {})

    for key, item in assets.items():
        if not NAME_RE.match(key):
            errors.append(f"[命名] {key} 不符合命名规则")

        kind = item.get("kind")
        slots = item.get("slots", [])
        if kind == "fish":
            for need in ("body", "fin", "eye"):
                if need not in slots:
                    errors.append(f"[槽位] {key} 缺 {need}")
            species = item.get("species")
            if species:
                stage = "juvenile" if "juv" in key else "adult"
                param_key = f"scale.fish.{species}.{stage}"
                if param_key in params:
                    low, high = params[param_key]["range"]
                    length = item.get("lengthM", 0)
                    if not (low - 1e-6 <= length <= high + 1e-6):
                        errors.append(f"[尺寸] {key} lengthM={length} 超出 {param_key} 区间")
                budget = TRI_BUDGET.get(species, 0)
                if budget and item.get("tris", 0) > budget:
                    errors.append(f"[面数] {key} tris={item.get('tris')} 超过预算 {budget}")

        file_name = item.get("file")
        if file_name:
            if item.get("placeholder"):
                errors.append(f"[占位] {key} 标了 placeholder 却又声明 file")
            elif not (ROOT / "assets" / file_name).exists():
                errors.append(f"[缺失] {key} 声明的 {file_name} 不存在")
        elif not item.get("placeholder"):
            errors.append(f"[占位] {key} 既无 file 又未标 placeholder")

        fallback = item.get("fallback")
        if fallback and XCASSETS.exists():
            if not (XCASSETS / f"{fallback}.imageset").exists():
                errors.append(f"[回退] {key} 的 fallback {fallback} 在 Assets.xcassets 里不存在")

    print(f"资产 {len(assets)} 项，检查完成")
    if errors:
        print(f"共 {len(errors)} 处问题：")
        for e in errors:
            print(" -", e)
        return 1
    print("PASS 命名/槽位/尺寸/面数/占位声明/回退资源全部合规。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
