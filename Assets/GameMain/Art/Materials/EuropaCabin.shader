Shader "Europa/Pressure cabin"
{
    Properties
    {
        [HideInInspector] _CabinPower("Power", Float) = 0
        [HideInInspector] _Exterior("Exposed to sky", Float) = 0
        [HideInInspector] _Passage("Interior corridor", Float) = 0
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "EuropaSurface.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Lighting/AtmosphericScattering/EuropaMist.hlsl"
        #include "EuropaPassage.hlsl"
        CBUFFER_START(UnityPerMaterial)
            float _CabinPower, _Exterior, _Passage;
            float4x4 _HullInverse;
        CBUFFER_END
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float3 normalWS : TEXCOORD1;
            float4 paint : COLOR;
        };
        Varyings Vert(float3 pos : POSITION, float3 normal : NORMAL, float4 paint : COLOR)
        {
            Varyings o;
            if (_Passage > 0 && !InsidePassage(mul(_HullInverse,float4(GetAbsolutePositionWS(GetCurrentViewPosition()),1)).xyz))
            {
                ZERO_INITIALIZE(Varyings,o);
                o.positionCS = float4(2,0,0,1);
                return o;
            }
            o.positionRWS = TransformObjectToWorld(pos);
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normalWS = TransformObjectToWorldNormal(normal);
            o.paint = paint;
            return o;
        }
        ENDHLSL
        Pass
        {
            Name "DepthForwardOnly"
            Tags { "LightMode"="DepthForwardOnly" }
            ZWrite On ColorMask 0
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
            float4 Frag(Varyings i) : SV_Target
            {
                float3 N = normalize(i.normalWS);
                float3 V = GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float3 base = i.paint.rgb;
                if (i.paint.a < .01)
                {
                    float3 lamp = base * (base.r > base.b ? lerp(.95,1.42,_CabinPower) : lerp(.06,1.65,_CabinPower));
                    float3 specular = 0;
                    if (_Exterior > 0) ApplyEuropaSurfaceMist(i.positionRWS, GetCurrentExposureMultiplier(), lamp, specular);
                    return float4(lamp,1);
                }
                float3 p = mul(_HullInverse,float4(GetAbsolutePositionWS(i.positionRWS),1)).xyz;
                float3 n = normalize(mul((float3x3)_HullInverse,N));
                float3 v = normalize(mul((float3x3)_HullInverse,V));
                float3 r = reflect(-v,n);
                float metal = i.paint.a < .9 ? .78 : .025;
                float rough = i.paint.a < .9 ? .33 : (base.b < .05 ? .79 : .46);
                if (_Exterior > 0)
                {
                    float3 sky = EuropaSky(reflect(-V,N),rough);
                    float3 ambient = float3(.25,.34,.46)*(.83+.32*N.y);
                    float3 exterior = EuropaIndirect(base,metal,rough,dot(N,V),ambient,sky);
                    if (_DirectionalLightCount > 0)
                        exterior += EuropaDirect(base,metal,rough,N,V,-_DirectionalLightDatas[0].forward,
                            _DirectionalLightDatas[0].color*GetCurrentExposureMultiplier());
                    float3 specular = 0;
                    ApplyEuropaSurfaceMist(i.positionRWS, GetCurrentExposureMultiplier(), exterior, specular);
                    return float4(exterior,1);
                }
                float3 light = lerp(float3(.19,.105,.068),float3(.78,1.02,1.31),_CabinPower);
                float3 ambient = CabinIrradiance(n.y,_CabinPower);
                // Project the reflection onto the two overhead light rails in vehicle space.
                float roof = p.x + r.x*max(.08,2.75-p.y)/max(.04,r.y);
                float spread = .045 + rough*rough*1.25;
                float rail = saturate(1-abs(abs(roof)-.69)/spread)*saturate(r.y*6);
                float3 env = light*(.19+rail*rail*.82/spread);
                env += EuropaSky(reflect(-V,N),rough)*saturate(r.z*2)*smoothstep(-.4,1.7,p.z);
                float3 col = EuropaIndirect(base,metal,rough,dot(n,v),ambient,env);
                float3 toRail = float3((p.x>0?.69:-.69)-p.x,max(.03,2.71-p.y),.36);
                col += EuropaDirect(base,metal,rough,n,v,normalize(toRail),light*2.1/(.75+dot(toRail,toRail)));
                col += EuropaDirect(base,metal,rough,n,v,normalize(float3(.12,.48,1)),float3(.84,1.25,1.68)*smoothstep(-1,1.6,p.z));
                return float4(col,1);
            }
            ENDHLSL
        }
    }
}
