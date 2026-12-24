Shader "Europa/EVA visor"
{
    Properties
    {
        _MainTex("Seal and optical wear", 2D) = "white" {}
        _SealDetail("Lining RGB / condensation A", 2D) = "gray" {}
    }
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
            TEXTURE2D(_SealDetail);
            SAMPLER(sampler_SealDetail);
            float4 _Wake; // exhalation, air purge, eyelid closure, Timeline seconds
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
                // Close the inner ring into a fan only while blinking or breathing on the glass.
                if ((_Wake.x + _Wake.z) > 0 && dot(radial,radial) < .32)
                {
                    radial=0;
                    pos.xy=0;
                }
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
                float4 finish=SAMPLE_TEXTURE2D(_MainTex,sampler_MainTex,uv);
                float opaque=smoothstep(.98,.995,r);
                float3 ray=reflect(eye,n);
                float grazing=saturate(dot(n,_SunDirection));
                float edge=smoothstep(.60,.99,r);
                // Beyond the atlas the inner wall continues in matte fabric, not
                // a stretched copy of the last texel at the edge of the glass.
                float3 lining=lerp(finish.rgb,float3(.002,.003,.005),smoothstep(.997,1.035,max(abs(i.radial.x),abs(i.radial.y))));
                float3 rim=lining*(2.2+1.5*saturate(-ray.y)+2.8*grazing);
                rim+=float3(.011,.017,.026)*exp2(-abs(r-1.024)*70);
                if(r>.979)
                {
                    float2 sealUV=float2(atan2(i.radial.y,i.radial.x)*(.5*INV_PI)*5, saturate((r-.987)*15.8)*.997);
                    float3 seal=SAMPLE_TEXTURE2D_LOD(_SealDetail,sampler_SealDetail,sealUV,1.15).rgb;
                    float band=smoothstep(.984,.997,r)*(1-smoothstep(1.035,1.055,r));
                    rim=lerp(rim,seal*(.48+.65*grazing+.36*saturate(-ray.y)),band);
                }
                if(opaque>=1 && _Wake.z<=0) return float4(rim,1);
                // Two interfaces separated by a small wedge, visible in raking sunlight.
                float sun=saturate(dot(-eye,_SunDirection));
                float glare=PositivePow(sun,16)+.15*PositivePow(grazing,8);
                float scratches=saturate((finish.r-.009)*8);
                float3 glint=float3(1,.62,.21)*(glare*(.026+.28*scratches)+.058*PositivePow(grazing,9)*exp2(-abs(r-.962)*92));
                float reflection=exp2(-abs(ray.y)*38)+.31*exp2(-abs(ray.y+.028)*58);
                float3 glass=finish.rgb*min(finish.a,.13)+edge*(float3(.42,.71,1)*(.018*reflection+.017*saturate(-ray.y))+glint);
                float4 lens=float4(lerp(glass,rim,opaque),lerp(min(finish.a,.15),1,opaque));
                float2 screen=i.position.xy*_ScreenSize.zw;
                UNITY_BRANCH if (_Wake.x>0 && r<.99)
                {
                    // Moisture rises from the mouth. The visor vents clear the line of sight first.
                    float2 p=i.radial;
                    float2 flow=p*float2(.31,.94)-float2(.005,.035)*_Wake.w;
                    float cloud=SAMPLE_TEXTURE2D_LOD(_SealDetail,sampler_SealDetail,flow,3).a;
                    float bead=SAMPLE_TEXTURE2D_LOD(_SealDetail,sampler_SealDetail,p*float2(1.7,6.8),0).a;
                    float2 plume=float2(p.x*.75,p.y+.56-.32*_Wake.x);
                    float wet=_Wake.x*(1-smoothstep(.18,.94,length(plume)+.13*(.5-cloud)));
                    float front=length(p*float2(.85,1))+.18*(cloud-.5)+.06*(bead-.5);
                    wet*=smoothstep(-.24,.08,front-1.46*_Wake.y+.21)*(1-opaque);
                    float2 refractUV=screen+float2(cloud-.5,bead-.5)*(.008*wet);
                    float3 scene=SampleCameraColor(saturate(refractUV),1.1+4.25*wet);
                    float3 mist=lerp(scene,float3(.46,.58,.69),wet*(.14+.13*cloud+.065*bead));
                    lens=lerp(lens,float4(mist,1),smoothstep(0,.74,wet)*.98);
                }
                if (_Wake.z>0)
                {
                    float2 p=screen*2-1;
                    float lid=abs(p.y+.085*p.x*p.x)+.23*p.x*p.x;
                    float mask=smoothstep(-.22,.07,lid+.09-1.68*(1-_Wake.z));
                    lens=lerp(lens,float4(.0002,.0004,.0008,1),mask);
                }
                return lens;
            }
            ENDHLSL
        }
    }
}
