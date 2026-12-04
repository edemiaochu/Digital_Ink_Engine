# Digital Ink Engine 开发计划（iPad / Apple Pencil）

- 状态：`approved`
- 日期：2026-12-04
- 负责人：Claude Code（AI 实现与自动化验收）+ 用户（真机手写验收、签名确认）
- 基线：`main` @ `575e08a`；工作区：存在未跟踪文件 `Digital_Ink_Engine_开发技术路线.md`（本计划输入）
- 计划路径：`docs/plans/2026-12-04-digital-ink-engine.md`
- 交付策略：`push-merge`（每阶段通过门禁后提交并推送到 `main`，不使用强制推送）
- 需求来源：`Digital_Ink_Engine_开发技术路线.md` v1.0

---

## 1. 背景与问题

仓库当前只有需求文档和空 README，没有可运行工程。目标是把文档中的输入、轨迹、笔刷、几何、渲染、编辑、持久化链路变成一个可在 iPad 上真实书写、可测量、可回放的 Demo 引擎。

不做的后果：只有设计没有基线，后续任何“更快、更顺滑”的判断都只能靠主观感觉；输入采集、坐标系、缓存粒度、文档容器这些底层决策一旦做错，后期返工成本很高。

因此本计划先建立**可运行闭环 + 可重复测量**，再按 P0–P5 逐步增加复杂度。PencilKit 只作为同设备对照组，不作为最终引擎。

## 2. 目标与成功指标

- 目标 1：在真实 iPad + Apple Pencil 上连续书写，输入到显示链路稳定，不崩溃、不丢笔。
- 目标 2：快速书写时轨迹稳定，预测段能即时显示并在真实采样到达后被正确替换。
- 目标 3：至少 5 种笔刷（圆珠笔、钢笔、铅笔、荧光笔、毛笔）在宽度、透明度、压力/速度/倾斜响应与纹理上肉眼可区分，且全部效果由 Metal 主路径提供。
- 目标 4：Metal 增量渲染与分块缓存支撑大量历史笔迹下的连续书写，静态内容不逐帧重绘。
- 目标 5：具备撤销/重做、笔迹级与分段橡皮擦、套索选择与变换能力。
- 目标 6：文档可保存、加载、崩溃恢复，并支持多页与缩略图。

成功指标（均可观察，指标定义见 S12-1）：

- 自动化：`Scripts/check.sh` 在模拟器上构建成功，`InkCoreTests`、`DigitalInkRendererTests`、`DigitalInkUITests` 全部通过。
- 真机稳定性：连续书写 10 分钟无崩溃；连续书写期间采样间隔超过 50 ms 的次数为 0（HUD 计数）。
- 性能按当前刷新率分别验收：
  - 120Hz：CPU+GPU 工作耗时 p95 ≤ 8.3 ms；presentation 间隔 p95 ≤ 9.0 ms；丢帧定义为间隔超过 12.5 ms（1.5 倍目标）。
  - 60Hz 回退：CPU+GPU 工作耗时 p95 ≤ 8.3 ms；presentation 间隔 p95 ≤ 18.0 ms；丢帧定义为间隔超过 25.0 ms（1.5 倍目标）。
  - 两种模式都必须满足“10 秒压力回放中无连续 3 个丢帧”。
- 延迟近似：`UITouch.timestamp` 到 `MTLDrawable.presentedTime` 的 p95 ≤ 20 ms（目标，不含显示面板扫描与合成队列）。
- 回放：同一录制轨迹回放 3 次，几何最大偏差 ≤ 0.5 pt。
- 静态规模：10k 笔迹缓存预热后，活动书写工作耗时 p95 ≤ 8.3 ms（当前刷新率对应模式）。
- 数据：
  - 已完成的笔迹在强制退出后可恢复：每条笔迹在 `touchesEnded` 时写入 journal 并 fsync；恢复时重放 journal。
  - 进行中的笔画不承诺强退保留（最多丢失当前未完成笔画）。
  - 自动保存从最后一次编辑到 manifest 提交的 p95 ≤ 250 ms；journal 追加 p95 ≤ 10 ms。
  - 损坏文件回退最近 3 份历史 manifest 之一且不崩溃。
- 多页：100 页文档首屏 ≤ 1.5 s、页面切换 ≤ 300 ms、峰值内存 ≤ 600 MB 为目标；tile 纹理缓存预算 256 MB。
- 对照：同一设备、同一组手写任务下完成 PencilKit 与自研引擎的帧时间、CPU/GPU、内存对比报告；PencilKit 不参与逐点同轨迹与管线延迟对比。

## 3. 非目标

- 不做完整笔记应用：页面模板、文本输入、PDF 批注/导出、iCloud 同步、协作、App Store 上架均不在本期。
- 不做像素级纹理橡皮擦（本期做到笔迹级 + 分段笔迹级；像素擦除列入 deferred）。
- 不做用户可编程的完整笔刷编辑器；本期自定义笔刷 = 可调参数化预设（宽度、颜色、压力曲线等）。
- 不做多笔迹组合（group）；本期支持选择、变换、复制/粘贴与重复，组合列入 deferred。
- 不追求跨平台；仅 iPadOS + Apple Pencil。
- 不保证 InkCore 的公开 API/ABI 稳定；本期是引擎与 Demo，不是对外 SDK。
- 不实现 Pencil hover、挤压手势、触觉反馈等 iPadOS 27 新特性。
- 不在本期实现 Kalman Filter、Neural 笔刷、湿墨水扩散等实验特性。

## 4. 现状与事实基线

| 项目 | 现状 | 证据 |
|---|---|---|
| 代码 | 仅有 README（1 行）与技术路线文档，无 Xcode 工程、无 Swift Package、无测试 | `find .` 输出；`git status` |
| 基线提交 | `main` @ `575e08a`（Initial commit） | `git log --oneline` |
| 工作区 | 技术路线文档与 `docs/plans/` 未跟踪 | `git status --short` |
| Xcode | 27.2（Build 27B52），Swift 6.4.2，iOS 27.2 SDK | `xcodebuild -version`、`xcodebuild -showsdks` |
| 模拟器 | 仅安装 iOS 17.0 runtime；存在 iPad Pro 11 英寸（第 4 代）模拟器；XCTest/XCTRunner 最低版本为 17.0 | `xcrun simctl list runtimes/devices` |
| 真机 | iPad Pro 11 英寸（第 2 代，iPad8,9），iPadOS 27.2.1，已配对、开发者模式已开启；验收时需解锁并保持连接 | `xcrun devicectl list/info` |
| Apple Pencil | 用户确认有可用 Apple Pencil | 本次规划问答 |
| 签名 | 存在有效开发证书，Team ID `87875G69UN`；当前无本 App 的 provisioning profile；现有个人团队 profile 到期日为 2026-12-09/10 | `security find-identity`、profile 检查 |
| 工程生成工具 | 未安装 XcodeGen；Homebrew 可安装最新版；计划通过 2.49.0 release 二进制固定版本 | `which xcodegen`、`brew info xcodegen` |
| 远端 | `git push --dry-run origin main` 成功；`gh` 未登录 | 实机命令 |
| 指标导出 | `devicectl` 支持 `device copy from --domain-type appDataContainer`；模拟器可用 `simctl get_app_container` | 实机命令 |

## 5. 约束与假设

- 平台：仅 iPad（`TARGETED_DEVICE_FAMILY=2`），部署目标 iOS 17.0（与已安装模拟器 runtime 一致；真机 iPadOS 27.2.1 向下兼容）。
- 语言模式：App 与 Package 都固定 Swift 5 语言模式（`Package.swift` 使用 tools 5.9 且 `swiftLanguageVersions: [.v5]`），降低 UIKit/Metal 与 Swift 6 严格并发之间的摩擦。
- 工程形态：XcodeGen 2.49.0 生成 `DigitalInkEngine.xcodeproj`，App target + 本地 Swift Package `Packages/InkCore`；生成的工程不入库，`project.yml` 入库。版本固定方式：下载 2.49.0 release 二进制到本机 `tools/xcodegen/`（不入库），`check.sh` 校验精确版本；Homebrew 仅作兜底并 pin 实际版本。
- 测试形态：
  - `InkCoreTests`：XcodeGen 的 `bundle.unit-test` target，编译 `Packages/InkCore/Tests/InkCoreTests` 与 Fixtures；`Package.swift` 只声明 library target，不使用 `swift test`。
  - `DigitalInkRendererTests`：App-hosted `bundle.unit-test`，`hostApplication: DigitalInkEngine`，并显式依赖 `target: DigitalInkEngine`；可 `@testable import DigitalInkEngine`，使用 host app 的默认 `MTLLibrary` 做离屏渲染与像素断言。
  - `DigitalInkUITests`：`bundle.ui-testing`，显式 `TEST_TARGET_NAME: DigitalInkEngine`。
- 渲染入口：P0/P1 用 Core Graphics 做可验证原型；P3 起 Metal 为主路径，Core Graphics 只保留为调试/对照渲染。Metal 主路径必须独立覆盖 5 种笔刷表现。
- Metal shader 放在 App target（默认 `MTLLibrary` 最可靠），`InkRenderer` 接受注入的 `MTLLibrary`；这与技术文档建议目录略有差异，理由是可测试性与打包可靠性。
- 坐标：所有持久化笔迹使用页面坐标，1 页面点 = 100% 缩放下的 1 逻辑点；屏幕坐标、纹理像素只在边界层出现。
- 画布视口：支持双指缩放与平移，缩放范围 0.25x–8x，平移限制在页面边界外扩一屏内；视口变换只影响渲染与输入映射，不写入文档。
- 变换语义：选中笔迹只支持等比缩放；变换在手势期间为临时矩阵，提交时把位移/旋转/等比缩放烘焙进点坐标与笔宽，文档不保存矩阵。这样擦除、命中测试、几何与持久化共用同一页面坐标。
- 文档容器：`.inkdoc` 为目录包，包含 `manifest.json`（schemaVersion、journalSequence、页面顺序、元数据、页面文件版本引用、废纸篓条目）与 `pages/<pageID>-<version>.json`。**manifest 是唯一提交点**：
  1. 先把变更页写成新版本文件并 fsync。
  2. 再把引用新页面版本的新 manifest 写入临时文件，decode/checksum 验证后 fsync，最后原子 rename 覆盖 `manifest.json`。
  3. 提交成功后才回收不再被任何保留 manifest、活动页或废纸篓引用的旧页面版本。
  备份 = 保留最近 3 份历史 manifest 及它们引用的页面版本（按需保留，不复制整包）。崩溃只会留下旧 manifest 或新 manifest，二者都自洽。
- 页面删除：页面文件不搬走；manifest 把页面移入 `trash[]` 并保留 `pageID/version/deletedAt`；历史 manifest 仍能引用同一版本。物理回收只在该版本不再被活动页、废纸篓和 3 份历史 manifest 引用时发生。文档删除是整包移动到 App 废纸篓，保持内部一致。
- 自动保存与 journal：
  - 每条笔迹在 `touchesEnded` 时追加一条 journal 记录到 `journal.log` 并 fsync；journal 记录带递增序号与页面 ID。
  - 自动保存 100 ms 防抖，只写脏页面；manifest 提交目标 p95 ≤ 150 ms，从最后编辑到提交的总 p95 ≤ 250 ms。
  - 保存使用单串行队列 + 代数号（generation）；只允许最高代数提交，旧代数结果丢弃；App 进入后台时用 `beginBackgroundTask` 完成当前提交。
  - 启动时若 journal 序号高于 manifest 的 `journalSequence`，先重放 journal 再提交新 manifest。提交成功后只截断序号 ≤ `manifest.journalSequence` 的记录；更高序号保留，避免部分页面提交时误删其他页面的已完成笔迹。
  - 强退保证：已完成并写入 journal 的笔迹可恢复；正在书写的笔画不承诺保留。
- 输入策略：Apple Pencil 用于书写；手指默认用于导航/工具操作，不产生墨迹。若后续需要手指书写，作为工具设置项另开。
- 验收环境：AI 无法物理操作 Apple Pencil。所有需要手写的验收由用户按 `docs/qa/device-checklist.md` 执行；AI 负责构建、安装、启动、日志导出与自动化部分。
- 延迟测量：使用 `UITouch.timestamp` 到 `MTLDrawable.presentedTime` 的差值作为管线延迟近似值，并明确它不包含显示面板扫描时间；不宣称等于端到端延迟。
- 签名：个人团队 profile 有效期约 7 天；阶段开始时用 `-allowProvisioningUpdates -allowProvisioningDeviceRegistration` 重新签名，到期前重新安装。
- 估算口径：会话按 AI 连续 6–8 小时计；S = 2 小时内，M = 4–6 小时（不超过 1 个会话）；单阶段最多 3 个 M 任务，目标 1–3 个会话（S 任务可与 M 任务合并完成）。本期不设 L 任务。技术文档中的周数为参考，不作为承诺。
- 关键假设：XcodeGen 2.49.0 release 可下载；自动签名可用且 Xcode 账号已登录；真机在开发期间保持解锁、连接与配对。

## 6. 方案概览

采用技术文档的分层架构：Input → Signal → Brush → Geometry → Renderer → Document → Interaction。关键实现选择：

1. **先闭环后优化**：P0 用 Core Graphics 画出笔迹并打通录制/回放/性能 HUD；P3 再切换 Metal，避免渲染问题掩盖输入问题。
2. **三层数据分离**：原始采样 `InkInputPoint`、笔迹语义 `InkStroke`、可重建的 `StrokeMesh` 分开存储；持久化只保存语义层。
3. **预测层隔离**：Committed path 与 Predicted path 分别持有几何与缓冲区；预测点永不写入文档。
4. **增量几何 + 分块静态缓存**：完成笔迹按页面坐标分块（256 pt tile）渲染进离屏纹理；活动笔迹使用可增长 buffer，只上传变化区间；追加/擦除/变换只失效与笔迹包围盒相交的 tile。tile 按缩放级别选择 LOD（1x/2x/4x/8x 像素每页面点），纹理预算 256 MB，超出时降 LOD 并淘汰离屏 tile。
5. **GPU 笔刷表现**：Metal 主路径按笔刷模式选择 fragment 行为（纯色、颗粒/纹理、荧光笔 Alpha），顶点属性携带宽度/压力/倾斜/方位角；CG 原型只用于开发期对照，不提供最终笔刷效果。
6. **可重复测量**：固定轨迹 JSON（Trajectory v1）+ os_signpost + HUD 指标导出 + 截图基线，保证不同构建可比较。
7. **测试优先落在纯计算层**：滤波器、曲线、笔刷映射、几何、空间索引、文档编解码均有单元测试；GPU 笔刷与 tile 缓存由 App-hosted `DigitalInkRendererTests` 覆盖；手写体验只能真机验收的部分明确标注。

