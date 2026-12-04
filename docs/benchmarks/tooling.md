# 工具链固定记录

## XcodeGen

- 期望版本：2.49.0
- 官方 release：`https://github.com/yonaskolb/XcodeGen/releases/tag/2.49.0`
- 资产：`https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip`
- 资产 SHA-256：`ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53`
- `check.sh` 行为：
  1. 若存在 `tools/xcodegen/xcodegen`，优先使用本地二进制；
  2. 若存在 `tools/xcodegen/xcodegen.zip`，按上面的 SHA-256 校验；
  3. 否则使用 `PATH` 中的 `xcodegen`，并要求 `--version` 包含 `2.49.0`。

### 本次安装记录

- 2026-12-04：GitHub release 下载在 120 秒内未完成（curl exit 28），改用 Homebrew：
  ```bash
  brew install xcodegen
  brew pin xcodegen
  ```
- 实际版本：`xcodegen 2.49.0`（Homebrew stable 2.49.0，bottled）。
- 后续如重新安装，优先使用上面的 release 资产与 SHA-256，避免版本漂移。
