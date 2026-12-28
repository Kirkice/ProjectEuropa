Shader "Europa/Sea Floor"
{
    Properties
    {
        [NoScaleOffset] _MudAlbedo ("Sediment", 2D) = "white" {}
        [NoScaleOffset] _MudNormal ("Sediment slopes (AG)", 2D) = "gray" {}
        [NoScaleOffset] _MudSurface ("Sediment gloss (B)", 2D) = "gray" {}
        [NoScaleOffset] _RockAlbedo ("Basalt", 2D) = "white" {}
        [NoScaleOffset] _RockNormal ("Basalt slopes (AG)", 2D) = "gray" {}
        [NoScaleOffset] _RockSurface ("Basalt gloss (B)", 2D) = "gray" {}
        _MudTint ("Mud tint", Color) = (0.88, 0.95, 0.82, 1)
        _RockTint ("Rock tint", Color) = (0.72, 0.80, 0.95, 1)
        _AlbedoBoost ("Albedo scale", Float) = 2.5
        _TileMud ("Sediment scale (m)", Float) = 8
        _TileRock ("Basalt scale (m)", Float) = 7
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "SubnauticaWaterCommon.hlsl"

        TEXTURE2D(_MudAlbedo); TEXTURE2D(_MudNormal); TEXTURE2D(_MudSurface);
        TEXTURE2D(_RockAlbedo); TEXTURE2D(_RockNormal); TEXTURE2D(_RockSurface);
        CBUFFER_START(UnityPerMaterial)
            float4 _MudTint, _RockTint;
            float _AlbedoBoost, _TileMud, _TileRock;
        CBUFFER_END

        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float3 normalWS : TEXCOORD1;
            float skyVisibility : TEXCOORD2;
        };

        Varyings Vert(float3 positionOS : POSITION, float3 normalOS : NORMAL, float4 visibility : COLOR)
        {
            Varyings o;
            o.positionRWS = TransformObjectToWorld(positionOS);
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normalWS = TransformObjectToWorldNormal(normalOS);
            o.skyVisibility = visibility.r;
            return o;
        }

        struct Layer { float4 pigment; float3 gradient; float gloss; };

        Layer Project(TEXTURE2D_PARAM(colorMap, smp), TEXTURE2D(slopeMap), TEXTURE2D(surfaceMap), float3 p, float3 w)
        {
            Layer a;
            a.pigment = SAMPLE_TEXTURE2D(colorMap, smp, p.zy) * w.x
                      + SAMPLE_TEXTURE2D(colorMap, smp, p.xz) * w.y
                      + SAMPLE_TEXTURE2D(colorMap, smp, p.xy) * w.z;
            float2 x = SAMPLE_TEXTURE2D(slopeMap, smp, p.zy).ag * 2 - 1;
            float2 y = SAMPLE_TEXTURE2D(slopeMap, smp, p.xz).ag * 2 - 1;
            float2 z = SAMPLE_TEXTURE2D(slopeMap, smp, p.xy).ag * 2 - 1;
            a.gradient = float3(0,x.y,x.x) * w.x + float3(y.x,0,y.y) * w.y + float3(z,0) * w.z;
            a.gloss = SAMPLE_TEXTURE2D(surfaceMap, smp, p.zy).b * w.x
                    + SAMPLE_TEXTURE2D(surfaceMap, smp, p.xz).b * w.y
                    + SAMPLE_TEXTURE2D(surfaceMap, smp, p.xy).b * w.z;
            return a;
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
                float3 p = GetAbsolutePositionWS(i.positionRWS);
                float3 n = normalize(i.normalWS);
                float3 w = n*n;
                w *= w;
                w /= w.x + w.y + w.z;
                Layer rock = Project(TEXTURE2D_ARGS(_RockAlbedo, s_linear_repeat_sampler), _RockNormal, _RockSurface, p / _TileRock, w);
                Layer mud = Project(TEXTURE2D_ARGS(_MudAlbedo, s_linear_repeat_sampler), _MudNormal, _MudSurface, p / _TileMud, w);
                float patchiness = SAMPLE_TEXTURE2D(_MudAlbedo, s_linear_repeat_sampler, p.xz * 0.018).a;
                float fill = smoothstep(0.55, 0.98, n.y + 0.45 * (patchiness - 0.5) + 0.24 * (mud.pigment.a - rock.pigment.a));
                float3 color = lerp(rock.pigment.rgb * _RockTint.rgb, mud.pigment.rgb * _MudTint.rgb, fill);
                float3 slope = lerp(rock.gradient, mud.gradient, fill);
                float3 normal = normalize(n + (slope - n * dot(n, slope)) * 1.25);
                float rough = clamp(1 - lerp(rock.gloss, mud.gloss, fill), 0.23, 0.94);
                float cavity = lerp(rock.pigment.a, mud.pigment.a, fill);
                float ao = lerp(0.43, 1.0, smoothstep(0.08,0.58,cavity));
                return float4(OceanShadeSurface(color * _AlbedoBoost, 0, p, normal, rough, ao, i.skyVisibility), 1);
            }
            ENDHLSL
        }
    }
}
