Shader "Europa/Survey Rover"
{
    Properties { [NoScaleOffset] _Paint("EU-07 livery", 2D) = "white" {} }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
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
        };
        Varyings Vert(float3 pos : POSITION, float3 normal : NORMAL, float2 uv : TEXCOORD0, float4 color : COLOR)
        {
            Varyings o;
            if (_Roll.z > 0) Articulate(pos, normal, color.g);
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
            ZWrite Off ZTest Equal
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            TEXTURE2D(_Paint);
            SAMPLER(sampler_Paint);
            float4 Frag(Varyings i) : SV_Target
            {
                float3 N = SafeNormalize(i.normalWS);
                float3 V = GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float3 paint = SAMPLE_TEXTURE2D(_Paint, sampler_Paint, i.uv).rgb;
                float3 lighting = lerp(float3(0.065,0.09,0.14), float3(0.26,0.35,0.51), saturate(N.y * 0.5 + 0.5));
                lighting += float3(0.11,0.068,0.042) * saturate(dot(N, float3(-0.02,0.51,-0.86)));
                float3 specular = 0;
                if (_DirectionalLightCount > 0)
                {
                    float3 L = -_DirectionalLightDatas[0].forward;
                    float3 sun = _DirectionalLightDatas[0].color * (INV_PI * GetCurrentExposureMultiplier() * i.visibility.x);
                    float cosine = saturate(dot(N, L));
                    lighting += sun * cosine;
                    specular = sun * cosine * PositivePow(saturate(dot(N, SafeNormalize(V + L))), 48.0) * 0.42;
                }
                float rim = PositivePow(1.0 - saturate(dot(N, V)), 4.0);
                float3 color = paint * lighting + specular + float3(0.032,0.056,0.085) * rim;
                color *= lerp(0.35, 1.0, i.visibility.y);
                return float4(color, 1);
            }
            ENDHLSL
        }
    }
}
