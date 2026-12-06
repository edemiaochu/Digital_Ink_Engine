# Stage 0 验收基线

- 日期：2026-12-04
- 计划：`docs/plans/2026-12-04-digital-ink-engine.md`
- 仓库基线：`main` @ `575e08a`（阶段 0 提交前）

## 工具链

| 项目 | 值 | 证据 |
|---|---|---|
| macOS | Darwin 27.2.0 (arm64) | `uname -a` |
| Xcode | 27.2（Build 27B52） | `xcodebuild -version` |
| Swift | 6.4.2 | `swift --version` |
| iOS SDK | 27.2 | `xcodebuild -showsdks` |
| 模拟器 runtime | iOS 17.0 | `xcrun simctl list runtimes` |
| XcodeGen | 2.49.0（Homebrew，已 pin） | `xcodegen --version` |

## 测试设备

| 项目 | 值 |
|---|---|
| 机型 | iPad Pro 11 英寸（第 2 代，iPad8,9） |
| 系统 | iPadOS 27.2.1 |
| 刷新率 | 120Hz（ProMotion） |
| 开发者模式 | 已开启 |
| 连接 | wired，paired，booted |
| Apple Pencil | 用户确认可用 |

设备 UDID、序列号不写入仓库。

## 构建命令

```bash
xcodegen generate
xcodebuild -project DigitalInkEngine.xcodeproj -scheme DigitalInkEngine \
  -destination 'platform=iOS Simulator,name=iPad Pro (11-inch) (4th generation),OS=17.0' \
  -derivedDataPath build build
```

结果：**BUILD SUCCEEDED**（2026-12-04 22:51 左右）。

## 测试结果

```bash
./Scripts/test.sh
```

- `InkCoreTests/SmokeTests.testCoreLoads`：通过
- `DigitalInkRendererTests/RendererSmokeTests.testInlineMSLRendersTriangle`：通过
- `DigitalInkUITests/LaunchUITests.testCanvasAppears`：通过
- 总计：3 个测试，0 失败。

## 真机安装与启动

```bash
./Scripts/run-device.sh
```

- 签名：Apple Development，Team `87875G69UN`
- Provisioning Profile：`iOS Team Provisioning Profile: com.luokun.DigitalInkEngine`
- 安装：成功
- 启动：成功（返回启动结果）
- 截图：`artifacts/screenshots/stage0-launch.png`（白底网格画布，标题 Digital Ink）

## 指标导出

```bash
./Scripts/export-metrics.sh --simulator --smoke
./Scripts/export-metrics.sh --device --smoke
```

- 模拟器：success，`artifacts/simulator-.../Documents/launch-marker.txt`
- 真机：success，`artifacts/device-.../Documents/launch-marker.txt`

## 说明

- 输入到显示延迟、帧时间、采样缺口等指标在阶段 1 开始采集；本文件只记录阶段 0 基线。
- 模拟器只有 iOS 17.0 runtime；真机为 iPadOS 27.2.1，后续代码需避免使用 iOS 17 之后的新 API，或用 `#available` 守卫。

## 阶段 1B 真机基线（2026-12-06）

| 指标 | 值 |
|---|---|
| 连续书写 | 约 10 分钟，25 笔 |
| 采样总数 | 21,840 |
| coalesced 批次 | 10,474；最大批次 16 |
| 同笔画 50 ms 采样缺口 | 0 |
| 事件处理 p95 | 0.47 ms |
| 帧间隔 p95 | 8.34 ms（120Hz） |
| 帧间隔 max | 45.18 ms |
| FPS（最近 180 帧均值） | 106.9 |
| 累计丢帧（>12.5 ms） | 363 |
| 录制轨迹 | 17 笔 / 1,208 点 / 7.44 s，version 1 |
| 回放 | 使用原始点重放，几何偏差 0（单元测试 `testReplayPreservesEveryPointExactly`） |

说明：

