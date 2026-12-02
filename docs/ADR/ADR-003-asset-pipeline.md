# ADR-003 · 资产管线（含无 DCC 产出时的替代路线）

> 修订记录：第 2 版 / 依据审查意见 D-015（初版写「美术提供模型即可」，不可执行）/ 变更摘要：补 §5 灰盒替代路线与贴图槽位契约、补 §6 可替换点。
>
> 状态：已接受（CR-3D-001）｜决策人：TA + 美术主管 + 主程

## 1. 背景

现状：仓库**没有任何 3D 资产**。可用的只有 12 张写实 2D PNG（鲫/鲤/草/青 × 成体/幼体/出水，1024×512 与 900×713 级，已入 `Assets.xcassets`）。3D 版必须能先跑起来，再逐步替换成真模型。

## 2. 候选

| 方案 | 说明 |
|---|---|
| A. 等 DCC 产出再开发 | 阻塞，不可取 |
| B. 程序化灰盒 + 贴图槽位契约 + 后期替换 | 先跑通，后替换 |
| C. 直接买商用模型包 | 授权与风格风险 |

## 3. 判据

- 不阻塞：今天就能出可编译可运行的 3D 画面。
- 可替换：替换资产不改代码，只换文件 + 改 manifest。
- 可验证：每件资产的单位、轴向、朝向、材质槽位可被脚本检查。

## 4. 决策

**B。** 定义「资产契约」+「manifest 清单」，代码只认 manifest。

### 4.1 资产契约

| 项 | 规定 |
|---|---|
| 单位 | 米（1 unit = 1m），禁止厘米/英寸 |
| 轴向 | Y-up、右手系、-Z 朝前；模型正面朝 +Z |
| 原点 | 鱼：体中心；浮漂：漂脚底端；竿：手柄端 |
| 朝向 | 鱼头朝 +Z（导入后由代码统一转向，不靠美术调） |
| 材质槽位 | `body` / `fin` / `eye` / `scale_normal`，缺一即报错 |
| 贴图 | 基色 sRGB 8bit；法线/粗糙度/金属度线性；尺寸 2048 [[fish.texture.size]] px（LOD0） |
| LOD | LOD0 全量 / LOD1 50% 面 / LOD2 25% 面，切换距离 3m / 8m |
| 命名 | `fish_<species>_<lod>.usdz`、`float_<variant>.usdz`、`water_tile_caustic_512.png` |

### 4.2 manifest

`assets/manifest.json`（本轮随灰盒一起落地）：

```json
{
  "fish_crucian": { "file": "fish_crucian_lod0.usdz", "lengthM": 0.20, "tris": 12000, "bones": 18,
                    "slots": ["body","fin","eye"], "fallback": "billboard:fish_crucian_adult" }
}
```

代码只读 manifest：文件缺失 → 用 `fallback`（2D 贴图 billboard），不崩、不黑模型。

## 5. 无 DCC 产出时的替代路线（可执行）

阶段一（本周可完成）：

1. **灰盒几何**：SceneKit 程序化生成——鱼 = 拉长的 `SCNSphere` + 缩放，浮漂 = 圆柱 + 圆锥，水面 = 平面网格。
2. **贴图占位**：把现有 12 张写实 PNG 作为 billboard（始终朝向相机）贴在灰盒上，保证「看得到真鱼的样子」。
3. **manifest 指向 fallback**：`"model": null, "fallback": "billboard:..."`。
4. **替换点唯一**：`FishNode3D.load(key:)` 内部先查 USDZ，再查 billboard，最后查灰盒；三层顺序固定。

阶段二（有模型后）：只填 `assets/` 与 manifest 的 `file`，代码零改动。

## 6. 后果

正面：立刻不阻塞；替换成本 = 拷文件。
负面：灰盒阶段的画面达不到「生产级」，必须在 [DOC-ROADMAP](../ROADMAP-3D.md) 阶段三前完成替换，否则不能宣称 3D 生产级。

## 7. 禁止项

1. 禁止用几何体/emoji/纯色剪影冒充「真实鱼模型」（可作为灰盒，但必须在 manifest 标 `placeholder: true`，且 UI 不得宣称写实）。
2. 禁止把 2D PNG 直接当 3D 模型缩放硬贴（必须 billboard 且标注）。
3. 禁止在代码里硬编码资产路径（只读 manifest）。

## 8. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| manifest 完整 | `python3 tools/check_assets.py`（校验槽位/单位/命名） | 全绿 |
| 替换不改码 | 把 `fish_crucian_lod0.usdz` 放进 assets/ | 重启后模型替换且无代码改动 |
| 缺失不崩 | 删掉 manifest 里某个文件 | 自动回落 billboard，日志 warning |
