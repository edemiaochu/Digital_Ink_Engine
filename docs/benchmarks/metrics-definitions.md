# 指标定义

| 指标 | 定义 | 采集方式 |
|---|---|---|
| FPS | 最近 180 个 `CADisplayLink` 间隔的倒数均值 | HUD / diagnostics JSON |
| 帧间隔 p95 | 最近 180 个 `CADisplayLink` 间隔的 95 分位 | HUD / diagnostics JSON |
| 帧间隔 max | 最近 180 个间隔的最大值 | diagnostics JSON |
| 丢帧 | 间隔 > 1.5 × 当前刷新率（120Hz 为 12.5 ms，60Hz 为 25 ms）的累计次数 | HUD / diagnostics JSON |
| 采样总数 | UIKit 回调中收到的触摸采样数（含 coalesced） | `InkInputPipeline.Diagnostics` |
| coalesced 批次 | 单次回调携带多于 1 个采样的次数 | `InkInputPipeline.Diagnostics` |
| 采样缺口 | 同一笔画内相邻接受采样间隔 > 50 ms 的次数；笔画之间不计 | `InkInputPipeline.beginStroke` 重置连续性 |
| 事件处理耗时 | `touchesBegan/Moved/Ended` 中从进入回调到更新活动笔迹 layer 的耗时；最近 120 次 p95 | HUD / diagnostics JSON |
| 采样率 | 接受采样数 / 首末采样时间跨度 | HUD / diagnostics JSON |
| 管线延迟近似 | `UITouch.timestamp` 到 `MTLDrawable.presentedTime` 的差值；不含面板扫描 | 阶段 9 实现 |
| GPU 工作耗时 | command buffer `GPUStartTime`/`GPUEndTime` | 阶段 9 实现 |

## Instruments 对比协议

1. 同一台 iPad、同一固定轨迹、同一 10 秒窗口。
2. 使用 Time Profiler + Metal System Trace（阶段 9 起）；关闭 Metal API Validation。
3. 运行 3 次，取中位数；HUD 与 Instruments 同一指标偏差 ≤ 15%。
4. 记录设备型号、系统版本、刷新率、热状态、低电量模式。

## 当前阶段（P0）说明

- HUD 与 diagnostics JSON 已实现；延迟近似与 GPU 时间待阶段 9。
- 50 ms 缺口只在同一笔画内统计，避免把两次书写之间的停顿算作丢采样。
- 拾笔时最后一段真实采样会被补画，属于 P0 已知限制；阶段 2B 用预测段缓解。