放弃的方案：

- 纯 PencilKit：无法控制笔刷、几何、数据格式和编辑行为，仅保留为对照组。
- 手写维护 `project.pbxproj`：冲突多、不可复现；改为 XcodeGen。
- 一开始就上 Metal：调试成本高，P0 用 Core Graphics 更快暴露输入与坐标问题。
- 单张整页缓存：擦除/撤销会触发整页重绘；改为分块缓存与脏区失效。
- 文档单文件 JSON：100 页时无法懒加载；改为 manifest + 每页版本文件。
- 一开始就做分段橡皮擦/复杂编辑：先保证书写链路和撤销栈，再增加编辑复杂度。

工程目录：

```text
Digital_Ink_Engine/
├── project.yml
├── Scripts/
│   ├── check.sh
│   ├── build.sh
│   ├── test.sh
│   ├── run-device.sh
│   └── export-metrics.sh
├── DigitalInkEngine/                 # App target
│   ├── App/                          # AppDelegate / SceneDelegate / Demo 入口
│   ├── Canvas/                       # CanvasViewController、工具 UI
│   ├── Benchmarks/                   # PencilKit 对照页、Perf、LargeDocument
│   ├── Debug/                        # HUD、参数面板、录制/回放入口
│   └── Renderer/Shaders/InkShaders.metal
├── DigitalInkRendererTests/          # App-hosted GPU 测试
├── DigitalInkUITests/
├── Packages/InkCore/
│   ├── Package.swift                 # 仅 library target，Swift 5 模式
│   ├── Sources/InkCore/
│   │   ├── Input/ Signal/ Brush/ Geometry/ Renderer/ Document/ Interaction/ Debug/
│   └── Tests/InkCoreTests/
│       ├── Fixtures/
│       └── ...
├── tools/xcodegen/                   # 本地固定版本，git 忽略
├── docs/plans/
├── docs/benchmarks/
├── docs/qa/
└── artifacts/                        # 本地产物与导出，git 忽略
```

## 7. 阶段与任务

> 阶段对应技术文档 P0–P5：阶段 1A/1B = P0，2A/2B = P1，3 = P2，4–12 = P3，13–17 = P4，18–23 = P5。每个阶段以 M/S 任务组合，目标 1–3 个 AI 会话，不设 L 任务；每个任务都必须有可判定的验收。

### 阶段 0 · 工程脚手架与验收基线

- 状态：`pending`
- 目标：一条命令完成工程生成、模拟器构建、三类测试；一条命令把 Demo 安装并启动到真机；设备验收清单与指标导出链路就绪。
- 范围：XcodeGen 工程、InkCore Package、单元/GPU/UI 测试目标、脚本、签名与真机预检、性能基线与设备清单模板。
- 依赖：无
- 交付物：`project.yml`、`Packages/InkCore` 骨架、`Scripts/*.sh`、可启动的空白画布 App、`docs/benchmarks/baseline.md`、`docs/qa/device-checklist.md`
- 执行方：AI 实现；用户解锁并连接 iPad、完成首次签名授权

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S0-1 | P0 | 初始化目录、`.gitignore`（忽略 `build/`、`*.xcodeproj`、DerivedData、`artifacts/`、`tools/`、用户态文件）；把技术路线文档与本计划纳入版本控制；更新 README 构建说明 | 忽略规则生效；技术文档与计划已被 `git add`；README 含构建、测试、真机运行命令 | `git check-ignore build/x` 输出命中；`git status --short` 无遗漏输入文档 | S | — |
| S0-2 | P0 | 固定 XcodeGen 2.49.0：下载 `https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip`，校验 SHA-256 `ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53`，放入 `tools/xcodegen/`；编写 `project.yml`、`Package.swift`、App target、`InkCoreTests`（含 `SmokeTests.swift` 与 Fixtures）、`DigitalInkRendererTests`（显式依赖 App target，含内联 MSL 渲染纯色三角形的 `RendererSmokeTests.swift`，`MTLCompileOptions.languageVersion = .version2_4`）、`DigitalInkUITests` 与共享 scheme | 固定 SHA-256 校验通过；`xcodegen --version` 精确为 2.49.0；`xcodegen generate` 退出码 0；模拟器构建成功；三类测试 target 在 scheme 中可见；`SmokeTests` 与 `RendererSmokeTests` 可运行 | `shasum -a 256 tools/xcodegen/xcodegen.zip` 与固定值比对；`xcodegen --version`；`xcodegen generate`；`xcodebuild -project DigitalInkEngine.xcodeproj -scheme DigitalInkEngine -destination 'platform=iOS Simulator,name=iPad Pro (11-inch) (4th generation),OS=17.0' -derivedDataPath build build`；`./Scripts/test.sh -only-testing:DigitalInkRendererTests/RendererSmokeTests` | M | S0-1 |
| S0-3 | P0 | 真机预检与签名：确认 iPad 解锁、连接、开发者模式；使用 `-allowProvisioningUpdates -allowProvisioningDeviceRegistration` 自动生成 profile；`run-device.sh` 在恰好一台已连接 iPad 时自动发现设备，否则要求 `INK_DEVICE_ID` 并给出提示 | 真机构建、安装、启动成功，用户看到空白画布；自动发现与显式 UDID 两种方式都有文档 | 用户解锁 iPad；`xcrun devicectl list devices` 显示 connected；`./Scripts/run-device.sh` 返回启动 PID | M | S0-2 |
| S0-4 | P0 | 编写 `build.sh`、`test.sh`（支持 `--device` 切换真机 destination、转发额外参数）、`check.sh`、`export-metrics.sh`（支持 `--simulator` 与 `--device`）；导出脚本在模拟器上做一次真实 Documents 导出 smoke test | 脚本可执行；`check.sh` 全部通过；`test.sh -only-testing:InkCoreTests/SmokeTests` 命中；模拟器导出 smoke test 取到测试文件 | `./Scripts/check.sh`；`./Scripts/test.sh -only-testing:InkCoreTests/SmokeTests`；`./Scripts/export-metrics.sh --simulator --smoke` | M | S0-2 |
| S0-5 | P1 | 记录验收基线：设备型号、系统版本、刷新率、Xcode/XcodeGen 版本、构建命令、首帧耗时、热状态 | `docs/benchmarks/baseline.md` 含真实命令输出与日期，不含设备序列号 | 人工核对文件内容与命令输出 | S | S0-3 |
| S0-6 | P0 | 创建 `docs/qa/device-checklist.md`：每项操作、通过标准、需记录的计数器、截图/指标导出步骤；在真机执行一次导出 smoke test | 清单覆盖 P0–P5 所有人工验收项；真机导出命令可直接执行 | 人工评审清单；`./Scripts/export-metrics.sh --device <UDID> --smoke` | S | S0-3, S0-4 |

关键 `project.yml` 配置：

```yaml
name: DigitalInkEngine
options:
  deploymentTarget: { iOS: "17.0" }
  bundleIdPrefix: com.luokun
packages:
  InkCore: { path: Packages/InkCore }
targets:
  DigitalInkEngine:
    type: application
    platform: iOS
    sources: [DigitalInkEngine]
    dependencies:
      - package: InkCore
      - sdk: MetalKit.framework
    settings:
      base:
        SWIFT_VERSION: "5.0"
        TARGETED_DEVICE_FAMILY: "2"
        DEVELOPMENT_TEAM: 87875G69UN
        CODE_SIGN_STYLE: Automatic
        PRODUCT_BUNDLE_IDENTIFIER: com.luokun.DigitalInkEngine
  InkCoreTests:
    type: bundle.unit-test
    platform: iOS
    hostApplication: DigitalInkEngine
    sources:
      - path: Packages/InkCore/Tests/InkCoreTests
    dependencies:
      - package: InkCore
  DigitalInkRendererTests:
    type: bundle.unit-test
    platform: iOS
    hostApplication: DigitalInkEngine
    sources:
      - path: DigitalInkRendererTests
    dependencies:
      - target: DigitalInkEngine
      - package: InkCore
  DigitalInkUITests:
    type: bundle.ui-testing
    platform: iOS
    sources: [DigitalInkUITests]
    dependencies:
      - target: DigitalInkEngine
    settings:
      base:
        TEST_TARGET_NAME: DigitalInkEngine
schemes:
  DigitalInkEngine:
    build:
      targets: { DigitalInkEngine: all }
    test:
      targets: [InkCoreTests, DigitalInkRendererTests, DigitalInkUITests]
```

- 阶段验收：
  - [ ] `xcodegen --version` 精确为 2.49.0，`xcodegen generate` 与模拟器构建成功。
  - [ ] `./Scripts/check.sh` 全部通过（含 `SmokeTests`、`RendererSmokeTests`、UI 冒烟）。
  - [ ] `./Scripts/run-device.sh` 在 iPad 上安装并启动 App。
  - [ ] 用户确认看到空白画布，且 App 无启动崩溃。
  - [ ] 设备清单与模拟器/真机导出 smoke test 均可用。
- 验证命令：
  ```bash
  cd /Users/luokun/Documents/GitHub/Digital_Ink_Engine
  xcodegen --version
  xcodegen generate
  ./Scripts/check.sh
  ./Scripts/run-device.sh
  ./Scripts/export-metrics.sh --simulator --smoke
  ```
- 风险与回滚：XcodeGen 版本不可得 → 使用 Homebrew 最新版并在 baseline 记录实际版本；RendererSmokeTests 内联 MSL 在 iOS 17 模拟器失败 → 改用测试 bundle 预编译 `.metallib`；签名失败 → 用户在 Xcode 登录后重试；设备锁屏/未连接 → 预检失败即停止并提示用户。回滚为删除生成物并 revert 本阶段提交。

### 阶段 1A · P0 输入与绘制基线

- 状态：`pending`
- 目标：在真机上用 Pencil 连续书写，输入采集、页面坐标与 Core Graphics 绘制成立。
- 范围：输入采集、coalesced、笔迹生命周期、页面坐标、Core Graphics 绘制、真机书写基线。不含录制/回放/HUD。
- 依赖：阶段 0
- 交付物：可书写 Demo、输入流水线测试、页面坐标测试、绘制截图
- 执行方：AI 实现与模拟器验收；用户完成真机手写清单

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S1-1 | P0 | `CanvasView` + `InkInputPoint` 采集：`preciseLocation(in:)`、`timestamp`、force、`altitudeAngle`、`azimuthAngle(in:)`、`estimationUpdateIndex`、`estimatedPropertiesExpectingUpdates`；处理 began/moved/ended/cancelled；Pencil-only 墨迹策略 | 真机日志中压力/倾斜/方位角随书写变化；估计属性更新能修正对应采样；手指不产生墨迹 | `./Scripts/test.sh -only-testing:InkCoreTests/InputSampleTests`；真机日志（最小计数器） | M | 阶段 0 |
| S1-2 | P0 | 接入 `coalescedTouches(for:)`：抽象 `RawSampleEvent` 流水线，保留全部历史采样，按时间排序、去重、记录批次大小与 50 ms 采样缺口计数到日志 | 快速书写时批次大小大于 1 的事件存在；合成事件测试排序/去重正确；日志可读出 gap 与批次计数 | `InputPipelineTests`；真机日志 | S | S1-1 |
| S1-3 | P0 | 笔迹生命周期与页面坐标：`InkStroke` 最小模型、屏幕↔页面变换、窗口尺寸/方向变化不丢失对齐 | 变换往返误差 ≤ 1e-4；旋转/分屏后已有笔迹位置正确（人工） | 单元测试；真机旋转检查 | M | S1-1 |
| S1-4 | P0 | Core Graphics 调试渲染器：活动笔迹与完成笔迹分段绘制，圆角连接/端点 | 真机连续书写无断裂、无明显锯齿；截图存档 | 真机书写；设备清单勾选 | M | S1-3 |

- 阶段验收：
  - [ ] 用户用 Pencil 连续书写 10 分钟，无崩溃；输入日志记录 50 ms 采样缺口与 coalesced 批次（HUD 验收留到 1B）。
  - [ ] 快速书写日志证明 coalesced 生效（批次 > 1）。
  - [ ] 页面坐标往返误差 ≤ 1e-4，旋转/分屏后笔迹对齐。
  - [ ] 真机绘制无断裂、无明显锯齿。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/run-device.sh
  ```
- 风险与回滚：Core Graphics 在 120Hz 下可能偏慢，仅作为 P0 原型不设性能门槛；坐标错误会在后续放大，S1-3 必须通过单元测试与旋转检查。回滚为 revert 本阶段提交。

### 阶段 1B · P0 轨迹录制、HUD 与 PencilKit 对照

- 状态：`pending`
- 目标：能录制/回放轨迹、观察性能，并与 PencilKit 对照。
- 范围：Trajectory v1、回放播放器、性能 HUD、指标导出、PencilKit 对照页、Benchmark 入口页骨架。
- 依赖：阶段 1A
- 交付物：Trajectory v1、回放播放器、性能 HUD、PencilKit 对照页、Benchmark 入口页、真机验收记录
- 执行方：AI 实现；用户完成真机手写清单

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S1-5 | P0 | Trajectory v1 录制/回放：JSON 字段（version、设备型号、页面尺寸、每笔采样、时间、压力、倾斜、方位角）；实时与固定步长回放；配置 Files 共享、launch screen、scene manifest | 录制 10 秒至少 3 条笔迹，回放 3 次几何最大偏差 ≤ 0.5 pt；文件可从 Files App 取出 | 单元测试解析/回放；真机录制后回放 | M | S1-4 |
| S1-6 | P0 | 性能 HUD + os_signpost + 指标导出：FPS、工作耗时、presentation 间隔、丢帧、采样间隔超过 50 ms 次数、coalesced 批次、事件处理耗时、采样率 | HUD 在真机显示；Instruments 能看到命名区间；导出 JSON 含 ≥10 秒数据；定义写入 `docs/benchmarks/metrics-definitions.md` | 真机 + Time Profiler/Core Animation；`export-metrics.sh` | M | S1-4 |
| S1-7 | P1 | Benchmark 入口页骨架：分段切换 PencilKit 对照、Perf、LargeDocument 三个占位页；本轮实现 PencilKit 对照页 | 三页可进入；PencilKit 页可书写；切换不串数据；对照协议写入 `docs/qa/pencilkit-comparison.md` | 模拟器启动 + 真机手写 | S | S1-4 |
| S1-8 | P0 | 真机基线验收：慢速直线、快速直线、连续圆弧、高频转折各 10 秒，记录指标、热状态、低电量模式 | 清单全部勾选；指标写入 `docs/benchmarks/baseline.md`；50 ms 采样缺口计数有记录 | 用户按设备清单执行；AI 导出指标 | S | S1-6 |

- 阶段验收：
  - [ ] 录制→回放 3 次，几何偏差 ≤ 0.5 pt。
  - [ ] HUD 显示工作耗时、presentation 间隔、丢帧、采样缺口，且导出 JSON 可读。
  - [ ] PencilKit 对照页可书写，Benchmark 三入口可进入。
  - [ ] 真机基线指标写入 `docs/benchmarks/baseline.md`。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/run-device.sh
  ./Scripts/export-metrics.sh --device <设备 ID>
  ```
