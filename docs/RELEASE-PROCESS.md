# 发布流程（DOC-RELEASE）

> 修订记录：第 2 版 / 依据审查意见 D-045（初版未写失败日志留存与版本回退）/ 变更摘要：补 §4 等待与查证节奏、§5 失败处置、§6 回退。
>
> 目的：定义唯一发布链路：VERSION → 构建注入 → Actions → IPA → Release。
> 上游：[DOC-TEST](../TEST-PLAN.md)、[DOC-ARCH §7](../ARCHITECTURE.md)（回退开关）。

---

## 1. 版本单一来源

- 唯一来源：仓库根 `VERSION`（内容形如 `1.4.0`，不带换行以外的多余字符）。
- `project.yml` 不得写死版本：`MARKETING_VERSION: "${MARKETING_VERSION}"`。
- CI 读取 `VERSION` → 注入 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` → 构建 →
  `PlistBuddy` 校验 `CFBundleShortVersionString == VERSION`，不等即失败。
- App 内显示读 `Info.plist`（`AppVersion.display`），不允许代码里另写版本字符串。

## 2. 构建链

| 步 | 动作 | 失败即停 |
|---|---|---|
| 1 | checkout + 读 VERSION（校验 semver） | 是 |
| 2 | 闸门：源码出现 `fillTexture` | 是（真机闪退回归防护） |
| 3 | XcodeGen 生成工程 | 是 |
| 4 | xcodebuild（`CODE_SIGNING_ALLOWED=NO`） | 是 |
| 5 | 校验注入版本 | 是 |
| 6 | 单测（无模拟器则告警跳过） | 是（有模拟器时） |
| 7 | 打包 `Payload/App-unsigned.ipa` | 是 |
| 8 | 打 `v*` tag 并发布 Release（含字节数） | 是 |

## 3. 产物

| 项 | 规定 |
|---|---|
| 文件名 | `App-unsigned.ipa` |
| 归档 | Release 附件 |
| 字节数 | Release notes 里必须写实际字节数 |
| 安装 | 未签名，需自签/侧载，iOS 16+，iPhone 竖屏 |

## 4. 等待与查证节奏

- 推送后**必须等 1 分钟**（60 [[ci.waitBeforeCheck]] s）再查流水线，禁止立即宣告成功。
- 查证命令：`gh run list --limit 3` 与 `gh run watch <id>`。
- 判绿条件：结论 `success` 且 Release 存在 `App-unsigned.ipa`。

## 5. 失败处置

1. `gh run view <id> --log-failed` 或下载 artifacts（`xcodebuild.log` / `test.log`）。
2. 定位到具体文件行号后再改，禁止猜测式重试。
3. 同一失败连续两次未定位 → 按方案问题升级（总纲纪律）。
4. 修完重新走 §2 全链。

## 6. 回退

| 场景 | 做法 |
|---|---|
| 新版本真机崩溃 | Release 标记 `pre-release` + 发上一个 tag 的 IPA 链接 |
| 渲染问题 | 远程/本地开关 `rendererMode=spritekit`（不需发版） |
| 存档格式变更 | 保留旧 key，新 key 版本号 `v2`，双向兼容读取 |

## 7. 禁止项

1. 禁止手改 `project.yml` 里的版本号。
2. 禁止跳过 CI 直接发 Release。
3. 禁止在未确认 `success` 时报告「已发布」。
4. 禁止删除历史 tag。

## 8. 验收方法

| 条目 | 方法 | 判过 |
|---|---|---|
| 版本一致 | 安装包内 Info.plist 版本 vs `VERSION` | 完全相等 |
| 产物存在 | Release 资产列表 | 有 `App-unsigned.ipa` |
| 字节数 | `stat -f%z` | 与 Release notes 一致 |
| 闸门有效 | 人为加一行 fillTexture 提交 | CI 立即失败 |
