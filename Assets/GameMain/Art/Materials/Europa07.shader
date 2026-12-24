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
            float4 hull : TEXCOORD4;
            float2 maskUV : TEXCOORD5;
            float2 grainUV : TEXCOORD6;
        };
        Varyings Vert(float3 pos : POSITION, float3 normal : NORMAL, float2 uv : TEXCOORD0, float2 maskUV : TEXCOORD1, float4 color : COLOR)
        {
            Varyings o;
            // Object-locked finish, independent of both livery seams and animated parts.
            o.grainUV = (pos.zy + pos.x*float2(.73,.61))*2.7;
            if (_Roll.z > 0) Articulate(pos, normal, color.g);
            // COLOR.a: door and handle (12), moving glass (13), fixed glass (14),
            // reversed inner faces of the door (15) and pane (16).
            float tag = round(color.a*255);
            if (_Roll.w*pos.x > 0 && (tag == 12 || tag == 13 || tag == 15 || tag == 16))
            {
                float s,c;
                sincos(-1.47*_Roll.w,s,c);
                float2x2 hinge = float2x2(c,s,-s,c);
                float2 pivot = float2(sign(pos.x)*.77,2.69);
                pos.xz = mul(hinge,pos.xz-pivot)+pivot;
                normal.xz = mul(hinge,normal.xz);
            }
            o.hull = float4(pos,tag);
            o.maskUV = maskUV;
            o.positionRWS = TransformObjectToWorld(pos);
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normalWS = TransformObjectToWorldNormal(normal);
            o.uv = uv;
            o.visibility = color.rb; // baked solar visibility and clearance above the ice
            return o;
        }
        void Airlock(float4 hull)
        {
            if (_Roll.w == 0) return;
            hull.w = round(hull.w);
            float side = sign(_Roll.w);
            if (hull.w != 14 && hull.w != 255 && hull.x*side > 0) return;
            float3 eye = TransformWorldToObject(GetCurrentViewPosition());
            float3 ray = hull.xyz-eye;
            float2 yz = eye.yz + ray.yz * ((side*eye.x-.94)/max(.001,-side*ray.x));
            if (side*hull.x < 1.04 && -side*ray.x > 0)
                clip(max(abs(yz.x-1.74)-.36-.15*abs(_Roll.w),abs(yz.y-1.94)-.55));
        }
        ENDHLSL
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Depth
            void Depth(Varyings i) { Airlock(i.hull); }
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
                Airlock(i.hull);
                uint tag = (uint)round(i.hull.w);
                bool pane = tag == 13 || tag == 14 || tag == 16;
                bool liner = tag == 15;
                float3 paint = SAMPLE_TEXTURE2D(_Paint,sampler_Paint,i.uv).rgb;
                float3 mask = SAMPLE_TEXTURE2D(_Surface,sampler_Surface,i.maskUV).rgb;
                float3 grain = SAMPLE_TEXTURE2D(_Grain,sampler_Grain,i.grainUV).rgb-.5;
                float3 N = SafeNormalize(i.normalWS);
                float3 T = SafeNormalize(cross(N,abs(N.y)>.95 ? float3(1,0,0) : float3(0,1,0)));
                float enamel = smoothstep(.19,.55,max(paint.r,paint.b));
                float dirt = saturate((.83-i.hull.y)*1.38 + grain.z*.27);
                float frost = dirt*saturate(N.y+.28)*.42;
                float rough = clamp(mask.g*.59+.23-.13*enamel+grain.z*.27,.27,.89);
                float metal = mask.r*(1-.96*enamel);
                paint = lerp(paint*(.91+grain.z*.12),float3(.46,.57,.69),frost);
                if (pane) { paint=float3(.019,.044,.069); metal=.08; rough=.135+grain.z*.055; }
                if (liner) { paint=float3(.092,.128,.166); metal=.42; rough=.54; }
                float ao = lerp(.36,1,mask.b)*lerp(.48,1,i.visibility.y)*lerp(.56,1,i.visibility.x);
                SurfaceData surface;
                ZERO_INITIALIZE(SurfaceData,surface);
                surface.materialFeatures = MATERIALFEATUREFLAGS_LIT_STANDARD;
                surface.baseColor = paint;
                surface.geomNormalWS = N;
                surface.normalWS = normalize(N + (T*grain.x + cross(N,T)*grain.y)*(pane?.006:.18));
                surface.perceptualSmoothness = 1-lerp(rough,.81,frost);
                surface.metallic = metal*(1-frost);
                surface.ambientOcclusion = ao;
                surface.specularOcclusion = lerp(ao,1,.24);
                BuiltinData data;
                ZERO_INITIALIZE(BuiltinData,data);
                uint2 pixel = (uint2)i.positionCS.xy;
                // The procedural ice is absent from the baked probes. Approximate
                // its lower hemisphere radiance, retaining HDRP's direct shadows.
                float3 gi = SampleBakedGI(i.positionRWS,surface.normalWS,pixel,0,0);
                float3 ice = float3(.31,.46,.71)*(.52-.36*N.y);
                float3 reflected = 0;
                if (pane || metal > .45)
                {
                    float3 V = GetWorldSpaceNormalizeViewDir(i.positionRWS);
                    float3 R = reflect(-V,surface.normalWS);
                    float3 F = F_Schlick(lerp(.04,paint,metal),saturate(dot(N,V)));
                    reflected = EuropaSky(R,rough)*F*(1-rough*.8);
                    // Broad blue scatter in the laminated side panes; exposed
                    // glazing must not inherit the dark cavity mask behind it.
                    if (pane)
                    {
                        ao = .95;
                        reflected += float3(.022,.06,.112)*saturate(1.1-R.y)*(.45+.55*saturate(2.6-i.hull.y));
                        surface.ambientOcclusion = ao;
                        surface.specularOcclusion = 1;
                    }
                }
                float3 diffuse = paint*(1-surface.metallic);
                data.bakeDiffuseLighting = gi*diffuse + (ice*diffuse+reflected)*GetInverseCurrentExposureMultiplier();
                ENCODE_INTO_GBUFFER(surface,data,pixel,outGBuffer);
            }
            ENDHLSL
        }
    }
}
