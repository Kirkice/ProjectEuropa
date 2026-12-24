Shader "Europa/EVA Suit"
{
    Properties { [NoScaleOffset] _Paint("EU-07 flight suit", 2D) = "white" {} }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" "DisableBatching"="True" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"

        float4x4 _Joints[13];
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float3 normalWS : TEXCOORD1;
            float3 paint : TEXCOORD2;
            float neck : TEXCOORD3;
        };
        Varyings Vert(float3 pos : POSITION, float3 normal : NORMAL, float2 uv : TEXCOORD0, float2 rig : TEXCOORD1)
        {
            Varyings o;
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
            o.neck = min(1.34-pos.y, max(.276-abs(pos.x),.69-pos.y));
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
            void Depth(Varyings i) { clip(i.neck); }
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
                clip(i.neck);
                float3 N = SafeNormalize(i.normalWS);
                float3 V = GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float3 R = reflect(-V, N);
                float gloss = i.paint.z;
                float3 albedo = SAMPLE_TEXTURE2D(_Paint, sampler_Paint, i.paint.xy).rgb;
                float rim = PositivePow(1.0 - saturate(dot(N,V)), 4.0);
                float3 ambient = lerp(float3(0.065,0.09,0.14), float3(0.26,0.35,0.51), N.y * 0.5 + 0.5);
                ambient += float3(0.11,0.068,0.042) * saturate(dot(N, float3(-0.02,0.51,-0.86)));
                float3 diffuse = ambient;
                float3 spec = 0;
                if (_DirectionalLightCount > 0)
                {
                    float3 L = -_DirectionalLightDatas[0].forward;
                    float3 sun = _DirectionalLightDatas[0].color * (INV_PI * GetCurrentExposureMultiplier());
                    float nl = saturate(dot(N,L));
                    diffuse += sun * nl;
                    float nh = saturate(dot(N, SafeNormalize(V + L)));
                    spec = sun * nl * PositivePow(nh, 16 + 360 * gloss * gloss) * (0.06 + gloss * gloss * 4);
                }
                float3 color = albedo * diffuse + spec + float3(0.08,0.13,0.21) * rim;
                if (gloss > 0.98)
                {
                    // Gold-coated shield: dark sky above a cold broken ice horizon.
                    float h = R.y + 0.022 * sin(R.x * 17 + R.z * 11) + 0.009 * sin(R.z * 43);
                    float ice = 1 - smoothstep(-0.045, 0.018, h);
                    float band = exp2(-abs(h) * 31);
                    float3 gold = float3(1, 0.49, 0.105);
                    color = gold * (0.026 + ice * (0.39 + h * 0.26) + band * 0.43 + spec);
                    color += rim * float3(0.65,0.57,0.39);
                }
                return float4(color, 1);
            }
            ENDHLSL
        }
    }
}
