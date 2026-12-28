Shader "Europa/Sea Floor"
{
    Properties
    {
        _MudAlbedo ("Tree Spires mud albedo", 2D) = "white" {}
        _RockAlbedo ("Tree Spires rock albedo", 2D) = "white" {}
        _MudTint ("Mud tint", Color) = (0.88, 0.95, 0.82, 1)
        _RockTint ("Rock tint", Color) = (0.72, 0.80, 0.95, 1)
        _AlbedoBoost ("Albedo boost", Float) = 1.4
        _TileMud ("Mud tiling (m)", Float) = 18
        _TileRock ("Rock tiling (m)", Float) = 11
        _WaterLevel ("Water level", Float) = 0
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"

        TEXTURE2D(_MudAlbedo);
        TEXTURE2D(_RockAlbedo);

        float4 _MudTint;
        float4 _RockTint;
        float _AlbedoBoost;
        float _TileMud;
        float _TileRock;
        float _WaterLevel;

        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionWS : TEXCOORD0;
            float3 normalWS : TEXCOORD1;
        };

        Varyings Vert(float3 positionOS : POSITION, float3 normalOS : NORMAL)
        {
            Varyings o;
            o.positionWS = TransformObjectToWorld(positionOS);
            o.positionCS = TransformWorldToHClip(o.positionWS);
            o.normalWS = TransformObjectToWorldNormal(normalOS);
            return o;
        }

        float Hash(float2 p)
        {
            p = frac(p * float2(127.1, 311.7));
            p += dot(p, p + 34.23);
            return frac(p.x * p.y);
        }

        float Noise(float2 p)
        {
            float2 i = floor(p);
            float2 f = frac(p);
            f = f * f * (3.0 - 2.0 * f);
            float a = Hash(i);
            float b = Hash(i + float2(1, 0));
            float c = Hash(i + float2(0, 1));
            float d = Hash(i + float2(1, 1));
            return lerp(lerp(a, b, f.x), lerp(c, d, f.x), f.y);
        }

        float4 SampleAlbedo(Varyings i)
        {
            float3 n = normalize(i.normalWS);
            float2 xz = i.positionWS.xz;
            float slope = 1.0 - saturate(n.y);
            float patch = Noise(xz * 0.018) * 0.65 + Noise(xz * 0.055) * 0.35;
            float rockMask = smoothstep(0.20, 0.56, slope + (patch - 0.5) * 0.32);
            float mudMix = smoothstep(0.30, 0.68, patch + slope * 0.45);

            float3 mud = SAMPLE_TEXTURE2D(_MudAlbedo, s_linear_repeat_sampler, xz / _TileMud).rgb;
            float3 rock = SAMPLE_TEXTURE2D(_RockAlbedo, s_linear_repeat_sampler, xz / _TileRock).rgb;
            float3 albedo = lerp(mud * _MudTint.rgb, rock * _RockTint.rgb, rockMask);
            // Subtle second-scale breakup keeps the 2048 maps from tiling at distance.
            albedo *= 0.82 + 0.32 * lerp(mudMix, 1.0 - mudMix, 0.45);
            albedo *= lerp(0.80, 1.0, saturate(n.y * 0.5 + 0.5));
            return float4(albedo * _AlbedoBoost, 1.0);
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
            void Depth(Varyings i) {}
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
                return SampleAlbedo(i);
            }
            ENDHLSL
        }
    }
}
