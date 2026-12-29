Shader "Hidden/Europa/Waterscape Fog"
{
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" }

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/RenderPass/CustomPass/CustomPassCommon.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        ENDHLSL

        Pass
        {
            Name "WaterscapeFog"
            ZWrite Off
            ZTest Always
            Cull Off
            Blend Off

            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag

            // Opposing slopes cancel on a plane. Reject distant layers at
            // silhouettes so passing fish don't cast halos over the seabed.
            float OcclusionSlope(int2 pixel, float centre, float radius)
            {
                int2 tap = clamp(pixel, int2(0,0), int2(_ScreenSize.xy) - 1);
                float dz = centre - LinearEyeDepth(LoadCameraDepth(uint2(tap)), _ZBufferParams);
                return dz * rsqrt(radius * radius + dz * dz) * (1.0 - smoothstep(0.09, 0.32, abs(dz)));
            }

            float ReefContact(int2 pixel, float depth)
            {
                float pitch = 2.0 * depth / (_ScreenSize.y * abs(UNITY_MATRIX_P._m11));
                int r = int(clamp(0.085 / pitch, 2.0, 12.0));
                int2 axes[4] = {int2(2,0), int2(0,2), int2(r,r), int2(r,-r)};
                float sum = 0;
                [unroll] for (int j=0; j<4; ++j)
                {
                    float radius = pitch * length(float2(axes[j]));
                    float a = OcclusionSlope(pixel + axes[j], depth, radius);
                    float b = OcclusionSlope(pixel - axes[j], depth, radius);
                    sum += saturate(a + b - 0.095);
                }
                return 1.0 - 0.115 * sum;
            }

            float4 Frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                float2 uv = input.positionCS.xy * _ScreenSize.zw;
                uint2 pixel = uint2(input.positionCS.xy);
                float rawDepth = LoadCameraDepth(pixel);
                float3 cameraAbs = GetAbsolutePositionWS(GetCurrentViewPosition());
                bool sky = rawDepth == UNITY_RAW_FAR_CLIP_VALUE;
                float3 pos = ComputeWorldSpacePosition(uv, sky ? UNITY_NEAR_CLIP_VALUE : rawDepth, UNITY_MATRIX_I_VP);
                float3 ray = pos - GetCurrentViewPosition();
                float3 direction = normalize(ray);

                if (sky)
                {
                    // At the waterline the wave can be above the camera even
                    // while its height is positive. Downward misses see water.
                    float h = cameraAbs.y - _OceanWaterLevel;
                    bool endsInAir = h + direction.y * 560 >= 0;
                    if (endsInAir && h >= 0) return float4(OceanSky(direction), 1);
                    float3 background = endsInAir ? OceanSky(direction) : 0;
                    return float4(EuropaOceanFog(background, direction, 560, cameraAbs), 1);
                }
                float3 color = CustomPassLoadCameraColor(pixel, 0.0);
                float metres = length(ray);
                [branch] if (cameraAbs.y < _OceanWaterLevel && metres < 22.0)
                {
                    float contact = ReefContact(int2(pixel), LinearEyeDepth(rawDepth, _ZBufferParams));
                    float nearWeight = 1.0 - smoothstep(12.0, 22.0, metres);
                    color *= lerp(1.0, contact, nearWeight);
                }
                return float4(EuropaOceanFog(color, direction, metres, cameraAbs), 1.0);
            }
            ENDHLSL
        }

        Pass
        {
            Name "HullCaustics"
            ZWrite Off ZTest Equal Cull Back Blend DstColor One ColorMask RGB
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex HullVertex
            #pragma fragment HullLight

            struct HullVaryings
            {
                float4 positionCS : SV_POSITION;
                float3 positionRWS : TEXCOORD0;
                float3 normalWS : TEXCOORD1;
            };

            HullVaryings HullVertex(float3 positionOS : POSITION, float3 normalOS : NORMAL)
            {
                HullVaryings o;
                o.positionRWS = TransformObjectToWorld(positionOS);
                o.positionCS = TransformWorldToHClip(o.positionRWS);
                o.normalWS = TransformObjectToWorldNormal(normalOS);
                return o;
            }

            float4 HullLight(HullVaryings i) : SV_Target
            {
                float3 p = GetAbsolutePositionWS(i.positionRWS);
                float depth = _OceanWaterLevel - p.y;
                float nl = saturate(dot(normalize(i.normalWS), UnderwaterSun()));
                if (depth <= 0 || nl <= 0) return 0;
                float3 sky = OceanDaylight(depth, OceanWaterAt(p).extinction.rgb) * IceSunlight(p);
                return float4(OceanCaustic(p, depth) * sky * nl, 0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