- 风险与回滚：Core Graphics 仍为原型，不设性能门槛；录制格式变化必须 bump Trajectory 版本。回滚为 revert 本阶段提交。

### 阶段 2A · P1 滤波与曲线拟合

- 状态：`pending`
- 目标：输入点经自适应滤波与曲线拟合后，快速书写稳定且形状偏差可控。
- 范围：One Euro Filter、滤波管线、Catmull-Rom 拟合、端点保持、基础测试。
- 依赖：阶段 1B
- 交付物：滤波与拟合模块、单元测试、回放对比数据
- 执行方：AI 实现与自动化测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S2-1 | P0 | 实现 `OneEuroFilter`（位置、压力分通道；参数可配置；无 NaN/Inf） | 阶跃响应、噪声抑制、极值保持均有单元测试且通过 | `./Scripts/test.sh -only-testing:InkCoreTests/OneEuroFilterTests` | M | 阶段 1B |
| S2-2 | P0 | 滤波管线接入：原始点永久保留，显示使用滤波结果；调试开关使用 UserDefaults key `ink.filterEnabled`（可用启动参数覆盖），S2-7 只做正式面板 | 关闭滤波=原始轨迹；开启后抖动指标下降且形状偏差有记录；真机可通过开关对比 | `./Scripts/test.sh -only-testing:InkCoreTests/FilterComparisonTests` + 真机调试开关对比 | M | S2-1 |
| S2-3 | P0 | Catmull-Rom 曲线拟合：向心参数化、自适应细分（目标 ≤1 px 间距）、端点保持 | 直线/圆弧/S 形/重复点/零长度测试通过；无 NaN；端点误差 ≤ 1e-4 | `./Scripts/test.sh -only-testing:InkCoreTests/CurveFitterTests` | M | S2-2 |

- 阶段验收：
  - [ ] 滤波器阶跃/噪声/极值测试通过。
  - [ ] 拟合器覆盖直线/圆弧/S 形/重复点/零长度，端点误差 ≤ 1e-4。
  - [ ] 原始点未被滤波结果覆盖；滤波开关对比测试通过。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/OneEuroFilterTests
  ./Scripts/test.sh -only-testing:InkCoreTests/CurveFitterTests
  ./Scripts/test.sh -only-testing:InkCoreTests/FilterComparisonTests
  ```
- 风险与回滚：滤波过强导致延迟/细节丢失 → 调参面板（阶段 2B）；回滚为关闭滤波，保留原始点。

### 阶段 2B · P1 预测、回归与调参

- 状态：`pending`
- 目标：预测段只影响即时显示，真实点到达后替换；回放回归稳定，参数可调。
- 范围：Committed/Predicted 双路径、predictedTouches、回放 golden、调参面板、真机快速书写验收。
- 依赖：阶段 2A
- 交付物：预测层、golden 回归测试、调参面板、真机验收记录
- 执行方：AI 实现与测试；用户完成快速书写体验验收

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S2-4 | P0 | Committed/Predicted 双路径：预测段独立渲染、真实点到达后替换；预测不写入文档 | 单元测试证明持久化模型不含预测点；真机快速书写尾部无残留 | 单元测试 + 真机录制回放 | M | S2-3 |
| S2-5 | P0 | 接入 `predictedTouches(for:)`：时间戳对齐、去重、取消/结束时清理 | 合成序列测试覆盖追加、替换、取消；真机无尾部跳动 | `./Scripts/test.sh -only-testing:InkCoreTests/PredictionPipelineTests` + 真机 | M | S2-4 |
| S2-6 | P1 | 回放回归基线：固定轨迹经滤波+拟合生成坐标文本，带容差的 golden 断言 | 同一构建结果稳定；参数变更必须显式更新基线 | `./Scripts/test.sh -only-testing:InkCoreTests/ReplayGoldenTests` | S | S2-3 |
| S2-7 | P1 | 调试调参面板：滤波 minCutoff/beta、拟合细分阈值；UserDefaults 持久化，支持重置 | 拖动即时生效；重启保留；重置恢复默认 | 模拟器 UI + 真机手写 | S | S2-5 |
| S2-8 | P0 | 真机快速书写验收：快速直线、小半径圆弧、锐角转折、连续汉字；记录主观问题、热状态与指标 | 清单勾选；问题与参数写入验收记录 | 用户按清单执行；AI 导出指标 | S | S2-5 |

- 阶段验收：
  - [ ] 预测流水线单元测试全部通过。
  - [ ] 回放 golden 测试稳定（连续运行 5 次无差异）。
  - [ ] 快速书写时预测尾段出现后能被真实笔迹替换，无持久化残留。
  - [ ] 用户确认小半径圆弧与汉字转折未因过度平滑明显失真。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/PredictionPipelineTests
  ./Scripts/test.sh -only-testing:InkCoreTests/ReplayGoldenTests
  ```
- 风险与回滚：预测衔接抖动 → 预测层与持久层隔离，最坏情况关闭预测显示；回滚为关闭特性开关并 revert 对应提交。

### 阶段 3 · P2 笔刷引擎

- 状态：`pending`
- 目标：5 种笔刷在宽度、透明度、压力/速度/倾斜响应上肉眼可区分，设置可持久化；CG 阶段提供可对照的原型。
- 范围：笔刷配置与预设、压力曲线、速度/倾斜/方位角响应、Core Graphics 笔刷原型、笔刷 UI、参数化自定义预设、golden 参数回归。纹理与最终 GPU 表现放到阶段 6/7。
- 依赖：阶段 2B
- 交付物：`BrushEngine`、预设、UI、参数回归测试、真机笔刷样张
- 执行方：AI 实现；用户评估笔刷差异

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S3-1 | P0 | `BrushConfiguration` 与预设（圆珠笔、钢笔、铅笔、荧光笔、毛笔），Codable 往返；支持基于预设的参数化自定义（宽度/颜色/压力曲线） | 5 个预设字段完整；编码-解码-编码语义一致；自定义配置可保存 | `./Scripts/test.sh -only-testing:InkCoreTests/BrushConfigurationTests` | S | 阶段 2B |
| S3-2 | P0 | 压力映射：`w(p)=min+(max-min)*f(p)`，支持线性、Gamma、分段 Bezier；范围与单调性约束 | 曲线输出始终在 [min,max]；定义域外输入被夹取；测试通过 | `PressureCurveTests` | M | S3-1 |
| S3-3 | P0 | 速度估计与响应、倾斜/方位角响应：平滑速度、宽度/透明度映射；方位角保留给 P3 网格 | 合成速度序列测试稳定；倾斜增强宽度/透明度可观察 | `BrushDynamicsTests` + 真机 | M | S3-2 |
| S3-4 | P0 | Core Graphics 笔刷原型：逐段宽度/透明度、荧光笔 Alpha 混合、铅笔颗粒的最小实现；固定轨迹渲染截图基线 | 5 种笔刷截图差异明显；荧光笔叠加不过度遮盖；截图基线可重复 | `RenderSnapshotTests`（仅 CG bitmap）+ 真机样张 | M | S3-3 |
| S3-5 | P0 | 笔刷选择 UI、颜色/宽度、压力预览、自定义预设编辑；工具状态持久化 | 切换笔刷立即改变笔迹；重启后保留上次工具与自定义预设 | 模拟器 UI 测试 + 真机 | S | S3-4 |
| S3-6 | P1 | 笔刷参数 golden 回归：固定轨迹输出每点宽度/透明度数组，带容差断言 | 连续运行 5 次一致；参数改动需显式更新基线 | `BrushGoldenTests` | S | S3-4 |
| S3-7 | P0 | 真机笔刷验收：每种笔刷慢速、快速、倾斜书写；保存截图与主观评价，标注哪些效果留待 GPU 阶段 | 5 种笔刷均可辨认；问题清单记录 | 用户按设备清单执行 | S | S3-5 |

- 阶段验收：
  - [ ] 5 种预设均能书写并肉眼区分。
  - [ ] 压力/速度/倾斜响应测试通过，输出不越界。
  - [ ] 荧光笔叠加结果符合预期（半透明、不遮盖下层到不可读）。
  - [ ] 工具设置与自定义预设重启后保留。
  - [ ] CG 截图基线与参数 golden 可重复。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/PressureCurveTests
  ./Scripts/test.sh -only-testing:InkCoreTests/BrushGoldenTests
  ```
- 风险与回滚：Core Graphics 纹理表现有限，最终质感在阶段 6/7 验收；若某笔刷差异不明显，先调参数不改架构。回滚为移除对应预设，保留其他笔刷。

### 阶段 4A · P3-A1 几何核心

- 状态：`pending`
- 目标：把中心线转换为 GPU 可绘制的三角网格，支持圆角连接/端点、退化段与急转弯。
- 范围：`StrokeMeshBuilder`、法线扩展、圆角 Cap/Join、Miter Limit、增量几何 API、线程安全快照接口。
- 依赖：阶段 3
- 交付物：几何模块、增量/全量一致性测试、顶点公式文档
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S4-1 | P0 | `StrokeMeshBuilder`：中心线 + 宽度 + 法线 → 三角形带顶点/索引；页面坐标与 UV/宽度属性布局；顶点公式写入 `docs/benchmarks/geometry-formulas.md` | 直线网格顶点数/包围盒符合文档公式；索引无越界 | `./Scripts/test.sh -only-testing:InkCoreTests/StrokeMeshBuilderTests` | M | 阶段 3 |
| S4-2 | P0 | 圆角 Cap/Join、Miter Limit、退化段（重复点、零长度）、急转弯 | 尖锐拐角不出现超长尖刺；退化输入不崩溃；测试覆盖 | `./Scripts/test.sh -only-testing:InkCoreTests/JoinCapTests` | M | S4-1 |
| S4-3 | P0 | 增量几何 API：`append` 只更新尾部，`finalize` 全量校正；不可变前缀缓存契约；线程安全快照接口 | 增量结果与全量重建在容差内一致；重复 append 不重复顶点 | `./Scripts/test.sh -only-testing:InkCoreTests/IncrementalMeshTests` | M | S4-2 |

- 阶段验收：
  - [ ] 几何测试覆盖直线、圆弧、S 形、重复点、零长度、急转弯且全部通过。
  - [ ] 增量结果与全量重建一致（位置容差 ≤ 0.01 pt）。
  - [ ] 顶点公式文档与测试断言一致；快照接口通过并发测试。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/StrokeMeshBuilderTests
  ./Scripts/test.sh -only-testing:InkCoreTests/JoinCapTests
  ./Scripts/test.sh -only-testing:InkCoreTests/IncrementalMeshTests
  ```
- 风险与回滚：自交与尖刺是已知风险，默认圆角连接并限制 miter；若网格异常影响渲染，保留 Core Graphics 渲染路径作为降级。回滚为 revert 几何提交，不影响已保存数据。

### 阶段 4B · P3-A2 缓冲、基准与后台 finalize

- 状态：`pending`
- 目标：几何缓冲布局稳定，性能基线可测，后台 finalize 是否启用有数据依据。
- 范围：顶点/索引缓冲布局、golden 几何夹具、CPU 性能基线、条件后台 finalize。
- 依赖：阶段 4A
- 交付物：缓冲布局测试、几何夹具、CPU 性能记录、后台 finalize 决策记录
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S4-4 | P0 | 顶点/索引缓冲布局、对齐、容量增长策略；避免每点分配 | 单元测试校验 stride/offset；批量 append 无重新分配 | `BufferLayoutTests` + signpost | S | S4-3 |
| S4-5 | P1 | golden 几何夹具：直线、圆、S 形、锯齿、急转弯的顶点/索引数与包围盒快照 | 快照稳定；几何算法改动需显式更新 | `GeometryGoldenTests` | S | S4-3 |
| S4-6 | P0 | CPU 性能基线：单次 append 8 点、10k 点重建、1000 笔追加；记录 p50/p95 | 数据写入基准；若 append p95 超过 1 ms 或 10k 重建超过 16 ms，标记 S4-7 为必做 | 真机 Instrument + HUD 导出 | S | S4-5 |
| S4-7 | P1 | 条件后台 finalize：按 S4-6 阈值决定是否实现；包含快照交接、取消、并发测试与线程模型说明 | 阈值触发时必须完成并通过并发测试；未触发时记录“不启用”的决定与数据 | `BackgroundFinalizeTests` + 真机 | M | S4-6 |

