Shader "Europa/Marine Snow"
{
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+5" "RenderType"="Transparent" }

        Pass
        {
            Name "Marine Snow"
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
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Random.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "SubnauticaWaterCommon.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float _SnowTileSize;
                float _SnowTime;
            CBUFFER_END

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 local : TEXCOORD0;
                float eyeDepth : TEXCOORD1;
                float4 color : TEXCOORD2;
            };

            Varyings Vert(uint vertexID : SV_VertexID)
            {
                uint seed = (vertexID / 3u) * 6u;
                float3 anchor = float3(Hash(seed), Hash(seed + 1u), Hash(seed + 2u)) * _SnowTileSize;
                float size = Hash(seed + 3u);
                float grain = Hash(seed + 4u);
                float phase = Hash(seed + 5u) * TWO_PI + _SnowTime * lerp(0.18, 0.42, grain);
                float s, c;
                sincos(phase, s, c);
                float3 drift = float3(0.13 * s, 0.055 * c, 0.09 * c);
                drift.y -= _SnowTime * lerp(0.006, 0.032, size);

                // Pick the nearest periodic copy of each drifting world-space point.
                // The visible sphere ends inside the tile, before any copy can switch.
                float3 cameraWS = GetAbsolutePositionWS(GetCurrentViewPosition());
                float3 delta = anchor + drift - cameraWS;
                delta -= round(delta / _SnowTileSize) * _SnowTileSize;
                float depth = _OceanWaterLevel - cameraWS.y - delta.y;
                float range = length(delta);
                float3 centerVS = mul((float3x3)UNITY_MATRIX_V, delta);
                float eye = -centerVS.z;
                float fade = smoothstep(0.55, 1.6, eye) * smoothstep(0.06, 0.6, depth);
                fade *= 1.0 - smoothstep(0.24, 0.48, range / _SnowTileSize);

                Varyings output = (Varyings)0;
                if (fade <= 0.0)
                {
                    output.positionCS = float4(2, 2, 2, 1);
                    return output;
                }

                // An equilateral triangle circumscribes the soft ellipse. Bound its
                // projected size to avoid subpixel sparkle and large near-camera blobs.
                static const float2 corners[3] = { float2(0, 2), float2(-1.732051, -1), float2(1.732051, -1) };
                float2 local = corners[vertexID % 3u];
                float pixelSize = 2.0 * _ScreenSize.w * (IsPerspectiveProjection() ? eye : 1.0) / abs(UNITY_MATRIX_P[1][1]);
                float radius = clamp(lerp(0.007, 0.023, size * size), 1.65 * pixelSize, 6.0 * pixelSize);
                float2 offset = local * float2(1.0, lerp(0.62, 1.0, grain)) * min(radius, 0.04);
                centerVS.xy += float2(c * offset.x - s * offset.y, s * offset.x + c * offset.y);
                output.positionCS = mul(UNITY_MATRIX_P, float4(centerVS, 1.0));
                output.local = local;
                output.eyeDepth = eye;

                float light = exp2(-depth / 95.0);
                float3 tint = lerp(float3(0.055, 0.135, 0.18), float3(0.68, 0.91, 0.96), light);
                float opacity = lerp(0.18, 0.56, grain * grain) * (0.88 + 0.12 * s);
                output.color = float4(tint, fade * opacity);
                return output;
            }

            float4 Frag(Varyings input) : SV_Target
            {
                float raw = LoadCameraDepth(uint2(input.positionCS.xy));
                float sceneEye = IsPerspectiveProjection() ? LinearEyeDepth(raw, _ZBufferParams)
                    : LinearEyeDepthOrtho(raw, _ProjectionParams.y, _ProjectionParams.z);
                float soft = saturate((sceneEye - input.eyeDepth) / 0.28);
                float shape = saturate(1.0 - dot(input.local, input.local));
                float alpha = input.color.a * shape * shape * soft;
                return float4(input.color.rgb * alpha, alpha);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
