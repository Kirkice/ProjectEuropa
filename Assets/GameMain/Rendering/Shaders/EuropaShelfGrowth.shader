Shader "Europa/Shelf Growth"
{
    Properties
    {
        [NoScaleOffset] _BaseMap("Base colour | metallic or emission", 2D) = "white" {}
        [NoScaleOffset] _SurfaceMap("Normal XY | roughness | height or scattering", 2D) = "gray" {}
        [NoScaleOffset] _MaskMap("Opacity | occlusion | emission | transmission", 2D) = "white" {}
        [Toggle(_LEAF_CARDS)] _LeafCards("Use BCM / NRH / OAE maps", Float) = 0
        [HDR] _Tint("Pigment", Color) = (1,1,1,1)
        _Glow("Emission", Range(0, 3)) = .5
        _Flex("Current response", Range(0, 1)) = .45
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="TransparentCutout" "Queue"="AlphaTest" }
        Cull Off
        HLSLINCLUDE
        #pragma target 4.5
        #pragma multi_compile_instancing
        #pragma shader_feature_local_fragment _LEAF_CARDS
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        #include "EuropaShelfSurface.hlsl"
        TEXTURE2D(_BaseMap);
        TEXTURE2D(_SurfaceMap);
        TEXTURE2D(_MaskMap);
        CBUFFER_START(UnityPerMaterial)
            float4 _Tint;
            float _Glow, _Flex;
        CBUFFER_END
        struct Input
        {
            float3 position : POSITION;
            float3 normal : NORMAL;
            float4 tangent : TANGENT;
            float2 uv : TEXCOORD0;
            UNITY_VERTEX_INPUT_INSTANCE_ID
        };
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float3 normal : TEXCOORD1;
            float4 tangent : TEXCOORD2;
            float2 uv : TEXCOORD3;
            float height : TEXCOORD4;
        };
        Varyings Vert(Input i)
        {
            UNITY_SETUP_INSTANCE_ID(i);
            Varyings o;
            float3 origin = TransformObjectToWorld(0);
            float3 p = TransformObjectToWorld(i.position);
            // Both submeshes of a plant use the same pivot and phase. Compute
            // height after FBX axis conversion, in metres above the root.
            float height = max(0, p.y - origin.y);
            float phase = dot(GetAbsolutePositionWS(origin).xz, float2(.54,.23)) + _OceanTime * 1.12;
            float2 flow = float2(.83,.31)*sin(phase - .34*height)
                        + float2(-.10,.28)*sin(.69*phase + .61*height);
            p.xz += flow * (_Flex * min(.82, .12*height) * smoothstep(0,.26,height));
            o.positionCS = TransformWorldToHClip(p);
            o.positionRWS = p;
            o.normal = TransformObjectToWorldNormal(i.normal);
            o.tangent = float4(TransformObjectToWorldDir(i.tangent.xyz), i.tangent.w * GetOddNegativeScale());
            o.uv = i.uv;
            o.height = height;
            return o;
        }
        float4 FrondMask(float2 uv)
        {
            float4 mask = SAMPLE_TEXTURE2D(_MaskMap, s_trilinear_repeat_sampler, uv);
            clip(mask.r - .36);
            return mask;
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
            void Depth(Varyings i)
            {
                #if defined(_LEAF_CARDS)
                    FrondMask(i.uv);
                #endif
            }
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
            float4 Frag(Varyings i, bool front : SV_IsFrontFace) : SV_Target
            {
                float3 p = GetAbsolutePositionWS(i.positionRWS);
                float4 base = SAMPLE_TEXTURE2D(_BaseMap, s_trilinear_repeat_sampler, i.uv);
                float4 surface = SAMPLE_TEXTURE2D(_SurfaceMap, s_trilinear_repeat_sampler, i.uv);
                #if defined(_LEAF_CARDS)
                    float4 mask = FrondMask(i.uv);
                    float ao = mask.g;
                    float glow = mask.b;
                    float thin = mask.a;
                #else
                    float ao = 1;
                    float glow = base.a;
                    float thin = surface.a;
                #endif
                float3 n = normalize(i.normal);
                float3 t = SafeNormalize(i.tangent.xyz - n*dot(n, i.tangent.xyz));
                float3 b = cross(n,t) * i.tangent.w;
                // Packed DirectX normal maps use the opposite tangent-space Y.
                float2 xy = (surface.rg - .5) * float2(2,-2);
                n = SafeNormalize(n * sqrt(saturate(1-dot(xy,xy))) + xy.x*t + xy.y*b);
                if (!front) n = -n;
                // Wet film collects around the holdfast, not at the leaf tips.
                // Match the seabed's world-space tile and keep its fine relief.
                float4 film = SAMPLE_TEXTURE2D(_ShelfCrust, s_trilinear_repeat_sampler, p.xz * .51);
                float root = 1 - smoothstep(.015, .16 + .21 * film.b, i.height);
                float contact = ShelfContact(p);
                float3 pigment = base.rgb * _Tint.rgb;
                pigment = lerp(pigment, ShelfFilm(film, .48) * 2.5, root * .48);
                float3 emission = pigment * (_Glow * glow * (1 - root) * contact);
                float rough = lerp(clamp(surface.b,.26,.94), .76, root);
                return float4(OceanShadeSurface(pigment, emission, p, n, rough,
                    ao * contact, 1 - .36 * root, true, thin * (1 - root), .06, false), 1);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