- 阶段验收：
  - [ ] 缓冲布局测试通过，批量 append 无重新分配。
  - [ ] 几何夹具快照可重复。
  - [ ] 10k 点笔迹构建不崩溃，耗时与后台触发结论已记录。
  - [ ] S4-7 按阈值执行：触发则通过后台 finalize 测试；未触发则有书面决定。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/BufferLayoutTests
  ./Scripts/test.sh -only-testing:InkCoreTests/GeometryGoldenTests
  ```
- 风险与回滚：后台 finalize 触发后接口变化 → S4-3 已定义快照接口；未触发则保持主线程并记录数据。回滚为关闭后台 finalize，保留主线程路径。

### 阶段 5 · P3-B1 Metal 基础管线

- 状态：`pending`
- 目标：Metal 绘制出与页面坐标一致、Retina 正确的纯色笔迹，Debug 校验干净。
- 范围：MTKView、device/queue、shader 注入、页面→NDC、实心笔刷绘制、像素尺寸、CG 对照、离屏测试入口。
- 依赖：阶段 4B
- 交付物：`InkRenderer`、`InkShaders.metal`、实心笔迹、CG 对照截图、离屏渲染测试
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S5-1 | P0 | MTKView + 渲染管线 + shader 加载（注入 `MTLLibrary`）+ 清屏；Debug 配置启用 Metal API Validation | 模拟器与真机渲染出背景；Debug Validation 错误为 0，警告逐条记录 | `./Scripts/run-device.sh`；Xcode Metal Validation | M | 阶段 4B |
| S5-2 | P0 | 绘制实心笔迹网格：页面→NDC、页面点宽度、Retina 缩放、预乘 Alpha；与 CG 对照 | 同一笔迹在 Metal/CG 下位置与宽度一致（`MetalCGSnapshotTests` 离屏对比，容差内）；1x/2x 无接缝 | `./Scripts/test.sh -only-testing:DigitalInkRendererTests/MetalCGSnapshotTests` | M | S5-1 |
| S5-3 | P0 | 扩展 `RendererSmokeTests`：使用 host app 的 `MTLLibrary` 渲染笔迹到 `MTLTexture` 并读回像素 | 测试可渲染固定三角形/笔迹并断言像素；无 Validation 错误 | `./Scripts/test.sh -only-testing:DigitalInkRendererTests/RendererSmokeTests` | M | S5-2 |
| S5-4 | P1 | Metal/CG 对照与设备冒烟：固定轨迹分别渲染，记录位置/宽度差异；不把 CG 作为最终笔刷能力 | 对照截图差异可解释并记录；Metal 主路径可连续书写 | 真机截图对比；设备清单 | S | S5-3 |

- 阶段验收：
  - [ ] Metal 主路径可书写，Debug Validation 错误为 0。
  - [ ] 同一笔迹在 Metal/CG 下位置与宽度一致（离屏像素对比）。
  - [ ] `DigitalInkRendererTests` 可离屏渲染并读回像素。
  - [ ] 1x/2x 笔迹无接缝。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/run-device.sh
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/MetalCGSnapshotTests
  ```
- 风险与回滚：页面→NDC 变换错误 → 固定坐标夹具测试；Validation 污染性能 → 只在 Debug 配置开启，性能测试关闭。回滚为关闭 Metal 开关，保留 CG。

### 阶段 6 · P3-B2 GPU 笔刷基础

- 状态：`pending`
- 目标：Metal 笔刷具备宽度/压力/倾斜属性、纯色与颗粒/纹理模式，完成基础样张。
- 范围：笔刷顶点属性、参数上传、纯色与颗粒/纹理图集模式、固定轨迹样张。
- 依赖：阶段 5
- 交付物：GPU 笔刷基础 shader、属性测试、样张
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S6-1 | P0 | GPU 笔刷顶点属性：宽度、压力、倾斜、方位角、颜色、纹理坐标；每笔刷参数由 `BrushConfiguration` 上传 | 属性布局测试通过；5 笔刷使用同一网格但参数不同 | `GPUBrushLayoutTests` | M | 阶段 5 |
| S6-2 | P0 | Fragment 模式（基础）：纯色、程序化颗粒/纹理图集；UV 由页面坐标映射到图集 | 圆珠笔/钢笔/铅笔在 Metal 下宽度、透明度、颗粒可区分 | 离屏像素统计 + 真机截图 | M | S6-1 |
| S6-3 | P1 | 基础样张与设备冒烟：固定轨迹渲染 3 种笔刷，记录观感差异 | 样张可重复；无 Validation 错误 | 真机截图；设备清单 | S | S6-2 |

- 阶段验收：
  - [ ] 笔刷属性布局与参数上传测试通过。
  - [ ] 纯色、颗粒/纹理模式在 Metal 下可区分。
  - [ ] 基础样张可重复。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/GPUBrushLayoutTests
  ./Scripts/run-device.sh
  ```
- 风险与回滚：纹理图集加载失败 → 程序化颗粒兜底；观感差异 → 在阶段 7 校准，不提前放宽验收。

### 阶段 7 · P3-B3 GPU 笔刷进阶与 Metal-only 验收

- 状态：`pending`
- 目标：荧光笔混合与毛笔倾斜表现完成；5 种笔刷全部由 Metal 提供，不以 CG 差异通过。
- 范围：荧光笔 Alpha 混合、毛笔倾斜/方向、Metal-only 矩阵、CG spy、用户样张确认。
- 依赖：阶段 6
- 交付物：完整 GPU 笔刷、矩阵测试、用户确认记录
- 执行方：AI 实现与测试；用户做外观确认

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S7-1 | P0 | 荧光笔 Alpha 混合与毛笔倾斜/方向响应；每笔刷参数可调 | 荧光笔叠加半透明；毛笔宽度/方向随倾斜变化；不依赖 CG | 离屏像素统计 + 真机截图 | M | 阶段 6 |
| S7-2 | P0 | Metal-only 验收矩阵：5 种笔刷分别断言宽度响应、透明度/混合、颗粒存在性、倾斜响应；用 spy 断言 `CGRenderer` 调用次数为 0 | 矩阵测试全部通过；无 CG 绘制调用 | `./Scripts/test.sh -only-testing:DigitalInkRendererTests/GPUBrushMatrixTests` | M | S7-1 |
| S7-3 | P0 | 真机样张与用户确认：5 笔刷固定轨迹截图；只允许不影响识别度的外观差异，并由用户书面接受 | 用户确认 5 笔刷可区分；接受项写入验收记录 | 用户按设备清单执行 | S | S7-2 |

- 阶段验收：
  - [ ] 5 种笔刷的最终效果全部由 Metal 提供，测试证明未调用 CG 绘制。
  - [ ] Metal-only 矩阵覆盖宽度、透明度/混合、颗粒、倾斜。
  - [ ] 用户确认 5 笔刷可区分；外观差异有书面接受。
  - [ ] 无“该效果留给 CG”的未完成任务。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/GPUBrushMatrixTests
  ./Scripts/run-device.sh
  ```
- 风险与回滚：GPU 笔刷与 CG 观感不一致 → 固定轨迹逐项校准，只接受不影响识别的差异；回滚为关闭 Metal 开关，保留 CG 原型；不以 CG 作为最终笔刷效果。

### 阶段 8 · P3-B4 分块缓存基础

- 状态：`pending`
- 目标：完成笔迹按 256 pt tile 渲染并合成到屏幕，活动笔迹不进入 tile。
- 范围：tile 生命周期、完成笔迹渲染、逐帧合成、整页重建入口、离屏像素对比。
- 依赖：阶段 7
- 交付物：tile 管理器、合成路径、测试
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S8-1 | P0 | Tile 管理：256 pt 页面 tile、tile key、完成笔迹渲染到离屏纹理；活动笔迹不进入 tile | tile 正确创建/复用/释放；完成笔迹进入 tile | `TileManagerTests` + 离屏像素对比 | M | 阶段 7 |
| S8-2 | P0 | 逐帧合成：按视口绘制可见 tile；提供整页重建入口；1x/2x 分辨率正确 | 屏幕输出与直接绘制一致（容差）；整页重建正确 | `TileCompositeTests` | M | S8-1 |
| S8-3 | P1 | 基础设备冒烟：固定轨迹书写后检查 tile 合成无缺块 | 真机无缺块、无闪屏；记录问题 | 真机设备清单 | S | S8-2 |

- 阶段验收：
  - [ ] 完成笔迹进入 tile，活动笔迹不进入 tile。
  - [ ] 屏幕合成与直接绘制一致（容差内）。
  - [ ] 整页重建入口可用，真机无缺块。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/TileManagerTests
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/TileCompositeTests
  ```
- 风险与回滚：tile 边界缺块 → 使用 1 px guard band（阶段 9 完整验证）；回滚为关闭 tile 缓存，退回直接绘制。

### 阶段 9 · P3-B5 脏区失效与跨 tile 合成

- 状态：`pending`
- 目标：追加/擦除/变换只失效包围盒相交的 tile；跨 tile 半透明不重复混合。
- 范围：包围盒脏区集合、1 px guard band、裁剪合成、跨 tile 荧光笔测试、重建耗时。
- 依赖：阶段 8
- 交付物：脏区失效、混合正确性测试、重建耗时记录
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S9-1 | P0 | 脏区失效：按“笔迹包围盒（含笔宽与 2 pt 边距）相交的 tile 集合”失效，不设固定上限 | 失效集合等于包围盒相交 tile 集合；10k 笔迹页面追加/擦除一笔无整页重绘 | `./Scripts/test.sh -only-testing:DigitalInkRendererTests/TileInvalidationTests` + signpost | M | 阶段 8 |
| S9-2 | P0 | Guard band 与合成：tile 间 1 px guard band，合成时按 tile 边界裁剪；跨 tile 荧光笔/半透明与整页参考对比 | 跨 tile 半透明无重复混合；接缝颜色差异在容差内 | `TileBlendTests` + 截图对比 | M | S9-1 |
| S9-3 | P0 | 设备重建耗时：10k 笔迹页面追加/擦除一笔，记录失效 tile 数与 p95 重建耗时 | 追加一笔 p95 ≤ 30 ms；擦除一笔 p95 ≤ 50 ms（目标）；无整页重绘 | 真机 signpost + 设备清单 | S | S9-2 |

- 阶段验收：
  - [ ] 失效集合可被测试精确断言，无固定 ≤4 的假设。
  - [ ] 10k 笔迹场景无整页重绘。
  - [ ] 跨 tile 荧光笔无重复混合，接缝在容差内。
  - [ ] 重建耗时目标达标或记录基线。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/TileInvalidationTests
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/TileBlendTests
  ```
- 风险与回滚：tile 接缝/重复混合 → 1 px guard band + 裁剪合成 + 像素测试；回滚为关闭 tile 缓存，退回整页缓存（仅调试）。

### 阶段 10 · P3-B6 增量缓冲与画布视口

- 状态：`pending`
- 目标：活动笔迹增量上传，画布可缩放/平移，输入映射与文档坐标一致。
- 范围：活动/预测动态 buffer、画布 pinch/pan、页面↔屏幕变换、视口触发 tile 失效、测试。
- 依赖：阶段 9
- 交付物：增量 buffer、视口、测试
- 执行方：AI 实现；用户真机手势验收

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S10-1 | P0 | 活动笔迹与预测笔迹动态 buffer：容量增长、仅上传变化区间；预测独立 buffer | 每次事件上传字节数 ≤ 32 KB；无每帧全量重建或重新分配 | signpost `MetalUploadBytes`；`./Scripts/test.sh -only-testing:InkCoreTests/DynamicBufferTests` | M | 阶段 9 |
| S10-2 | P0 | 画布视口：双指 pinch/pan、0.25x–8x 缩放、平移边界、页面↔屏幕变换、视口变化触发 tile 失效/重建 | 缩放手势跟手；边界不越界；缩放后笔迹位置与宽度正确 | `./Scripts/test.sh -only-testing:InkCoreTests/ViewportTests` + 真机 | M | S10-1 |
| S10-3 | P1 | 视口集成测试：缩放/平移后输入映射、tile 失效、笔迹位置一致 | 测试覆盖 0.25x/1x/4x/8x；无错位 | `ViewportIntegrationTests` | S | S10-2 |

- 阶段验收：
  - [ ] 活动笔迹只上传变化区间，预测 buffer 独立。
  - [ ] 画布缩放/平移可用，笔迹位置与宽度正确。
  - [ ] 视口变化只失效相关 tile。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/ViewportTests
  ./Scripts/test.sh -only-testing:InkCoreTests/DynamicBufferTests
  ```
- 风险与回滚：视口与缓存失效耦合 → 集成测试覆盖；回滚为固定 1x 视口。

### 阶段 11 · P3-B7 Tile LOD、Retina 与 120Hz

- 状态：`pending`
- 目标：0.25x–8x 缩放下 tile 清晰、内存受控，真机帧节奏正确。
- 范围：tile LOD、内存预算与淘汰、Retina、120Hz 配置、前后台切换。
- 依赖：阶段 10
- 交付物：LOD 策略、内存预算、120Hz 配置、测试
- 执行方：AI 实现；用户真机确认

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S11-1 | P0 | Tile LOD：LOD 1x/2x/4x/8x（像素每页面点），按 `zoom × contentsScale` 选择最小满足档；跨 1.5x/3x/6x 阈值重建可见 tile；只保留可见与相邻 tile | 0.25x/1x/4x/8x 截图清晰度达标（8x 边缘额外模糊 ≤ 1 px）；重建可见 tile p95 ≤ 50 ms | `TileLODTests` + 真机截图/耗时 | M | 阶段 10 |
| S11-2 | P0 | Tile 纹理内存预算：上限 256 MB，按 `MTLDevice.currentAllocatedSize` 与 Instruments Allocations 测量；超出时降 LOD、淘汰离屏 tile，并记录降级 | 8x 场景不超 256 MB；超预算时自动降级且 HUD 告警 | `TileMemoryTests` + 真机 Instruments | M | S11-1 |
| S11-3 | P0 | Retina 与帧节奏：`drawableSize` 与逻辑点换算、`preferredFramesPerSecond=120`、校验 `UIScreen.maximumFramesPerSecond`、前后台切换 | 1x/2x 无接缝；真机 HUD 显示当前刷新率；后台恢复不丢笔 | 真机 HUD；截图 | S | S11-2 |

- 阶段验收：
  - [ ] 0.25x/1x/4x/8x 下清晰度达标，tile LOD 重建耗时达标。
  - [ ] 8x 场景 tile 纹理内存 ≤ 256 MB；超预算时自动降级并告警。
  - [ ] 真机显示 120Hz（或记录实际刷新率），1x/2x 无接缝。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/TileLODTests
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/TileMemoryTests
  ./Scripts/run-device.sh
  ```
- 风险与回滚：8x 下 tile 分辨率过高 → LOD 只保留可见 tile + 256 MB 预算 + 自动降级；回滚为限制最大缩放或退回 2x tile。

### 阶段 12 · P3-B8 HUD、延迟与规模性能

