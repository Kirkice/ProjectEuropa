Shader "Europa/EVA visor"
{
    Properties { _MainTex("Seal and optical wear", 2D) = "white" {} }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+90" "RenderType"="Transparent" }
        Pass
        {
            Name "EVA optics"
            Tags { "LightMode"="ForwardOnly" }
            Cull Off ZWrite Off ZTest Always
            Blend One OneMinusSrcAlpha, Zero One
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            TEXTURE2D(_MainTex);
            SAMPLER(sampler_MainTex);
            float3 _SunDirection;
            struct Varyings
            {
                float4 position : SV_POSITION;
                float2 radial : TEXCOORD0;
                float3 positionRWS : TEXCOORD1;
                float3 normalWS : TEXCOORD2;
            };
            Varyings Vert(float3 pos : POSITION,float2 radial : TEXCOORD0)
            {
                Varyings o;
                o.positionRWS=TransformObjectToWorld(pos);
                o.position=TransformWorldToHClip(o.positionRWS);
                o.radial=radial;
                o.normalWS=TransformObjectToWorldNormal(float3(radial*.84,sqrt(saturate(1-.7056*dot(radial,radial)))));
                return o;
            }
            float4 Frag(Varyings i) : SV_Target
            {
                float r=length(i.radial);
                float3 eye=GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float3 n=normalize(i.normalWS);
                float2 uv=.5+.5*i.radial;
                // Only defocus the near lining, never the landscape or the optical centre.
                float blur=smoothstep(.969,1.01,r);
                float4 finish=SAMPLE_TEXTURE2D_LOD(_MainTex,sampler_MainTex,uv,blur*3.15);
                float opaque=smoothstep(.98,.995,r);
                float3 ray=reflect(eye,n);
                float grazing=saturate(dot(n,_SunDirection));
                float edge=smoothstep(.60,.99,r);
                // Beyond the atlas the inner wall continues in matte fabric, not
                // a stretched copy of the last texel at the edge of the glass.
                float3 lining=lerp(finish.rgb,float3(.002,.003,.005),smoothstep(.997,1.035,max(abs(i.radial.x),abs(i.radial.y))));
                float3 rim=lining*(2.2+1.5*saturate(-ray.y)+2.8*grazing);
                rim+=float3(.011,.017,.026)*exp2(-abs(r-1.024)*70);
                if(opaque>=1) return float4(rim,1);
                // Two interfaces separated by a small wedge, visible in raking sunlight.
                float sun=saturate(dot(-eye,_SunDirection));
                float glare=PositivePow(sun,16)+.15*PositivePow(grazing,8);
                float scratches=saturate((finish.r-.009)*8);
                float3 glint=float3(1,.62,.21)*(glare*(.026+.28*scratches)+.058*PositivePow(grazing,9)*exp2(-abs(r-.962)*92));
                float reflection=exp2(-abs(ray.y)*38)+.31*exp2(-abs(ray.y+.028)*58);
                float3 glass=finish.rgb*min(finish.a,.13)+edge*(float3(.42,.71,1)*(.018*reflection+.017*saturate(-ray.y))+glint);
                return float4(lerp(glass,rim,opaque),lerp(min(finish.a,.15),1,opaque));
            }
            ENDHLSL
        }
    }
}
