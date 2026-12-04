# Digital Ink Engine 开发技术路线

> 面向 iPad 的高性能数字墨水引擎技术设计\
> 技术栈：Swift、UIKit、Metal、Core Graphics\
> 文档版本：1.0

------------------------------------------------------------------------

## 1. 项目目标

构建一个面向 iPad 和 Apple Pencil 的原生数字墨水引擎（Digital Ink
Engine），重点解决书写延迟、笔迹平滑度、笔刷表现、增量渲染和笔迹编辑等问题。

### 1.1 核心目标

-   Apple Pencil 输入响应及时，尽可能降低端到端书写延迟。
-   利用 UIKit 提供的历史采样点和预测采样点，改善快速书写时的跟手性。
-   根据压力、倾斜角度、方位角、速度等输入属性动态生成笔迹。
-   支持钢笔、圆珠笔、铅笔、荧光笔和自定义笔刷。
-   使用 Metal 实现高效的笔迹增量渲染。
-   支持笔迹选择、橡皮擦、撤销/重做和持久化。
-   为后续 PDF、多页笔记和复杂文档能力预留扩展接口。

### 1.2 非目标

第一阶段不追求完整复刻 Goodnotes，也不优先实现完整笔记应用。重点是把 Ink
Engine 的输入、轨迹、笔刷、几何和渲染链路做扎实。

------------------------------------------------------------------------

## 2. 总体架构

建议采用分层、低耦合架构：

``` text
┌──────────────────────────────────────────────┐
│                 Application                  │
│       Canvas View / Tool UI / Document UI     │
└──────────────────────┬───────────────────────┘
                       │
┌──────────────────────▼───────────────────────┐
│               Interaction Layer              │
│       Eraser / Lasso / Undo / Transform       │
└──────────────────────┬───────────────────────┘
                       │
┌──────────────────────▼───────────────────────┐
│               Document Engine                │
│       Stroke Store / Page / Persistence      │
└──────────────────────┬───────────────────────┘
                       │
┌──────────────────────▼───────────────────────┐
│               Metal Renderer                 │
│       Incremental Draw / Cache / Compositing  │
└──────────────────────┬───────────────────────┘
                       │
┌──────────────────────▼───────────────────────┐
│                Geometry Engine               │
│       Stroke Mesh / Join / Cap / Tessellation │
└──────────────────────┬───────────────────────┘
                       │
┌──────────────────────▼───────────────────────┐
│                 Brush Engine                 │
│       Pen Model / Pressure / Tilt / Texture   │
└──────────────────────┬───────────────────────┘
                       │
┌──────────────────────▼───────────────────────┐
│             Signal Processing                │
│       Filtering / Smoothing / Prediction     │
└──────────────────────┬───────────────────────┘
                       │
┌──────────────────────▼───────────────────────┐
│                  Input Layer                 │
│       UITouch / Pencil / Coalesced / Predicted│
└──────────────────────────────────────────────┘
```

### 2.1 模块职责

  模块                主要职责                   关键技术
  ------------------- -------------------------- ---------------------------
  Input Layer         获取 Pencil 和触摸输入     UIKit、UITouch
  Signal Processing   轨迹滤波、平滑和预测       One Euro Filter、曲线拟合
  Brush Engine        将输入属性映射为笔刷效果   压力曲线、速度响应、纹理
  Geometry Engine     将中心线转换为可渲染几何   Stroke Mesh、Join、Cap
  Metal Renderer      GPU 绘制、缓存和合成       Metal、MTKView
  Document Engine     笔迹数据和文档管理         Codable、文件持久化
  Interaction Layer   编辑和交互                 空间索引、命中测试

------------------------------------------------------------------------

## 3. 技术选型

### 3.1 平台与语言

-   **Swift**：核心业务和数据模型。
-   **UIKit**：触摸事件、手势、视图生命周期。
-   **Metal**：高性能笔迹渲染。
-   **MetalKit / MTKView**：Metal 渲染视图管理。
-   **Core Graphics**：原型验证、路径辅助和对照渲染。
-   **simd**：向量、矩阵和几何计算。
-   **XCTest**：单元测试与性能测试。

### 3.2 为什么不直接把 PencilKit 作为最终引擎

PencilKit 提供了成熟的数字墨水
API，适合快速验证输入体验和建立性能基线。但如果产品需要完全控制笔刷模型、笔迹几何、渲染管线、数据格式和编辑行为，自研
UIKit + Metal 引擎会有更大的控制空间。