- 状态：`pending`
- 目标：性能指标闭环，120Hz/60Hz 各自有硬验收，压力回放可重复。
- 范围：HUD v2、指标定义、Instruments 协议、延迟近似、Perf 页与 1k/5k/10k 压力回放、120/60Hz 阈值、真机验收。
- 依赖：阶段 11
- 交付物：HUD v2、`docs/benchmarks/metrics-definitions.md`、Perf 页、性能报告、真机验收记录
- 执行方：AI 实现；用户真机书写确认

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S12-1 | P0 | HUD v2 与指标定义：CPU+GPU 工作耗时、presentation 间隔、丢帧计数、上传字节、tile 重建次数、管线延迟近似、热状态/低电量；Instruments 协议（模板、指标、10 秒窗口、3 次运行） | 数值与 Instruments 偏差 ≤ 15%（同一 10 秒窗口、同一指标、3 次运行取中位数）；定义写入文档 | 真机 + Instruments Metal System Trace/Time Profiler | M | 阶段 11 |
| S12-2 | P0 | 管线延迟近似：记录 `UITouch.timestamp` 到 `MTLDrawable.presentedTime`，输出 p50/p95，并注明不含面板扫描 | 真机导出 p50/p95；p95 目标 ≤ 20 ms，未达标记录差距 | 真机固定轨迹；`export-metrics.sh` | M | S12-1 |
| S12-3 | P0 | Perf 页 + 压力回放：1k/5k/10k 静态笔迹 + 10 秒连续书写；固定种子生成数据；按当前刷新率选择阈值；性能配置关闭 Validation | 120Hz：工作耗时 p95 ≤ 8.3 ms、presentation p95 ≤ 9.0 ms；60Hz：工作耗时 p95 ≤ 8.3 ms、presentation p95 ≤ 18.0 ms；均无连续 3 个丢帧 | 真机 Perf 页；`docs/benchmarks/runs/` | M | S12-2 |
| S12-4 | P0 | 真机验收：连续书写 10 分钟、缩放/平移、后台恢复、缓存重建、记录热状态 | 无崩溃；位置正确；问题清单记录 | 用户按设备清单执行 | S | S12-3 |

- 阶段验收：
  - [ ] 120Hz 或 60Hz 当前模式下，工作耗时、presentation、丢帧阈值全部达标（按第 2 节定义）。
  - [ ] 10 秒压力回放无连续 3 个丢帧。
  - [ ] HUD 与 Instruments 偏差 ≤ 15%，测试协议已记录。
  - [ ] 延迟近似 p95 有数值；未达 20 ms 时记录差距与优化项。
  - [ ] Perf 页可重复生成 1k/5k/10k 场景。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/run-device.sh
  ./Scripts/export-metrics.sh --device <设备 ID>
  ```
- 风险与回滚：A12Z 上 120Hz + 10k 笔迹可能达不到目标 → 按 D4 切 60Hz，并按 60Hz 阈值验收；tile LOD 内存超预算 → 降 LOD 或限制可见范围。回滚为关闭 Metal 开关，不影响文档数据。

### 阶段 13A · P4-A1 撤销/重做、空间索引与整笔橡皮擦

- 状态：`pending`
- 目标：撤销栈、空间索引与整笔橡皮擦核心可用。
- 范围：命令式 Undo/Redo、Uniform Grid 空间索引、笔迹级橡皮擦核心。
- 依赖：阶段 12
- 交付物：`UndoStack`、`SpatialIndex`、`Eraser`、核心测试
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S13-1 | P0 | `UndoableCommand` 协议与 `UndoStack`：插入、删除、清空；栈上限 100 并限制内存 | 命令 apply/undo 后文档状态一致；超过上限淘汰最旧 | `./Scripts/test.sh -only-testing:InkCoreTests/UndoStackTests` | M | 阶段 12 |
| S13-2 | P0 | Uniform Grid 空间索引：插入、移除、矩形/圆形查询；更新笔迹时同步索引；功能与真机性能分离 | 查询结果与暴力扫描一致；真机单次查询 p95 ≤ 1 ms（10k 随机 + 聚类笔迹） | `SpatialIndexTests`（模拟器）；`SpatialIndexBenchmarkTests`（真机） | M | 阶段 12 |
| S13-3 | P0 | 笔迹级橡皮擦：橡皮擦轨迹采样、半径、网格候选、整笔删除、失效相关 tile、可撤销 | 真机擦除命中准确；撤销恢复原笔迹；只重建受影响 tile | 单元测试 + 真机 | M | S13-1, S13-2 |

- 阶段验收：
  - [ ] 撤销/重做覆盖插入、删除、整笔擦除。
  - [ ] 空间索引查询与暴力扫描结果一致，真机 p95 已记录。
  - [ ] 擦除只失效受影响的 tile。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/UndoStackTests
  ./Scripts/test.sh --device -only-testing:InkCoreTests/SpatialIndexBenchmarkTests
  ```
- 风险与回滚：撤销栈内存超限 → 优先丢弃最旧命令并提示；擦除后索引未同步 → 集成测试覆盖。回滚为禁用橡皮擦入口，保留撤销栈。

### 阶段 13B · P4-A2 编辑 UI、集成与真机验收

- 状态：`pending`
- 目标：撤销/重做有可达入口，编辑状态机与真机体验闭合。
- 范围：撤销/重做 UI 与快捷键、编辑集成测试、真机验收。
- 依赖：阶段 13A
- 交付物：编辑 UI、集成测试、真机验收记录
- 执行方：AI 实现与测试；用户真机擦除验收

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S13-4 | P0 | 撤销/重做 UI：工具栏按钮、`Cmd+Z` / `Shift+Cmd+Z` 快捷键、可用状态；accessibility identifier | 按钮与快捷键均可用；空栈时禁用；UI 测试可定位 | `DigitalInkUITests` + 真机 | S | S13-1 |
| S13-5 | P1 | 编辑集成测试：书写→擦除→撤销→重做→再擦除，文档、索引、缓存一致 | 状态机测试通过；无残留网格/索引项 | `EditingIntegrationTests` | M | S13-3 |
| S13-6 | P0 | 真机验收：整笔擦除、连续撤销/重做 50 次（使用 UI 与快捷键） | 无崩溃；无笔迹残影；索引与渲染一致 | 用户按清单执行 | S | S13-4, S13-5 |

- 阶段验收：
  - [ ] 撤销/重做有按钮与快捷键入口。
  - [ ] 撤销 50 次后文档与首帧一致。
  - [ ] 编辑集成测试无残留网格/索引项。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/EditingIntegrationTests
  ```
- 风险与回滚：UI 入口与命令状态不同步 → UI 测试覆盖；回滚为隐藏编辑入口，保留核心命令。

### 阶段 14 · P4-B 分段橡皮擦基础

- 状态：`pending`
- 目标：支持擦除笔迹的一部分，按参数切分并重建子笔迹。
- 范围：橡皮擦圆与中心线求交、参数切分、子笔迹重建、保留压力/笔刷数据。
- 依赖：阶段 13B
- 交付物：切分算法、重建逻辑、基础测试
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S14-1 | P0 | 求交：橡皮擦圆与笔迹中心线求交，得到参数区间与交点 | 直线/圆弧/折线求交测试通过；相切/重合有明确结果 | `StrokeIntersectionTests` | M | 阶段 13B |
| S14-2 | P0 | 切分与重建：按参数切分子笔迹，保留压力/倾斜/笔刷数据，重新生成网格；保存切分前快照供撤销 | 直线中段擦除得到 2 笔；端点擦除得到 1 笔；撤销恢复原始数据 | `./Scripts/test.sh -only-testing:InkCoreTests/StrokeSplitTests` | M | S14-1 |
| S14-3 | P1 | 基础切分测试集：单交点、双交点、整笔覆盖、零长度子段 | 测试通过；无 NaN；子段参数单调 | `StrokeSplitBasicTests` | S | S14-2 |

- 阶段验收：
  - [ ] 求交算法覆盖直线/圆弧/折线。
  - [ ] 中段切分得到 2 笔，端点切分得到 1 笔。
  - [ ] 子笔迹保留压力/笔刷语义，撤销可恢复原数据。
  - [ ] 零长度/单交点/双交点测试通过。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/StrokeIntersectionTests
  ./Scripts/test.sh -only-testing:InkCoreTests/StrokeSplitTests
  ```
- 风险与回滚：切分改变原笔迹语义 → 保存切分前快照；回滚为关闭分段擦除开关，保留整笔擦除。

### 阶段 15 · P4-C 分段橡皮擦进阶

- 状态：`pending`
- 目标：分段擦除在边界、缓存、撤销与真机场景下闭合。
- 范围：边界用例、索引/缓存同步、编辑集成、真机性能。
- 依赖：阶段 14
- 交付物：边界测试、缓存集成、真机验收
- 执行方：AI 实现与测试；用户真机验收

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S15-1 | P0 | 切分边界测试：重复交点、相切、自交笔迹、极短子段、擦除整笔 | 边界用例不崩溃；子段长度/参数符合预期；无 NaN | `StrokeSplitEdgeCaseTests` | M | 阶段 14 |
| S15-2 | P0 | 编辑与缓存集成：擦除/撤销/重做后只重建受影响 tile；索引同步；文档模型一致 | 10k 笔迹页面擦除一笔，失效 tile 等于包围盒相交集合，p95 完成 ≤ 50 ms | `EditingCacheTests` + signpost | M | S15-1 |
| S15-3 | P0 | 真机验收：分段擦除、连续分段擦除、撤销恢复、缓存重建 | 无残影；撤销恢复原笔迹；性能记录 | 用户按清单执行 | S | S15-2 |

- 阶段验收：
  - [ ] 边界用例（相切、自交、极短子段、整笔覆盖）全部通过。
  - [ ] 擦除/撤销只重建受影响 tile，p95 ≤ 50 ms。
  - [ ] 撤销后原笔迹完整恢复。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/StrokeSplitEdgeCaseTests
  ./Scripts/test.sh -only-testing:InkCoreTests/EditingCacheTests
  ```
- 风险与回滚：自交/相切切分错误 → 边界测试与特性开关；回滚为关闭分段擦除，保留整笔擦除。

### 阶段 16 · P4-D 套索选择

- 状态：`pending`
- 目标：可用套索选择笔迹，选择语义明确，覆盖层不影响缓存。
- 范围：套索采集、网格粗筛、选择判定、覆盖层、测试。
- 依赖：阶段 15
- 交付物：`LassoTool`、选择测试、覆盖层、真机验收
- 执行方：AI 实现与测试；用户真机验收

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S16-1 | P0 | 套索多边形采集与闭合、网格粗筛候选笔迹 | 闭合后候选集与暴力筛选一致；取消手势不改变选择 | `./Scripts/test.sh -only-testing:InkCoreTests/LassoTests` | S | 阶段 15 |
| S16-2 | P0 | 选择判定：中心线点在内或多边形边与笔迹段相交即选中；记录选择集 | 固定夹具（全内、部分、全外、穿孔）结果符合定义 | `LassoSelectionTests` | M | S16-1 |
| S16-3 | P0 | 选择覆盖层：描边/高亮选中笔迹，不修改原始缓存 | 选择/取消选择视觉正确；缓存内容不变（哈希对比） | 真机截图 + 单元测试 | S | S16-2 |
| S16-4 | P1 | 套索边界：自交多边形（奇偶规则）、跨 tile 选择、空白区域 | 边界测试通过；选择集合稳定 | `LassoEdgeCaseTests` | S | S16-2 |

- 阶段验收：
  - [ ] 套索选择夹具全部符合定义。
  - [ ] 覆盖层不修改原始缓存。
  - [ ] 自交多边形与跨 tile 选择稳定。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/LassoSelectionTests
  ./Scripts/test.sh -only-testing:InkCoreTests/LassoEdgeCaseTests
  ```
- 风险与回滚：复杂自交多边形 → 奇偶规则 + 测试；回滚为禁用套索入口。

### 阶段 17 · P4-E 变换、tile 失效与复制粘贴

- 状态：`pending`
- 目标：选中笔迹可等比移动/缩放/旋转，变换后编辑、缓存与持久化正确，并支持复制粘贴。
- 范围：变换手势与烘焙、撤销快照、旧/新包围盒 tile 失效、擦除命中、复制/粘贴/重复、真机验收。
- 依赖：阶段 16
- 交付物：`TransformTool`、tile 失效测试、复制粘贴、真机验收
- 执行方：AI 实现与测试；用户真机验收

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S17-1 | P0 | 变换手势与烘焙：移动/等比缩放/旋转；手势期间用临时矩阵，提交时把变换烘焙进点坐标与笔宽；保存撤销快照 | 变换矩阵复合测试通过；撤销后点坐标与笔宽精确恢复；变换后擦除命中正确 | `./Scripts/test.sh -only-testing:InkCoreTests/TransformTests` | M | 阶段 16 |
| S17-2 | P0 | 变换 tile 失效：失效旧/新包围盒并集相交的 tile；缓存重建正确 | 失效集合等于并集；无关 tile 不重建；像素正确 | `./Scripts/test.sh -only-testing:DigitalInkRendererTests/TransformCacheTests` | M | S17-1 |
| S17-3 | P1 | 复制/粘贴/重复：应用内复制选中笔迹，粘贴产生偏移且独立 ID；可撤销 | 复制后偏移可见；新笔迹独立 ID；文档往返一致 | 单元测试 + 真机 | M | S17-2 |
| S17-4 | P0 | 真机验收：套索选中、移动、缩放、旋转、擦除选中笔迹、撤销、复制粘贴 | 无错位；缓存正确更新；性能可接受 | 用户按清单执行 | S | S17-2, S17-3 |

- 阶段验收：
  - [ ] 变换后点坐标与笔宽正确，文档往返保留烘焙结果。
  - [ ] 变换后橡皮擦命中正确。
  - [ ] 变换只失效旧/新包围盒并集相交的 tile。
  - [ ] 撤销可精确恢复变换前状态。
  - [ ] 复制/粘贴/重复不共享 ID，可独立编辑。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/TransformTests
  ./Scripts/test.sh -only-testing:DigitalInkRendererTests/TransformCacheTests
  ```
- 风险与回滚：缩放时线宽语义混乱 → 已固定等比缩放并烘焙笔宽；回滚为禁用套索/变换入口。

### 阶段 18 · P5-A1 文档容器与编解码

- 状态：`pending`
- 目标：定义可懒加载的 `.inkdoc` 容器与 Document v1 编解码。
- 范围：manifest + 每页版本文件、显式字段、单页独立解码、canonical JSON。
- 依赖：阶段 17
- 交付物：`InkDocument`、容器读写、编解码测试
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S18-1 | P0 | `.inkdoc` 容器与 Document v1：`manifest.json`（schemaVersion、journalSequence、页面顺序、页面版本引用、元数据、废纸篓条目）+ `pages/<pageID>-<version>.json`；显式字段名、页面坐标 | 10k 笔迹编码→解码→语义比较一致；空文档合法；单页文件可独立加载；manifest 含 journalSequence 并通过编解码测试 | `./Scripts/test.sh -only-testing:InkCoreTests/DocumentCodecTests` | M | 阶段 17 |
| S18-2 | P1 | canonical JSON 与语义比较工具：`.sortedKeys`、Float 容差；避免字节级比较受环境影响 | 跨运行/重排字段后仍可比较；测试不 flaky | `CanonicalJSONTests` | S | S18-1 |
| S18-3 | P0 | 页面版本引用：同一页面可存在多个版本；manifest 只引用活动版本；旧版本保留给历史 manifest/废纸篓引用 | 版本引用计数正确；删页后历史 manifest 仍可加载 | `PageVersionTests` | M | S18-1 |

- 阶段验收：
  - [ ] 文档 v1 往返测试通过，10k 笔迹无 Float 范围外精度丢失。
  - [ ] 单页文件可独立加载。
  - [ ] 版本引用正确，历史 manifest 可加载已删除页面。
  - [ ] canonical JSON 比较稳定。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/DocumentCodecTests
  ./Scripts/test.sh -only-testing:InkCoreTests/PageVersionTests
  ```
