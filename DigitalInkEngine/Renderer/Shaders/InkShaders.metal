#include <metal_stdlib>
using namespace metal;

struct StrokeVertexIn {
    float2 position;
    float2 uv;
    float width;
    float pressure;
    float altitude;
    float azimuth;
};

struct StrokeVertexOut {
    float4 position [[position]];
    float2 uv;
    float width;
    float pressure;
    float altitude;
    float azimuth;
};

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

vertex StrokeVertexOut ink_vertex(
    uint vertexID [[vertex_id]],
    device const StrokeVertexIn *vertices [[buffer(0)]],
    constant float2 &pageSize [[buffer(1)]],
    constant float2 &pageOrigin [[buffer(2)]],
    constant float2 &pageScale [[buffer(3)]],
    constant float2 &pageTranslation [[buffer(4)]]
) {
    StrokeVertexIn v = vertices[vertexID];
    float2 viewPosition = v.position * pageScale + pageTranslation;
    float2 local = (viewPosition - pageOrigin) / pageSize;
    float2 ndc = float2(local.x * 2.0 - 1.0, 1.0 - local.y * 2.0);
    StrokeVertexOut result;
    result.position = float4(ndc, 0.0, 1.0);
    result.uv = v.uv;
    result.width = v.width;
    result.pressure = v.pressure;
    result.altitude = v.altitude;
    result.azimuth = v.azimuth;
    return result;
}

fragment float4 ink_fragment(
    StrokeVertexOut in [[stage_in]],
    constant float4 &color [[buffer(0)]],
    constant int &mode [[buffer(1)]],
    constant float &grain [[buffer(2)]]
) {
    if (mode == 1) {
        float noise = hash21(floor(in.position.xy * 0.55));
        if (noise < grain) {
            discard_fragment();
        }
        float shade = 0.85 + 0.15 * hash21(in.position.xy * 0.13);
        return float4(color.rgb * shade, color.a);
    }
    return color;
}

struct TileVertexIn {
    float2 position;
    float2 uv;
};

struct TileVertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex TileVertexOut tile_vertex(
    uint vertexID [[vertex_id]],
    device const TileVertexIn *vertices [[buffer(0)]]
) {
    TileVertexIn v = vertices[vertexID];
    TileVertexOut out;
    out.position = float4(v.position, 0.0, 1.0);
    out.uv = v.uv;
    return out;
}

fragment float4 tile_fragment(
    TileVertexOut in [[stage_in]],
    texture2d<float> tileTexture [[texture(0)]],
    sampler tileSampler [[sampler(0)]]
) {
    return tileTexture.sample(tileSampler, in.uv);
}