建议保留 PencilKit
作为基准实现（Benchmark），用同一设备、同一输入轨迹对比自研引擎的延迟、平滑度、帧率和资源占用。

需要注意：不能仅凭 API
层面的差异就断言某一方案在所有场景下必然更快。最终应以真实设备测量结果为准。

------------------------------------------------------------------------

## 4. Input Layer：输入采集

输入层负责从 UIKit 获取触摸数据，并尽可能保留原始采样信息。

### 4.1 采集属性

建议将每个采样点统一转换为引擎内部的数据结构：

``` swift
struct InkInputPoint {
    var position: SIMD2<Float>
    var timestamp: TimeInterval
    var force: Float
    var altitude: Float
    var azimuth: Float
    var estimatedProperties: UITouch.Properties
}
```

核心属性：

-   `location`：触点位置。
-   `timestamp`：采样时间。
-   `force`：压力值。
-   `altitudeAngle`：Apple Pencil 与屏幕之间的倾斜角。
-   `azimuthAngle`：笔尖方向。
-   `estimationUpdateIndex` / estimated
    properties：处理可能延迟修正的输入属性。

### 4.2 Coalesced Touches

快速移动时，系统可能在一次事件回调中积累多个采样点。应通过
`coalescedTouches(for:)`
获取这些历史点，而不是只使用当前回调中的单个点。

示意代码：

``` swift
override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard let touch = touches.first else { return }

    let samples = event?.coalescedTouches(for: touch) ?? [touch]

    for sample in samples {
        inputPipeline.append(sample)
    }

    if let predicted = event?.predictedTouches(for: touch) {
        inputPipeline.updatePrediction(predicted)
    }
}
```

### 4.3 Predicted Touches

预测点可以让画面提前显示用户可能继续移动到的位置，从而降低主观延迟。但预测结果不是最终输入：

1.  将预测点作为临时数据绘制。
2.  真实采样点到达后，撤销或覆盖对应预测段。
3.  使用真实数据重新生成最终笔迹。

预测点不能直接写入最终持久化笔迹，否则会出现笔迹偏移或尾部抖动。

------------------------------------------------------------------------

## 5. Signal Processing：轨迹处理

输入采样点通常存在噪声、采样间隔不均匀和快速运动抖动，需要在视觉平滑与输入延迟之间取得平衡。

### 5.1 滤波策略

建议先实现 One Euro Filter。

One Euro Filter
是一种自适应低通滤波器：低速时加强平滑，高速时降低滤波强度，以减少快速书写时的跟手延迟。

可以将位置、压力等属性分别滤波，避免所有属性共用同一组参数。

Kalman Filter 可作为后续实验选项，但不建议一开始就把系统设计复杂化。

### 5.2 曲线拟合

可按阶段采用以下策略：

-   初期：线段连接，先打通输入到渲染链路。
-   第二阶段：Catmull-Rom 曲线，改善点间连续性。
-   后续：三次 Bezier 或基于速度的自适应曲线拟合。

曲线拟合不能只追求视觉圆滑。过度平滑会改变笔迹形状，尤其会损害汉字转折、短笔画和快速勾画的细节。

### 5.3 预测与修正

建议将数据分成两条路径：

-   **Committed Path**：由真实输入构成，可持久化。
-   **Predicted Path**：临时预测结果，只用于即时显示。

真实数据到达时，更新 committed path，并清除失效的预测部分。

------------------------------------------------------------------------

## 6. Brush Engine：笔刷引擎

笔刷引擎将输入点转换为具有视觉特征的笔迹参数。

### 6.1 统一笔刷输入

``` swift
struct BrushSample {
    var position: SIMD2<Float>
    var timestamp: TimeInterval
    var pressure: Float
    var altitude: Float
    var azimuth: Float
    var velocity: Float
}
```

### 6.2 笔刷参数

``` swift
struct BrushConfiguration {
    var baseWidth: Float
    var minWidth: Float
    var maxWidth: Float
    var opacity: Float
    var pressureResponse: Float
    var velocityResponse: Float
    var tiltResponse: Float
    var smoothing: Float
}
```

### 6.3 笔刷类型

  笔刷     主要表现             关键参数
  -------- -------------------- ----------------------------
  圆珠笔   线宽相对稳定         基础宽度、轻微压力响应
  钢笔     粗细变化明显         压力曲线、笔尖方向
  铅笔     颗粒和纹理           纹理贴图、透明度、随机扰动
  荧光笔   半透明、较宽         宽度、混合模式、透明度
  毛笔     粗细和方向变化明显   压力、速度、倾斜、方向