- 风险与回滚：格式变更 → bump schemaVersion；回滚为保留旧格式读取器。

### 阶段 19 · P5-A2 事务存储与崩溃注入

- 状态：`pending`
- 目标：多文件容器只有一个提交点，任意写入步骤崩溃都只留下自洽版本。
- 范围：页面版本写入、manifest 提交、校验、3 份历史 manifest、磁盘满、崩溃注入。
- 依赖：阶段 18
- 交付物：`DocumentStore`、事务测试、崩溃注入、磁盘满处理
- 执行方：AI 实现与测试

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S19-1 | P0 | 页面版本写入：变更页写新版本文件 + fsync；旧版本保留；未引用版本回收 | 新版本可读；旧版本在保留期内存在；回收规则可测试 | `PageVersionWriteTests` | M | 阶段 18 |
| S19-2 | P0 | manifest 提交：临时文件 + decode/checksum + fsync + 原子 rename；写入并校验 `journalSequence`；保留最近 3 份历史 manifest 及其引用页面；磁盘满/校验失败保留旧文件 | 提交成功后才切换；校验失败不替换；备份可加载；journalSequence 与已提交记录一致；磁盘满有错误提示 | `DocumentTransactionTests`、`DiskFullTests` | M | S19-1 |
| S19-3 | P0 | 崩溃注入：在页面写入后、manifest 临时文件写入后、rename 前分别杀进程；重启后只加载自洽的旧或新版本 | 三个注入点都不产生混合版本；恢复结果可再次保存 | `CrashInjectionTests` | M | S19-2 |

- 阶段验收：
  - [ ] 三个写入步骤的崩溃注入都只产生自洽旧/新版本。
  - [ ] 写后校验失败不会替换 manifest。
  - [ ] manifest 写入并校验 journalSequence；部分页面提交不会推进到未包含的序号。
  - [ ] 保留 3 份历史 manifest 及其页面版本，备份可加载。
  - [ ] 磁盘满时保存失败有错误提示，旧文件保留。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/DocumentTransactionTests
  ./Scripts/test.sh -only-testing:InkCoreTests/CrashInjectionTests
  ```
- 风险与回滚：数据丢失是最高风险 → manifest 提交点 + 写后验证 + 版本引用 + 3 份历史 manifest；回滚为保留旧格式读取器，不删除备份。

### 阶段 20 · P5-A3 自动保存、journal 与恢复

- 状态：`pending`
- 目标：已完成笔迹强退可恢复；自动保存有可测量的时间预算与串行队列。
- 范围：journal 追加/重放、自动保存防抖、串行保存队列、后台任务、恢复流程、测试。
- 依赖：阶段 19
- 交付物：journal、自动保存、恢复器、测试、真机验收
- 执行方：AI 实现与测试；用户验收强退恢复

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S20-1 | P0 | Journal：`touchesEnded` 追加笔迹记录 + fsync；递增序号；启动时序号高于 `manifest.journalSequence` 则重放；提交后只截断序号 ≤ manifest 已包含的记录 | 已完成笔迹强退后可恢复；journal 追加 p95 ≤ 10 ms；多脏页面部分提交时高序号记录保留；重放去重正确 | `JournalTests`、`JournalSequenceTests`、`PartialCommitJournalTests` + 真机 | M | 阶段 19 |
| S20-2 | P0 | 自动保存队列：100 ms 防抖、只写脏页面、单串行队列 + 代数号、最高代数提交、`beginBackgroundTask`；记录从最后编辑到 manifest 提交的 p95 | 总提交 p95 ≤ 250 ms；旧代数结果被丢弃；后台挂起前完成或安全放弃 | `AutosaveTests`、`OutOfOrderSaveTests` + 真机 | M | S20-1 |
| S20-3 | P0 | 恢复流程：启动检测 journal/临时文件/较新历史 manifest，提示恢复；恢复后提交新 manifest | 杀进程模拟未完成写入后可恢复；不重复、不丢失；恢复结果可再次保存 | `RecoveryTests` + 真机 | M | S20-2 |
| S20-4 | P0 | 真机验收：书写→等待自动保存→切后台/强制退出→重开；进行中笔画丢失符合定义 | 已完成笔迹完整；进行中笔画按定义最多丢当前笔；问题清单记录 | 用户按清单执行 | S | S20-3 |

- 阶段验收：
  - [ ] 已完成笔迹强退后通过 journal 恢复，不重复/不丢失。
  - [ ] journal 追加 p95 ≤ 10 ms；自动保存提交 p95 ≤ 250 ms。
  - [ ] 多脏页面部分提交时只截断 ≤ 已提交序号的记录，高序号记录保留。
  - [ ] 旧代数保存不会覆盖新代数。
  - [ ] 进行中的笔画不承诺保留，验收记录符合定义。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/JournalTests
  ./Scripts/test.sh -only-testing:InkCoreTests/JournalSequenceTests
  ./Scripts/test.sh -only-testing:InkCoreTests/PartialCommitJournalTests
  ./Scripts/test.sh -only-testing:InkCoreTests/AutosaveTests
  ./Scripts/test.sh -only-testing:InkCoreTests/RecoveryTests
  ```
- 风险与回滚：journal 写入过慢 → 批量/减小记录，但必须重新定义丢失窗口；后台保存乱序 → 代数号与单队列测试；回滚为关闭 journal，退回纯自动保存（丢失窗口按实测记录）。

### 阶段 21 · P5-A4 迁移、废纸篓与文档 I/O

- 状态：`pending`
- 目标：旧格式可迁移、删除可找回，文档 I/O 有完整 UI。
- 范围：迁移框架、文档/页面废纸篓、新建/打开/重命名/删除、Files App 共享、UI 测试、真机验收。
- 依赖：阶段 20
- 交付物：迁移、废纸篓、I/O UI、测试、真机验收
- 执行方：AI 实现；用户验收删除找回

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S21-1 | P1 | 迁移框架：`schemaVersion` 分派、v1 夹具、未来版本迁移接口；未知更高版本拒绝并保留原文件 | v1 夹具可加载；未知版本返回明确错误；迁移函数有测试 | `MigrationTests` | S | 阶段 20 |
| S21-2 | P0 | 废纸篓：文档删除整包移动到 App 废纸篓（带时间戳）；页面删除只改 manifest 的 `trash[]`，页面文件不搬走，物理回收等所有引用消失；二次确认 | 删除后可从废纸篓恢复；删除页面后历史 manifest 仍可加载；崩溃后废纸篓仍在 | `TrashTests`、`PageTrashConsistencyTests` + 真机 | M | S21-1 |
| S21-3 | P0 | 文档 I/O UI：新建、打开、重命名、删除（确认+废纸篓）、Files App 共享/导出；UI 冒烟测试 | 模拟器 UI 测试通过；真机 Files 中可见并导出 `.inkdoc` | `DigitalInkUITests` + 真机 | M | S21-2 |
| S21-4 | P0 | 真机验收：导出→重命名→再打开；删除文档/页面→废纸篓恢复；删除中崩溃 | 删除可找回；历史备份可加载；问题清单记录 | 用户按清单执行 | S | S21-3 |

- 阶段验收：
  - [ ] 未知更高版本被拒绝，不覆盖用户文件。
  - [ ] 文档删除整包进入废纸篓，可恢复。
  - [ ] 页面删除后历史 manifest 仍可加载，恢复一致。
  - [ ] Files App 可看到并导出 `.inkdoc`。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/TrashTests
  ./Scripts/test.sh -only-testing:InkCoreTests/PageTrashConsistencyTests
  ```
- 风险与回滚：废纸篓与自动保存竞争 → 删除先写废纸篓/trash 条目再提交 manifest；回滚为禁用废纸篓入口，保留备份文件。

### 阶段 22 · P5-B1 多页与缩略图

- 状态：`pending`
- 目标：多页文档可用，页面按需加载，缩略图不拖慢书写。
- 范围：多页模型与 UI、页面增删改排、按页懒加载与内存预算、缩略图后台生成与磁盘缓存、失效策略、测试。
- 依赖：阶段 21
- 交付物：多页 UI、按页加载、缩略图缓存、测试
- 执行方：AI 实现与测试；用户多页验收

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S22-1 | P0 | 多页模型与 UI：新增、删除（二次确认 + 废纸篓）、重排、切换；manifest 页面顺序持久化 | 页面顺序与内容持久化；删除可恢复；切换后画布正确 | `PageModelTests` + 模拟器 UI | M | 阶段 21 |
| S22-2 | P0 | 页面按需加载/卸载与内存预算：只保留当前页与相邻页几何，超出预算释放缓存；内存警告处理 | 100 页文档内存不随页数线性增长；释放后重建正确；内存警告不崩溃 | `PageLoadingTests` + 真机 Instruments | M | S22-1 |
| S22-3 | P0 | 缩略图：后台生成、磁盘缓存、内容版本/哈希失效；缩略图尺寸与内存预算 | 修改页面后缩略图更新；未修改页面命中缓存；删除页面清理缓存 | `ThumbnailCacheTests` | M | S22-2 |
| S22-4 | P1 | 多页集成测试：新建页→书写→切换→重排→删除→恢复，文档与缩略图一致 | 集成用例通过；无残留页面文件/缓存 | `MultiPageIntegrationTests` | S | S22-3 |

- 阶段验收：
  - [ ] 多页增删改排可持久化，删除可从废纸篓恢复。
  - [ ] 100 页文档内存不随页数线性增长。
  - [ ] 缩略图失效与缓存命中正确。
  - [ ] 内存警告下不崩溃。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/test.sh -only-testing:InkCoreTests/PageLoadingTests
  ./Scripts/test.sh -only-testing:InkCoreTests/ThumbnailCacheTests
  ```
- 风险与回滚：缩略图后台任务与主线程文档读写竞争 → 使用页面内容快照与版本号；回滚为禁用缩略图，保留多页。

### 阶段 23 · P5-B2 规模性能、PencilKit 对照与最终验收

- 状态：`pending`
- 目标：大规模文档有可复现基准，PencilKit 对照有可信协议，完成最终验收与交接文档。
- 范围：LargeDocument 场景、100 页/10k 笔迹基准、PencilKit 对照报告、最终设备验收、README、deferred 清单。
- 依赖：阶段 22
- 交付物：性能报告、PencilKit 对照报告、最终验收记录、README、deferred 清单
- 执行方：AI 实现与汇总；用户最终真机验收

| ID | 优先级 | 任务 | 验收标准 | 验证方式 | 估算 | 依赖 |
|---|---|---|---|---|---|---|
| S23-1 | P0 | LargeDocument 场景：固定种子生成 100 页 × 100 笔（10k 笔迹）数据集；Benchmark 页可打开并运行；记录首屏加载、页面切换、内存峰值、热状态 | 数据集可重复生成；场景可打开；首屏 ≤ 1.5 s、页切换 ≤ 300 ms、峰值内存 ≤ 600 MB 为目标；未达标记录基线 | 真机 LargeDocument 页 + Instruments | M | 阶段 22 |
| S23-2 | P0 | PencilKit 对照报告：同设备同一组手写任务；用 Instruments 采集 CPU/GPU/内存；程序化 `PKDrawing` 渲染对比帧时间；不宣称同轨迹与管线延迟 | 报告含测试条件、原始数据、限制说明、结论；PencilKit 延迟不参与数值对比 | 真机两套实现分别测量；`docs/benchmarks/` | M | S23-1 |
| S23-3 | P0 | 最终验收：按技术文档第 13 章场景逐项执行，更新 README、设备清单、性能报告 | 清单全部勾选；README 可从零构建运行；已知问题列表完整 | 用户按清单执行；AI 汇总 | M | S23-2 |
| S23-4 | P1 | deferred 清单确认：PDF、iCloud、像素擦除、笔刷编辑器、多笔迹组合、Kalman | 清单写入 README/计划非目标；不混入本期验收 | 人工评审 | S | S23-3 |

- 阶段验收：
  - [ ] LargeDocument 数据集可重复生成，100 页/10k 笔迹场景达到目标或留下明确基线。
  - [ ] PencilKit 对照报告完成并注明测量局限。
  - [ ] 从零按 README 构建、运行、测试成功。
  - [ ] 技术文档第 13 章测试场景均有结果或明确未覆盖原因。
  - [ ] deferred 清单已确认，且与 S4-7 后台 finalize 决定一致。
- 验证命令：
  ```bash
  ./Scripts/check.sh
  ./Scripts/run-device.sh
  ./Scripts/export-metrics.sh --device <设备 ID>
  ```
- 风险与回滚：大规模内存与加载时间可能不达标 → 分页加载、缓存淘汰、降低缩略图尺寸；数据格式不变，回退仅涉及缓存。回滚为禁用多页/缩略图功能，保留单页文档。

## 8. 测试策略