- 363 次丢帧分布在 10 分钟内，多数出现在笔画结束时的完成笔迹缓存合成；p95 仍在 120Hz 帧预算内。
- 快速直线抬笔时最后一段真实采样（约 4 ms、12 pt）会在抬笔瞬间补画，列为 P0 已知限制，阶段 2B 用预测段缓解。
- HUD 采样率已改为最近 1 秒窗口，不再受长时间空闲影响。
- PencilKit 对照页、Perf / LargeDocument 占位页已在真机打开；PencilKit 页可书写。

## 阶段 2A 真机基线（2026-12-06）

- 对比内容：Filter On / Filter Off 各写汉字转折、短笔画、小圆弧、快速直线。
- 用户结论：**Filter On 效果更好**；转折与短笔画不再明显变圆/丢细节。
- 参数：One Euro `minCutoff=2.0`、`beta=0.02`、`dCutoff=1.0`；Catmull-Rom 仅在最大转角 < 35° 且点数 ≥ 4 时启用。
- 诊断（约 20 笔、3,993 采样）：FPS 114.2；帧间隔 p95 8.34 ms；max 47.05 ms；丢帧 28；采样缺口 0；事件处理 p95 0.62 ms；单次事件 max 28.82 ms（笔画结束缓存合成，阶段 3 分块缓存优化）。
- 采样率（最近 1 秒）175/s，证明 HUD 滚动窗口已生效。

## 阶段 2B 真机验收（2026-12-06）

- 预测层：抬笔无闪烁、无拖尾；真实采样到达后预测段被替换，不写入轨迹。
- 录制轨迹：25 笔 / 1,471 点 / 13.39 s；笔画内时间戳单调、笔画间无重叠、全部 finalized，说明预测点未进入持久化数据。
- 诊断：FPS 114.8；帧 p95 8.34 ms；max 46.24 ms；事件 p95 1.02 ms；单次事件 max 24.20 ms（笔画结束缓存合成）；采样缺口 0。
- Tune 面板：minCutoff / beta / Catmull-Rom / Predicted tail 与 Reset 用户确认可用。
- 已知限制：笔画结束的整页缓存合成仍有偶发 ~24–46 ms 帧，阶段 3 用分块缓存/Metal 解决。

## 阶段 3 真机验收（2026-12-06）

- 五种预设（Ballpoint / Pen / Pencil / Highlighter / Brush）用户确认均可区分。
- 笔刷设置持久化：设备 Preferences 中 `ink.selectedBrushID = ballpoint`、`ink.brushWidthScale = 1.24`，重启后由 CanvasView 读取。
- 诊断：FPS 119.95；帧 p95 8.34 ms；最近 180 帧 max 8.34 ms；事件 p95 2.36 ms；采样率 240/s；采样缺口 0。
- Pencil 颗粒纹理未在 CG 阶段实现，按计划留到阶段 6 的 GPU 笔刷；当前用低透明度 + 压力响应区分。
- BrushEngine 宽度语义：`InkStroke.width = configuration.baseWidth × 用户宽度倍数`；`BrushEngine` 以 `stroke.width/baseWidth` 作为缩放。

## 阶段 5 Metal 基础管线（2026-12-06）

- Metal 主路径默认开启；用户确认笔迹正常显示，Metal On/Off 切换后位置/宽度一致，无黑底/缺笔/闪烁。
- HUD：FPS 118.6；帧 p95 8.34 ms；最近 180 帧 max 17.8 ms；丢帧 28；事件处理 p95 0.22 ms（Metal 下活动笔迹不在触摸回调里走 CG 路径）。
- 真机快照：`artifacts/screenshots/stage5-metal.png`，21 笔 / 5,058 采样。
- 自动化：`RendererSmokeTests.testHostShaderRendersStrokeMesh`、`MetalCGSnapshotTests.testMetalAndCGBoundsMatch` 通过（位置包围盒误差 ≤2 px）。
- 已知问题：半透明荧光笔的网格由重叠三角形/圆盘组成，Metal alpha 混合会在重叠处加深，快照中出现规律条纹；阶段 6 用单次覆盖（stencil/离屏 mask）修复。

## 阶段 6 GPU 笔刷（2026-12-06）

