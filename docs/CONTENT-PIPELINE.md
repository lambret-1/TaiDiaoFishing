# 内容管线（DOC-PIPE）

> 修订记录：第 3 版 / 依据议题七 R3 鱼与动画 / 变更摘要：补 §9「USDZ 替换规范（R3 后）」——命名、mesh 槽位映射、体长与面数校验、manifest 回写规则。
>
> 目的：让任何一个人（含 AI）都能把一份 DCC 文件变成仓库里可用的资产，且可被脚本校验。
> 上游：[ADR-003](ADR/ADR-003-asset-pipeline.md)（决策）、[DOC-FISH](../FISH-SYSTEM.md)（鱼规格）、[DOC-PERF](../PERFORMANCE-BUDGET.md)（面数）。

---

## 1. 管线总览

```
DCC(Blender) ──export──▶ assets_src/ ──convert──▶ assets/*.usdz ──manifest──▶ App
                                    └──▶ assets/textures/*.png（sRGB/线性分开）
```

## 2. 命名与目录

```
assets/
  manifest.json
  fish_crucian_lod0.usdz  fish_crucian_lod1.usdz  fish_crucian_lod2.usdz
  float_jujube.usdz
  rod_45.usdz
  textures/
    fish_crucian_basecolor.png     (sRGB)
    fish_crucian_normal.png        (linear)
    fish_crucian_orm.png           (linear: AO/Roughness/Metalness)
    water_tile_caustic_512.png
```

规则：全小写、下划线分词、LOD 后缀必须 `lod0/lod1/lod2`、贴图后缀区分色彩空间。

## 3. 导出（可执行命令）

```bash
# Blender 3.x，单位=米，Y-up，应用变换，导出 USDZ
blender -b model.blend \
  --python-expr "import bpy; bpy.ops.wm.usd_export(filepath='assets/fish_crucian_lod0.usdz', export_materials=True, export_yup=True)" \
  --python-expr "bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)"

# 贴图批处理：基色 sRGB、其余线性，统一 2048
python3 tools/prep_textures.py assets_src/textures --out assets/textures --size 2048
```

## 4. 校验规则（脚本硬门槛）

`tools/check_assets.py` 检查：

| 检查 | 判过 |
|---|---|
| 单位 | 包围盒最大边与 manifest `lengthM` 误差 ≤ 10% |
| 轴向 | 无 -90° X 旋转残留（矩阵检查） |
| 朝向 | 鱼头在 +Z 半轴 |
| 面数 | ≤ [DOC-FISH §3](../FISH-SYSTEM.md) 表 |
| 材质槽位 | `body/fin/eye` 齐全（鱼），`body` 齐全（漂/竿） |
| 贴图尺寸 | 2048 [[fish.texture.size]] px，2 的幂 |
| 贴图色彩空间 | 基色 sRGB，其余 linear |
| LOD | lod0 ≥ lod1 ≥ lod2，面数递减 ≥ 40% |
| 命名 | 正则 `^(fish|float|rod)_[a-z0-9_]+\.usdz$` |

任一项失败 → 资产不入库，CI 打回。

## 5. 贴图规范

| 类型 | 尺寸 | 色彩空间 | 压缩 |
|---|---|---|---|
| 基色 | 2048 | sRGB | ASTC 4×4（iOS） |
| 法线 | 2048 | Linear | ASTC 4×4 |
| ORM 打包 | 2048 | Linear | ASTC 4×4 |
| 焦散平铺 | 512 | Linear | ASTC 6×6 |

禁止：4096 贴图进包（除展示用高模，且需单独申请预算）。

## 6. 合批与 LOD

- 同材质静态物（岸线、石块）合并为 1 个 mesh，draw call ≤ 3。
- LOD 切换距离：3m / 8m（相机到物体）。
- 同一时刻只允许 1 条高模鱼 + ≤3 条中模鱼（背景鱼用 LOD2）。

## 7. 禁止项

1. 禁止直接提交 `.blend` 到 `assets/`（只进 `assets_src/`）。
2. 禁止无 manifest 的资产（代码不认路径，只认 manifest）。
3. 禁止贴图内烘焙光照（法线贴图不许带阴影）。

## 8. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 脚本校验 | `python3 tools/check_assets.py` | 0 error |
| 替换即生效 | 换 lod0 文件重启 | 模型更新，无代码改动 |
| 包体 | `App-unsigned.ipa` 体积对比 | 增量 ≤ 15MB |

## 9. USDZ 替换规范（R3 后）

程序化放样网格过渡完成后，DCC 高模按本节规则替换，场景装配代码零改动。

| 项 | 规则 |
|---|---|
| 命名 | `fish_<species>_lod<0\|1\|2>.usdz`，species ∈ crucian / carp / grass / black |
| 槽位 → mesh 名 | 槽位 `body` ↔ mesh `body`；槽位 `fin` ↔ mesh `fin_l` / `fin_r` / `fin_dorsal` / `fin_caudal`；槽位 `eye` ↔ body 贴图眼位 |
| 体长校验 | 导入时校验包围盒体长与原体长误差 ≤ 10%；成体基准取 [[scale.fish.crucian.adult]]（鲫）、[[scale.fish.carp.adult]]（鲤）、[[scale.fish.grass.adult]]（草）、[[scale.fish.black.adult]]（青） |
| 面数校验 | tris ≤ [DOC-FISH §3](../FISH-SYSTEM.md) 表预算；LOD0 程序化过渡预算 ≤ 3000 [[fish3d.mesh.trisBudget]] |
| manifest 回写 | 替换后在 `assets/manifest.json` 把对应条目 `placeholder` 置 `false` 并填 `file`；未替换条目保持 `placeholder: true` 且 `file: null` |
| billboard 保留范围 | 仅 LOD2 允许继续使用贴图 billboard；LOD0 / LOD1 替换为 USDZ 后不得回退 billboard |
