---
plan: docs/plans/2026-12-04-digital-ink-engine.md
plan_hash: 8b9482f9353553826571519107394eda28be366bf6c9dfe84b4d5ceb964dec6a
updated: 2026-12-04
status: running
current_stage: 12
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
| 1A | P0 输入与绘制基线 | done | 7cb7055 | 真机约 10 分钟 / 25 笔 / 21,840 采样；coalesced 10,474（最大 16）；同笔画 50ms 缺口 0；压力/方位角变化可见；无崩溃；环影/尾笔问题已记录 |
| 1B | P0 轨迹录制、HUD 与 PencilKit 对照 | done | 6b3b981 | HUD 120Hz（p95 8.34ms）；录制 17 笔/1,208 点/7.44s，回放使用原始点（偏差 0）；PencilKit 页可书写；用户确认完成 |
| 2A | P1 滤波与曲线拟合 | done | 5dcb99d | 29 个 InkCore 测试通过；Filter On/Off 真机对比用户确认 On 更好；汉字转折/短笔画保持；帧 p95 8.34ms；采样缺口 0 |
| 2B | P1 预测、回归与调参 | done | 3190c78 | 预测层无闪烁/拖尾；Tune 面板可用；录制 25 笔/1,471 点/13.39s，无预测点残留、无重叠；golden 测试通过；帧 p95 8.34ms |
| 3 | P2 笔刷引擎 | done | 1dd1b1e | 5 种笔刷用户确认可区分；压力/速度/倾斜测试通过；笔刷/宽度持久化（Preferences 证据）；帧 p95 8.34ms；Pencil 颗粒留阶段 6 |
| 4A | P3-A1 几何核心 | done | d8d126c | 54 个测试通过；增量=全量；圆角 cap/join、退化/急转弯、并发 snapshot；10k 点构建 17.4ms（模拟器） |
| 4B | P3-A2 缓冲、基准与后台 finalize | done | 541ffd5 | BufferLayout/GeometryGolden 通过；10k 真机 25.76ms；BackgroundMeshFinalizer 完成/取消/最新代次测试通过 |
| 5 | P3-B1 Metal 基础管线 | done | db03da4 | Metal 默认开启；用户确认正常；Metal/CG 包围盒误差 ≤2px；FPS 118.6、p95 8.34ms；高亮笔重叠条纹留阶段 6 |
| 6 | P3-B2 GPU 笔刷基础 | done | 4854593 | pressure/altitude/azimuth 顶点属性；BrushEngine 参数上传；GPU 笔刷布局测试 |
| 7 | P3-B3 GPU 笔刷进阶与 Metal-only 验收 | done | 4854593 | Pencil 颗粒；高亮笔 stencil 单次覆盖；GPUBrushMatrix 通过；用户确认继续 |
| 8 | P3-B4 分块缓存基础 | done | 6fb1c68 | 256pt tile 离屏渲染 + 透明合成；TileCacheTests 通过；用户确认无缺块/接缝；整页重建留阶段 9 |
| 9 | P3-B5 脏区失效与跨 tile 合成 | done | 待填 | 包围盒脏区只重建相交 tile；1pt guard band + UV 内缩；TileCacheTests 通过；用户确认 |
| 10 | P3-B6 增量缓冲与画布视口 | done | 8a52654 | ViewportTests/DynamicBufferTests 通过；视口锚点/边界/输入映射正确；活动/预测独立动态 buffer；用户确认 |
| 11 | P3-B7 Tile LOD、Retina 与 120Hz | done | 5abefc8 | 1x/2x/4x/8x/16x LOD、可见 tile、256MB 预算、矢量网格、2x 超采样 drawable；HUD 诊断；用户确认可写；清晰度主观问题记 follow-up |
| 12 | P3-B8 HUD、延迟与规模性能 | in_progress | — | — |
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
| 2026-12-06 | 1A | 50 ms 采样缺口只在同一笔画内统计 | 笔画之间停顿不是丢采样；`beginStroke()` 重置连续性 |
| 2026-12-06 | 1B | HUD 采样率改为最近 1 秒窗口 | 长时间空闲会把累计平均拉低，无法反映当前书写采样率 |
| 2026-12-06 | 1B | 快速直线抬笔补画最后一段真实采样，接受为 P0 限制 | 数据确认非重复绘制；阶段 2B 预测段缓解 |
| 2026-12-06 | 2A | One Euro 默认 minCutoff 2.0 / beta 0.02 | 用户反馈默认 1.0/0.007 过度平滑；降低低速平滑、提高高速响应 |
| 2026-12-06 | 2A | Catmull-Rom 仅在最大转角 < 35° 且点数 ≥ 4 时启用 | 保留汉字转折、钩和短笔画；平滑弧线仍启用拟合 |
| 2026-12-06 | 2A | 滤波开关偏好键改为 `ink.filterEnabled.v2` | 避免旧测试值导致新默认参数不生效 |
| 2026-12-06 | 2B | 预测层使用独立 CAShapeLayer，所有 path 更新禁用隐式动画 | 修复预测段被 Core Animation 平滑变形导致的拖尾 |
| 2026-12-06 | 2B | 抬笔后延迟到下一帧再清活动层 | 避免完成笔迹缓存尚未显示时出现一帧空白闪烁 |
| 2026-12-06 | 2B | 预测点只进入 PredictionBuffer，不写入 activeStroke/轨迹 | 预测数据不可持久化 |
| 2026-12-06 | 3 | `InkStroke.width` 表示 baseWidth × 用户倍数；BrushEngine 用 stroke.width/baseWidth 缩放 | 兼容已有轨迹与用户宽度设置 |
| 2026-12-06 | 3 | 压力统一归一化为 `touch.force / maximumPossibleForce` | 笔刷曲线以 0–1 压力为输入 |
| 2026-12-06 | 3 | Pencil 颗粒纹理延后到阶段 6 | CG 阶段先保证 5 笔刷宽度/透明度/压力差异，GPU 阶段实现纹理 |
| 2026-12-06 | 4B | 真机 10k 重建 25.76ms > 16ms，启用 BackgroundMeshFinalizer | 避免笔画结束时主线程几何重建造成掉帧；后续 Metal 路径使用该接口 |
| 2026-12-06 | 4B | Join 使用圆角扇面，未实现 Miter Limit | 默认圆角避免尖刺；Miter 留到需要时再补 |
| 2026-12-06 | 5 | Metal 默认开启，CG 作为回退 | 阶段 5 要求 Metal 主路径；用户可随时 Metal On/Off |
| 2026-12-06 | 5 | 完成笔迹网格按 UUID 缓存，活动/预测笔迹每次重建 | 阶段 5 先保证正确性；阶段 7 分块缓存/增量优化 |
| 2026-12-06 | 6 | 半透明笔刷用 stencil 单次覆盖（notEqual/replace，每笔唯一 reference） | 消除重叠三角形 alpha 加深；reference 超过 255 时回绕，长会话后续可改为分块重置 |
| 2026-12-06 | 6 | Pencil 颗粒在 fragment 用程序化 hash | 无需纹理资源即可验证 GPU 笔刷模式；后续可换纹理图集 |
| 2026-12-06 | 8 | Tile 256 pt，页坐标渲染，tile 纹理尺寸随边缘 tile 收缩 | 避免边缘 tile 拉伸；阶段 9 加 guard band |
| 2026-12-06 | 8 | 阶段 8 每次完成笔迹整页重建 tile | 先保证正确性；阶段 9 改包围盒脏区 |
| 2026-12-06 | 9 | 脏区 = 笔迹网格包围盒 +2pt 相交 tile；无固定上限 | 长笔迹跨多个 tile 时按实际覆盖数重建 |
| 2026-12-06 | 9 | Tile 渲染外扩 1pt，合成 UV 内缩 | 减少 tile 边界 AA 接缝和半透明重复混合 |
| 2026-12-06 | 10 | 视口使用 PageTransform（scale/translation），tile 纹理保持页坐标 | 缩放/平移只影响合成与输入映射，不重建 tile |
| 2026-12-06 | 10 | 活动/预测笔迹用 InkDynamicBuffer + MeshDiff 只上传后缀 | 避免每帧重新分配 MTLBuffer；预测 buffer 独立 |
| 2026-12-06 | 11 | 高 LOD 自适应缩小 tile（256/128/64 pt） | 保持 1024px 纹理，控制 256MB 预算 |
| 2026-12-06 | 11 | ≤100 笔或 zoom≥4 直绘矢量；drawable 2x 超采样 | 少量笔迹避免 tile 重采样、提升边缘质量；大量笔迹仍走 tile 缓存 |
| 2026-12-06 | 11 | MTKView MSAA 尝试失败后回滚 | 4x MSAA 破坏绘制；改用 drawable 超采样，先保证可写 |

