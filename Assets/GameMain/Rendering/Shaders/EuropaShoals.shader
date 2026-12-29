Shader "Europa/Crescentfin Shoals"
{
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Cull Off

        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "SubnauticaWaterCommon.hlsl"

        CBUFFER_START(UnityPerMaterial)
            float4 _ShoalCircuit; // absolute centre, wrapped swim phase
            float4 _ShoalStyle;   // horizontal axis, palette, school maturity
        CBUFFER_END

        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 p : TEXCOORD0;
            float3 normal : TEXCOORD1;
            float3 uv : TEXCOORD2;
            nointerpolation float2 pigment : TEXCOORD3;
        };

        Varyings Vert(float3 vertex : POSITION, float3 normal : NORMAL, float3 uv : TEXCOORD0,
                      uint instance : SV_InstanceID)
        {
            // A low-discrepancy formation in longitudinal, vertical and radial coordinates.
            // Each follower encounters the bend a little later than its neighbour.
            float id = instance + _ShoalStyle.w * 31.0;
            float4 lane = frac(id * float4(0.8191725, 0.6710436, 0.5497005, 0.381966));
            float t = _ShoalCircuit.w;
            float drift, rise;
            sincos(3.0 * t + TWO_PI * lane.w, drift, rise);
            float angle = t + 1.72 * (lane.x - 0.5) + 0.052 * drift;
            float s, c;
            sincos(angle, s, c);
            float a = 4.15 + 1.44 * (lane.z - 0.5);
            float b = 2.35 + 1.44 * (lane.z - 0.5);
            float3 axis = float3(_ShoalStyle.x, 0, _ShoalStyle.y);
            float3 across = float3(-axis.z, 0, axis.x);
            float3 centre = _ShoalCircuit.xyz + axis * (a * s) - across * (b * c);
            centre.y += 2.24 * (lane.y - 0.5) + 0.92 * s * c + 0.16 * drift;

            // Differentiate the path for pitch and yaw; roll inward at the tight ends.
            float3 tangent = axis * (a * c) + across * (b * s);
            tangent.y = 0.92 * (c * c - s * s) + 0.48 * rise / (1.0 + 0.156 * rise);
            float3 forward = normalize(tangent);
            float3 side = normalize(cross(forward, float3(0, 1, 0)));
            float bank = 0.31 * s * s + 0.045 * drift;
            float3 up = normalize(cross(side, forward) + side * bank);
            side = cross(forward, up);

            // A travelling bend grows towards the fork. Apply its inverse transpose to
            // the normal too, so the iridescence follows the curve of the backbone.
            float beat = (29.0 + floor(10.0 * lane.w)) * t + TWO_PI * lane.z + 1.2 * drift;
            float wave, slope;
            sincos(beat + vertex.x * 7.0, wave, slope);
            float flex = saturate((0.28 - vertex.x) / 0.9);
            float amplitude = 0.004 + 0.135 * flex * flex;
            vertex.y += max(0.0, abs(vertex.z) - 0.1) * 0.37 * wave;
            vertex.z += amplitude * wave;
            normal.x -= (7.0 * amplitude * slope - 0.3 * flex * wave) * normal.z;
            float morph = lerp(0.84, 1.19, _ShoalStyle.z);
            vertex.y *= morph;
            normal.y /= morph;

            float3 eye = GetAbsolutePositionWS(GetCurrentViewPosition());
            float size = lerp(0.28, 0.83, _ShoalStyle.w) * lerp(0.78, 1.15, lane.w);
            size *= 1.0 - smoothstep(68.0, 96.0, distance(eye, centre));
            float3 p = centre + size * (forward * vertex.x + up * vertex.y + side * vertex.z);
            Varyings o;
            o.positionCS = TransformWorldToHClip(GetCameraRelativePositionWS(p));
            o.p = p;
            o.normal = forward * normal.x + up * normal.y + side * normal.z;
            o.uv = uv;
            o.pigment = float2(saturate(_ShoalStyle.z + 0.36 * (lane.y - 0.5)), 0.9 + 0.1 * drift);
            return o;
        }
        ENDHLSL

        Pass
        {
            Name "DepthForwardOnly"
            Tags { "LightMode"="DepthForwardOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Depth
            void Depth() {}
            ENDHLSL
        }
        Pass
        {
            Name "ForwardOnly"
            Tags { "LightMode"="ForwardOnly" }
            ZTest Equal ZWrite Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag

            float4 Frag(Varyings i) : SV_Target
            {
                float3 V = SafeNormalize(GetAbsolutePositionWS(GetCurrentViewPosition()) - i.p);
                float3 N = normalize(i.normal);
                float facing = dot(N, V);
                if (facing < 0.0) N = -N; // fins are thin, double-sided membranes
                float rim = 1.0 - saturate(abs(facing));
                float warmth = i.pigment.x;
                float3 lightOrgan = lerp(float3(0.06, 0.93, 1.0), float3(1.0, 0.50, 0.14), warmth);
                float3 silk = lerp(float3(0.035, 0.59, 0.69), float3(0.47, 0.22, 0.83), warmth);
                float3 trim = lerp(float3(0.99, 0.32, 0.09), float3(0.09, 0.85, 0.95), warmth);
                float3 albedo, emission;
                float roughness = 0.29;
                float2 uv = i.uv.xy;
                if (i.uv.z < 0.5)
                {
                    // Countershading, swept bars and a pearl flash that changes with roll.
                    float x = uv.x, y = uv.y;
                    float bars = smoothstep(0.2, 0.94, cos(55.0 * (x - 0.056 * y * y)));
                    float flash = 0.5 + 0.5 * cos(11.0 * rim + 8.0 * x + 1.8 * y);
                    float3 flank = lerp(silk, float3(0.65, 0.94, 0.94), flash * 0.58);
                    albedo = lerp(float3(0.66, 0.83, 0.85), flank, smoothstep(-0.72, -0.19, y));
                    albedo = lerp(albedo, float3(0.012, 0.025, 0.105), smoothstep(0.05, 0.89, y + 0.31 * bars));
                    float gill = 1.0 - smoothstep(0.002, 0.013, abs(x - 0.18 - 0.068 * y * y));
                    albedo *= 1.0 - 0.73 * gill * (1.0 - smoothstep(0.28, 0.73, abs(y)));
                    albedo *= 1.0 - 0.86 * smoothstep(0.337, 0.36, x) * (1.0 - smoothstep(0.02, 0.12, abs(y + 0.13)));

                    float stripe = abs(y - 0.12 + 0.14 * sin(9.0 * x));
                    float band = (1.0 - smoothstep(0.042, 0.165, stripe)) * (1.0 - smoothstep(0.13, 0.23, x));
                    float2 spot = float2(frac(14.0 * x) - 0.5, (y + 0.34) * 1.55);
                    float spots = (1.0 - smoothstep(0.11, 0.24, length(spot))) * (1.0 - smoothstep(0.21, 0.33, abs(x)));
                    albedo = lerp(albedo, lightOrgan, band);
                    emission = lightOrgan * (0.24 * band + 0.56 * spots);
                    emission += silk * (0.012 + 0.052 * rim * rim) * (0.55 + 0.45 * flash);
                }
                else if (i.uv.z < 1.5)
                {
                    float rayPhase = 79.0 * (uv.x - 0.5) / max(uv.y, 0.08);
                    float rays = 0.5 + 0.5 * cos(rayPhase) * saturate(1.0 - fwidth(rayPhase) / PI);
                    float border = smoothstep(0.72, 0.95, uv.y);
                    albedo = lerp(silk * (0.36 + 0.47 * rays), trim, border);
                    emission = trim * (0.012 + 0.125 * border) + silk * 0.018;
                    roughness = 0.42;
                }
                else
                {
                    float r = length(uv);
                    float iris = smoothstep(0.45, 0.55, r) * (1.0 - smoothstep(0.73, 0.86, r));
                    float catchlight = 1.0 - smoothstep(0.07, 0.2, length(uv - float2(0.17, 0.27)));
                    albedo = lerp(float3(0.003, 0.006, 0.014), trim, iris);
                    emission = trim * (0.3 * iris) + catchlight * 0.68;
                    roughness = 0.11;
                }
                emission *= i.pigment.y;
                float thin = i.uv.z > 0.5 && i.uv.z < 1.5 ? 0.68 : 0.0;
                return float4(OceanShadeSurface(albedo, emission, i.p, N, roughness, 1.0, 1.0, true, thin, 0.38), 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
