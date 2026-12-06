#include <metal_stdlib>
using namespace metal;

struct StrokeVertexIn {
    float2 position;
    float2 uv;
    float width;
};

struct StrokeVertexOut {
    float4 position [[position]];
    float2 uv;
    float width;
};

vertex StrokeVertexOut ink_vertex(
    uint vertexID [[vertex_id]],
    device const StrokeVertexIn *vertices [[buffer(0)]],
    constant float2 &pageSize [[buffer(1)]]
) {
    StrokeVertexIn v = vertices[vertexID];
    float2 ndc = float2(
        (v.position.x / pageSize.x) * 2.0 - 1.0,
        1.0 - (v.position.y / pageSize.y) * 2.0
    );
    StrokeVertexOut result;
    result.position = float4(ndc, 0.0, 1.0);
    result.uv = v.uv;
    result.width = v.width;
    return result;
}

fragment float4 ink_fragment(
    StrokeVertexOut in [[stage_in]],
    constant float4 &color [[buffer(0)]]
) {
    return color;
}
