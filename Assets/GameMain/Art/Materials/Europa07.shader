Shader "Europa/Survey Rover"
{
    Properties
    {
        [NoScaleOffset] _Paint("EU-07 livery", 2D) = "white" {}
        [NoScaleOffset] _Surface("Metal / roughness / occlusion", 2D) = "white" {}
        [NoScaleOffset] _Grain("Finish normal XY / wear", 2D) = "gray" {}
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/ShaderPass/FragInputs.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipeline/ShaderPass/ShaderPass.cs.hlsl"
        float4x4 _LabPose, _CargoPose;
        float4 _Roll;
        void Articulate(inout float3 pos, inout float3 normal, float id)
        {
            // COLOR.g = module * 4 + axle (zero denotes the rigid body).
            uint part = (uint)round(id * 255);
            uint axle = part % 4;
            uint module = part / 4;
            if (axle != 0)
            {
                float3 centers = module == 0 ? float3(-2.079, -0.6846, 2.6166)
                    : float3(-4.158, -5.9934, -7.8078) - (module - 1) * 4.956;
                float2 hub = float2(module == 0 && axle == 3 ? 0.475 : 0.483, centers[axle-1]);
                float2x2 roll = float2x2(_Roll.y, -_Roll.x, _Roll.x, _Roll.y);
                pos.yz = mul(roll, pos.yz - hub) + hub;
                normal.yz = mul(roll, normal.yz);
            }
            if (module != 0)
            {
                float4x4 pose = module == 1 ? _LabPose : _CargoPose;
                pos = mul(pose, float4(pos, 1)).xyz;
                normal = mul((float3x3)pose, normal);
            }
        }
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float3 normalWS : TEXCOORD1;
            float2 uv : TEXCOORD2;
            float2 visibility : TEXCOORD3;
            float2 heightTag : TEXCOORD4;
            float2 maskUV : TEXCOORD5;
            float2 grainUV : TEXCOORD6;
        };
        Varyings Vert(float3 pos : POSITION, float3 normal : NORMAL, float2 uv : TEXCOORD0, float2 maskUV : TEXCOORD1, float4 color : COLOR)
        {
            Varyings o;
            // Object-locked finish, independent of both livery seams and animated parts.
            o.grainUV = (pos.zy + pos.x*float2(.73,.61))*2.7;
            if (_Roll.z > 0) Articulate(pos, normal, color.g);
            // Detached leaves have their own object space, with the origin on the hinge.
            float height = pos.y + (_Roll.z > 0 ? 0 : 1.65);
            o.heightTag = float2(height,round(color.a*255));
            o.maskUV = maskUV;
            o.positionRWS = TransformObjectToWorld(pos);
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normalWS = TransformObjectToWorldNormal(normal);
            o.uv = uv;
            o.visibility = color.rb; // baked solar visibility and clearance above the ice
            return o;
        }
        ENDHLSL
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode"="ShadowCaster" }
            ZWrite On ColorMask 0 ZClip [_ZClip]
            HLSLPROGRAM
            #pragma vertex Shadow
            #pragma fragment Depth
            float4 Shadow(float3 pos : POSITION, float3 normal : NORMAL, float4 color : COLOR) : SV_POSITION
            {
                if (_Roll.z > 0) Articulate(pos,normal,color.g);
                return TransformObjectToHClip(pos);
            }
            void Depth() {}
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
            void Depth() {}
            ENDHLSL
        }
        Pass
        {
            // All project quality tiers use HDRP deferred. Keep the articulated
            // vertex stage and write native Lit buffers for the HDRP light loop.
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
            TEXTURE2D(_Grain);
            SAMPLER(sampler_Grain);
            TEXTURE2D(_Paint);
            SAMPLER(sampler_Paint);
            TEXTURE2D(_Surface);
            SAMPLER(sampler_Surface);
            void Frag(Varyings i, OUTPUT_GBUFFER(outGBuffer))
            {
                uint tag = (uint)round(i.heightTag.y);
                bool liner = tag == 15;
                float3 paint = SAMPLE_TEXTURE2D(_Paint,sampler_Paint,i.uv).rgb;
                float3 mask = SAMPLE_TEXTURE2D(_Surface,sampler_Surface,i.maskUV).rgb;
                float3 grain = SAMPLE_TEXTURE2D(_Grain,sampler_Grain,i.grainUV).rgb-.5;
                float3 N = SafeNormalize(i.normalWS);
                float3 T = SafeNormalize(cross(N,abs(N.y)>.95 ? float3(1,0,0) : float3(0,1,0)));
                float enamel = smoothstep(.13,.36,max(paint.r,paint.b));
                float rough = lerp(.23,.68,mask.g)-.085*enamel;
                float metal = mask.r*(1-enamel)*smoothstep(.015,.09,max(paint.r,paint.b));
                if(tag==12) { metal=.035; rough=.303; }
                if (liner) { paint=float3(.042,.06,.074); metal=.23; rough=.48; }
                // Machined fittings share the chassis draw and its wheel/trailer transforms.
                if (tag>=32 && tag<=39)
                {
                    static const float3 finish[8] = {
                        float3(.032,.041,.049),float3(.52,.48,.39),float3(.31,.029,.017),
                        float3(.36,.387,.39),float3(.014,.017,.02),float3(.95,.245,.019),
                        float3(.98,.64,.27),float3(.64,.88,1)
                    };
                    paint=finish[tag-32]*(.94+.16*grain.z);
                    metal=tag==35 ? .86 : .045;
                    rough=(tag==35 ? .32 : (tag==36 ? .8 : .44))+.115*grain.z;
                    mask.b=1;
                }
                // R is cosine-weighted visibility baked against the assembled convoy.
                // B is the welded normal discontinuity, independent of UV seams.
                float ao=lerp(.23,1,sqrt(saturate(i.visibility.x)))*lerp(.52,1,mask.b);
                float breakup=SAMPLE_TEXTURE2D(_Grain,sampler_Grain,i.grainUV*.158).b;
                // The stamped leaves have coincident inner and outer skins. Do not
                // interpret their opposing normals as an exposed edge across the panel.
                float wear=smoothstep(.717,.89,grain.z+breakup*.37+i.visibility.y*.41)
                    *smoothstep(.37,.83,i.visibility.y)*smoothstep(.24,.72,ao);
                if(tag==12 || liner || tag==36 || tag==38 || tag==39) wear=0;
                float skirt=saturate(1.12-i.heightTag.x);
                float frost=smoothstep(.43,.76,breakup+.26*grain.z+.31*skirt)
                    *smoothstep(.21,.87,N.y+.44*grain.z)*(.34+.44*skirt)*ao;
                paint=lerp(paint*(1+grain.z*.13),float3(.42,.405,.374),wear);
                metal=lerp(metal,.93,wear)*(1-frost);
                rough=clamp(lerp(rough,.234,wear)+.21*grain.z+.115*(breakup-.5),.188,.86);
                paint=lerp(paint,float3(.59,.72,.82),frost);
                SurfaceData surface;
                ZERO_INITIALIZE(SurfaceData,surface);
                surface.materialFeatures = MATERIALFEATUREFLAGS_LIT_STANDARD;
                surface.baseColor = paint;
                surface.geomNormalWS = N;
                surface.normalWS = normalize(N + (T*grain.x + cross(N,T)*grain.y)*(.11+.19*frost));
                surface.perceptualSmoothness = 1-lerp(rough,.81,frost);
                surface.metallic = metal;
                surface.ambientOcclusion = ao;
                surface.specularOcclusion = lerp(ao,1,.12);
                BuiltinData data;
                ZERO_INITIALIZE(BuiltinData,data);
                uint2 pixel = (uint2)i.positionCS.xy;
                // HDRP handles sun, specular IBL and shadowing. Add only diffuse
                // bounce from the ice, driven by the same incident sun as the ground.
                float3 irradiance=SampleBakedGI(i.positionRWS,surface.normalWS,pixel,0,0);
                if (_DirectionalLightCount>0)
                {
                    float3 L=-_DirectionalLightDatas[0].forward;
                    float3 incident=_DirectionalLightDatas[0].color*(INV_PI*saturate(L.y));
                    irradiance+=incident*float3(.41,.56,.73)*(.49-.42*N.y);
                }
                // The ice and deep-space shaders also carry pre-exposed radiance
                // (snow scatter and Jupiter), which is absent from the light probes.
                float3 V=GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float3 sky=lerp(float3(.115,.168,.241),float3(.036,.055,.098),N.y*.5+.5);
                float3 ice=EuropaSky(reflect(-V,surface.normalWS),rough);
                float3 indirect=EuropaIndirect(paint,metal,rough,saturate(dot(N,V)),sky,ice*.52);
                data.bakeDiffuseLighting=irradiance*paint*(1-metal)+indirect*GetInverseCurrentExposureMultiplier();
                if(tag==38 || tag==39) data.emissiveColor=paint*2.4*GetInverseCurrentExposureMultiplier();
                ENCODE_INTO_GBUFFER(surface,data,pixel,outGBuffer);
            }
            ENDHLSL
        }
    }
}