## 阻塞

- 阶段：无
- 现象 / 命令 / 错误：无
- 已尝试：—
- 需要用户决定或提供：无

## Follow-ups

- 快速直线抬笔瞬间最后一段真实采样会补画（约 4 ms / 12 pt），用户已确认接受为 P0 限制，阶段 2B predicted touches 缓解。
- 笔画结束时的完成笔迹缓存合成偶发 ~45 ms 帧；阶段 3 分块缓存/Metal 解决。
- 阶段 2A 单次事件 max 28.8 ms，位于笔画结束缓存合成路径；阶段 2B 仍偶发 24–46 ms，阶段 3 优化。
- 阶段 2B：拖尾/闪烁已修复，用户确认。
- 阶段 3：Pencil 颗粒纹理留到阶段 6；当前用透明度/压力区分。
- 阶段 4B：BackgroundMeshFinalizer 已实现但尚未接入渲染路径；阶段 5/6 接入。
- 阶段 5：半透明笔刷网格重叠导致 Metal alpha 加深，阶段 6 已用 stencil 单次覆盖修复。
- 阶段 11：清晰度主观不如 Goodnotes；像素检查未见低分辨率放大，疑似 Ballpoint 过细/对比度低。待 Pen/Brush 粗线 A/B，再决定加粗默认笔刷或换抗锯齿方案。

## 恢复说明

- 下一次从第 0 阶段继续。
- 开始前先核对：`git status -sb`、`git log --oneline -5`、本文件的阶段表。
