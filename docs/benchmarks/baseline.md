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