| 层级 | 覆盖内容 | 命令/方式 | 何时运行 |
|---|---|---|---|
| 单元测试 | 滤波、曲线拟合、预测合并、笔刷曲线、几何、空间索引、撤销、变换、文档编解码、迁移、容器事务 | `./Scripts/test.sh`（Xcode `InkCoreTests`，iPad 模拟器） | 每次提交 |
| GPU/渲染测试 | 实心笔迹、5 笔刷 Metal-only 矩阵、tile 失效/LOD/混合、变换缓存失效 | `DigitalInkRendererTests`（App-hosted，离屏 `MTLTexture`） | 每次提交 |
| Golden/快照 | 回放坐标、笔刷宽度数组、几何顶点/索引数、CG 渲染截图、Metal/CG 离屏对比 | `ReplayGoldenTests`、`BrushGoldenTests`、`GeometryGoldenTests`、`RenderSnapshotTests`（CG）、`MetalCGSnapshotTests` | 每次提交 |
| 集成测试 | 书写→擦除→撤销→重做、文档事务→加载、多页切换、缩略图失效、变换后擦除 | 单元测试内的集成用例 + `DigitalInkUITests` | 阶段门禁 |
| UI 冒烟 | App 启动、画布存在、工具切换、撤销按钮、文档 I/O 入口、多页切换 | XCUITest | 阶段门禁 |
| 真机手写 | 延迟体感、压力/倾斜、笔刷差异、预测尾部、擦除命中、变换、保存恢复、多页 | 用户按 `docs/qa/device-checklist.md` 执行，AI 导出指标 | 每阶段结束 |
| 性能 | 工作耗时、presentation、丢帧、GPU 时间、上传字节、tile 重建、内存、加载时间、热状态 | HUD + os_signpost + Instruments（Time Profiler、Metal System Trace、Allocations） | 阶段 12 起每阶段 |
| 对照组 | 同设备同一组手写任务的 PencilKit 帧时间/资源；不做同轨迹与延迟对比 | 手工任务 + Instruments | 阶段 1 与阶段 23 |

- Instruments 对比协议：同一 10 秒固定轨迹回放、同一指标（工作耗时/帧时间）、运行 3 次取中位数；HUD 与 Instruments 偏差 ≤ 15% 才算通过。
- 关键失败路径与覆盖位置：
  - 空笔迹、单点、重复点、NaN/Inf：S2 拟合测试、S4 几何测试。
  - 100k 点超长笔迹：S4-6 与 S12-3 压力回放。
  - 急转弯自交：S4-2 与 S15-1。
  - 损坏/截断文档、未知 schemaVersion：S19-2、S21-1。
  - 多文件事务在任一步崩溃：S19-3 崩溃注入。
  - 页面删除后历史 manifest：S18-3、S21-2。
  - 磁盘满、写后校验失败：S19-2。
  - 后台切换时写入、强制退出：S20-2、S20-3。
  - 内存警告：S22-2。
  - 旋转/分屏：S1-3。
  - 缓存失效、跨 tile 半透明：S9-1、S9-2、S15-2、S17-2。
- 无法自动化的验收项与人工步骤：Apple Pencil 触感、压力/倾斜、预测尾部观感、笔刷质感、真实面板延迟；全部写入设备清单，由用户勾选。
- 测试数据：真机录制的固定轨迹 JSON 入库到 `Packages/InkCore/Tests/InkCoreTests/Fixtures/`；大规模数据集由固定种子脚本生成，不把大文件入库。
- 清理策略：UI 测试与文档测试使用独立临时目录；每次测试前清空，避免相互污染。

## 9. 发布、迁移与回滚

- 发布方式：Demo 通过 `Scripts/run-device.sh` 安装到开发设备；不做 TestFlight/App Store 发布。
- 数据格式：`.inkdoc` 容器，`manifest.json` 记录 `schemaVersion`、`journalSequence`、页面版本引用与废纸篓条目；每页一个版本化文件；任何字段变更必须 bump 版本并提供迁移函数与夹具测试。
- 事务：manifest 是唯一提交点；页面先写并 fsync，manifest 校验后原子替换；崩溃只会留下自洽的旧/新版本；提交后回收未引用页面版本。
- 备份：保留最近 3 份历史 manifest 及其引用的页面版本；备份可加载；不复制整包。页面删除只改 manifest，页面文件保留到所有引用消失。文档删除整包进入废纸篓。
- 迁移：本期没有旧用户数据；迁移框架为后续版本预留。未知更高版本拒绝加载，不覆盖文件。
- 回滚：代码用 `git revert`；文档格式向后兼容读取，不删除备份；渲染路径保留 Core Graphics 开关；预测、Metal、分段橡皮擦均有独立开关，出问题可单项关闭。
- 破坏性操作与授权：删除文档/页面必须二次确认并进入废纸篓；不自动删除用户文件；测试数据与用户数据目录隔离。

## 10. 文档与记忆

- 需要更新的文档：`README.md`（构建/运行/测试/真机/签名步骤）、`docs/qa/device-checklist.md`、`docs/qa/pencilkit-comparison.md`、`docs/benchmarks/baseline.md`、`docs/benchmarks/tooling.md`（XcodeGen URL/哈希）、`docs/benchmarks/metrics-definitions.md`、`docs/benchmarks/geometry-formulas.md`、各阶段性能记录。
- 项目记忆：默认**不更新**；只有用户明确要求“写日报/更新记忆/记录进度/总结”时才更新。
- 需要新增/修改的计划：本计划随阶段状态更新；阶段完成后更新状态、验收勾选与审核记录。

## 11. 风险登记

| 风险 | 影响 | 概率 | 缓解 | 触发信号 |
|---|---|---|---|---|
| 真机 120Hz + 大规模笔迹达不到帧时间目标 | 高 | 中 | P0 先测基线；P3 增量+分块缓存；按 D4 切 60Hz 并用 60Hz 阈值验收 | HUD 连续丢帧、Instruments 工作耗时超标 |
| GPU 笔刷与 CG 原型观感不一致 | 高 | 中 | 阶段 6/7 专门做 Metal-only 矩阵；固定轨迹逐项对比；只接受不影响识别的差异 | 5 笔刷截图无法区分 |
| 预测点与真实点衔接不自然 | 中 | 高 | 预测层与提交层完全分离；真实点到达立即替换；可关闭预测显示 | 快速书写尾部跳动 |
| 滤波过强导致汉字转折/短笔画失真 | 中 | 中 | 自适应滤波、调参面板、回放 golden；用户真机验收 | 转折变圆、短笔画消失 |
| 曲线过度平滑改变笔迹形状 | 中 | 中 | 向心 Catmull-Rom、按曲率/速度自适应细分；保留原始点 | 形状偏差超出容差 |
| Mesh 急转弯尖刺/自交 | 中 | 高 | 默认圆角连接、Miter Limit、退化段测试 | 真机出现尖刺 |
| tile 接缝/重复混合/LOD 模糊 | 高 | 中 | 1 px guard band + 裁剪合成；LOD 像素测试；8x 清晰度验收 | 缩放/擦除后残影、接缝或模糊 |
| 擦除/撤销触发整页重绘 | 高 | 中 | 分块缓存 + 包围盒脏区；10k 笔迹擦除专项验收 | 擦除 p95 超过 50 ms |
| 画布视口与页面坐标混淆 | 高 | 中 | 视口变换独立于文档坐标；缩放/平移测试 | 缩放后笔迹偏移 |
| 多文件文档事务不一致 | 高 | 中 | manifest 单一提交点 + 页面版本引用 + 崩溃注入 + 3 份历史 manifest | 崩溃后混合版本或备份不可加载 |
| journal 追加过慢或丢失 | 高 | 中 | 独立 journal 文件 + fsync；p95 ≤ 10 ms 验收；重放测试 | 强退后已完成笔迹缺失 |
| 自动保存队列乱序/后台挂起 | 中 | 中 | 单串行队列 + 代数号 + 最高代数提交 + `beginBackgroundTask` | 旧快照覆盖新快照 |
| 页面删除与历史 manifest 引用冲突 | 中 | 中 | 页面文件保留到所有引用消失；manifest `trash[]`；一致性测试 | 恢复旧 manifest 缺页 |
| 个人团队 profile 7 天到期 | 中 | 高 | 每阶段用 `-allowProvisioningUpdates` 重签；到期前重装 | 设备构建报 profile 过期 |
| 真机锁屏/未连接导致安装失败 | 中 | 高 | 阶段开始预检；要求用户解锁并保持连接 | devicectl 显示 disconnected |
| XcodeGen 版本漂移 | 中 | 低 | 2.49.0 release 二进制固定；check.sh 校验精确版本 | `xcodegen --version` 不匹配 |
| Metal shader 打包/加载异常 | 中 | 低 | shader 放 App target，注入 `MTLLibrary`；阶段 0/5 提前验证 | `makeDefaultLibrary` 返回 nil |
| 分段橡皮擦切分错误 | 中 | 中 | 先整笔擦除；分段擦除带开关；切分测试与撤销恢复 | 擦除后残留/丢段 |
| 热节流导致性能数据不可比 | 中 | 中 | HUD 记录热状态/低电量/充电；固定冷却条件 | 后段帧率持续下降 |
| Swift 6 并发检查阻塞 UIKit/Metal 集成 | 低 | 中 | App 与 Package 都固定 Swift 5 语言模式 | 大量 actor 隔离错误 |

## 12. 待决策

| ID | 问题 | 选项 | 建议 | 需要谁拍板 | 截止 |
|---|---|---|---|---|---|
| D1 | Bundle ID 使用 `com.luokun.DigitalInkEngine` 是否可接受（自动签名会注册该标识） | 使用该 ID / 用户提供其他 ID | 使用该 ID；冲突时只改 `project.yml` | 用户 | 阶段 0 真机构建前 |
| D2 | 本期是否要求像素级橡皮擦 | 本期做 / 放到后续 | 放到后续；本期做笔迹级 + 分段笔迹级 | 用户 | 阶段 13A 前 |
| D3 | 管线延迟近似目标定为 p95 ≤ 20 ms 是否可接受（不含面板扫描） | 接受 / 调整阈值 | 接受 20 ms；阶段 12 实测后如有差距记录并调整 | 用户 | 阶段 12 验收前 |
| D4 | 120Hz 性能目标未达标时是否接受 60Hz 回退（按 60Hz 阈值验收） | 接受回退 / 必须 120Hz 才验收 | 接受回退并按 60Hz 阈值验收，记录 120Hz 差距 | 用户 | 阶段 12 验收前 |

> 2026-12-04 用户确认：D1–D4 全部按“建议”执行，计划升级为 `approved`。

## 13. 审核记录

### 13.1 轮次

| 轮次 | 日期 | 方式 | 审核员 | 结论 | 阻断项 | 主要修改 |
|---|---|---|---|---|---|---|
| 1 | 2026-12-04 | agent（只读独立审核） | 独立评审代理 | BLOCKED | R-01 | 修复 P3 笔刷渲染、测试/验收链路、视口与分块缓存、文档容器、签名预检 |
| 2 | 2026-12-04 | agent（聚焦复核） | 独立评审代理 | BLOCKED | R2-01 | 修复 60Hz 回退指标、多文件事务、GPU 笔刷测试入口、tile 预算、阶段拆分、Benchmark 页 |
| 3 | 2026-12-04 | agent（聚焦复核） | 独立评审代理 | BLOCKED | R3-01 | 修复自动保存时间预算与 journal、页面删除/备份一致性、RendererTests 依赖、L 阶段拆分 |
| 4 | 2026-12-04 | agent（聚焦复核） | 独立评审代理 | BLOCKED | R4-01 | 修复阶段 0 RendererSmokeTests、journalSequence、1A/2A 验收入口、阶段 4/13 拆分 |
| 5 | 2026-12-04 | agent（聚焦复核） | 独立评审代理 | PASS WITH RISKS | 无 | 统一会话估算、固定 XcodeGen SHA-256、明确 2A 调试开关与内联 MSL、同步状态表 |
| 6 | 2026-12-04 | agent（残余项确认） | 独立评审代理 | PASS | 无 | 确认 R4-04/R4-05/R4-06/R4-07/R4-08 全部修复，无新矛盾 |

### 13.2 第 1 轮发现

| ID | 严重度 | 位置 | 问题 | 失败场景 | 处理 | 状态 |
|---|---|---|---|---|---|---|
| R-01 | Blocker | 阶段 5–7 / 目标 3 | P3 未安排 GPU 笔刷纹理、铅笔颗粒、荧光笔混合、毛笔倾斜表现 | 5 种笔刷差异丢失，最终验收返工 | 新增阶段 6/7 GPU 笔刷与 Metal-only 矩阵；删除 CG 逃生口 | fixed |
| R-02 | Major | S0-2 / 验证命令 | 测试 target 归属不明确；命令含 `...` 占位；命名不一致 | check.sh 找不到测试 | 明确测试 target 与命令；统一 `DigitalInkUITests` | fixed |
| R-03 | Major | 阶段 10 | 无画布缩放/平移任务 | 阶段 5 验收无法执行 | 新增 S10-2 视口任务与测试 | fixed |
| R-04 | Major | 阶段 8–17 | 单张整页缓存无法支撑擦除/撤销/变换 | 首次擦除整页重绘 | 改为 256 pt 分块缓存 + 包围盒脏区 | fixed |
| R-05 | Major | 阶段 18–22 | 单文件文档无法按页懒加载 | 100 页目标不达标，格式返工 | 改为 `.inkdoc` manifest + 每页版本文件 | fixed |
| R-06 | Major | 阶段 21 | 文档删除无废纸篓，崩溃后不可恢复 | 误删无法找回 | 新增 S21-2 废纸篓与恢复测试 | fixed |
| R-07 | Major | S19-2 | 原子 rename 不防逻辑损坏；备份会覆盖；未处理磁盘满 | 编码 bug 覆盖好数据 | 写后 decode/checksum、3 份历史 manifest、磁盘满测试 | fixed |
| R-08 | Major | S20-2 | 1 秒防抖最多丢 1 秒笔迹 | 强退丢最后一笔却通过 | journal 保证已完成笔迹 + 250 ms 提交预算 | fixed |
| R-09 | Major | 成功指标 / S23-2 | PencilKit 无法逐点注入 UITouch，不能同轨迹测延迟 | 对照报告不可信 | 改为同任务 + Instruments + 程序化 PKDrawing 渲染；明确不做同轨迹/延迟 | fixed |
| R-10 | Major | 成功指标 / S5-1 / S12-3 | 帧间隔与工作耗时混用；Validation 污染性能 | 目标不可达或误判 | 分开定义工作耗时/presentation/丢帧；性能配置关闭 Validation | fixed |
| R-11 | Major | 阶段拆分 | 阶段过大 | 门禁拖长，返工 | 分段拆分为 0–23；L 任务继续拆分 | fixed |
| R-12 | Major | S0-3 / 交接 | 无 profile；未加 `-allowProvisioningUpdates`；设备可能锁屏 | 首次真机构建失败 | 预检 + 自动签名参数 + 7 天续签说明 | fixed |
| R-13 | Major | 设备清单 / Benchmark 页 / 导出 | 清单、页面、导出脚本无任务 | 验收不可执行 | S0-6 清单；S0-4 导出；S1-7/S12-3/S23-1 页面 | fixed |
| R-14 | Major | 阶段 13 | 无撤销/重做 UI | 无法执行 50 次撤销验收 | 新增 S13-4 按钮与快捷键 | fixed |
| R-15 | Major | S17-1 / 决策 | 变换矩阵与烘焙语义冲突 | 变换后擦除错位 | 固定等比缩放 + 提交烘焙 + 往返/擦除测试 | fixed |
| R-16 | Major | 成功指标 / S12-2 | 缺输入到显示绝对延迟目标 | 低延迟只靠主观 | 增加 p95 ≤ 20 ms 目标（D3） | fixed |
| R-17 | Major | 多处验收 | “无断笔/无残影”等缺计数与窗口 | 验收 flaky | 定义计数器、窗口、Validation 错误计数 | fixed |
| R-18 | Minor | S11-3 / S1-5 / S21-3 | 未明确 120Hz、Files 键、launch/scene 配置 | 只跑 60Hz 或 Files 看不到 | 明确配置并真机实测 | fixed |
| R-19 | Minor | S18-1 / 测试策略 | 字节级 JSON 比较 flaky；失败路径漏映射 | 测试不稳定 | canonical JSON + 语义比较；失败路径映射 | fixed |
| R-20 | Minor | S1-1 / S2-5 | 未指定 preciseLocation、azimuth、估计属性更新、Pencil-only | 精度与策略缺失 | S1-1 明确采集/更新与策略 | fixed |
| R-21 | Minor | 非目标 / S17-3 | 自定义笔刷/复制粘贴不完整；两种 v1 同名 | 验收争议 | 参数化预设；复制/粘贴；Trajectory/Document 命名 | fixed |
| R-22 | Minor | S0-1/S0-2 | XcodeGen 未固定；输入文档未明确提交 | 新会话缺文档 | 固定 2.49.0 release；明确提交输入文档与计划 | fixed |
| R-23 | Minor | S4-6 / 线程 | 后台几何无任务且与 deferred 冲突 | 后加线程返工 | 新增 S4-7 条件后台 finalize，移除 deferred 冲突 | fixed |
| R-24 | Minor | 性能验收 | 未记录热节流/低电量 | 数据不可比 | HUD 与基准记录热状态 | fixed |

