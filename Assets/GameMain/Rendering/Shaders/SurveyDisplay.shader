Shader "Europa/Survey display"
{
    Properties
    {
        [NoScaleOffset] _Atlas("Panel artwork and glyphs", 2D) = "black" {}
        _Readings("Heading, signed speed, cabin C, charge", Vector) = (0,0,20,1)
        [HideInInspector] _TopSpeed("Top speed", Float) = 6
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Cull Off
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        TEXTURE2D(_Atlas);
        SAMPLER(sampler_Atlas);
        CBUFFER_START(UnityPerMaterial)
            float4 _Readings;
            float _TopSpeed;
        CBUFFER_END
        struct Varyings { float4 positionCS : SV_POSITION; float2 uv : TEXCOORD0; };
        Varyings Vert(float3 position : POSITION, float2 uv : TEXCOORD0)
        {
            Varyings o;
            o.positionCS = TransformWorldToHClip(TransformObjectToWorld(position));
            o.uv = uv;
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
            // The last 144 rows contain 96 px cells: 0..9, R, N, D.
            float Glyph(float2 p, float index, float footprint)
            {
                if (any(abs(p) >= .5)) return 0;
                float2 uv = float2((index+.5+p.x)*96,72-p.y*144) / float2(2048,1024);
                return SAMPLE_TEXTURE2D_LOD(_Atlas,sampler_Atlas,uv,clamp(log2(max(footprint,1)),0,3)).r;
            }
            float Number(float2 p, float value, float footprint, bool pad)
            {
                float slot = round(p.x);
                if (abs(slot)>1) return 0;
                float divisor = slot < 0 ? 100 : slot > 0 ? 1 : 10;
                if (!pad && slot<0 && value<100) return 0;
                return Glyph(float2(p.x-slot,p.y),fmod(floor(value/divisor),10),footprint);
            }
            float4 Frag(Varyings i) : SV_Target
            {
                float2 p = float2(i.uv.x,1-i.uv.y)*float2(2048,1024);
                float footprint = max(fwidth(p.x),fwidth(p.y));
                float3 col = SAMPLE_TEXTURE2D(_Atlas,sampler_Atlas,i.uv).rgb;
                float3 ice = float3(.21,.8,1.2);
                float speed = abs(_Readings.y);
                if (p.y<512)
                {
                    float h = Number((p-float2(282,252))/float2(133,227),fmod(round(_Readings.x),360),footprint,true);
                    float2 v = p-float2(913,249);
                    if (p.x>1028) v.x-=48;
                    float digits = Number(v/float2(178,285),round(speed*10),footprint,false);
                    float gear = Glyph((p-float2(1520,254))/float2(157,245),11+sign(_Readings.y),footprint);
                    col += float3(.82,1,1.12)*(h+gear)+ice*digits;
                    if (p.y>=405 && p.y<441 && p.x>=620 && p.x<620+29*round(24*speed/_TopSpeed) && fmod(p.x-620,29)<22) col=ice;
                }
                else if (p.x<1024)
                {
                    bool battery = p.x>=512;
                    float value = battery ? _Readings.w*100 : _Readings.z;
                    float level = battery ? _Readings.w : saturate(value/22);
                    p.x=fmod(p.x,512);
                    col+=ice*Number((p-float2(201,695))/float2(97,161),round(value),footprint,false);
                    if (p.y>=805 && p.y<827 && p.x>=49 && p.x<49+26*round(level*16) && fmod(p.x-49,26)<20) col=ice;
                }
                return float4(col,1);
            }
            ENDHLSL
        }
    }
}
