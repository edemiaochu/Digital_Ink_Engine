# Digital Ink Engine

面向 iPad + Apple Pencil 的原生数字墨水引擎 Demo。技术方案见
[`Digital_Ink_Engine_开发技术路线.md`](Digital_Ink_Engine_开发技术路线.md)，
执行计划见 [`docs/plans/2026-12-04-digital-ink-engine.md`](docs/plans/2026-12-04-digital-ink-engine.md)。

## 环境

- macOS + Xcode 27.2 或更新
- iPad 真机（Apple Pencil 验收）+ 已开启开发者模式
- XcodeGen 2.49.0（本地 `tools/xcodegen/`，不入库）

### 安装 XcodeGen

```bash
mkdir -p tools/xcodegen
curl -L -o tools/xcodegen/xcodegen.zip \
  https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip
echo "ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53  tools/xcodegen/xcodegen.zip" \
  | shasum -a 256 -c -
unzip -q tools/xcodegen/xcodegen.zip -d tools/xcodegen
```

若 GitHub release 下载不可用，可使用 Homebrew 兜底并固定版本：

```bash
brew install xcodegen
brew pin xcodegen
xcodegen --version   # 期望 2.49.0
```

## 构建与测试

```bash
# 生成工程 + 模拟器构建 + 三类测试
./Scripts/check.sh

# 只构建模拟器
./Scripts/build.sh

# 指定测试
./Scripts/test.sh -only-testing:InkCoreTests/SmokeTests

# 真机测试（需要 INK_DEVICE_ID）
INK_DEVICE_ID=<UDID> ./Scripts/test.sh --device
```

## 真机运行

```bash
# 恰好一台已连接 iPad 时自动发现；否则设置 INK_DEVICE_ID
./Scripts/run-device.sh

# 导出 App Documents
./Scripts/export-metrics.sh --simulator
./Scripts/export-metrics.sh --device
```

签名使用 automatic signing，Team ID `87875G69UN`；个人团队 profile 约 7 天到期，
重新安装时会用 `-allowProvisioningUpdates` 自动续签。

## 目录

```text
DigitalInkEngine/             App target
DigitalInkRendererTests/      App-hosted GPU 测试
DigitalInkUITests/            UI 冒烟测试
Packages/InkCore/             引擎核心（Swift Package）
Scripts/                      构建、测试、真机、导出脚本
docs/plans/                   计划
docs/autodev/                 执行状态
docs/benchmarks/              性能基线
docs/qa/                      真机验收清单
```