### 13.3 第 2 轮发现

| ID | 严重度 | 位置 | 问题 | 失败场景 | 处理 | 状态 |
|---|---|---|---|---|---|---|
| R2-01 | Blocker | 成功指标 / S12-3 / 阶段 12 / D4 | 60Hz 回退仍按 120Hz 阈值验收 | 阶段 12 卡死或误放行 | 按刷新率分别定义工作耗时/presentation/丢帧阈值；D4 同步 | fixed |
| R2-02 | Major | S18-1–S20-3 / 阶段 21 | 多文件 `.inkdoc` 没有跨文件事务与备份一致性 | 崩溃后混合版本、备份不可加载 | manifest 单一提交点 + 页面版本 + 崩溃注入 + 3 份历史 manifest | fixed |
| R2-03 | Major | S7-2 / 阶段 7 | “记录仍需 CG 的差异项”允许笔刷效果只由 CG 提供 | Metal 主路径不成立 | 删除逃生口；Metal-only 矩阵；spy 断言不调用 CG | fixed |
| R2-04 | Major | 测试 target | `InkCoreTests` 无法访问 App shader | GPU 测试覆盖不到真实输出 | 新增 App-hosted `DigitalInkRendererTests`，显式依赖 App target | fixed |
| R2-05 | Major | S0-4 | 验收引用不存在的 `SmokeTests` | 阶段 0 命令失败 | S0-2 创建 `SmokeTests.swift`，S0-4 验收对齐 | fixed |
| R2-06 | Major | S9-1 / S15-2 / S17-2 | 固定“失效 tile ≤4”对长笔迹不成立；变换缺 tile 失效验收 | 正确行为被判失败 | 改为包围盒相交 tile 集合；变换失效旧/新包围盒并集 | fixed |
| R2-07 | Major | 阶段 5/6 | 拆分后阶段 5/6 仍过大 | 门禁拖长，返工 | 再拆为 5/6/7 与 10/11/12，并继续拆 L 任务 | fixed |
| R2-08 | Major | LargeDocument / S23-1 | Benchmark 页只出现在目录树，无任务创建 | 阶段 23 无法运行 | S1-7 建入口、S12-3 建 Perf 页、S23-1 建 LargeDocument 与固定种子数据 | fixed |
| R2-09 | Major | S4-6 / S23-4 | 要求后台 finalize，却又列为 deferred | 执行口径矛盾 | 新增 S4-7 条件后台 finalize；deferred 移除后台几何线程 | fixed |
| R2-10 | Minor | S11-1 / S10-2 | 8x 缩放没有 tile LOD/清晰度验收 | 8x 模糊仍通过 | 定义 LOD 1x/2x/4x/8x、重建阈值、清晰度与耗时验收 | fixed |
| R2-11 | Minor | S0-2 / project.yml | S0-2 验证命令不完整；UI test 未明确 TEST_TARGET_NAME | 新会话无法复现 | 补全 xcodebuild 命令；UI test 显式 TEST_TARGET_NAME | fixed |
| R2-12 | Minor | S12-1 / 阶段 1 验收 | 15% 偏差与“无断笔”缺协议 | 判定不一致 | 定义 Instruments 模板/窗口/3 次运行；阶段 1 改用 50 ms 缺口计数 | fixed |
| R2-13 | Minor | S13-2 / S4-1 | 空间索引基准未说硬件/数据；几何公式未写 | 不可复核 | 真机 benchmark + 10k 随机/聚类；公式写入 geometry-formulas.md | fixed |
| R2-14 | Minor | S0-4 / Package.swift | 导出脚本未实测；XcodeGen 未真正固定；Package 语言模式未写 | 导出失败、版本漂移、Swift 6 错误 | 导出 smoke；2.49.0 release 固定；tools 5.9 + `.v5` | fixed |

### 13.4 第 3 轮发现

| ID | 严重度 | 位置 | 问题 | 失败场景 | 处理 | 状态 |
|---|---|---|---|---|---|---|
| R3-01 | Blocker | 成功指标 / S20-2 / 阶段 20 | 250 ms 防抖 + 保存耗时与“最多丢 250 ms”不相容 | 强退丢笔迹却通过验收 | 改为 journal 保证已完成笔迹；自动保存改 100 ms 防抖 + 提交 p95 ≤ 250 ms；不再承诺进行中笔画 | 部分修复（R4-02） |
| R3-02 | Major | S21-2 / 第 5、9 节 | 页面删除搬走文件会破坏历史 manifest 引用 | 恢复旧 manifest 缺页 | 页面删除只改 manifest `trash[]`，文件保留至所有引用消失；新增一致性测试 | fixed |
| R3-03 | Major | 阶段 6/7/11/12/13 | 多个阶段仍含 L 任务，超过 2–4 个 M 任务上限 | 门禁跨会话，返工 | 继续拆分为阶段 6/7、8/9、10/11、14/15、18/19/20，共 0–23 阶段，并再拆 1A/1B/2A/2B、4A/4B、13A/13B | 部分修复（R4-04） |
| R3-04 | Major | project.yml / 测试 | `DigitalInkRendererTests` 未显式依赖 App target | GPU 测试编译失败或测不到 App | 显式加 `- target: DigitalInkEngine`；S0-2 创建 `RendererSmokeTests` 占位并实际运行 | 部分修复（R4-01） |
| R3-05 | Minor | S5-2 / 测试策略 | Metal/CG 对照错误引用 CG 的 `RenderSnapshotTests` | Metal 侧仍靠人工 | 改为 `DigitalInkRendererTests/MetalCGSnapshotTests` | fixed |
| R3-06 | Minor | S0-4 / 导出脚本 | 导出 smoke 依赖真机，接口不一致 | smoke 失败或歧义 | 导出脚本支持 `--simulator`/`--device`；S0-4 用模拟器 smoke，S0-6 真机 smoke | fixed |
| R3-07 | Minor | S13-2 / 阶段 13 | 真机 benchmark 无命令 | 性能结论不可复现 | `test.sh --device` + `SpatialIndexBenchmarkTests`；阶段 13 命令已补 | fixed |
| R3-08 | Minor | S11-2 | LOD 内存预算未量化 | 8x 内存无法判定 | 256 MB 上限 + MTLDevice/Instruments 测量 + 自动降级 | fixed |
| R3-09 | Minor | S20-2 | 后台保存无队列/代数/完成保证 | 旧快照覆盖新快照 | 单串行队列 + 代数号 + 最高代数提交 + beginBackgroundTask + 乱序测试 | fixed |
| R3-10 | Minor | S0-2 / 交接 | `brew pin` 不能保证精确 2.49.0 | 版本漂移 | 2.49.0 release 二进制固定；check.sh 校验；Homebrew 仅兜底 | fixed |
| R3-11 | Minor | S0-3 / 命令 | `run-device.sh` 自动发现与 UDID 参数不一致 | 阶段 0 验收命令失败 | 唯一已连接设备自动发现，否则要求 `INK_DEVICE_ID` | fixed |

### 13.5 第 4 轮发现

| ID | 严重度 | 位置 | 问题 | 失败场景 | 处理 | 状态 |
|---|---|---|---|---|---|---|
| R4-01 | Blocker | S0-2 / S0-4 / S5-3 | 阶段 0 要求 `RendererSmokeTests`，但该测试到阶段 5 才创建 | 阶段 0 门禁直接失败 | S0-2 创建内联 MSL 的 `RendererSmokeTests` 占位；S5-3 扩展为使用 App `MTLLibrary` 渲染笔迹 | fixed |
| R4-02 | Major | 第 5 节 / S18-1 / S19-2 / S20-1 | manifest v1 缺 `journalSequence`，journal 截断规则未定义 | 无法判断重放，部分提交误删高序号记录 | manifest v1 增加 journalSequence；提交写入并校验；只截断 ≤ 已提交序号，保留更高；新增 `JournalSequenceTests`/`PartialCommitJournalTests` | fixed |
| R4-03 | Major | 1A/2A | 1A 验收依赖 1B 的 HUD；2A 依赖 2B 的 golden/调参面板 | 拆分后阶段门禁无法执行 | 1A 改为最小日志计数器（gap/coalesced）；2A 改为 `FilterComparisonTests` + 调试开关，golden/面板留到 2B | fixed |
| R4-04 | Major | 估算 / 阶段 4 / 阶段 13 | 4M 阶段超过 1–3 会话；规则与时间口径不一致 | 门禁跨会话，返工 | 拆为 4A/4B、13A/13B；M 定义为 4–6 小时≈1 会话，单阶段 ≤3M，目标 1–3 会话 | fixed |
| R4-05 | Minor | S0-2 / 交接 | XcodeGen release 无 URL/哈希 | 无法复现或被篡改 | 固定 release URL 与 SHA-256 `ae5598…5e53`，check.sh/验收校验固定值 | fixed |
| R4-06 | Minor | 13.4 | 部分 fixed 状态与正文残留不一致 | 后续会话误信 fixed | 改 R3-01/R3-03/R3-04 为部分修复，并在本轮补齐 | fixed |
| R4-07 | Minor | S2-2 | 2A 调试开关没有实现载体 | 真机对比无法执行或与 2B 面板重复 | S2-2 明确 UserDefaults key `ink.filterEnabled` + 启动参数覆盖；S2-7 只做正式面板 | fixed |
| R4-08 | Minor | S0-2 / S5-3 | 内联 MSL 运行时编译未经验证 | 阶段 0 冒烟失败或行为不一致 | S0-2 指定 `languageVersion = .version2_4` 并实际运行；失败改用测试 bundle 预编译 `.metallib` | fixed |

### 13.6 已接受风险

| ID | 风险 | 理由 | 影响 | 拍板人 |
|---|---|---|---|---|
| A-1 | PencilKit 无法提供逐点同轨迹与管线延迟对比 | 系统框架不暴露原始输入注入与 `presentedTime`；强行对比会产生不可信数字 | 对照报告只覆盖同任务帧时间/资源；延迟以自研引擎为主并注明局限 | 计划默认 |
| A-2 | 进行中的笔画在强退时不保证保留 | 正在书写的笔迹尚未完成语义数据，持续 journal 每个采样代价高且收益低 | 最多丢失当前未完成笔画；已完成笔迹由 journal 保证 | 计划默认 |

### 13.7 结论

- 最终状态：`approved`
- 第 6 轮结论：PASS；无 Blocker，无未解决 Major；R4-04/R4-05/R4-06/R4-07/R4-08 均已修复，无新矛盾。
- 用户确认：2026-12-04 接受 D1–D4 全部默认决策。
- 未解决项：无。
- 审核员签名/来源：独立评审代理（第 6 轮）

## 14. 交接

- 当前可开始的位置：阶段 0（工程脚手架）。
- 启动前必须读取的文件：`Digital_Ink_Engine_开发技术路线.md`、本计划、`README.md`、`docs/qa/device-checklist.md`（阶段 0 产出后）。
- 环境准备命令：
  ```bash
  # 首选：下载 https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip
  # 校验 SHA-256 ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53，解压到本地 tools/xcodegen/
  # 兜底：brew install xcodegen && brew pin xcodegen，并记录实际版本
  xcodegen --version   # 期望 2.49.0
  xcodegen generate
  ./Scripts/check.sh
  ./Scripts/run-device.sh
  ./Scripts/export-metrics.sh --simulator --smoke
  ```
- 已知坑：
  - 模拟器只有 iOS 17.0 runtime；真机是 iPadOS 27.2.1，避免使用 iOS 17 之后的新 API，或用 `#available` 守卫。
  - AI 不能物理书写 Pencil；真机验收任务必须交给用户，AI 负责安装、启动、导出日志与指标。
  - 设备 UDID 不写入仓库；`run-device.sh` 在恰好一台已连接 iPad 时自动发现，否则通过 `INK_DEVICE_ID` 指定。
  - 个人团队 profile 约 7 天到期；设备构建失败时先用 `-allowProvisioningUpdates` 重签，必要时在 Xcode 中重新登录账号。
  - 设备必须解锁并保持连接；`devicectl` 在锁屏时读取详情会失败。
  - 生成的 `.xcodeproj` 不入库，修改工程配置只改 `project.yml`。
  - 性能数字必须来自真机；模拟器数据只作冒烟参考；记录热状态与低电量模式。
  - 120Hz 与 60Hz 的验收阈值不同，切换刷新率后必须按第 2 节对应模式验收。
- 下一个会话的第一步：执行阶段 0 的 S0-1 与 S0-2，先让 `xcodegen generate`、模拟器构建与三类测试通过，再做 S0-3 真机预检。