### 6.4 压力映射

不要简单地将压力线性映射为线宽。可以使用可配置曲线：

\[ w(p)=w\_{`\min`{=tex}}+(w\_{`\max`{=tex}}-w\_{`\min`{=tex}})f(p) \]

其中：

-   \(p\) 为归一化压力。
-   (f(p)) 为压力响应曲线。
-   (w\_{`\min`{=tex}})、(w\_{`\max`{=tex}}) 为笔刷宽度范围。

不同笔刷应有不同的响应曲线。

------------------------------------------------------------------------

## 7. Geometry Engine：笔迹几何

几何引擎将经过处理的中心线转换为 GPU 可以绘制的三角形网格。

### 7.1 中心线扩展

对每个采样点，根据局部切线计算法线，再沿法线方向扩展半个笔宽：

\[ P_L=P+`\frac{w}{2}`{=tex}N \]

\[ P_R=P-`\frac{w}{2}`{=tex}N \]

其中：

-   (P)：中心线点。
-   (N)：单位法线。
-   (w)：当前笔宽。
-   (P_L)、(P_R)：左右边界点。

相邻边界点组成三角形带（Triangle Strip）。

### 7.2 Join 与 Cap

必须处理以下情况：

-   **Join**：相邻线段连接处。
-   **Cap**：笔迹起点和终点。
-   **Miter Limit**：限制尖角连接过度延伸。
-   **Self-intersection**：急转弯或复杂路径造成的自交。
-   **Degenerate Segment**：重复点或极短线段。

建议先实现 Round Cap 和 Round Join，再补充 Bevel、Miter 等样式。

### 7.3 增量几何更新

书写过程中不要每次都重新计算整条笔迹。

建议：

1.  保留最近一段尚未稳定的控制点。
2.  新输入到达时，只更新末端几何。
3.  稳定的历史几何写入持久 GPU Buffer 或缓存。
4.  笔迹结束时执行一次完整收尾和几何校正。

------------------------------------------------------------------------

## 8. Metal Renderer：GPU 渲染

渲染层负责将笔迹几何高效绘制到屏幕。

### 8.1 关键组件

-   `MTKView`：承载 Metal 绘制。
-   `MTLDevice`：GPU 设备。
-   `MTLCommandQueue`：命令队列。
-   `MTLRenderPipelineState`：渲染管线状态。
-   `MTLBuffer`：笔迹顶点和索引数据。
-   `MTLTexture`：纹理、图层缓存。
-   `MTLCommandBuffer`：每帧 GPU 命令。

### 8.2 渲染策略

建议采用增量渲染，而不是每帧重绘全部历史笔迹：

-   已完成笔迹：进入静态缓存。
-   当前笔迹：单独增量更新。
-   预测笔迹：单独临时绘制。
-   页面缩放或缓存失效：按需重建缓存。

### 8.3 帧循环

``` text
Input Event
    │
    ▼
Append Raw Samples
    │
    ▼
Filter / Fit Curve
    │
    ▼
Generate Brush Parameters
    │
    ▼
Update Stroke Mesh
    │
    ▼
Upload Changed Buffer Range
    │
    ▼
Metal Render Pass
    │
    ▼
Present Drawable
```

### 8.4 性能注意事项

-   避免每个触摸采样点都创建大量临时对象。
-   使用连续内存和可复用 Buffer。
-   尽量减少 CPU-GPU 数据传输。
-   对静态内容做纹理缓存或分块缓存。
-   避免在主线程执行复杂几何计算。
-   控制透明图层和过度绘制。
-   对高分辨率屏幕注意 Retina 像素尺寸与逻辑点尺寸的换算。

------------------------------------------------------------------------

## 9. Document Engine：笔迹数据与文档

笔迹数据应保存输入和笔刷语义，而不仅仅保存最终三角形网格。这样才能支持缩放、编辑、换笔刷和高分辨率重渲染。

### 9.1 数据模型建议

``` swift
struct InkStroke {
    var id: UUID
    var brushID: String
    var colorRGBA: SIMD4<Float>
    var width: Float
    var points: [InkPoint]
    var transform: simd_float3x3
}

struct InkPoint {
    var x: Float
    var y: Float
    var timestamp: Double
    var pressure: Float
    var altitude: Float
    var azimuth: Float
}
```

生产实现中，建议根据序列化方案使用稳定的数据类型，不要直接假设所有 SIMD
类型都能无缝 Codable。

### 9.2 持久化