- 顶点属性：`StrokeVertex` 增加 pressure/altitude/azimuth，Metal 着色器读取并插值；为后续 GPU 笔刷参数做好准备。
- Pencil：fragment 模式 1，程序化 hash 颗粒 + 明暗扰动，消除与 Pen 过于相似的问题。
- 高亮笔：单次覆盖 stencil（每笔唯一 reference，`notEqual/replace`），重叠三角形不会重复 alpha 混合，条纹消失。
- 自动化：`GPUBrushMatrixTests` 断言 5 笔刷均有墨迹、荧光笔平均暗度 < Pen 的 75%、Pencil 暗度方差 > Pen、Brush 覆盖 > Ballpoint；`MetalCGSnapshotTests` 仍通过。
- 用户真机确认可继续（未报告高亮笔条纹/铅笔颗粒异常）。

## 阶段 8 分块缓存基础（2026-12-06）

- 完成笔迹按 256 pt tile 渲染到离屏 `bgra8Unorm` 纹理，逐帧用带透明混合的 tile pipeline 合成；主 drawable 先清透明，再绘制 tile，活动/预测笔迹直绘在最上层。
- 页 600×600（测试）生成 3×3 tile；`TileCacheTests` 断言 tile 数、合成后存在墨迹、追加第二笔后墨迹面积增加。
- 用户真机确认可继续（未报告缺块/接缝/卡顿）。
- 已知限制：阶段 8 每次完成笔迹都整页重建 tile；tile 之间无 guard band。阶段 9 改脏区 + 1 pt guard band + UV 内缩合成。

## 阶段 9 脏区与跨 tile 合成（2026-12-06）

- 脏区：新笔/删除笔只重建“网格包围盒（含 2 pt 边距）相交的 tile”；测试中 3×3 页新增一笔只重建 <9 个 tile，删除后同样只重建其 tile。
- Guard band：tile 渲染区域外扩 1 pt，合成时按 UV 内缩到显示区域，减少边界 AA 接缝。
- `TileCacheTests` 追加笔迹后墨迹面积增加、重建 tile 数 <9、删除后只重建对应 tile、重建耗时 <200 ms（模拟器阈值）。
- 用户真机确认可继续（未报告接缝/荧光笔重复混合/追加卡顿）。

## 阶段 10 增量缓冲与画布视口（2026-12-06）

- 视口：双指 pinch/pan，0.25x–8x；`Viewport` 保持缩放锚点、限制平移范围；输入映射、CG 活动笔迹、Metal tile 合成与直绘活动笔迹都使用同一 `PageTransform`。
- 动态 buffer：活动/预测笔迹各用独立 `InkDynamicBuffer`；`MeshDiff` 找到首个变化顶点/索引，只上传后缀；容量按需增长。
- 测试：`ViewportTests`（锚点、缩放范围、平移边界、输入往返）、`DynamicBufferTests`（容量增长/内容保留、偏移上传、mesh diff）、`TileCacheTests` 仍通过。
- 用户真机确认可继续（未报告错位/卡顿）。

## 阶段 11 Tile LOD、Retina 与 120Hz（2026-12-06）

- LOD：按 drawable 像素选择 1x/2x/4x/8x/16x，高 LOD 自动缩小 tile（256/128/64 pt），只保留可见 tile + 一圈邻居；256MB 预算不足时自动降 LOD。
- 网格：改为矢量绘制（不再放大 1x 位图）。
- 渲染路径：完成笔迹 ≤100 笔或 zoom≥4 时直接画矢量网格；大量笔迹用 tile 缓存。drawable 采用 2x 超采样（render 4.0x）后由系统缩回，提供边缘抗锯齿。
- HUD：新增 zoom/LOD/tiles/MB/render 诊断。
- 真机：用户确认能正常书写；8x 下 LOD/直接矢量路径可写，HUD 119.9 FPS。
- **已知问题（follow-up）**：用户主观认为清晰度仍不如 Goodnotes，尤其是细 Ballpoint；原生像素检查显示 1x 下笔迹约 4 px 宽、边缘 1 px AA，8x 直绘边缘为 1 px 硬边/AA 过渡，未发现低分辨率放大。下一步做 Pen/Brush 粗线 A/B，并按结果决定是否加粗 Ballpoint/默认笔刷或改抗锯齿方案。
