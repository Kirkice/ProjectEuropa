Shader "Europa/Vent Plumes"
{
    Properties
    {
        _VentDensity("Mineral extinction", Range(0, 3)) = 1.55
        _VentMineralLight("Warm mineral radiance", Range(0, 3)) = 1.2
    }

    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+1" "RenderType"="Transparent" }
        Pass
        {
            Name "Black smoker"
            Tags { "LightMode"="ForwardOnly" }
            // The exit face can be behind a rock while the column is in front of it.
            // Test the entire ray interval against camera depth in Frag instead.
            Cull Front
            ZWrite Off
            ZTest Always
            Blend One OneMinusSrcAlpha

            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag

            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Random.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "SubnauticaWaterCommon.hlsl"

            TEXTURE3D(_VentNoise);
            CBUFFER_START(UnityPerMaterial)
                float4 _VentOutlet; // absolute chimney lip, phase seed
                float4 _VentFlow;   // seconds, column height, distance fade, detail
                float _VentDensity;
                float _VentMineralLight;
            CBUFFER_END

            static const float2 current = float2(0.16, 0.045);
            static const float3 baseOffset = float3(0, -0.12, 0);

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionRWS : TEXCOORD0;
                float4 mote : TEXCOORD1; // ellipse coordinates, heat, opacity; zero for the volume
            };

            float ProxyRadius(float h) { return 0.48 + 0.27 * h; }

            Varyings Vert(uint id : SV_VertexID)
            {
                Varyings o = (Varyings)0;
                float3 p = GetCameraRelativePositionWS(_VentOutlet.xyz);
                if (id < 36u)
                {
                    // Closed, tapered proxy, sheared downstream. Only its far faces draw,
                    // including when the camera passes through the column.
                    static const uint indices[36] = {
                        0,1,2, 0,2,3,  4,6,5, 4,7,6,
                        0,4,5, 0,5,1,  1,5,6, 1,6,2,
                        2,6,7, 2,7,3,  3,7,4, 3,4,0
                    };
                    static const float2 ring[4] = { float2(-1,-1), float2(1,-1), float2(1,1), float2(-1,1) };
                    uint corner = indices[id];
                    float h = corner < 4u ? 0.0 : _VentFlow.y;
                    p += baseOffset;
                    p.y += h;
                    p.xz += current * h + ring[corner & 3u] * ProxyRadius(h);
                }
                else
                {
                    uint seed = (id / 3u) * 5u;
                    float heat = Hash(seed);
                    float age = frac(Hash(seed + 1u) + _VentOutlet.w + _VentFlow.x * lerp(0.14, 0.34, heat));
                    float h = age * lerp(2.0, 5.5, Hash(seed + 2u));
                    float a = TWO_PI * (Hash(seed + 3u) + _VentOutlet.w + age * 0.62);
                    float s, c;
                    sincos(a, s, c);
                    p.y += h;
                    p.xz += current * (h * h / _VentFlow.y) + float2(c, s) *
                        ((0.18 + 0.29 * h) * lerp(0.55, 1.35, Hash(seed + 4u)));
                    float depth = dot(p - GetCurrentViewPosition(), GetViewForwardDir());
                    float opacity = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.34, 1.0, age));
                    opacity *= smoothstep(0.35, 1.3, depth) * _VentFlow.w;
                    if (opacity <= 0.0)
                    {
                        o.positionCS = float4(2, 2, 2, 1);
                        return o;
                    }
                    // Counterclockwise in view XY to survive front-face culling.
                    static const float2 corners[3] = { float2(0,2), float2(-1.732051,-1), float2(1.732051,-1) };
                    float2 uv = corners[id % 3u];
                    float pixel = 2.0 * _ScreenSize.w * (IsPerspectiveProjection() ? depth : 1.0) / abs(UNITY_MATRIX_P[1][1]);
                    float size = min(0.05, clamp(lerp(0.013, 0.032, heat), 1.8 * pixel, 7.0 * pixel));
                    p += mul((float3x3)UNITY_MATRIX_I_V, float3(uv * float2(0.75, 1.15) * size, 0));
                    o.mote = float4(uv, heat, opacity);
                }
                o.positionRWS = p;
                o.positionCS = TransformWorldToHClip(p);
                return o;
            }

            float4 SidePlanes(float3 p)
            {
                float2 d = p.xz - current * p.y;
                return float4(d, -d) - ProxyRadius(p.y);
            }

            // Signed distances are linear along the ray. The last entering plane gives
            // the near intersection; all six fractions vanish for an eye inside.
            float EntryFraction(float3 start, float3 end)
            {
                float4 sides = max(0.0, SidePlanes(start));
                float4 t = sides / max(1e-5, sides - SidePlanes(end));
                float2 caps = max(0.0, float2(-start.y, start.y - _VentFlow.y));
                float2 u = caps / max(1e-5, caps + float2(end.y, _VentFlow.y - end.y));
                return max(max(u.x, u.y), max(max(t.x, t.y), max(t.z, t.w)));
            }

            float4 Eddies(float3 p)
            {
                return SAMPLE_TEXTURE3D_LOD(_VentNoise, s_linear_repeat_sampler, p / 32.0, 0) - 0.5;
            }

            // Density per metre, and local concentration for self-shading.
            float2 Suspension(float3 p, float travel)
            {
                float h = p.y;
                float age = h / _VentFlow.y;
                float radius = 0.245 + 0.157 * h;
                float2 r = (p.xz - current * (h * age)) / radius;
                float3 q = float3(r.x, h * (1.4 - 0.022 * h) - travel, r.y);
                q.xz += _VentOutlet.w * float2(19.0, 31.0);
                float4 roll = Eddies(q);
                float4 curl = Eddies(q.yzx * 2.63 + roll.xyz + float3(-0.29 * travel, 0, 0));
                r += roll.xy * 1.16 + curl.xy * 0.42;
                float body = saturate(1.0 - dot(r, r) + roll.z * 0.94 + curl.z * 0.58);
                body *= saturate(0.85 + roll.w + curl.w * 0.65);
                float envelope = saturate(10.0 * h) * (1.0 - smoothstep(0.48, 1.0, age));
                float2 side = abs(p.xz - current * h);
                envelope *= saturate((ProxyRadius(h) - max(side.x, side.y)) / (0.32 * radius));
                return float2(body * envelope / radius, body);
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float3 forward = GetViewForwardDir();
                float3 dir = -GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float toRay = rcp(dot(dir, forward));
                float exitDist = dot(i.positionRWS - GetCurrentViewPosition(), forward) * toRay;
                float3 eye = GetAbsolutePositionWS(i.positionRWS - dir * exitDist);
                float raw = LoadCameraDepth(uint2(i.positionCS.xy));
                float sceneDepth = IsPerspectiveProjection() ? LinearEyeDepth(raw, _ZBufferParams)
                    : LinearEyeDepthOrtho(raw, _ProjectionParams.y, _ProjectionParams.z);
                float limit = sceneDepth * toRay;
                float3 color;
                float alpha, hit;
                [branch] if (i.mote.w > 0.0)
                {
                    hit = exitDist;
                    float radial = saturate(1.0 - dot(i.mote.xy, i.mote.xy));
                    alpha = radial * radial * i.mote.w * saturate((limit - hit) / 0.12);
                    color = lerp(float3(0.42,0.065,0.008), float3(1.65,0.71,0.17), i.mote.z) * _VentMineralLight;
                }
                else
                {
                    float3 localEye = eye - (_VentOutlet.xyz + baseOffset);
                    float entry = exitDist * EntryFraction(localEye, localEye + dir * exitDist);
                    float span = min(limit, exitDist) - max(entry, _ProjectionParams.y * toRay);
                    if (span <= 0.0) discard;
                    float begin = min(limit, exitDist) - span;
                    int steps = int(10.0 + _VentFlow.w * 10.0 + abs(dir.y) * 8.0);
                    float jitter = InterleavedGradientNoise(i.positionCS.xy, 0);
                    float travel = _VentFlow.x * lerp(1.22, 1.66, _VentOutlet.w);
                    // Bias axial rays toward the narrow, fast-moving foot of the jet.
                    float bias = 0.8 * dir.y * saturate(span / 7.0);
                    float3 moment = 0.0;
                    [loop] for (int k = 0; k < steps; ++k)
                    {
                        float u = (k + jitter) / steps;
                        float t = begin + span * u * (1.0 + bias * (u - 1.0));
                        float2 sampleData = Suspension(localEye + dir * t, travel);
                        float weight = sampleData.x * (1.0 + bias * (2.0 * u - 1.0));
                        moment += float3(1.0, t, sampleData.y) * weight;
                    }
                    if (moment.x <= 0.0001) discard;
                    hit = moment.y / moment.x;
                    float opticalDepth = moment.x * (span / steps) * _VentDensity;
                    alpha = 0.92 * (1.0 - exp(-opticalDepth)) * lerp(0.22, 1.0, smoothstep(0.2, 2.5, hit));
                    float fringe = 1.0 - saturate(moment.z / moment.x);
                    float3 p = eye + dir * hit;
                    color = float3(0.00045,0.00075,0.0015) + float3(0.004,0.008,0.016) * (fringe * fringe);
                    color += OceanLampColor * (OceanLampIntensity(p) * (0.014 + 0.09 * fringe));
                    color += float3(0.093,0.022,0.003) * (_VentMineralLight * exp(-1.9 * (p.y - _VentOutlet.y)));
                }
                alpha *= _VentFlow.z;
                if (alpha < 0.001) discard;
                color = EuropaOceanFog(color, dir, hit, eye);
                return float4(color * alpha, alpha);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