第一阶段可使用 Codable + 文件存储。后续根据文档规模升级为：

-   页面级数据文件。
-   笔迹分块存储。
-   缩略图和渲染缓存。
-   版本号与迁移机制。
-   自动保存和崩溃恢复。

### 9.3 坐标系统

需要明确区分：

-   屏幕坐标（UIKit points）。
-   页面坐标（文档逻辑坐标）。
-   纹理坐标（GPU pixels）。
-   世界/变换坐标（缩放、平移、旋转后的坐标）。

所有笔迹应存储在页面坐标系中，避免把屏幕坐标直接持久化。

------------------------------------------------------------------------

## 10. Interaction Layer：笔迹编辑

建议在基础书写稳定后再实现复杂编辑功能。

### 10.1 功能顺序

1.  撤销 / 重做。
2.  笔迹级橡皮擦。
3.  像素级橡皮擦（如产品需要）。
4.  套索选择。
5.  笔迹移动、缩放和旋转。
6.  多笔迹组合和复制粘贴。

### 10.2 橡皮擦

笔迹级橡皮擦可以先做几何命中测试：判断橡皮擦轨迹是否与笔迹中心线或笔迹网格相交。

如果需要擦除笔迹的一部分，则需要将原始笔迹切分为多个子笔迹，并重新生成对应几何。

### 10.3 空间索引

笔迹数量增大后，不应逐条扫描所有笔迹。可以使用 Uniform Grid、R-Tree 或
BVH 等空间索引加速命中测试和局部重绘。

------------------------------------------------------------------------

## 11. 推荐工程目录

``` text
DigitalInkEngine/
├── App/
│   ├── InkDemoApp.swift
│   └── CanvasDemoViewController.swift
├── Packages/
│   └── InkCore/
│       ├── Sources/
│       │   ├── Input/
│       │   │   ├── PencilInputView.swift
│       │   │   └── InkInputPoint.swift
│       │   ├── Signal/
│       │   │   ├── OneEuroFilter.swift
│       │   │   └── CurveFitter.swift
│       │   ├── Brush/
│       │   │   ├── Brush.swift
│       │   │   └── BrushConfiguration.swift
│       │   ├── Geometry/
│       │   │   ├── StrokeMeshBuilder.swift
│       │   │   └── StrokeTessellator.swift
│       │   ├── Renderer/
│       │   │   ├── InkRenderer.swift
│       │   │   ├── InkShaders.metal
│       │   │   └── RenderCache.swift
│       │   ├── Document/
│       │   │   ├── InkStroke.swift
│       │   │   └── InkDocument.swift
│       │   └── Interaction/
│       │       ├── Eraser.swift
│       │       └── LassoTool.swift
│       └── Tests/
│           ├── FilterTests.swift
│           ├── GeometryTests.swift
│           └── PerformanceTests.swift
└── Resources/
    └── Textures/
```

------------------------------------------------------------------------

## 12. 分阶段开发计划

  --------------------------------------------------------------------------------------
  阶段              工作内容                    验收标准               预估
  ----------------- --------------------------- ---------------------- -----------------
  P0                UIKit                       Pencil 可连续书写      约 1 周
                    输入采集、基本线段绘制

  P1                Coalesced /                 快速书写轨迹稳定       约 1--2 周
                    Predicted、滤波、曲线拟合

  P2                压力、倾斜、多种笔刷        不同笔刷有明显差异     约 1--2 周

  P3                Stroke Mesh、Metal 增量渲染 长时间书写仍保持流畅   约 1--2 周

  P4                橡皮擦、套索、撤销重做      基本编辑闭环           约 2 周

  P5                文档持久化、多页和缓存      可保存、加载和恢复     约 2--3 周
  --------------------------------------------------------------------------------------

以上是单人熟悉 iOS / Metal
开发情况下的粗略估算，实际周期取决于笔刷复杂度、设备覆盖范围和产品验收标准。

------------------------------------------------------------------------

## 13. 性能测试与验收

不要只用"感觉流畅"作为验收标准。应建立可重复的测试轨迹和性能指标。

### 13.1 建议指标

  指标                       测量目的
  -------------------------- ------------------------
  Input-to-Display Latency   输入到屏幕显示的延迟
  Frame Time                 单帧 CPU / GPU 耗时
  FPS / Frame Pacing         帧率及帧时间稳定性
  Dropped Frames             丢帧情况
  CPU Usage                  CPU 占用
  GPU Usage                  GPU 占用
  Memory                     内存使用和增长趋势
  Stroke Point Throughput    单位时间处理采样点数量

