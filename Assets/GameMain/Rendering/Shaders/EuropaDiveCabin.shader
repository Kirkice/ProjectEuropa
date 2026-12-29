Shader "Europa/Pressure cabin"
{
    Properties
    {
        [NoScaleOffset] _Atlas("Panel artwork / digits", 2D) = "black" {}
        [Enum(Housing,0,Instruments,1,Gloves,2,Window,3)] _Part("Part", Float) = 0
        _Flight("Depth, speed, heading, rudder", Vector) = (0,0,0,0)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+70" "RenderType"="Transparent" }
        Pass
        {
            Tags { "LightMode"="ForwardOnly" }
            ZWrite On ZTest LEqual Cull Off Blend SrcAlpha OneMinusSrcAlpha
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            TEXTURE2D(_Atlas); SAMPLER(sampler_Atlas);
            CBUFFER_START(UnityPerMaterial)
                float4 _Flight;
                float _Part;
            CBUFFER_END
            float _OceanWaterLevel;
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 normal : TEXCOORD0;
                float3 eye : TEXCOORD1;
                float2 uv : TEXCOORD2;
                float4 paint : COLOR;
            };
            Varyings Vert(float3 position : POSITION, float3 normal : NORMAL, float2 uv : TEXCOORD0, float4 paint : COLOR)
            {
                Varyings o;
                float3 p = TransformObjectToWorld(position);
                o.eye = TransformWorldToView(p);
                o.normal = TransformWorldToViewDir(TransformObjectToWorldNormal(normal));
                o.positionCS = TransformWorldToHClip(p);
                // The cabin uses a fixed lens. Changing the pilot's world FOV
                // must not expose the back of the console or stretch the LCD.
                float aspect = abs(UNITY_MATRIX_P._m11 / UNITY_MATRIX_P._m00);
                float side = smoothstep(0.76, 0.95, abs(o.eye.x) / max(0.01, -o.eye.z));
                float2 mount = float2(1.34 / lerp(aspect, 16.0 / 9.0, side), 1.34);
                o.positionCS.xy = o.eye.xy * mount;
                o.positionCS.y *= sign(UNITY_MATRIX_P._m11);
                // Reserve a thin depth range for the dry cabin. Waves must not
                // cut through the controls when the eye crosses the surface.
                o.positionCS.z = lerp(UNITY_NEAR_CLIP_VALUE * o.positionCS.w, o.positionCS.z, 0.025);
                o.uv = uv;
                o.paint = paint;
                return o;
            }
            float Glyph(float2 p, float index)
            {
                float2 uv = (float2(index, 0) + saturate(p)) * float2(1.0/12.0, 0.5);
                return SAMPLE_TEXTURE2D_LOD(_Atlas, sampler_Atlas, uv, 1.0).r;
            }
            float3 Instruments(float2 uv)
            {
                float3 color = SAMPLE_TEXTURE2D(_Atlas, sampler_Atlas, uv * float2(1,0.5) + float2(0,0.5)).rgb;
                float sector = floor(uv.x * 3);
                float value = sector == 0 ? min(999, round(_Flight.x)) : sector == 1 ? fmod(round(_Flight.z),360) : min(99, round(abs(_Flight.y)*10));
                float2 p = float2((frac(uv.x*3)-0.5)*6.6 + 1.5, (uv.y-0.45)*1.62+0.5);
                float digit = floor(p.x);
                if (digit >= 0 && digit < 3 && p.y > 0 && p.y < 1)
                {
                    float index = fmod(floor(value / (digit == 0 ? 100 : digit == 1 ? 10 : 1)), 10);
                    if (sector == 2 && digit == 0) index = _Flight.y < -0.05 ? 10 : 11;
                    color += Glyph(frac(p), index) * float3(0.86,1.45,1.65);
                }
                if (sector == 1 && uv.y < 0.14)
                {
                    float x = frac(uv.x*3) - 0.5;
                    if (abs(x - _Flight.w*0.38) < 0.017) color += float3(1.6,0.66,0.06);
                }
                return color;
            }
            float4 Frag(Varyings i) : SV_Target
            {
                float3 V = SafeNormalize(-i.eye);
                float3 N = SafeNormalize(i.normal);
                if (dot(N,V) < 0) N = -N;
                float3 R = reflect(-V,N);
                float rim = pow(1.0 - saturate(dot(N,V)), 4.0);
                float depth = max(0.0, _OceanWaterLevel - GetAbsolutePositionWS(GetCurrentViewPosition()).y);
                float sun = exp(-0.038 * depth);
                if (_Part == 3)
                {
                    float edge = smoothstep(0.62, 1.0, i.uv.x);
                    float reflection = exp(-abs(V.y - 0.49 + V.x*V.x*0.29)*80.0);
                    return float4(float3(0.22,0.69,0.78), edge * (0.024 + sun*0.048 + 0.12*reflection));
                }
                if (_Part == 1) return float4(Instruments(i.uv),1);
                float3 base = i.paint.rgb;
                float gloss = i.paint.a;
                if (_Part == 2)
                {
                    base = SAMPLE_TEXTURE2D(_Atlas, sampler_Atlas, i.uv).rgb * float3(0.46,0.59,0.66);
                    gloss = 0.27;
                }
                else if (gloss < 0.01) return float4(base * 2.4,1);
                float key = saturate(dot(N,normalize(float3(-0.34,0.84,-0.45))));
                float3 fill = float3(0.19,0.33,0.45) * (0.32 + 0.68*sun) * (0.7 + 0.3*N.y);
                float3 daylight = lerp(float3(0.09,0.23,0.32), float3(1.04,1.17,1.19), sun);
                float3 light = fill + daylight*key + float3(0.11,0.14,0.15)*saturate(N.z);
                float strip = exp(-abs(R.y-0.63)*23.0) + 0.65*exp(-abs(abs(R.x)-0.8)*40.0);
                float3 spec = (strip*gloss*gloss*0.48 + rim*gloss*0.39) * daylight;
                float bounce = saturate(1.0 - length((i.eye - float3(0,-0.31,-0.58))*float3(2.6,6,5)));
                return float4(base * light + spec + float3(0.01,0.36,0.48)*bounce*bounce*(0.18+gloss),1);
            }
            ENDHLSL
        }
    }
}
