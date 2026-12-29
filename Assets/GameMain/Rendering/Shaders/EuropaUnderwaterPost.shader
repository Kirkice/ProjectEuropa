Shader "Hidden/Europa/Underwater Post"
{
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" }
        Cull Off ZWrite Off ZTest Always
        HLSLINCLUDE
        #pragma target 4.5
        #pragma vertex Vert
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/RenderPass/CustomPass/CustomPassCommon.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        TEXTURE2D_X(_DiveSource);
        TEXTURE2D_X(_DiveHalo);
        TEXTURE2D(_DiveMeter);
        TEXTURE3D(_DiveGrade);
        float4 _DiveSettings;
        float _DiveResponse;
        ENDHLSL

        Pass
        {
            Name "Meter"
            Blend SrcAlpha OneMinusSrcAlpha
            HLSLPROGRAM
            #pragma fragment Meter
            float4 Meter(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                // Log average over the central field, rejecting glints and black silhouettes.
                float sum = 0;
                [loop] for (int y = 0; y < 8; y++)
                [loop] for (int x = 0; x < 12; x++)
                {
                    float2 uv = .1 + .8 * (float2(x,y) + .5) / float2(12,8);
                    float3 c = SAMPLE_TEXTURE2D_X_LOD(_DiveSource, s_linear_clamp_sampler, uv * _RTHandleScale.xy, 0).rgb;
                    sum += log2(clamp(Luminance(c), .004, 1.5));
                }
                float ev = clamp(.42 * (log2(.23) - sum / 96), -.45, .75);
                return float4(ev, 0, 0, _DiveResponse);
            }
            ENDHLSL
        }
        Pass
        {
            Name "Bright water"
            HLSLPROGRAM
            #pragma fragment Highlights
            float4 Highlights(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                float2 uv = min(2 * input.positionCS.xy, _ScreenSize.xy - .5) * _ScreenSize.zw;
                float3 c = SAMPLE_TEXTURE2D_X_LOD(_DiveSource, s_linear_clamp_sampler, uv * _RTHandleScale.xy, 0).rgb;
                float peak = Max3(c.r,c.g,c.b);
                return float4(min(c, 3) * smoothstep(.46, 1.32, peak), 1);
            }
            ENDHLSL
        }
        Pass
        {
            Name "Underwater grade"
            HLSLPROGRAM
            #pragma fragment Composite
            float3 Gain(float3 uv, float layer)
            {
                uv.z = (uv.z + layer) / 3;
                return SAMPLE_TEXTURE3D_LOD(_DiveGrade, s_linear_clamp_sampler, uv, 0).rgb;
            }
            float4 Composite(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                float3 eye = GetAbsolutePositionWS(GetCurrentViewPosition());
                float depth = _OceanWaterLevel - eye.y;
                float deep = smoothstep(36, 150, depth);
                float2 uv = input.positionCS.xy * _ScreenSize.zw;
                float4 src = LOAD_TEXTURE2D_X(_DiveSource, uint2(input.positionCS.xy));
                float3 halo = SAMPLE_TEXTURE2D_X_LOD(_DiveHalo, s_linear_clamp_sampler, min(uv, 1 - _ScreenSize.zw) * _RTHandleScale.xy, 0).rgb;
                float ev = LOAD_TEXTURE2D(_DiveMeter, int2(0,0)).r;
                // Don't let dark adaptation turn the abyss into daylight.
                float3 c = max(0, src.rgb + halo * _DiveSettings.y) * exp2(ev * _DiveSettings.w * (1 - .88 * deep));
                float3 coord = (sqrt(c / (1 + c)) * 31 + .5) / 32;
                float3 gain = lerp(Gain(coord, 0), Gain(coord, 1), KelpBasin(eye));
                gain = lerp(gain, Gain(coord, 2), deep);
                float peak = Max3(c.r,c.g,c.b);
                float shoulder = 1 + .18 * max(0, peak - .8);
                c *= lerp(1, gain / shoulder, _DiveSettings.x);
                float2 p = uv * 2 - 1;
                c *= 1 - _DiveSettings.z * smoothstep(.32, 1.9, dot(p,p));
                return float4(lerp(src.rgb, c, smoothstep(0, 1.2, depth)), src.a);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
