Shader "Europa/Subnautica Vehicle Bubble"
{
    Properties
    {
        [NoScaleOffset] _MainTex("Particle sheet", 2D) = "white" {}
        _Color("Tint", Color) = (1, 1, 1, 1)
        _ColorStrength("Color strength", Float) = 2
        _AlphaPow("Alpha power", Range(0.1, 4)) = 1
        _NearFade("Near fade distance", Float) = 0.25
        _SoftDistance("Soft intersection distance", Float) = 0.45
    }

    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+10" "RenderType"="Transparent" "IgnoreProjector"="True" }

        Pass
        {
            Name "Subnautica vehicle bubble"
            Tags { "LightMode"="ForwardOnly" }
            Cull Off
            ZWrite Off
            ZTest LEqual
            Blend One OneMinusSrcAlpha

            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag

            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "SubnauticaWaterCommon.hlsl"

            TEXTURE2D(_MainTex);
            SAMPLER(sampler_MainTex);

            CBUFFER_START(UnityPerMaterial)
                float4 _Color;
                float _ColorStrength;
                float _AlphaPow;
                float _NearFade;
                float _SoftDistance;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                float4 color : COLOR;
                float2 uv : TEXCOORD0;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionRWS : TEXCOORD0;
                float4 color : TEXCOORD1;
                float2 uv : TEXCOORD2;
            };

            Varyings Vert(Attributes input)
            {
                Varyings output;
                output.positionRWS = TransformObjectToWorld(input.positionOS.xyz);
                output.positionCS = TransformWorldToHClip(output.positionRWS);
                output.color = input.color;
                output.uv = input.uv;
                return output;
            }

            float4 Frag(Varyings input) : SV_Target
            {
                float4 sheet = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, input.uv);
                float alpha = saturate(sheet.a * input.color.a * _Color.a);
                alpha = pow(alpha, _AlphaPow);
                if (alpha <= 0.0005)
                    discard;

                float3 rgb = sheet.rgb * input.color.rgb * _Color.rgb * _ColorStrength;

                // Soft particle edges against scene and vehicle geometry.
                float2 screenUV = input.positionCS.xy * _ScreenSize.zw;
                uint2 pixel = uint2(clamp(screenUV * _ScreenSize.xy, 0.0, _ScreenSize.xy - 1.0));
                float sceneEye = LinearEyeDepth(LoadCameraDepth(pixel), _ZBufferParams);
                float eye = -TransformWorldToView(input.positionRWS).z;
                alpha *= saturate((_OceanWaterLevel - GetAbsolutePositionWS(input.positionRWS).y) * 5.0);
                alpha *= saturate((sceneEye - eye) / max(_SoftDistance, 0.001));
                alpha *= saturate((eye - _NearFade) / max(_NearFade, 0.001));

                // The waterscape pass runs before transparents, so the particle integrates the same fog.
                float3 cameraAbs = GetAbsolutePositionWS(GetCurrentViewPosition());
                float camDist = distance(input.positionRWS, GetCurrentViewPosition());
                float3 viewDir = -GetWorldSpaceNormalizeViewDir(input.positionRWS);
                rgb = EuropaOceanFog(rgb, viewDir, camDist, cameraAbs);
                return float4(rgb * alpha, alpha);
            }
            ENDHLSL
        }
    }
}
