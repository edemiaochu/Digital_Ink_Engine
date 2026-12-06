# 几何公式与阶段 4A 基线

## 输入

- `n` 个 `BrushSample`：页面坐标 `p_i`、笔宽 `w_i`。
- 默认 `capSegments = 8`、`joinSegments = 6`、`joinThreshold = 0.2 rad`。

## 顶点与索引

- 基础顶点：每个采样点左右各 1 个，`2n`。
- 段三角形：每段 2 个三角形、6 个索引；共 `6(n-1)`。
- 圆角 Cap：首尾各 1 个中心 + `capSegments+1` 个弧点；每 cap `3 × capSegments` 索引。
- 圆角 Join：每个转角超过阈值的内部点，1 个中心 + `joinSegments+1` 个弧点；`3 × joinSegments` 索引。
- 单点笔迹：中心 + `2 × capSegments + 1` 个圆周点；`3 × 2 × capSegments` 索引。
- 包围盒：所有顶点 min/max；圆角 cap 使端点外扩 `w/2`。

## 法线与偏移

对点 `i`：

```text
tangent_i = normalize(p_{i+1} - p_{i-1})   // 端点用单侧
normal_i  = (-tangent_i.y, tangent_i.x)
L_i       = p_i + normal_i * w_i / 2
R_i       = p_i - normal_i * w_i / 2
```

增量追加新点时，会重新计算前一个点的法线并更新其左右顶点，保持居中法线；已完成的段/join 索引不需要重建。

## 阶段 4A 测试结果

- `StrokeMeshBuilderTests`：直线、单点、重复点、急转弯、确定性。
- `JoinCapTests`：圆角 cap 外扩、转角 join 顶点增加、极锐角索引有效。
- `IncrementalMeshTests`：增量与全量重建逐顶点/索引一致；旧快照不被后续 append 修改；并发 snapshot 不崩溃；10k 点构建。
- 10,000 点正弦路径构建（模拟器）：**17.4–18.4 ms**（`MESH_10K_SECONDS` / `GEOMETRY_10K_MS`）。
- 10,000 点正弦路径构建（iPad Pro 11 英寸第 2 代真机）：**25.76 ms**，超过 16 ms 阈值。
- 因真机 10k 重建超过 16 ms，S4-7 触发：已实现 `BackgroundMeshFinalizer`（后台串行队列、generation 取消、主线程回调），并通过完成/取消/最新代次测试。
- 线程模型：`NSLock` 保护 append/finalize/snapshot；snapshot 返回值类型，后台可安全读取。
- 缓冲：`StrokeVertexLayout` 提供 stride/offset；`reserveCapacity(sampleCount:)` 预留 samples/vertices/indices 容量，`bufferStats()` 可验证容量不收缩。

## 已知限制

- Join 使用圆弧扇面填充，不区分内外侧；半透明笔刷在 join 处可能重复覆盖，阶段 6 GPU 笔刷会用模板/单次覆盖或更精细的 join 处理。
- Miter Limit 未实现；默认圆角连接，避免尖刺。
- 终点/起点 cap 在 `finalize` 时追加，书写中的中间 snapshot 不含 cap。
