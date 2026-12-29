#ifndef EUROPA_FLOE_MOTION_INCLUDED
#define EUROPA_FLOE_MOTION_INCLUDED

#include "SubnauticaWaterCommon.hlsl"
float4 _FloeEye; // wave field origin, inverse wave patch size in metres
float4x4 _FloeVP;
TEXTURE2D(_FloeWaves);

float Hash21(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

float Noise(float2 p)
{
    float2 c = floor(p), f = frac(p);
    f = f * f * (3.0 - 2.0 * f);
    return lerp(lerp(Hash21(c), Hash21(c + float2(1,0)), f.x),
                lerp(Hash21(c + float2(0,1)), Hash21(c + 1), f.x), f.y);
}

float3 Wave(float2 xz)
{
    float range = distance(xz, _FloeEye.xz);
    float2 slope;
    return OceanSwell(xz, range, slope)
         + OceanChop(TEXTURE2D_ARGS(_FloeWaves, s_linear_repeat_sampler), xz * _FloeEye.w, range);
}

float WaterHeight(float2 xz)
{
    // Undo horizontal displacement before sampling the local crest.
    return Wave(xz - Wave(xz).xz).y;
}

// Shortest rotation from world up to the sampled normal, without shear.
float3 Tilt(float3 v, float3 up)
{
    float3 axis = float3(up.z, 0, -up.x);
    float3 turn = cross(axis, v);
    return v + turn + cross(axis, turn) / (1 + up.y);
}

struct FloeInput
{
    float3 position : POSITION;
    float3 normal : NORMAL;
    float4 tangent : TANGENT;
    float2 uv : TEXCOORD0;
    float2 support : TEXCOORD1;
};
struct FloeVertex
{
    float4 positionCS : SV_POSITION;
    float3 p : TEXCOORD0;
    float3 normal : TEXCOORD1;
    float4 tangent : TEXCOORD2;
    float2 uv : TEXCOORD3;
    float3 snow : TEXCOORD4;
};

FloeVertex FloePose(FloeInput i)
{
    float3 anchor = _FloeModel._m03_m13_m23;
    float2 dx = float2(_FloeSpan.x, 0);
    float west = Wave(anchor.xz - dx).y, east = Wave(anchor.xz + dx).y;
    float south = Wave(anchor.xz - dx.yx).y, north = Wave(anchor.xz + dx.yx).y;
    float3 motion = Wave(anchor.xz);
    motion.y = lerp((west + east + south + north) * 0.25, motion.y, 0.36);
    motion *= _FloeSpan.y;
    float3 up = normalize(float3((west-east) * _FloeSpan.y, 2 * dx.x, (south-north) * _FloeSpan.y));
    float3 relative = mul((float3x3)_FloeModel, i.position);
    float2 q = i.position.xz * _FloeSpan.w + _FloeSpan.z;
    float drift = Noise(q * _SnowScale * float2(0.63,1.36));
    float snow = smoothstep(0.23, 0.91, i.support.x + 0.22 * i.support.y + 0.45 * (drift - 0.5))
               * smoothstep(-0.05, 0.45, anchor.y + relative.y - _OceanWaterLevel) * _SnowCoverage;
    relative.y += _SnowDepth * snow * (0.44 + 1.08 * drift);
    FloeVertex o;
    o.p = anchor + motion + Tilt(relative, up);
    o.positionCS = TransformWorldToHClip(GetCameraRelativePositionWS(o.p));
    o.normal = Tilt(mul((float3x3)_FloeModel, i.normal), up);
    o.tangent = float4(Tilt(mul((float3x3)_FloeModel, i.tangent.xyz), up), i.tangent.w);
    o.uv = i.uv;
    o.snow = float3(q, snow);
    return o;
}

FloeVertex Top(FloeInput i)
{
    FloeVertex o = FloePose(i);
    float2 pos = FloeUV(o.p.xz) * 2 - 1;
    #if UNITY_UV_STARTS_AT_TOP
        pos.y = -pos.y;
    #endif
    o.positionCS = float4(pos,0.5,1);
    return o;
}
float4 Height(FloeVertex i) : SV_Target
{
    float y = i.p.y - _OceanWaterLevel;
    float h = y - WaterHeight(i.p.xz);
    // Max blending over both sides records the upper/lower surfaces
    // and how far each extends across the local wave in one draw.
    return float4(32 + y, 32 - y, smoothstep(-0.14,0,h), smoothstep(-0.14,0,-h));
}
#endif
