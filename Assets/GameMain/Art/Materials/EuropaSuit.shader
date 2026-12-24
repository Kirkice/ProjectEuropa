Shader "Europa/EVA Suit"
{
    Properties
    {
        [NoScaleOffset] _Paint("EU-07 flight suit", 2D) = "white" {}
        [NoScaleOffset] _Weave("Insulation normal XY / relief", 2D) = "gray" {}
        [HideInInspector] _Equipment("Rigid assembly", Float) = 0
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" "DisableBatching"="True" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"

        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/ShaderPass/FragInputs.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/ShaderPass/ShaderPass.cs.hlsl"
        float _Equipment;
        float4x4 _Joints[13];
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float3 normalWS : TEXCOORD1;
            float3 paint : TEXCOORD2;
            float2 visibility : TEXCOORD3;
            float2 weave : TEXCOORD4;
            float4 finish : COLOR;
        };
        Varyings Vert(float3 pos : POSITION, float3 normal : NORMAL, float2 uv : TEXCOORD0, float2 rig : TEXCOORD1, float4 color : COLOR)
        {
            Varyings o;
            o.finish = color;
            // Project in rest space to keep the weave locked to moving limbs.
            if (_Equipment > 0)
            {
                o.positionRWS = TransformObjectToWorld(pos);
                o.positionCS = TransformWorldToHClip(o.positionRWS);
                o.normalWS = TransformObjectToWorldNormal(normal);
                o.weave = (pos.xy + pos.z*float2(.58,.83))*9;
                o.paint = 0;
                o.visibility = 1;
                return o;
            }
            o.weave = (pos.xy + pos.z*float2(.67,.74))*8;
            // The imported FBX faces -Z; joint pivots and gameplay use +Z.
            pos.xz = -pos.xz;
            normal.xz = -normal.xz;
            // Recess the FBX's fixed chest placard under the active instrument tray.
            float tray = smoothstep(1.06,1.18,pos.y)*(1-smoothstep(.128,.175,abs(pos.x)));
            pos.z -= tray*max(0,pos.z-.178);
            // Each UV component holds one joint in the integer part. The
            // fractional parts hold skin weight and coating gloss respectively.
            uint2 joints = (uint2)rig;
            float2 values = frac(rig) * 2.5;
            if (pos.x > 0) joints += (uint2)(joints >= 3) * 5;
            float4x4 bone = lerp(_Joints[joints.x], _Joints[joints.y], values.x);
            o.positionRWS = TransformObjectToWorld(mul(bone, float4(pos, 1)).xyz);
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normalWS = TransformObjectToWorldNormal(mul((float3x3)bone, normal));
            o.paint = float3(uv, values.y);
            // The first-person assembly supplies the pressure shell and both sleeves.
            // Keep the helmet in the shadow silhouette but not in the eye camera.
            o.visibility.y = max(.276-abs(pos.x),.69-pos.y);
            o.visibility.x = min(1.34-pos.y,o.visibility.y);
            return o;
        }
        ENDHLSL
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode"="ShadowCaster" }
            ColorMask 0 ZWrite On ZClip [_ZClip]
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Shadow
            void Shadow(Varyings i) { clip(i.visibility.y); }
            ENDHLSL
        }
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Depth
            void Depth(Varyings i) { clip(i.visibility.x); }
            ENDHLSL
        }
        Pass
        {
            Name "GBuffer"
            Tags { "LightMode"="GBuffer" }
            ZWrite On ZTest LEqual
            Stencil { WriteMask 3 Ref 2 Comp Always Pass Replace }
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile_fragment _ RENDERING_LAYERS
            #define SHADERPASS SHADERPASS_GBUFFER
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Material/Material.hlsl"
            #include_with_pragmas "Packages/com.unity.render-pipelines.high-definition/Runtime/Material/Lit/Lit.hlsl"
            #include "EuropaSurface.hlsl"
            TEXTURE2D(_Paint);
            SAMPLER(sampler_Paint);
            TEXTURE2D(_Weave);
            SAMPLER(sampler_Weave);
            void Frag(Varyings i, OUTPUT_GBUFFER(outGBuffer))
            {
                clip(i.visibility.x);
                float3 N = SafeNormalize(i.normalWS);
                float3 relief = SAMPLE_TEXTURE2D(_Weave,sampler_Weave,i.weave).rgb-.5;
                float3 paint;
                float cloth, metal, led, rough;
                if (_Equipment > 0)
                {
                    paint = i.finish.rgb;
                    cloth = abs(i.finish.a-.75)<.03;
                    metal = abs(i.finish.a-.5)<.03 ? .84 : 0;
                    led = i.finish.a<.01;
                    rough = metal>0 ? .27 : (cloth>0 || paint.r<.02 ? .76 : .41);
                }
                else
                {
                    paint = SAMPLE_TEXTURE2D(_Paint,sampler_Paint,i.paint.xy).rgb;
                    float stripe = smoothstep(.19,.57,paint.r-paint.b);
                    paint = lerp(paint*float3(.88,.85,.8),float3(.41,.024,.016),stripe);
                    metal = .78*smoothstep(.63,.88,i.paint.z);
                    cloth = 1-smoothstep(.31,.6,i.paint.z);
                    led = 0;
                    rough = lerp(.8,.25,saturate(i.paint.z));
                }
                float3 T = SafeNormalize(cross(N,abs(N.y)>.94 ? float3(1,0,0) : float3(0,1,0)));
                float3 normal = normalize(N+(T*relief.x+cross(N,T)*relief.y)*(.035+.41*cloth));
                float frost = cloth*smoothstep(.42,.91,N.y)*smoothstep(.04,.42,relief.z);
                paint = lerp(paint*(1+.29*cloth*relief.z),float3(.61,.75,.89),.27*frost);
                SurfaceData surface;
                ZERO_INITIALIZE(SurfaceData,surface);
                surface.materialFeatures = MATERIALFEATUREFLAGS_LIT_STANDARD;
                surface.baseColor = paint*(1-led);
                surface.geomNormalWS = N;
                surface.normalWS = normal;
                surface.perceptualSmoothness = saturate(1-rough-.13*relief.z);
                surface.metallic = metal;
                surface.ambientOcclusion = 1+cloth*min(0,relief.z)*.44;
                surface.specularOcclusion = surface.ambientOcclusion;
                BuiltinData data;
                ZERO_INITIALIZE(BuiltinData,data);
                uint2 pixel = (uint2)i.positionCS.xy;
                data.bakeDiffuseLighting = EuropaBounce(surface,i.positionRWS,pixel);
                data.emissiveColor = paint*led*1.55*GetInverseCurrentExposureMultiplier();
                ENCODE_INTO_GBUFFER(surface,data,pixel,outGBuffer);
            }
            ENDHLSL
        }
    }
}
