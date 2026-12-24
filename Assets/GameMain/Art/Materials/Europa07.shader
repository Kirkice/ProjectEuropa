Shader "Europa/Survey Rover"
{
    Properties
    {
        [NoScaleOffset] _Paint("EU-07 livery", 2D) = "white" {}
        [NoScaleOffset] _Surface("Metal / roughness / occlusion", 2D) = "white" {}
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "EuropaSurface.hlsl"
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
        };
        Varyings Vert(float3 pos : POSITION, float3 normal : NORMAL, float2 uv : TEXCOORD0, float2 maskUV : TEXCOORD1, float4 color : COLOR)
        {
            Varyings o;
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
            Name "DepthForwardOnly"
            Tags { "LightMode"="DepthForwardOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Depth
            void Depth(Varyings i) { Airlock(i.hull); }
            ENDHLSL
        }
        Pass
        {
            Name "ForwardOnly"
            Tags { "LightMode"="ForwardOnly" }
            ZWrite Off ZTest Equal
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            TEXTURE2D(_Paint);
            SAMPLER(sampler_Paint);
            TEXTURE2D(_Surface);
            SAMPLER(sampler_Surface);
            float4 Frag(Varyings i) : SV_Target
            {
                Airlock(i.hull);
                float3 N = SafeNormalize(i.normalWS);
                float3 V = GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float3 paint = SAMPLE_TEXTURE2D(_Paint, sampler_Paint, i.uv).rgb;
                float3 mask = SAMPLE_TEXTURE2D(_Surface,sampler_Surface,i.maskUV).rgb;
                uint tag = (uint)round(i.hull.w);
                bool pane = tag == 13 || tag == 14 || tag == 16;
                bool liner = tag == 15;
                float rough = pane ? .14 : (liner ? .54 : clamp(mask.g,.23,.94));
                float metal = pane ? 0 : (liner ? .42 : mask.r);
                if (pane) paint = float3(.026,.057,.083);
                if (liner) paint = float3(.092,.128,.166);
                float3 sky = EuropaSky(reflect(-V,N),rough);
                float3 ambient = lerp(float3(.10,.14,.21),float3(.31,.41,.55),N.y*.5+.5);
                float3 color = EuropaIndirect(paint,metal,rough,dot(N,V),ambient,sky)*lerp(.36,1,mask.b);
                if (_DirectionalLightCount > 0)
                {
                    float3 sun = _DirectionalLightDatas[0].color * GetCurrentExposureMultiplier() * i.visibility.x;
                    color += EuropaDirect(paint,metal,rough,N,V,-_DirectionalLightDatas[0].forward,sun);
                }
                color *= lerp(.35,1,i.visibility.y);
                return float4(color, 1);
            }
            ENDHLSL
        }
    }
}
