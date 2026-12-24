Shader "Europa/Flight Deck"
{
    Properties
    {
        [NoScaleOffset] _BaseColorMap("Paint", 2D) = "white" {}
        [NoScaleOffset] _MaskMap("Metal / AO / detail / smoothness", 2D) = "white" {}
        [Normal][NoScaleOffset] _NormalMap("Panel normal", 2D) = "bump" {}
        _NormalScale("Normal scale", Range(0,2)) = .82
        [HideInInspector] _CabinPower("Power", Float) = 0
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex DepthVert
            #pragma fragment Depth
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            float4 DepthVert(float3 p : POSITION) : SV_POSITION { return TransformObjectToHClip(p); }
            void Depth() {}
            ENDHLSL
        }
        Pass
        {
            Name "GBuffer"
            Tags { "LightMode"="GBuffer" }
            ZWrite On ZTest LEqual
            Stencil { WriteMask 3 Ref 2 Comp Always Pass Replace }
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile_fragment _ RENDERING_LAYERS
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/ShaderPass/FragInputs.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/ShaderPass/ShaderPass.cs.hlsl"
            #define SHADERPASS SHADERPASS_GBUFFER
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Material/Material.hlsl"
            #include_with_pragmas "Packages/com.unity.render-pipelines.high-definition/Runtime/Material/Lit/Lit.hlsl"
            #include "EuropaSurface.hlsl"
            TEXTURE2D(_BaseColorMap); SAMPLER(sampler_BaseColorMap);
            TEXTURE2D(_MaskMap);
            TEXTURE2D(_NormalMap);
            CBUFFER_START(UnityPerMaterial)
                float _NormalScale, _CabinPower;
            CBUFFER_END
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 normalWS : TEXCOORD0;
                float4 tangentWS : TEXCOORD1;
                float2 uv : TEXCOORD2;
            };
            Varyings Vert(float3 p : POSITION, float3 n : NORMAL, float4 t : TANGENT, float2 uv : TEXCOORD0)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(p);
                o.normalWS = TransformObjectToWorldNormal(n);
                o.tangentWS = float4(TransformObjectToWorldDir(t.xyz),t.w*GetOddNegativeScale());
                o.uv = uv;
                return o;
            }
            void Frag(Varyings i, OUTPUT_GBUFFER(outGBuffer))
            {
                float4 mask = SAMPLE_TEXTURE2D(_MaskMap,sampler_BaseColorMap,i.uv);
                float3 detail = UnpackNormalScale(SAMPLE_TEXTURE2D(_NormalMap,sampler_BaseColorMap,i.uv),_NormalScale);
                float3 N = normalize(i.normalWS);
                float3 T = SafeNormalize(i.tangentWS.xyz-N*dot(N,i.tangentWS.xyz));
                SurfaceData surface;
                ZERO_INITIALIZE(SurfaceData,surface);
                surface.materialFeatures = MATERIALFEATUREFLAGS_LIT_STANDARD;
                surface.baseColor = SAMPLE_TEXTURE2D(_BaseColorMap,sampler_BaseColorMap,i.uv).rgb;
                surface.geomNormalWS = N;
                surface.normalWS = normalize(N*detail.z+T*detail.x+cross(N,T)*(i.tangentWS.w*detail.y));
                surface.metallic = mask.r;
                surface.ambientOcclusion = mask.g;
                surface.specularOcclusion = mask.g;
                surface.perceptualSmoothness = mask.a;
                BuiltinData data;
                ZERO_INITIALIZE(BuiltinData,data);
                // Replace outdoor diffuse GI inside the pressure hull; HDRP still applies
                // occlusion, direct lighting and the baked bridge reflection separately.
                float3 ambient = CabinIrradiance(surface.normalWS.y,_CabinPower);
                data.bakeDiffuseLighting = ambient*surface.baseColor*(1-mask.r)*GetInverseCurrentExposureMultiplier();
                uint2 pixel = (uint2)i.positionCS.xy;
                ENCODE_INTO_GBUFFER(surface,data,pixel,outGBuffer);
            }
            ENDHLSL
        }
    }
}
