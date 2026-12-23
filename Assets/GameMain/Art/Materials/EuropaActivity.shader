Shader "Europa/Ice Activity"
{
    Properties
    {
        _Sparkle("Crystal glints", Range(0, 2)) = 1
        _Dust("Rift dust", Range(0, 2)) = 1
        _Plume("Ice eruptions", Range(0, 2)) = 1
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent" "RenderType"="Transparent" }
        Pass
        {
            Name "Ice activity"
            Tags { "LightMode"="ForwardOnly" }
            Cull Off ZWrite Off ZTest LEqual
            Blend One One, Zero One
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            CBUFFER_START(UnityPerMaterial)
                float _Sparkle, _Dust, _Plume;
            CBUFFER_END

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv : TEXCOORD0;
                nointerpolation float4 light : TEXCOORD1;
            };

            Varyings Vert(float3 origin : POSITION, float4 data : TEXCOORD0, float4 motion : TEXCOORD1)
            {
                Varyings o;
                float phase = data.w;
                float size = motion.w;
                float2 extent = size.xx;
                float intensity;
                float time = _Time.y;
                float3 tint = float3(0.68, 0.84, 1.0);
                float sharp = 0;
                if (data.z < 0.5)
                {
                    float cycle = frac(time * (0.13 + phase * 0.09) + phase * 73.0);
                    float flash = 1.0 - smoothstep(0.0, 0.043, abs(cycle - 0.5));
                    float3 toEye = GetWorldSpaceNormalizeViewDir(TransformObjectToWorld(origin));
                    float alignment = 0;
                    if (_DirectionalLightCount > 0)
                    {
                        float3 sun = -_DirectionalLightDatas[0].forward;
                        alignment = saturate(dot(toEye, reflect(-sun, float3(0, 1, 0)))) * saturate(sun.y * 5);
                    }
                    intensity = _Sparkle * flash * alignment * alignment * 3.4;
                    tint = float3(1, 0.94, 0.84);
                    extent *= 1.0 + flash;
                    sharp = 1;
                }
                else if (data.z < 1.5)
                {
                    float life = frac(time * (0.095 + phase * 0.038) + phase);
                    origin += motion.xyz * (life * 9.0);
                    origin.x += 0.18 * sin(life * 5.0 + phase * 23.0);
                    float fade = smoothstep(0, 0.38, life) * (1.0 - smoothstep(0.54, 1, life));
                    intensity = _Dust * fade * (size < 0.1 ? 0.48 : 0.026);
                    extent *= 0.7 + life;
                }
                else
                {
                    // Independent vents stagger their bursts. Europa gravity is 1.315 m/s².
                    float age = frac((time - phase) / 72.0) * 72.0;
                    float life = age * 0.6575 / motion.y;
                    origin += motion.xyz * age;
                    origin.y -= 0.6575 * age * age;
                    float fade = smoothstep(0, 0.025, life) * (1.0 - smoothstep(0.36, 1.0, life));
                    float ascent = saturate(1.0 - 2.0 * life);
                    intensity = _Plume * fade * (size < 0.3 ? 0.25 : 0.033);
                    extent *= size < 0.3 ? float2(0.7, 1.0 + 8.0 * ascent) : float2(0.42 + life * 2.5, 1.6 + life);
                }
                float3 pos = TransformObjectToWorld(origin);
                float dist = distance(pos, GetCurrentViewPosition());
                intensity *= smoothstep(0.55, 2.5, dist) * (1.0 - smoothstep(320, 530, dist));
                o.uv = data.xy;
                o.light = float4(tint * intensity, sharp);
                if (intensity < 0.0002)
                {
                    o.positionCS = float4(0, 0, 0, 1);
                    return o;
                }
                float3 view = TransformWorldToView(pos);
                view.xy += data.xy * extent;
                o.positionCS = mul(UNITY_MATRIX_P, float4(view, 1));
                return o;
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float d = saturate(1.0 - dot(i.uv, i.uv));
                float2 axis = abs(i.uv);
                float star = exp2(-min(axis.x, axis.y) * 26.0 - dot(axis, axis) * 7.0);
                return float4(i.light.rgb * d * d * lerp(d, star, i.light.a), 0);
            }
            ENDHLSL
        }
    }
}
