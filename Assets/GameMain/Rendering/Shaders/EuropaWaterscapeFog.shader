Shader "Hidden/Europa/Waterscape Fog"
{
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" }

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

            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/RenderPass/CustomPass/CustomPassCommon.hlsl"
            #include "SubnauticaWaterCommon.hlsl"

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
                    if (cameraAbs.y > _OceanWaterLevel)
                        return float4(OceanSky(direction), 1.0);
                    return float4(OceanWaterRay(0.0, cameraAbs, direction, 560.0), 1.0);
                }
                float3 color = CustomPassLoadCameraColor(pixel, 0.0);
                return float4(EuropaOceanFog(color, direction, length(ray), cameraAbs), 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
