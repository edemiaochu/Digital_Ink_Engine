---
plan: docs/plans/2026-12-04-digital-ink-engine.md
plan_hash: 8b9482f9353553826571519107394eda28be366bf6c9dfe84b4d5ceb964dec6a
updated: 2026-12-04
status: running
current_stage: 1A
delivery: push-merge
---

# Auto Dev 执行状态

> 只记录执行控制信息。项目状态/日报放 `docs/ai-memory/`，过程知识放 `docs/devlog/`。

## 计划

- 路径：`docs/plans/2026-12-04-digital-ink-engine.md`
- 目标：iPad Apple Pencil 数字墨水引擎 Demo，按 P0–P5 完成输入、笔刷、Metal 增量渲染、编辑、持久化。
- 非目标：完整笔记应用、PDF/iCloud、像素擦除、笔刷编辑器、多笔迹组合。
- 总阶段数：28
- 最后同步：2026-12-04

## 阶段

| # | 阶段 | 状态 | 提交 | 验收证据 |
|---|---|---|---|---|
| 0 | 工程脚手架与验收基线 | done | 1b26403 | `./Scripts/check.sh` 通过；3 tests 0 failures；`run-device.sh` 安装启动成功；截图 `artifacts/screenshots/stage0-launch.png`；模拟器/真机导出 smoke 通过 |
| 1A | P0 输入与绘制基线 | in_progress | — | 13 个 InkCore 测试通过；模拟器 UI 冒烟通过；真机 build/install/launch 成功；已修复卡顿、尾笔飘与弧线内侧环影（子像素点坍缩为实心点），等待复测 |
| 1B | P0 轨迹录制、HUD 与 PencilKit 对照 | pending | — | — |
| 2A | P1 滤波与曲线拟合 | pending | — | — |
| 2B | P1 预测、回归与调参 | pending | — | — |
| 3 | P2 笔刷引擎 | pending | — | — |
| 4A | P3-A1 几何核心 | pending | — | — |
| 4B | P3-A2 缓冲、基准与后台 finalize | pending | — | — |
| 5 | P3-B1 Metal 基础管线 | pending | — | — |
| 6 | P3-B2 GPU 笔刷基础 | pending | — | — |
| 7 | P3-B3 GPU 笔刷进阶与 Metal-only 验收 | pending | — | — |
| 8 | P3-B4 分块缓存基础 | pending | — | — |
| 9 | P3-B5 脏区失效与跨 tile 合成 | pending | — | — |
| 10 | P3-B6 增量缓冲与画布视口 | pending | — | — |
| 11 | P3-B7 Tile LOD、Retina 与 120Hz | pending | — | — |
| 12 | P3-B8 HUD、延迟与规模性能 | pending | — | — |
| 13A | P4-A1 撤销/重做、空间索引与整笔橡皮擦 | pending | — | — |
| 13B | P4-A2 编辑 UI、集成与真机验收 | pending | — | — |
| 14 | P4-B 分段橡皮擦基础 | pending | — | — |
| 15 | P4-C 分段橡皮擦进阶 | pending | — | — |
| 16 | P4-D 套索选择 | pending | — | — |
| 17 | P4-E 变换、tile 失效与复制粘贴 | pending | — | — |
| 18 | P5-A1 文档容器与编解码 | pending | — | — |
| 19 | P5-A2 事务存储与崩溃注入 | pending | — | — |
| 20 | P5-A3 自动保存、journal 与恢复 | pending | — | — |
| 21 | P5-A4 迁移、废纸篓与文档 I/O | pending | — | — |
| 22 | P5-B1 多页与缩略图 | pending | — | — |
| 23 | P5-B2 规模性能、PencilKit 对照与最终验收 | pending | — | — |

## 自主决策

| 日期 | 阶段 | 决策 | 理由 |
|---|---|---|---|
| 2026-12-04 | 0 | XcodeGen 改用 Homebrew 2.49.0（pinned） | GitHub release 下载 120 秒超时（curl 28）；Homebrew 版本精确匹配 2.49.0，记录在 `docs/benchmarks/tooling.md` |
| 2026-12-04 | 0 | 测试 target 用 `GENERATE_INFOPLIST_FILE=YES`，移除无效的 `hostApplication` 键 | XcodeGen 2.49.0 不识别 hostApplication；由 target 依赖自动推导 TEST_HOST |
| 2026-12-04 | 0 | 真机自动安装使用已连接 iPad Pro 11 英寸第 2 代 | 当前 devicectl 显示 connected/booted |

## 阻塞

- 阶段：1A
- 现象 / 命令 / 错误：用户反馈“写多了有点卡，最后一笔位置有点飘”，随后反馈“画弧时内侧有环形阴影”。已修复：活动笔迹改 CAShapeLayer；估计属性不再改位置；子像素密集点坍缩为实心点而非描边圆环；路径按 0.75 pt 简化；后台导出 canvas-snapshot.png。
- 已尝试：13 个单元测试、Renderer 冒烟、UI 冒烟通过；真机 build/install/launch 成功；重新安装修复版本。
- 需要用户决定或提供：在 iPad 上画弧复测环影与卡顿；画完后切到后台（触发快照），回复“完成”。随后运行 `INK_DEVICE_ID=00008027-000C106C3A3A402E ./Scripts/export-metrics.sh --device`，检查 `canvas-snapshot.png` 与 `input-diagnostics.json`。

## Follow-ups

- 无

## 恢复说明

- 下一次从第 0 阶段继续。
- 开始前先核对：`git status -sb`、`git log --oneline -5`、本文件的阶段表。