### 13.2 测试场景

-   慢速直线。
-   快速直线。
-   小半径连续圆弧。
-   高频急转弯。
-   连续书写大量汉字。
-   长时间连续书写。
-   多层荧光笔叠加。
-   高缩放倍率和页面平移。
-   大量历史笔迹同时显示。

### 13.3 测试方法

-   使用固定轨迹回放，保证不同版本之间可比较。
-   在真实 iPad 和 Apple Pencil 上进行端到端测试。
-   使用 Instruments 检查 CPU、GPU、内存和主线程阻塞。
-   记录设备型号、系统版本、刷新率和测试条件。
-   将 PencilKit 实现作为同设备对照组。

------------------------------------------------------------------------

## 14. PencilKit 对照实验

建议先用 PencilKit 快速搭建一份基准
Demo，再用自研引擎实现相同交互和轨迹。

对照维度：

  维度       PencilKit             自研 Ink Engine
  ---------- --------------------- ---------------------
  输入采集   系统框架管理          自行采集 UIKit 输入
  轨迹处理   系统内部实现          自定义滤波与拟合
  笔刷模型   系统提供的 Ink 类型   完全自定义
  几何生成   系统内部实现          自定义 Stroke Mesh
  渲染管线   系统管理              自定义 Metal
  数据结构   PKDrawing 等          自定义数据格式
  可控性     API 范围内            高
  开发成本   较低                  较高

实验时应使用同一台设备、同一条轨迹、相同屏幕刷新条件，并分别记录延迟、帧时间、轨迹偏差、CPU/GPU
占用和内存。

------------------------------------------------------------------------

## 15. 主要技术风险

  风险                       影响                 应对方式
  -------------------------- -------------------- ------------------------
  预测点与真实点衔接不自然   笔迹尾部跳动         预测层与真实层分离
  滤波过强                   延迟增大、细节丢失   自适应滤波并做轨迹回放
  曲线过度平滑               汉字转折失真         根据速度和曲率自适应
  Mesh 急转弯异常            尖刺、自交           Join 限制、局部重建
  GPU 上传过多               帧时间上升           增量 Buffer 更新
  静态缓存失效频繁           重绘成本高           分块缓存和失效区域管理
  文档坐标混乱               缩放后笔迹错位       统一页面坐标系
  长文档内存增长             卡顿或崩溃           分页加载、缓存淘汰

------------------------------------------------------------------------

## 16. 第一周建议任务

第一周不要急于实现复杂笔刷。建议先完成一个最小可运行闭环：

1.  创建 iPad UIKit 工程。
2.  实现支持 Apple Pencil 的自定义 Canvas View。
3.  采集 `UITouch` 的位置、时间、压力和倾斜属性。
4.  接入 `coalescedTouches(for:)`。
5.  使用 Core Graphics 或 Metal 绘制基础笔迹。
6.  将输入点保存为可回放数据。
7.  实现固定轨迹回放和基础性能统计。
8.  创建 PencilKit 对照页面。

**第一周交付物：** 一个可以在真实 iPad 上使用 Apple Pencil
连续书写、录制轨迹、回放轨迹并观察性能的 Demo。

------------------------------------------------------------------------

## 17. 参考 API 与资料

建议优先查阅 Apple 官方文档：

-   UIKit `UITouch`
-   UIKit `UIEvent`
-   `coalescedTouches(for:)`
-   `predictedTouches(for:)`
-   PencilKit `PKCanvasView`
-   PencilKit `PKDrawing`
-   PencilKit `PKStroke`
-   Metal Programming Guide
-   MetalKit `MTKView`
-   Instruments：Time Profiler、Metal System Trace、Allocations

------------------------------------------------------------------------

## 18. 关键设计原则

1.  **输入数据与渲染数据分离。**
    原始采样点应保留，滤波和预测结果不能覆盖原始数据。
2.  **预测数据不可持久化。**
    预测只服务于即时显示，最终笔迹必须由真实输入确认。
3.  **笔迹语义优先于最终网格。**
    保存中心线、压力和笔刷参数，网格作为可重建的渲染产物。
4.  **增量更新优先于全量重绘。**
    书写中的笔迹和历史笔迹应采用不同更新策略。
5.  **性能必须实测。** 不要根据框架名称或主观感觉判断延迟和流畅度。
6.  **先完成最小闭环，再逐步增加复杂度。**
    输入、显示、保存、回放是整个引擎最重要的基础链路。
