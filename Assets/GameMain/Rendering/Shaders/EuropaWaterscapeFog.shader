Shader "Hidden/Europa/Waterscape Fog"
{
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" }

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/RenderPass/CustomPass/CustomPassCommon.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        TEXTURE2D(_OceanShaftFlux);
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
                    // Uncovered pixels beyond the grid meet the same horizon as the water.
                    if (cameraAbs.y >= _OceanWaterLevel)
                        return float4(OceanSky(direction), 1.0);
                    return float4(OceanWaterRay(0.0, cameraAbs, direction, 560.0) + OceanShafts(uv, 560), 1.0);
                }
                float3 color = CustomPassLoadCameraColor(pixel, 0.0);
                float metres = length(ray);
                [branch] if (cameraAbs.y < _OceanWaterLevel && metres < 22.0)
                {
                    float contact = ReefContact(int2(pixel), LinearEyeDepth(rawDepth, _ZBufferParams));
                    float nearWeight = 1.0 - smoothstep(12.0, 22.0, metres);
                    color *= lerp(1.0, contact, nearWeight);
                    // Add separation to the shallow receiver, not the fog or shafts.
                    float shelf = 1.0 - smoothstep(14.0, 42.0, _OceanWaterLevel - cameraAbs.y);
                    float luma = dot(color, float3(0.2126, 0.7152, 0.0722));
                    float contrast = lerp(0.76, 1.22, smoothstep(0.008, 0.19, luma));
                    color = lerp(color, max(0.0, color + 0.16 * (color - luma)) * contrast, shelf * nearWeight);
                }
                return float4(EuropaOceanFog(color, direction, metres, cameraAbs) + OceanShafts(uv, metres), 1.0);
            }
            ENDHLSL
        }

        Pass
        {
            Name "IceShafts"
            ZWrite Off ZTest Always Cull Off Blend Off
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Shafts
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Random.hlsl"

            float4 Shafts(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                float2 uv = input.positionCS.xy * 2 * _ScreenSize.zw;
                uint2 pixel = min(uint2(uv * _ScreenSize.xy), uint2(_ScreenSize.xy) - 1);
                float raw = LoadCameraDepth(pixel);
                bool sky = raw == UNITY_RAW_FAR_CLIP_VALUE;
                float3 hit = ComputeWorldSpacePosition(uv, sky ? UNITY_NEAR_CLIP_VALUE : raw, UNITY_MATRIX_I_VP);
                float3 ray = hit - GetCurrentViewPosition();
                float3 dir = SafeNormalize(ray);
                float3 eye = GetAbsolutePositionWS(GetCurrentViewPosition());
                float depth = _OceanWaterLevel - eye.y;
                if (depth <= 0) return 0;
                float reach = min(48.0, sky ? 48.0 : length(ray));
                if (dir.y > 0.001) reach = min(reach, depth / dir.y);
                float3 sun = UnderwaterSun();
                float alignment = dot(dir, sun);
                // Backscatter is much weaker when looking down the sunlight path.
                float phase = 0.035 + 0.205 * smoothstep(-0.85, 0.1, alignment)
                            + 0.76 * pow(saturate(alignment), 4);
                OceanMedium medium = OceanWaterAt(eye);
                float3 extinction = medium.extinction.rgb;
                // Suspended particles scatter a less saturated fraction of the sunlight.
                float3 scatter = lerp(medium.scattering.rgb, medium.scattering.bbb, 0.34) * medium.scattering.a;
                float3 sum = 0;
                // Fine shadows near the observer, wider penumbrae at depth.
                // A stable subpixel offset breaks up the march without temporal noise.
                float offset = 0.5 + 0.66 * (InterleavedGradientNoise(input.positionCS.xy, 0) - 0.5);
                const int steps = 20;
                float ds = reach / steps;
                // Both optical paths change linearly along the ray. Advance their
                // combined transmittance with one multiply per sample.
                float3 loss = OceanSunLoss(extinction);
                float3 delta = exp((loss * dir.y - extinction) * ds);
                float3 trans = exp(-loss * depth + (loss * dir.y - extinction) * (offset * ds));
                [loop] for (int i = 0; i < steps; i++)
                {
                    float t = (i + offset) * ds;
                    float3 p = eye + dir * t;
                    float d = max(0, depth - dir.y * t);
                    float2 entry = SunEntry(p, d);
                    float2 field = FloeUV(entry);
                    float lod = log2(1.6 + 0.18 * d + 0.08 * t);
                    float ice = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_trilinear_clamp_sampler, field, lod).b;
                    float open = 1 - smoothstep(0.02, 0.82, ice * FloeWeight(field));
                    // Keep the concentrated part of the refracted field. The base
                    // isotropic haze is already accounted for by OceanWaterRay.
                    float flux = SAMPLE_TEXTURE2D_LOD(_OceanShaftFlux, s_trilinear_repeat_sampler,
                        entry * _OceanOptics.x, lod + 1.35).r;
                    float light = open * (0.06 + 2.8 * smoothstep(0.94, 1.8, flux));
                    sum += light * trans;
                    trans *= delta;
                }
                float fade = (1 - smoothstep(42, 95, depth)) * smoothstep(0, 0.8, depth);
                float3 energy = _OceanFogLightColor.rgb * scatter * (2.5 * _OceanShaftStrength * phase * ds * fade);
                return float4(sum * energy, reach);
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
